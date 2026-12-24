import 'package:flutter/material.dart';
import 'package:meshup_app/features/frog_guide/companion/lane.dart';
import 'package:meshup_app/features/frog_guide/companion/events.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/features/book_catalog/desk.dart';
import 'package:meshup_app/features/local_reader/reader_model.dart';
import 'dart:convert';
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
    expect(find.byType(ReaderDesk), findsOneWidget);
    expect(find.text('Моя библиотека'), findsOneWidget);
    expect(disk, isEmpty);

    final importedBook = parseReaderFile({
      'name': 'Проба.txt',
      'bytes': Uint8List.fromList(utf8.encode(
          List.filled(260, 'Синтетическое содержимое для проверки чтения.')
              .join(' ')))
    });
    messenger.setMockMethodCallHandler(ReaderStore.channel, (call) async {
      storeCalls.add(call);
      final args = call.arguments as Map? ?? {};
      if (call.method != 'pick') expect(args['owner'], owner);
      if (call.method == 'pick')
        return {
          'name': 'Проба.txt',
          'bytes': Uint8List.fromList(utf8.encode(
              List.filled(260, 'Синтетическое содержимое для проверки чтения.')
                  .join(' ')))
        };
      if (call.method == 'load') return disk[owner];
      if (call.method == 'save') {
        disk[owner!] = args['payload'] as String;
        return true;
      }
      return true;
    });
    final pick = find.text('Импорт TXT, EPUB или FB2');
    await t.ensureVisible(pick);
    await t.runAsync(() async {
      await t.tap(pick);
      for (var i = 0; i < 100 && disk[owner] == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 15));
        await t.pump();
      }
    });
    await land();
    ReaderShelf storedShelf() => ReaderShelf.decode(disk[owner]);
    expect(storedShelf().books.single.name, importedBook.name);
    await tapVisible(find.text(importedBook.name).last);
    await tapVisible(find.byTooltip('Следующая страница'));
    final readingWorld = t
        .widgetList<FrogRoamingBody>(find.byType(FrogRoamingBody))
        .singleWhere((v) => v.reading);
    expect(readingWorld.uiCue, FrogCue.readerPageTurned);
    await tapVisible(find.byTooltip('Закладка'));
    final saved = storedShelf().books.single;
    expect(saved.ordinal, 2);
    expect(saved.bookmarks, {saved.position});
    await t.pageBack();
    await land();
    final resume = find.text('Продолжить чтение');
    await tapVisible(resume);
    expect(find.text('Страница 2 из ' + saved.totalPages.toString()),
        findsOneWidget);
    await t.pageBack();
    await land();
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
    expect(find.byType(ReaderDesk), findsNothing);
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
    expect(find.text('Моя библиотека'), findsOneWidget);
    await tapVisible(find.text('Моя библиотека'));
    expect(find.text('Моя библиотека'), findsOneWidget);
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
