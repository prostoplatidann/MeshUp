import '../../features/frog_guide/target.dart';
import '../../features/frog_guide/companion/preferences.dart';
import '../../features/local_reader/reader.dart';
import 'dart:async';

import 'diary_guide.dart';
import 'package:flutter/material.dart';
import 'apk_update_button.dart';
import 'release_picker_card.dart';
import '../studio/studio_settings.dart';
import '../../features/appearance/appearance_editor.dart';
import '../../features/marks/subject_goal_editor.dart';
import '../studio/studio_pick.dart';
import '../../core/models/app_settings.dart';
import '../../core/models/mesh_models.dart';
import '../../core/models/native_section.dart';
import '../../core/services/app_updater_service.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/app_snack_bar.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/filename_formatter.dart';
import '../../state/app_controller.dart';
import '../widgets/cdz_browser_sheet.dart';
import '../widgets/mark_badge.dart';
import '../widgets/mesh_color_picker.dart';
import 'app_lock_screen.dart';
import 'custom_events_screen.dart';
import 'diagnostics_screen.dart';
import 'home_shell.dart';
import 'homeworks_screen.dart';
import 'marks_screen.dart';
import 'schedule_screen.dart';
import 'school_screen.dart';
import 'settings_v15_pages.dart';
import 'watch_sync_page.dart';

part 'profile_controls.dart';
part 'settings/account.dart';
part 'settings/appearance.dart';
part 'settings/schedule.dart';
part 'settings/marks.dart';
part 'settings/food.dart';
part 'settings/filenames.dart';
part 'settings/offline.dart';
part 'settings/security.dart';
part 'settings/about.dart';
part 'settings/components.dart';
part 'settings/navigation.dart';
part 'settings/lock.dart';
part 'settings/updates.dart';

/// Clean, structured «Профиль» hub: Account card + categorized settings sub-pages.
class SettingsScreen extends StatefulWidget {
  final AppController ctrl;

