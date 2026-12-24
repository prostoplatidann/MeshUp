import 'package:flutter/material.dart';
import 'package:meshup_app/features/frog_guide/companion/lane.dart';
import 'package:meshup_app/features/frog_guide/companion/events.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/features/book_catalog/library_body.dart';
import 'package:meshup_app/features/frog_guide/target.dart';
import 'package:meshup_app/features/local_reader/reader_store.dart';
import 'package:meshup_app/ui/screens/home_shell.dart';
import 'package:meshup_app/ui/screens/settings_screen.dart';

import 'reader_attachment_test.dart' as fixture;

void main() {
  testWidgets(
      'real mobile home/profile → opt-in reader → local narrative → shelf → progress → hide and restore',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);

    // A confirmed but entirely synthetic owner allows testing the native shelf
    // contract. The real demo uses an intentionally temporary, in-memory shelf.
    // No login, MESH request, actual account or Android device is involved.
    final api = fixture.FixtureApi();
    final ctrl = fixture.FixtureCtrl(api);
    addTearDown(ctrl.dispose);
    final owner = readerOwnerForSession(ctrl.session);
    expect(owner, matches(RegExp(r'^[0-9a-f]{64}$')));
    final disk = <String, String>{};
    final storeCalls = <MethodCall>[];
    final nativeCalls = <MethodCall>[];
    final messenger = t.binding.defaultBinaryMessenger;
    const native = MethodChannel('ru.meshup/native');
    messenger.setMockMethodCallHandler(ReaderStore.channel, (call) async {
      storeCalls.add(call);
      expect(call.method, anyOf('load', 'save', 'revokeAttachmentAccess'));
      if (call.method == 'revokeAttachmentAccess') return true;
      final args = call.arguments as Map;
      expect(args['owner'], owner);
      switch (call.method) {
        case 'load':
          expect(args.keys.toSet(), {'owner'});
          return disk[owner];
        case 'save':
          expect(args.keys.toSet(), {'owner', 'payload'});
          final payload = args['payload'] as String;
          ReaderShelf.decode(payload);
          disk[owner!] = payload;
          return true;
      }
      throw StateError('Unexpected method');
    });
    messenger.setMockMethodCallHandler(native, (call) async {
      nativeCalls.add(call);
      return false;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(ReaderStore.channel, null);
      messenger.setMockMethodCallHandler(native, null);
    });

    // IndexedStack retains unrelated school/diary widgets, which can keep
    // their progress indicators ticking in a partially initialized fixture.
    // Wait for bounded navigation frames, not every unrelated animation.
    Future<void> land() async {
      for (final ms in [1, 16, 400, 350, 16]) {
        await t.pump(Duration(milliseconds: ms));
      }
    }

    await t.pumpWidget(MaterialApp(
      home: ListenableBuilder(
        listenable: ctrl,
        builder: (_, __) => HomeShell(ctrl: ctrl),
      ),
    ));
    await land();
    expect(find.byType(HomeShell), findsOneWidget);
    expect(ctrl.activeNavTabs, isNot(contains(NavTabId.reader)));

    Finder tab(NavTabId id) => find.byWidgetPredicate(
        (w) => w is FrogTarget && w.id == 'navigation.${id.name}');
    expect(tab(NavTabId.reader), findsNothing);

    Future<void> tapVisible(Finder f) async {
      expect(f, findsOneWidget);
      await t.ensureVisible(f);
      if (f.hitTestable().evaluate().isEmpty) {
        await Scrollable.ensureVisible(t.element(f), alignment: .5);
        await land();
      }
      expect(f.hitTestable(), findsOneWidget);
      await t.tap(f.hitTestable());
      await land();
    }

    Future<void> chooseTab(NavTabId id) => tapVisible(tab(id));

    Future<void> profileNavigation() async {
      await chooseTab(NavTabId.profile);
      final profile = find.byKey(const ValueKey('tab_profile'));
      expect(profile, findsOneWidget);
      final field =
          find.descendant(of: profile, matching: find.byType(TextField)).first;
      await t.ensureVisible(field);
      await t.enterText(field, 'Вкладки нижней');
      await land();
      t.testTextInput.hide();
      await tapVisible(find.text('Вкладки нижней панели'));
      expect(find.byType(NavigationCustomizationPage), findsOneWidget);
    }

    Finder navigationScrollable() => find
        .descendant(
            of: find.byType(NavigationCustomizationPage),
            matching: find.byType(Scrollable))
        .first;

    await profileNavigation();
    debugPrint('catalog e2e: profile navigation');
    await tapVisible(find.text('Все 7 вкладок'));
    expect(ctrl.activeNavTabs, NavTabId.values);
    await t.pageBack();
    await land();
    for (final id in NavTabId.values) {
      expect(tab(id), findsOneWidget, reason: 'Seven actual bottom tabs');
      expect(tab(id).hitTestable(), findsOneWidget);
    }
    expect(t.takeException(), isNull); // narrow seven-tab layout
    await chooseTab(NavTabId.reader);
    debugPrint('catalog e2e: reader tab');
    expect(find.byType(CatalogLibraryBody), findsOneWidget);
    expect(find.text('Моя полка · 0'), findsOneWidget);
    expect(disk, isEmpty);

    final search = find.byKey(const ValueKey('catalog_search'));
    await t.ensureVisible(search);
    await t.enterText(search, 'чехов хамелеон');
    await land();
    t.testTextInput.hide();
    expect(find.text('Результаты · 1'), findsOneWidget);
    final card = find
        .text('Хамелеон')
        .last; // Caption on the same visible card as its cover.
    final scroll = find
        .descendant(
            of: find.byType(CatalogLibraryBody),
            matching: find.byType(Scrollable))
        .first;
    if (card.evaluate().isEmpty) {
      await t.scrollUntilVisible(card, 250, scrollable: scroll);
    }
    await tapVisible(card);
    expect(find.text('К списку книг'), findsOneWidget);
    expect(find.text('Готово к чтению офлайн'), findsOneWidget);

    final preview = find.text('Временное чтение · не сохранено на полку');
    final literaryText = find.byWidgetPredicate((w) =>
        w is SelectableText &&
        (w.data?.contains(
                'Через базарную площадь идёт полицейский надзиратель Очумелов') ??
            false));

    Future<void> assetAction(Finder button, Finder ready) async {
      if (button.evaluate().isEmpty) {
        await t.scrollUntilVisible(button, 220, scrollable: scroll);
      }
      await t.ensureVisible(button);
      expect(button.hitTestable(), findsOneWidget);
      await t.runAsync(() async {
        // A preview was opened inside the real async zone to read rootBundle.
        // On returning its continuation must run in that zone before a new tap.
        for (var i = 0;
            i < 50 &&
                find.byType(CatalogLibraryBody).evaluate().isNotEmpty &&
                t
                    .widget<CatalogLibraryBody>(find.byType(CatalogLibraryBody))
                    .busy;
            i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await t.pump();
        }
        expect(
            t.widget<CatalogLibraryBody>(find.byType(CatalogLibraryBody)).busy,
            isFalse);

        await t.tap(button.hitTestable());
        for (var i = 0; i < 100 && ready.evaluate().isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await t.pump();
        }
      });
      await land();
      if (ready.evaluate().isEmpty) {
        debugPrint(
            'catalog e2e: store calls ${storeCalls.map((c) => c.method).toList()}, saved owners ${disk.length}, error: ${find.textContaining("Не удалось").evaluate().length}');
      }
      expect(ready, findsOneWidget);
    }

    await assetAction(find.widgetWithText(FilledButton, 'Читать'), preview);
    debugPrint('catalog e2e: temporary prose');
    expect(literaryText, findsOneWidget);
    expect(find.textContaining('Страница 1 из'), findsOneWidget);
    // Temporary preview must not save even if the user marks a page.
    await tapVisible(find.byTooltip('Закладка'));
    expect(disk, isEmpty);
    expect(storeCalls.where((c) => c.method == 'save'), isEmpty);
    await t.pageBack();
    await land();
    expect(preview, findsNothing);
    expect(find.byType(CatalogLibraryBody), findsOneWidget);

    await assetAction(find.widgetWithText(OutlinedButton, 'На мою полку'),
        find.text('На вашей полке'));
    ReaderShelf storedShelf() => ReaderShelf.decode(disk[owner]);
    expect(storedShelf().books, hasLength(1));
    expect(storedShelf().books.single.catalogEditionId, 'khameleon-5321506');
    expect(find.widgetWithText(OutlinedButton, 'На мою полку'), findsNothing);
    expect(storedShelf().books.single.bookmarks, isEmpty);
    expect(storedShelf().books.single.ordinal, 1);
    expect(storedShelf().lastReadIndex, isNull);
    expect(storedShelf().books.single.totalPages, greaterThan(1));

    final resume = find.widgetWithText(FilledButton, 'Продолжить чтение');
    await t.runAsync(() async {
      for (var i = 0;
          i < 50 &&
              t
                  .widget<CatalogLibraryBody>(find.byType(CatalogLibraryBody))
                  .busy;
          i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await t.pump();
      }
    });
    // The successful add Snackbar temporarily overlaps the reading action.
    await t.pump(const Duration(seconds: 5));
    await land();
    expect(t.widget<CatalogLibraryBody>(find.byType(CatalogLibraryBody)).busy,
        isFalse);
    expect(t.widget<FilledButton>(resume).onPressed, isNotNull);
    await tapVisible(resume);
    expect(preview, findsNothing);
    expect(literaryText, findsOneWidget);
    await tapVisible(find.byTooltip('Следующая страница'));
    final readingRail = t
        .widgetList<FrogRoamingBody>(find.byType(FrogRoamingBody))
        .singleWhere((w) => w.reading);
    expect(readingRail.uiCue, FrogCue.readerPageTurned);
    expect(readingRail.uiPulse, 1);
    await tapVisible(find.byTooltip('Закладка'));
    final saved = storedShelf().books.single;
    expect(saved.ordinal, 2);
    expect(saved.bookmarks, {saved.position});
    expect(storedShelf().lastReadIndex, 0);
    final pageLabel = 'Страница 2 из ${saved.totalPages}';
    expect(find.text(pageLabel), findsOneWidget);

    await t.pageBack();
    await land();
    await tapVisible(resume);
    expect(find.text(pageLabel), findsOneWidget);
    expect(
        find.descendant(
            of: find.byTooltip('Закладка'),
            matching: find.byIcon(Icons.bookmark)),
        findsOneWidget);
    await t.pageBack();
    await land();
    final backToCatalog = find.text('К списку книг');
    if (backToCatalog.evaluate().isEmpty) {
      await t.scrollUntilVisible(backToCatalog, -220, scrollable: scroll);
    }
    await tapVisible(backToCatalog);
    await tapVisible(find.text('Моя полка · 1'));
    expect(find.text('Мои книги'), findsOneWidget);
    expect(storedShelf().books, hasLength(1));
    final savedPayload = disk[owner];
    final saves = storeCalls.where((c) => c.method == 'save').length;

    await profileNavigation();
    final readerRow = find.ancestor(
        of: find.text('Читалка'),
        matching: find.byWidgetPredicate((w) =>
            w is Row &&
            w.children
                .whereType<IconButton>()
                .any((button) => button.tooltip == 'Убрать с панели')));
    if (readerRow.evaluate().isEmpty) {
      await t.scrollUntilVisible(readerRow, 220,
          scrollable: navigationScrollable());
    }
    final remove = find.descendant(
        of: readerRow, matching: find.byTooltip('Убрать с панели'));
    await tapVisible(remove);
    expect(ctrl.activeNavTabs, isNot(contains(NavTabId.reader)));
    await t.pageBack();
    await land();
    expect(tab(NavTabId.reader), findsNothing);
    expect(find.byType(CatalogLibraryBody), findsNothing);
    expect(disk[owner], savedPayload);
    expect(storeCalls.where((c) => c.method == 'save').length, saves);

    // Add back using the actual inactive-tab row, not AppController methods.
    final loads = storeCalls.where((c) => c.method == 'load').length;
    await profileNavigation();
    final inactive = find.widgetWithText(ListTile, 'Читалка');
    if (inactive.evaluate().isEmpty) {
      await t.scrollUntilVisible(inactive, 220,
          scrollable: navigationScrollable());
    }
    await tapVisible(
        find.descendant(of: inactive, matching: find.text('Добавить')));
    await t.pageBack();
    await land();
    await chooseTab(NavTabId.reader);
    expect(
        storeCalls.where((c) => c.method == 'load').length, greaterThan(loads));
    expect(find.text('Моя полка · 1'), findsOneWidget);
    await tapVisible(find.text('Моя полка · 1'));
    expect(find.text('Мои книги'), findsOneWidget);
    expect(storedShelf().books.single.ordinal, 2);
    expect(storedShelf().books.single.bookmarks, {saved.position});
    expect(storedShelf().lastReadIndex, 0);
    expect(disk[owner], savedPayload);
    expect(storeCalls.where((c) => c.method == 'save').length, saves);
    expect(api.urls, isEmpty);
    expect(nativeCalls, isEmpty);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump();
  });
}