  const SettingsScreen({super.key, required this.ctrl});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  AppController get ctrl => widget.ctrl;
  final _search = TextEditingController();
  String _query = '';
  bool _guideExpanded=false;
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => page),
    );
  }

  String _roleLabel() {
    if (ctrl.isDemo) return 'Демо-режим';
    final r = ctrl.profile?.role ?? ctrl.session?.normalizedRole ?? 'student';
    return r == 'parent' ? 'Родитель' : 'Ученик';
  }

  String _appearanceSummary(AppSettings s) {
    final palette = MeshTheme.paletteFor(s).label;
    final scale = s.fontScale < 0.96
        ? 'Мелкий текст'
        : (s.fontScale > 1.04 ? 'Крупный текст' : 'Обычный текст');
    return s.compactCards ? '$palette · Компактно' : '$palette · $scale';
  }

  String _scheduleSummary(AppSettings s) {
    final parts = <String>[];
    if (s.showBreaks) parts.add('Перемены');
    if (s.showTeacher) parts.add('Учителя');
    if (s.showCdzButtons) parts.add('ЦДЗ');
    return parts.isEmpty ? 'Минималистичный вид' : parts.join(' · ');
  }

  String _marksSummary(AppSettings s) {
    final color = s.colorizeMarks ? 'Цветные плитки' : 'Спокойные плитки МЭШ';
    final goal = 'цель ${s.targetGpa.toStringAsFixed(2)}';
    return '$color · $goal';
  }

  String _foodSummary(FoodSettings f) {
    if (!f.enabled) return 'Выключено в переменах';
    final parts = <String>[];
    if (f.breakfastBreak > 0) parts.add('Завтрак: ${f.breakfastBreak}-я');
    if (f.lunchBreak > 0) parts.add('Обед: ${f.lunchBreak}-я');
    if (f.snackBreak > 0) parts.add('Полдник: ${f.snackBreak}-я');
    return parts.isEmpty ? 'Перемены не выбраны' : parts.join(' · ');
  }

  String _filenameSummary(FilenameConfig cfg) {
    const names = {
      'filename': 'Файл',
      'subject': 'Предмет',
      'teacher': 'Учитель',
      'date': 'Дата',
      'day': 'День',
    };
    final active = cfg.tokens
        .where((t) => cfg.enabled[t] == true)
        .map((t) => names[t] ?? t)
        .toList();
    return active.join(cfg.separator);
  }

  String _cacheSummary() {
    if (ctrl.isDemo) return 'Демонстрационные данные';
    if (!ctrl.settings.offlineCacheEnabled) return 'Отключён';
    final synced = ctrl.lastSyncedAt;
    final size = ctrl.cacheSizeBytes > 0
        ? ' · ${MeshDateUtils.formatBytesRu(ctrl.cacheSizeBytes)}'
        : '';
    if (ctrl.isOfflineBanner) {
      return synced != null
          ? 'Офлайн · на ${MeshDateUtils.formatSyncCompact(synced)}'
          : 'Офлайн-режим';
    }
    if (synced != null) {
      return 'Актуально: ${MeshDateUtils.formatSyncCompact(synced)}$size';
    }
    return 'Автосохранение включено';
  }

  String _securitySummary() {
    if (ctrl.isDemo) return 'Без входа в mos.ru';
    final base = ctrl.isSessionStoredInKeystore
        ? 'Android Keystore AES-256'
        : 'Защищённая сессия';
    return ctrl.screenshotProtectionEnabled || ctrl.isAppLocked
        ? '$base · Защита экрана'
        : '$base · Доступ по назначению';
  }

  String _navSummary(AppSettings s) {
    final labels = s.navTabs.map((t) => navTabMeta(t).label).join(' · ');
    return 'Вкладки: $labels';
  }

  String _blocksSummary(AppSettings s) {
    final parts = <String>[];
    parts.add(
      s.customBlockColor != null ? 'Свой цвет блоков' : 'Фон из темы',
    );
    parts.add(
        'Активных правил: ${s.blockFrameRules.where((r) => r.enabled).length}');
    if (MeshTheme.blockBorderFor(s).a == 0) {
      parts.add('Без обводки');
    }
    return parts.join(' · ');
  }

  String _pinnedSummary() {
    final total = ctrl.pinnedMaterials.length;
    if (total == 0) return 'Учебники и справочники отдельно для каждого предмета';
    final subjects =
        ctrl.pinnedMaterials.map((m) => m.subjectKey).toSet().length;
    return 'Файлов: $total · предметов: $subjects';
  }

  String _extrasSummary(AppSettings s) {
    final count = s.enabledOptionalMeshCount;
    if (count == 0) return 'Все выключены по умолчанию';
    return 'Включено разделов: $count';
  }

  String _eventsSummary(AppSettings s) {
    if (s.notificationsEnabled && !ctrl.osNotificationsGranted && !ctrl.isDemo) {
      return 'Уведомления заблокированы в Android';
    }
    final total = ctrl.customEvents.length;
    if (total == 0) {
      return 'Кружки, репетиторы, своё расписание и напоминания';
    }
    final rem = ctrl.scheduledRemindersCount;
    final evLabel = MeshDateUtils.pluralEvents(total);
    if (!s.notificationsEnabled) return '$evLabel · уведомления выкл.';
    return rem > 0 ? '$evLabel · напоминаний: $rem' : evLabel;
  }

  String _appLockSummary(AppSettings s) {
    if (!ctrl.isPinEnabled) return 'Выключен · ПИН и отпечаток пальца';
    if (ctrl.canUseBiometricUnlock) {
      return 'Включён · ПИН-код + отпечаток пальца';
    }
    return 'Включён · ПИН-код (PBKDF2 + Keystore)';
  }

  void _openHiddenTab(BuildContext context, NavTabId id) {
    switch (id) {
      case NavTabId.schedule:
        _open(
          context,
          ScheduleScreen(
            ctrl: ctrl,
            onOpenProfile: () => Navigator.of(context).maybePop(),
            onOpenSchoolFood: () => _openHiddenTab(context, NavTabId.school),
          ),
        );
        return;
      case NavTabId.homeworks:
        _open(context, HomeworksScreen(ctrl: ctrl));
        return;
      case NavTabId.marks:
        _open(
          context,
          MarksScreen(
            ctrl: ctrl,
            onOpenSettings: () => _open(context, MarksSettingsPage(ctrl: ctrl)),
          ),
        );
        return;
      case NavTabId.events:
        _open(context, CustomEventsScreen(ctrl: ctrl));
        return;
      case NavTabId.school:
        _open(
          context,
          SchoolScreen(
            ctrl: ctrl,
            onOpenSettings: () => _open(context, FoodSettingsPage(ctrl: ctrl)),
          ),
        );
        return;
      case NavTabId.reader:
        unawaited(openLocalReader(context, ctrl));
        return;
      case NavTabId.profile:
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = ctrl.settings;
    final prof = ctrl.profile;
    final child = prof?.activeChild;
    final synced = ctrl.lastSyncedAt;

    final school = child?.schoolShortName.isNotEmpty == true
        ? child!.schoolShortName
        : child?.schoolName ?? '';
    final today = MeshDateUtils.toIsoDate(DateTime.now());
    final hasToday = ctrl.visits.any((v) => v.day == today);
    final known = ctrl.visitsAsOf == today;
    final passStale = ctrl.visitsError != null || ctrl.isOfflineBanner;
    String norm(String t) => t.toLowerCase().replaceAll('ё', 'е');
    List<Widget> section(String caption, List<_MenuTile> tiles) {
      final words = norm(_query).split(RegExp(r'\s+'));
      final shown = tiles
          .where((tile) => words.every(
              norm('${tile.title} ${tile.subtitle} ${tile.keywords}').contains))
          .toList();
      if (shown.isEmpty) return [];
      if (_query.trim().isEmpty && caption != 'ДНЕВНИК') {
        return [
          SizedBox(height: s.sectionSpacing),
          Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              key: PageStorageKey<String>('profile-$caption'),
              onExpansionChanged:(open){if(open && caption=='ВНЕШНИЙ ВИД')FrogScope.act(context,'settings.appearanceGroup'); if(open && caption=='ПРИЛОЖЕНИЕ И АККАУНТ')FrogScope.act(context,'settings.updatesGroup');},
              leading: Icon(switch (caption) {
                'ШКОЛА И ФАЙЛЫ' => Icons.folder_open_outlined,
                'ВНЕШНИЙ ВИД' => Icons.palette_outlined,
                'ЗАЩИТА И ДАННЫЕ' => Icons.shield_outlined,
                _ => Icons.settings_outlined,
              }),
              title: FrogTarget(caption=='ВНЕШНИЙ ВИД'?'settings.appearanceGroup':caption=='ПРИЛОЖЕНИЕ И АККАУНТ'?'settings.updatesGroup':'settings.section.$caption', child: StudioChromeText(ctrl, 'settings', caption,
                  caption[0] + caption.substring(1).toLowerCase(),
                  allLabel: 'Заголовки разделов настроек')),
              subtitle: StudioChromeText(ctrl, 'settings-description', caption,
                  switch (caption) {
                'ШКОЛА И ФАЙЛЫ' => 'Питание, разделы МЭШ, загрузки',
                'ВНЕШНИЙ ВИД' => 'Темы, жесты, карточки и вкладки',
                'ЗАЩИТА И ДАННЫЕ' => _appLockSummary(s),
                _ => 'Браслет, обновления, версия',
              }, maxLines: 2, overflow: TextOverflow.ellipsis),
              children: shown,
            ),
          ),
        ];
      }
      return [
        _GroupCaption(caption),
        Card(
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              for (final (i, tile) in shown.indexed) ...[
                if (i > 0)
                  Divider(height: 1, indent: 60, color: cs.outlineVariant),
                tile
              ]
            ]))
      ];
    }

    final menu = [
      // 2. Main settings categories
      ...section('ДНЕВНИК', [
        if (DiaryGuide.sessionAvailable(ctrl))
          _MenuTile(
            icon: Icons.eco_outlined,
            iconColor: cs.primary,
            title: 'Лягушка МЭШапа',
            subtitle: s.frogPresence.label,
            keywords: 'лягушка спутник проводник отключить скрыть полностью только знакомство',
            onTap: () => showFrogPreferences(context,ctrl),
          ),
        if (DiaryGuide.sessionAvailable(ctrl))
          _MenuTile(icon:Icons.auto_stories_outlined,iconColor:cs.primary,title:'Читалка',
            subtitle:'Каталог русской классики · своя полка и файлы TXT, EPUB, FB2',keywords:'читалка книги библиотека офлайн импорт открыть книгу текст',
            onTap:()=>openLocalReader(context,ctrl)),
        if (DiaryGuide.available(ctrl))
          _MenuTile(
            icon: Icons.tune_rounded,
            iconColor: cs.primary,
            title: 'Знакомство с приложением',
            keywords: 'что нового подсказки олимпиады материалы знакомство показ',
            subtitle: 'Короткое знакомство и отдельные подсказки',
            onTap: () => setState(()=>_guideExpanded=!_guideExpanded),
          ),
        if(_guideExpanded && DiaryGuide.available(ctrl)) ...[
          for(final item in const [('intro','Начать знакомство сначала'),('resume','Продолжить знакомство'),('calculator','Показать калькулятор оценок'),('interface','Показать настройки интерфейса')])
            if(item.$1!='resume'||FrogScope.read(context)?.history?.active.isNotEmpty==true) _MenuTile(icon:Icons.play_arrow_outlined,iconColor:cs.primary,title:item.$2,onTap:()=>DiaryGuide.show(context,ctrl,scenario:item.$1,resume:item.$1=='resume')),
          _MenuTile(icon:Icons.restart_alt,iconColor:cs.onSurfaceVariant,title:'Сбросить прогресс знакомства',subtitle:'Настройки дневника не изменятся',onTap:()async{
            await FrogScope.read(context)?.reset();
            if(context.mounted)ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content:Text('Прогресс знакомства сброшен')));
          }),
        ],
        _MenuTile(
          icon: Icons.notifications_outlined,
          iconColor: const Color(0xFFEC4899),
          title: 'Мои события и уведомления',
          keywords: 'разрешение напоминания локальные уведомления время',
          subtitle: _eventsSummary(s),
          onTap: () => _open(
            context,
            CustomEventsScreen(ctrl: ctrl),
          ),
        ),
        _MenuTile(
          icon: Icons.calendar_today_rounded,
          iconColor: const Color(0xFF0EA5E9),
          title: 'Расписание, задания и ЦДЗ',
          keywords:
              'фильтры заданий панель плашек скрыть без фильтров значок предстоящие на завтра выполненные статус домашние задания поиск события МЭШ учитель формат ФИО педсостава перемены таймер урока тема ссылки результаты встроенный браузер',
          subtitle: _scheduleSummary(s),
          onTap: () => _open(
            context,
            ScheduleSettingsPage(ctrl: ctrl),
          ),
        ),
        _MenuTile(
          icon: Icons.calculate_outlined,
          iconColor: MeshTheme.markThree,
          title: 'Оценки и калькулятор',
          keywords:
              'цветные оценки вес ×1 средний балл виртуальные оценки прогресс цели',
          subtitle: _marksSummary(s),
          onTap: () => _open(
            context,
            MarksSettingsPage(ctrl: ctrl),
          ),
        ),
        _MenuTile(
          icon: Icons.fact_check_outlined,
          iconColor: const Color(0xFF14B8A6),
          title: 'Итоговые оценки и аттестация',
          keywords: 'нагрузка минимальная норма предмет год триместр счётчик',
          subtitle: s.showAttestationCounter
              ? 'Итог вместо балла · норма от ${s.attestationAutoByWorkload ? '${s.attestationBiweeklyMin}–${s.attestationThreePlusMin}' : '${s.attestationDefaultMin}'} оц.'
              : 'Триместровые оценки и счётчик аттестации',
          onTap: () => _open(
            context,
            AttestationSettingsPage(ctrl: ctrl),
          ),
        ),
      ]),
      ...section('ШКОЛА И ФАЙЛЫ', [
        _MenuTile(
          icon: Icons.push_pin_outlined,
          iconColor: const Color(0xFFF97316),
          title: 'Закреплённые файлы',
          keywords: 'показывать карточка урока учебники кэш методички',
          subtitle: _pinnedSummary(),
          onTap: () => _open(
            context,
            PinnedMaterialsManagerPage(ctrl: ctrl),
          ),
        ),
        _MenuTile(
          icon: Icons.restaurant_rounded,
          iconColor: MeshTheme.markFive,
          title: 'Питание «МЭШ Еда»',
          keywords: 'включить питание меню завтрак обед полдник номер перемены',
          subtitle: _foodSummary(s.food),
          onTap: () => _open(
            context,
            FoodSettingsPage(ctrl: ctrl),
          ),
        ),
        _MenuTile(
          icon: Icons.file_download_outlined,
          iconColor: const Color(0xFF8B5CF6),
          title: 'Загрузка файлов',
          keywords:
              'шаблон конструктор разделитель дата формат оригинал фамилия',
          subtitle: _filenameSummary(s.filename),
          onTap: () => _open(
            context,
            FilenameSettingsPage(ctrl: ctrl),
          ),
        ),
        _MenuTile(
          icon: Icons.extension_outlined,
          iconColor: const Color(0xFF64748B),
          title: 'Дополнительные разделы МЭШ',
          keywords:
              'плитки школы порядок веб-версия запасная ссылка быстрые действия ${SchoolTileId.values.map((t) => t.title).join(' ')} ${MeshExtraShortcut.all.map((x) => x.title).join(' ')}',
          subtitle: _extrasSummary(s),
          onTap: () => _open(
            context,
            OptionalMeshExtrasPage(ctrl: ctrl),
          ),
        ),
      ]),

      ...section('ВНЕШНИЙ ВИД', [
        _MenuTile(
          icon: Icons.palette_outlined,
          iconColor: cs.primary,
          title: 'Оформление и темы', guideId:'settings.palette',
          keywords:
              'Плашки и блоки цвета акцент шрифт масштаб размер скругление компактные карточки ${_visibility(ctrl).map((t) => t.label).join(' ')}',
          subtitle: _appearanceSummary(s),
          onTap: () => _open(
            context,
            AppearanceSettingsPage(ctrl: ctrl),
          ),
        ),
        _MenuTile(icon:Icons.touch_app_outlined,iconColor:MeshTheme.markThree,title:'Жесты и подписи', guideId:'settings.gestures',keywords:'правила жесты текст фон цвет блока режим окрашивание название урока подписи',subtitle:'Цвета, подписи и сохранённые жесты',onTap:()=>_open(context,StudioSettings(ctrl))),
        _MenuTile(
          icon: Icons.border_style_rounded,
          iconColor: MeshTheme.defaultDarkFrame,
          title: 'Рамки и фон карточек',
          keywords:
              'рамки правило календарь цвет толщина фон дата один раз еженедельно первый урок сегодня завтра оценки задания',
          subtitle: _blocksSummary(s),
          onTap: () => _open(
            context,
            BlockStylingSettingsPage(ctrl: ctrl),
          ),
        ),
        _MenuTile(
          icon: Icons.dashboard_customize_outlined,
          iconColor: const Color(0xFF6366F1),
          title: 'Вкладки нижней панели', guideId:'settings.tabs',
          keywords:
              'порядок вкладок подписи пресеты ${NavTabId.values.map((n) => navTabMeta(n).label).join(' ')}',
          subtitle: _navSummary(s),
          onTap: () => _open(
            context,
            NavigationCustomizationPage(ctrl: ctrl),
          ),
        ),
      ]),
      // 3. App lock, offline cache & session security
      ...section('ЗАЩИТА И ДАННЫЕ', [
        _MenuTile(
          icon: ctrl.isPinEnabled
              ? Icons.fingerprint_rounded
              : Icons.lock_outline_rounded,
          iconColor: cs.primary,
          title: 'Блокировка приложения',
          keywords: 'ПИН биометрия таймер автоблокировки',
          subtitle: _appLockSummary(s),
          onTap: () => _open(
            context,
            AppLockSettingsPage(ctrl: ctrl),
          ),
        ),
        _MenuTile(
          icon: Icons.import_export_rounded,
          iconColor: const Color(0xFF3B82F6),
          title: 'Экспорт и импорт настроек',
          keywords: 'резервная копия backup JSON восстановление',
          subtitle: 'Сохранение и восстановление настроек из JSON-файла',
          onTap: () => _open(
            context,
            SettingsBackupPage(ctrl: ctrl),
          ),
        ),
        _MenuTile(
          icon: ctrl.isOfflineBanner
              ? Icons.cloud_off_rounded
              : Icons.cloud_done_outlined,
          iconColor: ctrl.isOfflineBanner
              ? MeshTheme.markThree
              : const Color(0xFF06B6D4),
          title: 'Офлайн-кэш и данные',
          keywords: 'синхронизация предзагрузка очистка кэша без интернета',
          subtitle: _cacheSummary(),
          onTap: () => _open(
            context,
            OfflineCachePage(ctrl: ctrl),
          ),
        ),
        _MenuTile(
          icon: Icons.verified_user_outlined,
          iconColor: MeshTheme.markFive,
          title: 'Безопасность сессии',
          keywords: 'скриншоты защита скрывать в недавних cookies очистить',
          subtitle: _securitySummary(),
          onTap: () => _open(
            context,
            SecuritySettingsPage(ctrl: ctrl),
          ),
        ),
      ]),

      // 4. Account, Updates & About
      ...section('ПРИЛОЖЕНИЕ И АККАУНТ', [
        if (_query.isNotEmpty)
          _MenuTile(
            icon: Icons.badge_outlined,
            iconColor: cs.primary,
            title: 'Аккаунт и учебный профиль',
            keywords:
                'переключение ученика ребёнок войти выйти завершить сессию выход',
            subtitle: child?.schoolShortName.isNotEmpty == true
                ? '${_roleLabel()} · ${child!.schoolShortName}'
                : 'Данные ученика, школа, кружки и подгруппы',
            onTap: () => _open(context, AccountDetailsPage(ctrl: ctrl)),
          ),
        _MenuTile(
          icon: Icons.watch_rounded,
          iconColor: const Color(0xFF2563EB),
          title: 'Браслет Xiaomi',
          keywords:
              'браслет часы band xiaomi расписание синхронизация interconnect rpk передать данные домашние задания',
          subtitle: 'Установка и обновление RPK · расписание и ДЗ на Smart Band 10',
          onTap: () => _open(
            context,
            WatchSyncPage(ctrl: ctrl),
          ),
        ),
        _MenuTile(
          icon: Icons.system_update_outlined,
          iconColor: const Color(0xFF10B981),
          title: 'Обновления приложения',guideId:'settings.updateLink',
          keywords: 'канал бета автоматически проверять обновления',
          subtitle:
              'Версия ${AppUpdaterService.currentVersion} · GitHub Releases',
          onTap: () => _open(context, AppUpdatesPage(ctrl: ctrl)),
        ),
        _MenuTile(
          icon: Icons.bug_report_outlined,
          iconColor: cs.secondary,
          title: 'Диагностика',
          keywords: 'журнал логи технические события ошибки копировать очистить',
          subtitle: 'Локальный журнал технических событий',
          onTap: () => _open(context, const DiagnosticsScreen()),
        ),
        _MenuTile(
          icon: Icons.info_outline_rounded,
          iconColor: cs.onSurfaceVariant,
          title: 'О приложении «МЭШап»',
          keywords: 'версия план развития сбросить все настройки',
          subtitle:
              'Версия ${AppUpdaterService.currentVersion} · возможности и планы',
          onTap: () => _open(context, AboutMeshUpPage(ctrl: ctrl)),
        ),
      ]),
    ];
    return Scaffold(
      appBar: AppBar(
        title: StudioChromeText(
          ctrl, 'appbar', 'profile', 'Профиль',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        actions: [
          if (!ctrl.isDemo)
            IconButton(
              tooltip: 'Синхронизировать данные',
              onPressed: ctrl.isLoading ? null : () => ctrl.refreshAll(),
              icon: ctrl.isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync_rounded),
            ),
        ],
      ),
      body: FrogScrollRail('settings.',builder:(scroll)=>ListView(controller:scroll,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
        children: [
          Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                  controller: _search,
                  onChanged: (s) => setState(() => _query = s.trim()),
                  decoration: InputDecoration(
                      labelText: 'Поиск по всем настройкам',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Очистить поиск',
                              icon: const Icon(Icons.close),
                              onPressed: () {
                                _search.clear();
                                setState(() => _query = '');
                              })))),
          if (_query.isEmpty) ...[
          // 1. Account hero card -> opens full Account & Profile screen
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                InkWell(
                  onTap: () => _open(context, AccountDetailsPage(ctrl: ctrl)),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                cs.primary,
                                cs.primary.withValues(alpha: 0.72),
                              ],
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            prof?.initials ?? 'М',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: cs.onPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                prof?.displayName ?? 'Ученик МЭШ',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                  height: 1.2,
                                ),
                              ),
                              if (s.showProfileSchoolName &&
                                  school.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  school,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 7),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (s.showProfileRolePill)
                                    _StatusPill(
                                      label: _roleLabel(),
                                      color: cs.primary,
                                    ),
                                  if (s.showProfileClassPill &&
                                      child?.className.isNotEmpty == true)
                                    _StatusPill(
                                        label: 'Класс ${child!.className}',
                                        color: cs.secondary),
                                  if (s.showProfileSyncPill && synced != null)
                                    _StatusPill(
                                      icon: ctrl.isOfflineBanner
                                          ? Icons.cloud_off_rounded
                                          : Icons.sync_rounded,
                                      label: ctrl.isOfflineBanner
                                          ? 'Без сети · данные от ${MeshDateUtils.formatSyncCompact(synced)}'
                                          : 'Данные обновлены: ${MeshDateUtils.formatSyncCompact(synced)}',
                                      color: ctrl.isOfflineBanner
                                          ? MeshTheme.markThree
                                          : MeshTheme.markFive,
                                    ),
                                  if (s.showProfileSchoolPassPill &&
                                      !(s.hideSchoolPassWhenEmpty &&
                                          known &&
                                          !passStale &&
                                          !hasToday))
                                    InkWell(
                                        borderRadius: BorderRadius.circular(10),
                                        onTap: () =>
                                            _schoolPassSheet(context, ctrl),
                                        child: _StatusPill(
                                            icon: hasToday &&
                                                    ctrl.visits
                                                        .where((v) =>
                                                            v.day == today)
                                                        .last
                                                        .exit
                                                        .isEmpty
                                                ? Icons.login
                                                : Icons.meeting_room_outlined,
                                            label: hasToday || known
                                                ? '${SchoolVisit.summary(ctrl.visits, today)}${passStale ? ' · по кэшу' : ''}'
                                                : ctrl.loadingVisits
                                                    ? 'Загружаем проходы…'
                                                    : 'Проходы: нет свежих данных',
                                            color: cs.secondary)),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: cs.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Optional quick access to any core tabs hidden from bottom bar
          if (s.showProfileHiddenTabs &&
              NavTabId.values.any(
                (t) =>
                    t != NavTabId.profile &&
                    t != NavTabId.events &&
                            t != NavTabId.reader &&
                    !s.navTabs.contains(t),
              )) ...[
            const _GroupCaption('СКРЫТЫЕ С ПАНЕЛИ РАЗДЕЛЫ'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final (idx, tab) in NavTabId.values
                      .where(
                        (t) =>
                            t != NavTabId.profile &&
                            t != NavTabId.events &&
                            t != NavTabId.reader &&
                            !s.navTabs.contains(t),
                      )
                      .indexed) ...[
                    if (idx > 0)
                      Divider(height: 1, indent: 60, color: cs.outlineVariant),
                    _MenuTile(
                      icon: navTabMeta(tab).selectedIcon,
                      iconColor: cs.primary,
                      title: navTabMeta(tab).label,
                      subtitle: navTabMeta(tab).description,
                      onTap: () => _openHiddenTab(context, tab),
                    ),
                  ],
                ],
              ),
            ),
          ],

            // Optional quick access to any core tabs hidden from bottom bar
            if (s.showProfileHiddenTabs &&
                NavTabId.values.any(
                  (t) =>
                      t != NavTabId.profile &&
                      t != NavTabId.events &&
                            t != NavTabId.reader &&
                      !s.navTabs.contains(t),
                )) ...[
              const _GroupCaption('СКРЫТЫЕ С ПАНЕЛИ РАЗДЕЛЫ'),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (final (idx, tab) in NavTabId.values
                        .where(
                          (t) =>
                              t != NavTabId.profile &&
                              t != NavTabId.events &&
                            t != NavTabId.reader &&
                              !s.navTabs.contains(t),
                        )
                        .indexed) ...[
                      if (idx > 0)
                        Divider(
                            height: 1, indent: 60, color: cs.outlineVariant),
                      _MenuTile(
                        icon: navTabMeta(tab).selectedIcon,
                        iconColor: cs.primary,
                        title: navTabMeta(tab).label,
                        subtitle: navTabMeta(tab).description,
                        onTap: () => _openHiddenTab(context, tab),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ], // normal profile content
          ...menu,
          if (_query.isNotEmpty && menu.isEmpty)
            const ListTile(title: Text('Настройка не найдена')),
        ],
      )),
    );
  }
}
