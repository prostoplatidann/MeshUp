import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../studio/studio_settings.dart';
import '../studio/studio_pick.dart';
import '../../core/models/app_settings.dart';
import '../../core/models/mesh_models.dart';
import '../../core/models/native_section.dart';
import '../../core/services/app_updater_service.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/filename_formatter.dart';
import '../../state/app_controller.dart';
import '../widgets/cdz_browser_sheet.dart';
import '../widgets/mark_badge.dart';
import 'app_lock_screen.dart';
import 'custom_events_screen.dart';
import 'home_shell.dart';
import 'homeworks_screen.dart';
import 'marks_screen.dart';
import 'schedule_screen.dart';
import 'school_screen.dart';
import 'settings_v15_pages.dart';
import 'watch_sync_page.dart';

part 'profile_controls.dart';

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
    final base = ctrl.isSessionHardwareProtected
        ? 'Android Keystore AES-256'
        : 'Защищённая сессия';
    return ctrl.settings.hideInRecents || ctrl.isPinEnabled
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
    if (s.customBlockBorderColor == AppSettings.borderlessSentinel) {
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
      ...section('НАСТРОЙКИ И КАСТОМИЗАЦИЯ', [
        _MenuTile(
          icon: Icons.palette_outlined,
          iconColor: cs.primary,
          title: 'Оформление и темы',
          keywords:
              'Плашки и блоки цвета акцент шрифт масштаб размер скругление компактные карточки ${_visibility(ctrl).map((t) => t.label).join(' ')}',
          subtitle: _appearanceSummary(s),
          onTap: () => _open(
            context,
            AppearanceSettingsPage(ctrl: ctrl),
          ),
        ),
        _MenuTile(icon:Icons.touch_app_outlined,iconColor:MeshTheme.markThree,title:'Жесты, цвета и подписи',keywords:'обучение свайп действие текст фон цвет блока режим окрашивание название урока подписи',subtitle:'Обучение свайпам, окрашивание и переименование касанием',onTap:()=>_open(context,StudioSettings(ctrl))),
        _MenuTile(
          icon: Icons.crop_square_rounded,
          iconColor: MeshTheme.defaultDarkFrame,
          title: 'Блоки и обводка',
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
          title: 'Нижняя панель',
          keywords:
              'порядок вкладок подписи пресеты ${NavTabId.values.map((n) => navTabMeta(n).label).join(' ')}',
          subtitle: _navSummary(s),
          onTap: () => _open(
            context,
            NavigationCustomizationPage(ctrl: ctrl),
          ),
        ),
        _MenuTile(
          icon: Icons.event_note_rounded,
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
          icon: Icons.star_rounded,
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
        _MenuTile(
          icon: Icons.push_pin_outlined,
          iconColor: const Color(0xFFF97316),
          title: 'Закреплённые файлы по предметам',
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
          icon: Icons.drive_file_rename_outline_rounded,
          iconColor: const Color(0xFF8B5CF6),
          title: 'Скачивание и имена файлов',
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

      // 3. App lock, offline cache & session security
      ...section('ЗАЩИТА И ДАННЫЕ', [
        _MenuTile(
          icon: ctrl.isPinEnabled
              ? Icons.fingerprint_rounded
              : Icons.lock_outline_rounded,
          iconColor: cs.primary,
          title: 'Код-пароль и отпечаток пальца',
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
      ...section('АККАУНТ И ПРИЛОЖЕНИЕ', [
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
          title: 'Браслет МЭШап (Xiaomi Band)',
          keywords:
              'браслет часы band xiaomi расписание синхронизация interconnect rpk передать данные домашние задания',
          subtitle: 'Расписание и ДЗ на браслете · отправка на Xiaomi Smart Band',
          onTap: () => _open(
            context,
            WatchSyncPage(ctrl: ctrl),
          ),
        ),
        _MenuTile(
          icon: Icons.system_update_outlined,
          iconColor: const Color(0xFF10B981),
          title: 'Обновления приложения',
          keywords: 'канал бета автоматически проверять обновления',
          subtitle:
              'Версия ${AppUpdaterService.currentVersion} · GitHub Releases',
          onTap: () => _open(context, AppUpdatesPage(ctrl: ctrl)),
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
        title: const Text(
          'Профиль',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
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
      body: ListView(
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
      ),
    );
  }
}

// ============================================================================
// 1. ACCOUNT & STUDENT PROFILE PAGE
// ============================================================================

class AccountDetailsPage extends StatelessWidget {
  final AppController ctrl;

  const AccountDetailsPage({super.key, required this.ctrl});

  Future<void> _logoutFromDetails(BuildContext context) async {
    if (ctrl.isDemo) {
      Navigator.of(context).popUntil((r) => r.isFirst);
      await ctrl.logout();
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Выйти из аккаунта?'),
        content: const Text(
          'Зашифрованная сессия mos.ru, cookies браузера и офлайн-кэш будут удалены с этого устройства.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Выйти'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      Navigator.of(context).popUntil((r) => r.isFirst);
      await ctrl.logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final prof = ctrl.profile;
        final child = prof?.activeChild;
        final isParent =
            (prof?.role ?? ctrl.session?.normalizedRole) == 'parent';
        final ownerName = prof == null
            ? ''
            : [prof.lastName, prof.firstName, prof.middleName]
                .where((p) => p.trim().isNotEmpty)
                .join(' ');
        final birthRaw = (child?.birthDate.isNotEmpty == true
                ? child!.birthDate
                : (prof?.birthDate ?? ''))
            .trim();
        final birthFormatted =
            birthRaw.isNotEmpty ? MeshDateUtils.formatRuDate(birthRaw) : '';
        final contract = child?.contractId ?? prof?.contractId;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Аккаунт и профиль',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            actions: [
              if (!ctrl.isDemo)
                IconButton(
                  tooltip: 'Обновить профиль',
                  onPressed: ctrl.isLoading ? null : () => ctrl.refreshAll(),
                  icon: const Icon(Icons.refresh_rounded),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
            children: [
              // Avatar & Name header card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      Container(
                        width: 68,
                        height: 68,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: cs.primaryContainer,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          prof?.initials ?? 'М',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: cs.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        prof?.displayName ?? 'Ученик МЭШ',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.center,
                        children: [
                          if (ctrl.settings.showProfileRolePill)
                            _StatusPill(
                              label: ctrl.isDemo
                                  ? 'Демо-режим'
                                  : (isParent
                                      ? 'Аккаунт родителя'
                                      : 'Аккаунт ученика'),
                              color: cs.primary,
                            ),
                          if (ctrl.settings.showProfileClassPill &&
                              child != null &&
                              child.className.isNotEmpty)
                            _StatusPill(
                              label: 'Класс ${child.className}',
                              color: MeshTheme.markFive,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              if (prof != null && prof.children.length > 1) ...[
                const _GroupCaption('ДЕТИ В АККАУНТЕ'),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: List.generate(prof.children.length, (i) {
                      final ch = prof.children[i];
                      final selected = i == prof.selectedChildIndex;
                      return Column(
                        children: [
                          if (i > 0)
                            Divider(
                              height: 1,
                              indent: 56,
                              color: cs.outlineVariant,
                            ),
                          ListTile(
                            onTap: () => ctrl.selectChild(i),
                            leading: CircleAvatar(
                              radius: 18,
                              backgroundColor: selected
                                  ? cs.primary
                                  : cs.surfaceContainerHigh,
                              child: Text(
                                ch.initials,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: selected
                                      ? cs.onPrimary
                                      : cs.onSurface,
                                ),
                              ),
                            ),
                            title: Text(
                              ch.fullName,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: selected
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              [
                                if (ch.className.isNotEmpty)
                                  '${ch.className} класс',
                                if (ch.schoolShortName.isNotEmpty)
                                  ch.schoolShortName,
                              ].join(' · '),
                              style: const TextStyle(fontSize: 12),
                            ),
                            trailing: selected
                                ? Icon(
                                    Icons.check_circle_rounded,
                                    color: cs.primary,
                                  )
                                : null,
                          ),
                        ],
                      );
                    }),
                  ),
                ),
              ],

              const _GroupCaption('ЛИЧНЫЕ ДАННЫЕ'),
              Card(
                child: Column(
                  children: [
                    if (isParent &&
                        ownerName.isNotEmpty &&
                        ownerName != prof?.displayName) ...[
                      _InfoRow(label: 'Владелец аккаунта', value: ownerName),
                      Divider(height: 1, color: cs.outlineVariant),
                    ],
                    _InfoRow(
                      label: 'Ученик',
                      value: prof?.displayName ?? '—',
                    ),
                    if (birthFormatted.isNotEmpty) ...[
                      Divider(height: 1, color: cs.outlineVariant),
                      _InfoRow(label: 'Дата рождения', value: birthFormatted),
                    ],
                    if (prof != null && prof.email.isNotEmpty) ...[
                      Divider(height: 1, color: cs.outlineVariant),
                      _InfoRow(label: 'Эл. почта', value: prof.email),
                    ],
                    if (prof != null && prof.phone.isNotEmpty) ...[
                      Divider(height: 1, color: cs.outlineVariant),
                      _InfoRow(label: 'Телефон', value: prof.phone),
                    ],
                    if (contract != null && contract > 0) ...[
                      Divider(height: 1, color: cs.outlineVariant),
                      _InfoRow(
                        label: 'Лицевой счёт «Москвёнок»',
                        value: '$contract',
                      ),
                    ],
                    if (prof != null && prof.effectiveStudentId > 0) ...[
                      Divider(height: 1, color: cs.outlineVariant),
                      _InfoRow(
                        label: 'ID профиля в МЭШ',
                        value: '${prof.effectiveStudentId}',
                      ),
                    ],
                  ],
                ),
              ),

              if (child != null &&
                  (child.schoolName.isNotEmpty ||
                      child.className.isNotEmpty)) ...[
                const _GroupCaption('ШКОЛА И ОБУЧЕНИЕ'),
                Card(
                  child: Column(
                    children: [
                      if (child.schoolName.isNotEmpty)
                        _InfoRow(label: 'Организация', value: child.schoolName),
                      if (child.className.isNotEmpty) ...[
                        Divider(height: 1, color: cs.outlineVariant),
                        _InfoRow(label: 'Класс', value: child.className),
                      ],
                      if (child.schoolCounty.isNotEmpty) ...[
                        Divider(height: 1, color: cs.outlineVariant),
                        _InfoRow(label: 'Округ', value: child.schoolCounty),
                      ],
                      if (child.schoolPrincipal.isNotEmpty) ...[
                        Divider(height: 1, color: cs.outlineVariant),
                        _InfoRow(
                          label: 'Директор',
                          value: child.schoolPrincipal,
                        ),
                      ],
                      if (child.schoolPhone.isNotEmpty) ...[
                        Divider(height: 1, color: cs.outlineVariant),
                        _InfoRow(
                          label: 'Телефон школы',
                          value: child.schoolPhone,
                        ),
                      ],
                    ],
                  ),
                ),
              ],

              if (child != null && child.groups.isNotEmpty) ...[
                const _GroupCaption('УЧЕБНЫЕ ПОДГРУППЫ'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: child.groups
                          .map(
                            (g) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHigh,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: cs.outline),
                              ),
                              child: Text(
                                g.name,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ),
              ],

              if (child != null && child.sections.isNotEmpty) ...[
                const _GroupCaption('КРУЖКИ И СЕКЦИИ'),
                Card(
                  child: Column(
                    children: List.generate(child.sections.length, (i) {
                      return Column(
                        children: [
                          if (i > 0)
                            Divider(height: 1, color: cs.outlineVariant),
                          ListTile(
                            dense: true,
                            leading: Icon(
                              Icons.auto_awesome_outlined,
                              size: 18,
                              color: cs.primary,
                            ),
                            title: Text(
                              child.sections[i].name,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      );
                    }),
                  ),
                ),
              ],

              const SizedBox(height: 20),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: ctrl.isDemo ? cs.primary : cs.error,
                  side: BorderSide(
                    color: (ctrl.isDemo ? cs.primary : cs.error)
                        .withValues(alpha: 0.45),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
                onPressed: () => _logoutFromDetails(context),
                icon: Icon(
                  ctrl.isDemo ? Icons.login_rounded : Icons.logout_rounded,
                  size: 19,
                ),
                label: Text(
                  ctrl.isDemo
                      ? 'Войти через официальный mos.ru'
                      : 'Выйти из аккаунта',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================================
// 2. APPEARANCE & INTERFACE SETTINGS PAGE
// ============================================================================

class AppearanceSettingsPage extends StatelessWidget {
  final AppController ctrl;

  const AppearanceSettingsPage({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Оформление и интерфейс',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              _ProfileVisibility(ctrl),
              const _GroupCaption('ТЕМА ОФОРМЛЕНИЯ', topPadding: 4),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 2.35,
                children: MeshTheme.presets.values.map((p) {
                  final selected = s.themePreset == p.id;
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => ctrl.updateSettings(
                      s.copyWith(
                        themePreset: p.id,
                        clearCustomAccent: true,
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: p.surface1,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected ? cs.primary : p.border,
                          width: selected ? 2 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: p.bg,
                              shape: BoxShape.circle,
                              border: Border.all(color: p.border),
                            ),
                            alignment: Alignment.center,
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: p.defaultAccent,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              p.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 13,
                                fontWeight: selected
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                              ),
                            ),
                          ),
                          if (selected)
                            Icon(
                              Icons.check_circle_rounded,
                              size: 18,
                              color: cs.primary,
                            ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),

              const _GroupCaption('АКЦЕНТНЫЙ ЦВЕТ'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 11,
                        runSpacing: 11,
                        children: MeshTheme.accentSwatches.map((color) {
                          final active = MeshTheme.accentFor(s).toARGB32() ==
                              color.toARGB32();
                          return InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => ctrl.updateSettings(
                              s.copyWith(customAccentColor: color.toARGB32()),
                            ),
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                                border: active
                                    ? Border.all(
                                        color: cs.onSurface,
                                        width: 2.5,
                                      )
                                    : null,
                              ),
                              child: active
                                  ? Icon(
                                      Icons.check_rounded,
                                      size: 18,
                                      color: MeshTheme.onColor(color),
                                    )
                                  : null,
                            ),
                          );
                        }).toList(),
                      ),
                      if (s.customAccentColor != null) ...[
                        const SizedBox(height: 10),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                          ),
                          onPressed: () => ctrl.updateSettings(
                            s.copyWith(clearCustomAccent: true),
                          ),
                          icon: const Icon(Icons.undo_rounded, size: 16),
                          label: const Text('Вернуть цвет темы по умолчанию'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              const _GroupCaption('ТЕКСТ И КАРТОЧКИ'),
              Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Размер текста',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            children: [
                              _SelectChip(
                                label: 'Мелкий',
                                selected: s.fontScale < 0.96,
                                onTap: () => ctrl.updateSettings(
                                  s.copyWith(fontScale: 0.92),
                                ),
                              ),
                              _SelectChip(
                                label: 'Обычный',
                                selected:
                                    s.fontScale >= 0.96 && s.fontScale <= 1.04,
                                onTap: () => ctrl.updateSettings(
                                  s.copyWith(fontScale: 1.0),
                                ),
                              ),
                              _SelectChip(
                                label: 'Крупный',
                                selected: s.fontScale > 1.04,
                                onTap: () => ctrl.updateSettings(
                                  s.copyWith(fontScale: 1.08),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Скругление карточек',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            children: [
                              _SelectChip(
                                label: 'Строгое',
                                selected: s.cardRadius <= 14,
                                onTap: () => ctrl.updateSettings(
                                  s.copyWith(cardRadius: 12.0),
                                ),
                              ),
                              _SelectChip(
                                label: 'Стандартное',
                                selected:
                                    s.cardRadius > 14 && s.cardRadius < 21,
                                onTap: () => ctrl.updateSettings(
                                  s.copyWith(cardRadius: 18.0),
                                ),
                              ),
                              _SelectChip(
                                label: 'Мягкое',
                                selected: s.cardRadius >= 21,
                                onTap: () => ctrl.updateSettings(
                                  s.copyWith(cardRadius: 24.0),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Компактные карточки'),
                      subtitle: const Text(
                        'Уменьшенные отступы — больше уроков помещается на экран',
                      ),
                      value: s.compactCards,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(compactCards: v)),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),
              Center(
                child: TextButton.icon(
                  onPressed: () {
                    ctrl.resetInterfaceSettings();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content:
                            Text('Оформление возвращено к стандартному виду'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text('Сбросить настройки оформления'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================================
// 3. SCHEDULE & CDZ SETTINGS PAGE
// ============================================================================

class ScheduleSettingsPage extends StatefulWidget {
  final AppController ctrl;

  const ScheduleSettingsPage({super.key, required this.ctrl});

  @override
  State<ScheduleSettingsPage> createState() => _ScheduleSettingsPageState();
}

class _ScheduleSettingsPageState extends State<ScheduleSettingsPage> {
  late final TextEditingController _staffUrlCtrl;

  @override
  void initState() {
    super.initState();
    _staffUrlCtrl =
        TextEditingController(text: widget.ctrl.settings.schoolStaffUrl);
  }

  @override
  void dispose() {
    _staffUrlCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.ctrl;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Расписание и ЦДЗ',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              const _GroupCaption('ЗАДАНИЯ', topPadding: 4),
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DropdownButtonFormField<HomeworkFilterLayout>(
                            decoration: const InputDecoration(
                                labelText: 'Фильтры заданий'),
                            initialValue: s.homeworkFilterLayout,
                            isExpanded: true,
                            items: [
                              for (final layout in HomeworkFilterLayout.values)
                                DropdownMenuItem(
                                    value: layout, child: Text(layout.label))
                            ],
                            onChanged: (v) {
                              if (v != null)
                                ctrl.updateSettings(ctrl.settings
                                    .copyWith(homeworkFilterLayout: v));
                            },
                          ),
                          const SizedBox(height: 8),
                          Text(switch (s.homeworkFilterLayout) {
                            HomeworkFilterLayout.panel =>
                              'Плашки над списком: даты, ЦДЗ и статус выполнения.',
                            HomeworkFilterLayout.menu =>
                              'Те же пункты открываются значком фильтра вверху. Панели нет.',
                            HomeworkFilterLayout.hidden =>
                              'Только задания со сроком с сегодняшнего дня, в том числе выполненные. Без плашек и значка.',
                          }),
                        ],
                      ))),
              const _GroupCaption('КАРТОЧКА УРОКА', topPadding: 4),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Перемены между уроками'),
                      subtitle: const Text(
                        'Длительность и время перемен в ленте дня',
                      ),
                      value: s.showBreaks,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showBreaks: v)),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Таймер текущего урока'),
                      subtitle: const Text(
                        'Плашка «Идёт урок» и обратный отсчёт до звонка',
                      ),
                      value: s.showLessonTimer,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showLessonTimer: v)),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Домашнее задание в карточке'),
                      subtitle: const Text(
                        'Краткий текст ДЗ сразу под названием предмета',
                      ),
                      value: s.showHomeworkOnCard,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(showHomeworkOnCard: v),
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Тема урока в карточке'),
                      value: s.showLessonTopicOnCard,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(showLessonTopicOnCard: v),
                      ),
                    ),
                  ],
                ),
              ),

              const _GroupCaption('СОБЫТИЯ ПОСЛЕ УРОКОВ'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Внеурочные события МЭШ'),
                      subtitle: const Text(
                        'Кружки, доп. образование, практикумы и школьные мероприятия',
                      ),
                      value: s.showMeshExtraEvents,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(showMeshExtraEvents: v),
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Мои события в расписании'),
                      subtitle: const Text(
                        'Показывать добавленные вручную занятия и секции на экране дня',
                      ),
                      value: s.showCustomEventsInSchedule,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(showCustomEventsInSchedule: v),
                      ),
                    ),
                    if (s.hiddenAfterSchoolKeys.isNotEmpty) ...[
                      Divider(height: 1, color: cs.outlineVariant),
                      ListTile(
                        leading: Icon(
                          Icons.restore_rounded,
                          color: cs.primary,
                        ),
                        title: Text(
                          'Вернуть скрытые события МЭШ (${s.hiddenAfterSchoolKeys.length})',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: const Text(
                          'Восстановить все плашки, убранные кнопкой × в расписании',
                          style: TextStyle(fontSize: 12),
                        ),
                        onTap: () async {
                          await ctrl.restoreAllHiddenAfterSchoolLessons();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content:
                                  Text('Все скрытые события МЭШ возвращены'),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),

              const _GroupCaption('УЧИТЕЛЯ И ЗАМЕНЫ'),
              Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      title: const Text('Показывать учителя и замены'),
                      subtitle: const Text(
                        'ФИО педагога и заметная плашка «Замена»',
                      ),
                      value: s.showTeacher,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showTeacher: v)),
                    ),
                    if (s.showTeacher) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            _SelectChip(
                              label: 'Иванов Иван Иванович',
                              selected: s.teacherFormat == 'full',
                              onTap: () => ctrl.updateSettings(
                                s.copyWith(teacherFormat: 'full'),
                              ),
                            ),
                            _SelectChip(
                              label: 'Иванов И.И.',
                              selected: s.teacherFormat == 'short',
                              onTap: () => ctrl.updateSettings(
                                s.copyWith(teacherFormat: 'short'),
                              ),
                            ),
                            _SelectChip(
                              label: 'Только фамилия',
                              selected: s.teacherFormat == 'last',
                              onTap: () => ctrl.updateSettings(
                                s.copyWith(teacherFormat: 'last'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    Divider(height: 1, color: cs.outlineVariant),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Сайт педагогов школы',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Открывается по нажатию на плашку замены учителя',
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _staffUrlCtrl,
                            keyboardType: TextInputType.url,
                            onChanged: (val) => ctrl.updateSettings(
                              s.copyWith(schoolStaffUrl: val),
                            ),
                            decoration: InputDecoration(
                              hintText:
                                  'https://schXXXX.mskobr.ru/o-nas/pedagogicheskii-sostav',
                              border: const OutlineInputBorder(),
                              isDense: true,
                              suffixIcon: s.schoolStaffUrl.trim().isNotEmpty
                                  ? IconButton(
                                      tooltip: 'Проверить ссылку',
                                      icon: const Icon(
                                        Icons.open_in_new_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () => launchExternalUrl(
                                        context,
                                        s.schoolStaffUrl.trim(),
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const _GroupCaption('ССЫЛКИ И ТЕСТЫ ЦДЗ'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Кликабельные ссылки в ДЗ'),
                      subtitle: const Text(
                        'Ссылки в тексте заданий открываются в одно касание',
                      ),
                      value: s.directHomeworkLinks,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(directHomeworkLinks: v),
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Кнопки запуска ЦДЗ'),
                      subtitle: const Text(
                        'Прямой запуск тестов ЦДЗ из расписания и заданий',
                      ),
                      value: s.showCdzButtons,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showCdzButtons: v)),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Баллы и проценты на кнопках ЦДЗ'),
                      subtitle: const Text(
                        'Подгружает лучший результат решённого теста',
                      ),
                      value: s.showCdzResults,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showCdzResults: v)),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Открывать ЦДЗ внутри приложения'),
                      subtitle: const Text(
                        'Использует текущую сессию mos.ru без повторного входа',
                      ),
                      value: s.openCdzInApp,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(openCdzInApp: v)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================================
// 4. MARKS & VIRTUAL CALCULATOR SETTINGS PAGE
// ============================================================================

class MarksSettingsPage extends StatelessWidget {
  final AppController ctrl;

  const MarksSettingsPage({super.key, required this.ctrl});

  static const List<MarkItem> _sampleMarks = [
    MarkItem(rawValue: '5', numericValue: 5, weight: 2),
    MarkItem(rawValue: '4', numericValue: 4, weight: 1),
    MarkItem(rawValue: '3', numericValue: 3, weight: 1),
    MarkItem(rawValue: '2', numericValue: 2, weight: 3, isExam: true),
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Оценки и калькулятор',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              // Live preview card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Как выглядят оценки',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          ..._sampleMarks.map(
                            (m) => Padding(
                              padding: const EdgeInsets.only(right: 7),
                              child: MarkTileBadge(
                                mark: m,
                                settings: s,
                                size: 38,
                              ),
                            ),
                          ),
                          const Spacer(),
                          AveragePillBadge(
                            average: 4.62,
                            colorizeAverages: s.colorizeAverages,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const _GroupCaption('ВНЕШНИЙ ВИД ОЦЕНОК'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Цветная подсветка оценок'),
                      subtitle: const Text(
                        'Выключите для спокойных однотонных плиток как в «Дневнике МЭШ»',
                      ),
                      value: s.colorizeMarks,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(colorizeMarks: v)),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Цветной средний балл'),
                      value: s.colorizeAverages,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(colorizeAverages: v)),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Показывать общий средний балл'),
                      subtitle: const Text(
                        'Сводная карточка над списком предметов',
                      ),
                      value: s.showOverallGpa,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showOverallGpa: v)),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Показывать средние баллы'),
                      subtitle: const Text(
                        'Средний балл рядом с каждым предметом и в подробностях',
                      ),
                      value: s.showSubjectAverages,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(showSubjectAverages: v),
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Показывать единичный вес (1)'),
                      subtitle: const Text(
                        'Подписывать индекс 1 в углу обычных оценок',
                      ),
                      value: s.showUnitWeight,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showUnitWeight: v)),
                    ),
                  ],
                ),
              ),

              const _GroupCaption('РАСЧЁТ И ВИРТУАЛЬНЫЕ ОЦЕНКИ'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Учитывать вес оценок'),
                      subtitle: const Text(
                        'Взвешенный средний балл по реальным весам МЭШ (×1–×5)',
                      ),
                      value: s.showWeightedGpa,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showWeightedGpa: v)),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Калькулятор виртуальных оценок'),
                      subtitle: const Text(
                        'Позволяет примерить оценки +2…+5 с целыми весами ×1–×5',
                      ),
                      value: s.virtualMarksEnabled,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(virtualMarksEnabled: v),
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Шкала прогресса до цели'),
                      subtitle: const Text(
                        'Подсказывает, сколько пятёрок не хватает по предмету',
                      ),
                      value: s.showGoalProgress,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showGoalProgress: v)),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              const Text(
                                'Целевой средний балл',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: cs.primaryContainer,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  s.targetGpa.toStringAsFixed(2),
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: cs.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Slider(
                            value: s.targetGpa.clamp(3.0, 5.0),
                            min: 3.0,
                            max: 5.0,
                            divisions: 20,
                            label: s.targetGpa.toStringAsFixed(2),
                            onChanged: (v) => ctrl.updateSettings(
                              s.copyWith(
                                targetGpa: (v * 100).round() / 100.0,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================================
// 5. FOOD SETTINGS PAGE (exported for direct access from SchoolScreen)
// ============================================================================

class FoodSettingsPage extends StatelessWidget {
  final AppController ctrl;

  const FoodSettingsPage({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;
        final f = s.food;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Питание «МЭШ Еда»',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              Card(
                child: SwitchListTile(
                  title: const Text('Показывать меню в переменах'),
                  subtitle: const Text(
                    'Добавляет комплексы столовой прямо между уроками в расписании',
                  ),
                  value: f.enabled,
                  onChanged: (v) => ctrl.updateSettings(
                    s.copyWith(food: f.copyWith(enabled: v)),
                  ),
                ),
              ),
              if (f.enabled) ...[
                const _GroupCaption('НОМЕРА ПЕРЕМЕН'),
                Card(
                  child: Column(
                    children: [
                      _BreakStepperRow(
                        label: 'Завтрак',
                        value: f.breakfastBreak,
                        onChanged: (v) => ctrl.updateSettings(
                          s.copyWith(food: f.copyWith(breakfastBreak: v)),
                        ),
                      ),
                      Divider(height: 1, color: cs.outlineVariant),
                      _BreakStepperRow(
                        label: 'Обед',
                        value: f.lunchBreak,
                        onChanged: (v) => ctrl.updateSettings(
                          s.copyWith(food: f.copyWith(lunchBreak: v)),
                        ),
                      ),
                      Divider(height: 1, color: cs.outlineVariant),
                      _BreakStepperRow(
                        label: 'Полдник',
                        value: f.snackBreak,
                        onChanged: (v) => ctrl.updateSettings(
                          s.copyWith(food: f.copyWith(snackBreak: v)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  'Полное меню на любой день, а также баланс и дневной лимит '
                  'карты «Москвёнок» всегда доступны во вкладке «Школа».',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: cs.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================================
// 6. FILENAME BUILDER SETTINGS PAGE
// ============================================================================

class FilenameSettingsPage extends StatelessWidget {
  final AppController ctrl;

  const FilenameSettingsPage({super.key, required this.ctrl});

  static const Map<String, String> _tokenLabels = {
    'filename': 'Исходное имя файла',
    'subject': 'Предмет',
    'teacher': 'Учитель',
    'date': 'Дата',
    'day': 'День месяца',
  };

  void _moveToken(FilenameConfig cfg, int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= cfg.tokens.length) return;
    final nextTokens = List<String>.from(cfg.tokens);
    final item = nextTokens.removeAt(index);
    nextTokens.insert(target, item);
    ctrl.updateSettings(
      ctrl.settings.copyWith(filename: cfg.copyWith(tokens: nextTokens)),
    );
  }

  void _toggleToken(FilenameConfig cfg, String token, bool enabled) {
    final nextMap = Map<String, bool>.from(cfg.enabled)..[token] = enabled;
    if (!nextMap.values.any((v) => v)) {
      nextMap['filename'] = true;
    }
    ctrl.updateSettings(
      ctrl.settings.copyWith(filename: cfg.copyWith(enabled: nextMap)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;
        final cfg = s.filename;

        final preview = MeshUpFilenameFormatter.formatDownloadName(
          '10_лаб_упругость.pdf',
          const FilenameMeta(
            subject: 'Физика',
            teacher: 'Гуляева Татьяна Владимировна',
          ),
          cfg,
        );

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Скачивание файлов',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.folder_outlined,
                            size: 17,
                            color: cs.primary,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            'Папка: Загрузки/МЭШап/',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: cs.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        preview,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const _GroupCaption('ЧАСТИ ИМЕНИ И ПОРЯДОК'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Column(
                    children: List.generate(cfg.tokens.length, (i) {
                      final tok = cfg.tokens[i];
                      final on = cfg.enabled[tok] == true;
                      return Row(
                        children: [
                          Checkbox(
                            visualDensity: VisualDensity.compact,
                            value: on,
                            onChanged: (v) => _toggleToken(cfg, tok, v ?? false),
                          ),
                          Expanded(
                            child: Text(
                              _tokenLabels[tok] ?? tok,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(
                              Icons.arrow_upward_rounded,
                              size: 18,
                            ),
                            onPressed:
                                i > 0 ? () => _moveToken(cfg, i, -1) : null,
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(
                              Icons.arrow_downward_rounded,
                              size: 18,
                            ),
                            onPressed: i < cfg.tokens.length - 1
                                ? () => _moveToken(cfg, i, 1)
                                : null,
                          ),
                        ],
                      );
                    }),
                  ),
                ),
              ),

              const _GroupCaption('ФОРМАТИРОВАНИЕ'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Разделитель',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final sep in const [' — ', ' - ', '_', ' '])
                            _SelectChip(
                              label: sep == ' ' ? 'Пробел' : '«$sep»',
                              selected: cfg.separator == sep,
                              onTap: () => ctrl.updateSettings(
                                s.copyWith(
                                  filename: cfg.copyWith(separator: sep),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Формат учителя в имени файла',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _SelectChip(
                            label: 'Гуляева Т.В.',
                            selected: cfg.teacherFormat == 'short',
                            onTap: () => ctrl.updateSettings(
                              s.copyWith(
                                filename: cfg.copyWith(teacherFormat: 'short'),
                              ),
                            ),
                          ),
                          _SelectChip(
                            label: 'Гуляева',
                            selected: cfg.teacherFormat == 'last',
                            onTap: () => ctrl.updateSettings(
                              s.copyWith(
                                filename: cfg.copyWith(teacherFormat: 'last'),
                              ),
                            ),
                          ),
                          _SelectChip(
                            label: 'Полностью',
                            selected: cfg.teacherFormat == 'full',
                            onTap: () => ctrl.updateSettings(
                              s.copyWith(
                                filename: cfg.copyWith(teacherFormat: 'full'),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Формат даты',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _SelectChip(
                            label: '17.11.2026',
                            selected: cfg.dateFormat == 'ru',
                            onTap: () => ctrl.updateSettings(
                              s.copyWith(
                                filename: cfg.copyWith(dateFormat: 'ru'),
                              ),
                            ),
                          ),
                          _SelectChip(
                            label: '17.11',
                            selected: cfg.dateFormat == 'short',
                            onTap: () => ctrl.updateSettings(
                              s.copyWith(
                                filename: cfg.copyWith(dateFormat: 'short'),
                              ),
                            ),
                          ),
                          _SelectChip(
                            label: '2026-11-17',
                            selected: cfg.dateFormat == 'iso',
                            onTap: () => ctrl.updateSettings(
                              s.copyWith(
                                filename: cfg.copyWith(dateFormat: 'iso'),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================================
// 7. OFFLINE CACHE & SYNC PAGE
// ============================================================================

class OfflineCachePage extends StatelessWidget {
  final AppController ctrl;

  const OfflineCachePage({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;
        final synced = ctrl.lastSyncedAt;
        final offline = ctrl.isOfflineBanner;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Офлайн-кэш и данные',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              // Status card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: (offline
                                  ? MeshTheme.markThree
                                  : MeshTheme.markFive)
                              .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          offline
                              ? Icons.cloud_off_rounded
                              : Icons.cloud_done_rounded,
                          color: offline
                              ? MeshTheme.markThree
                              : MeshTheme.markFive,
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ctrl.isDemo
                                  ? 'Демонстрационный режим'
                                  : (offline
                                      ? 'Сейчас нет интернета (офлайн)'
                                      : 'Офлайн-кэш готов к работе'),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              ctrl.isDemo
                                  ? 'После входа через mos.ru дневник автоматически сохраняется для работы без сети.'
                                  : (synced != null
                                      ? 'Данные актуальны на ${MeshDateUtils.formatActualAsOf(synced)}'
                                      : 'Выполните синхронизацию, чтобы сохранить дневник на устройстве'),
                              style: TextStyle(
                                fontSize: 13,
                                color: cs.onSurfaceVariant,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const _GroupCaption('СОХРАНЕНО НА УСТРОЙСТВЕ'),
              Card(
                child: Column(
                  children: [
                    _InfoRow(
                      label: 'Расписание',
                      value:
                          '${MeshDateUtils.pluralDays(ctrl.cachedDaysCount)} (${MeshDateUtils.pluralLessons(ctrl.cachedLessonsCount)})',
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    _InfoRow(
                      label: 'Домашние задания',
                      value: MeshDateUtils.pluralTasks(ctrl.homeworks.length),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    _InfoRow(
                      label: 'Оценки',
                      value: MeshDateUtils.pluralSubjects(ctrl.subjects.length),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    _InfoRow(
                      label: 'Меню столовой',
                      value: MeshDateUtils.pluralDays(ctrl.cachedMealDaysCount),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    _InfoRow(
                      label: 'Размер кэша',
                      value: MeshDateUtils.formatBytesRu(ctrl.cacheSizeBytes),
                    ),
                  ],
                ),
              ),

              const _GroupCaption('УПРАВЛЕНИЕ КЭШЕМ'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Автоматический офлайн-кэш'),
                      subtitle: const Text(
                        'Зашифрованный снимок дневника на устройстве. При отключении он удаляется. После 30 дней без сохранения понадобится обновление.',
                      ),
                      value: s.offlineCacheEnabled,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(offlineCacheEnabled: v),
                      ),
                    ),
                    if (!ctrl.isDemo) ...[
                      Divider(height: 1, color: cs.outlineVariant),
                      ListTile(
                        enabled: !ctrl.isPreloadingCache && !ctrl.isLoading,
                        leading: ctrl.isPreloadingCache
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2.2),
                              )
                            : Icon(
                                Icons.download_for_offline_outlined,
                                color: cs.primary,
                              ),
                        title: Text(
                          ctrl.isPreloadingCache
                              ? 'Загружаем данные для офлайна…'
                              : 'Обновить и скачать на 2 недели',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: const Text(
                          'Сохранит текущую и следующую неделю, учителей, ДЗ, оценки и меню',
                          style: TextStyle(fontSize: 12),
                        ),
                        onTap: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final ok = await ctrl.preloadOfflineTwoWeeks();
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                ok
                                    ? 'Офлайн-кэш обновлён на 2 недели вперёд'
                                    : 'Не удалось обновить кэш — проверьте интернет',
                              ),
                            ),
                          );
                        },
                      ),
                      Divider(height: 1, color: cs.outlineVariant),
                      ListTile(
                        leading: Icon(
                          Icons.delete_outline_rounded,
                          color: cs.error,
                        ),
                        title: Text(
                          'Очистить офлайн-кэш',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: cs.error,
                          ),
                        ),
                        subtitle: const Text(
                          'Удалит сохранённую копию с диска, не выходя из аккаунта',
                          style: TextStyle(fontSize: 12),
                        ),
                        onTap: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          await ctrl.clearOfflineCache();
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('Офлайн-кэш очищен'),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================================
// 8. SESSION SECURITY PAGE
// ============================================================================

class SecuritySettingsPage extends StatelessWidget {
  final AppController ctrl;

  const SecuritySettingsPage({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;
        final sess = ctrl.session;
        final loginAt = sess?.savedAtDateTime;
        final expiresAt = sess?.jwtExpiry;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Безопасность сессии',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              // Security banner card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: MeshTheme.markFive.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.shield_rounded,
                          color: MeshTheme.markFive,
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Сессия защищена на уровне ОС Android',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Приложение работает напрямую с официальными серверами МЭШ '
                              'без промежуточных серверов, аналитики и рекламы.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: cs.onSurfaceVariant,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const _GroupCaption('КАК ЗАЩИЩЁН ВАШ АККАУНТ'),
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(15),
                  child: Column(
                    children: [
                      _SecurityItem(
                        icon: Icons.vpn_key_rounded,
                        title: 'Шифрование Android Keystore (AES-256-GCM)',
                        subtitle:
                            'Токен хранится в зашифрованном виде; ключ создаётся внутри защищённого хранилища Android и не экспортируется.',
                      ),
                      SizedBox(height: 12),
                      _SecurityItem(
                        icon: Icons.https_rounded,
                        title: 'Авторизация только для дневника и API библиотеки',
                        subtitle:
                            'Дневник — school.mos.ru. Выбранные запросы к API uchebnik.mos.ru получают токен, но не cookies дневника. Публичные вложения загружаются без сессии.',
                      ),
                      SizedBox(height: 12),
                      _SecurityItem(
                        icon: Icons.backup_outlined,
                        title: 'Запрет облачных и ADB-копий сессии',
                        subtitle:
                            'Хранилище сессии и cookies исключены из автобэкапа Google и переноса данных между устройствами.',
                      ),
                      SizedBox(height: 12),
                      _SecurityItem(
                        icon: Icons.security_rounded,
                        title: 'Защита от перехвата трафика (MITM)',
                        subtitle:
                            'Незащищённый HTTP полностью отключён, доверяются только системные корневые сертификаты ОС.',
                      ),
                    ],
                  ),
                ),
              ),

              if (sess != null && !ctrl.isDemo) ...[
                const _GroupCaption('ТЕКУЩАЯ СЕССИЯ'),
                Card(
                  child: Column(
                    children: [
                      _InfoRow(
                        label: 'Хранилище ключа',
                        value: ctrl.isSessionHardwareProtected
                            ? 'Android Keystore (AES-256)'
                            : 'Локальная память',
                      ),
                      Divider(height: 1, color: cs.outlineVariant),
                      const _InfoRow(
                        label: 'Сервер авторизации',
                        value: 'school.mos.ru (HTTPS)',
                      ),
                      if (loginAt != null) ...[
                        Divider(height: 1, color: cs.outlineVariant),
                        _InfoRow(
                          label: 'Вход выполнен',
                          value: MeshDateUtils.formatActualAsOf(loginAt),
                        ),
                      ],
                      if (expiresAt != null) ...[
                        Divider(height: 1, color: cs.outlineVariant),
                        _InfoRow(
                          label: 'Срок действия токена',
                          value: MeshDateUtils.formatActualAsOf(expiresAt),
                        ),
                      ],
                    ],
                  ),
                ),
              ],

              const _GroupCaption('ДОПОЛНИТЕЛЬНАЯ ЗАЩИТА'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Защита от скриншотов'),
                      subtitle: const Text(
                        'Скрывает содержимое дневника в списке недавних приложений и запрещает запись экрана',
                      ),
                      value: s.hideInRecents,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(hideInRecents: v)),
                    ),
                    if (!ctrl.isDemo) ...[
                      Divider(height: 1, color: cs.outlineVariant),
                      ListTile(
                        leading: Icon(
                          Icons.cookie_outlined,
                          color: cs.primary,
                        ),
                        title: const Text(
                          'Очистить cookies встроенного браузера',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: const Text(
                          'Удалит временные данные WebView, сохранив вход в дневник',
                          style: TextStyle(fontSize: 12),
                        ),
                        onTap: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          await ctrl.clearWebCookiesOnly();
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Cookies и кэш встроенного браузера очищены',
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================================
// 9. ABOUT APP PAGE
// ============================================================================

class AboutMeshUpPage extends StatelessWidget {
  final AppController ctrl;

  const AboutMeshUpPage({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'О приложении',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 32),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.asset(
                      'assets/icons/icon128.png',
                      width: 68,
                      height: 68,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'МЭШап для Android',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Версия ${AppUpdaterService.currentVersion} (сборка ${AppUpdaterService.currentBuildNumber})',
                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Удобный и быстрый клиент «Дневника МЭШ» с разделом «Олимпиады» '
                    '(ВсОШ, МОШ, баллы по турам, дипломы и свои напоминания), полной '
                    'кастомизацией интерфейса и нижней панели, защитой ПИН-кодом и '
                    'отпечатком пальца, офлайн-кэшем, ЦДЗ и калькулятором оценок.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: cs.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),

          const _GroupCaption('В РАЗРАБОТКЕ (ПЛАН РАЗВИТИЯ)'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    Icons.cloud_download_outlined,
                    color: cs.primary,
                  ),
                  title: const Text(
                    'Автообновление через GitHub Releases',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Модуль подготовлен — активируется при публикации открытого репозитория',
                    style: TextStyle(fontSize: 12),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AppUpdatesPage(ctrl: ctrl),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),
          Center(
            child: TextButton.icon(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Сбросить все настройки?'),
                    content: const Text(
                      'Все параметры оформления, расписания, оценок, питания и имён файлов вернутся к значениям по умолчанию. Вход в аккаунт сохранится.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Отмена'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Сбросить'),
                      ),
                    ],
                  ),
                );
                if (ok == true && context.mounted) {
                  await ctrl.resetAllSettings();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content:
                            Text('Все настройки сброшены по умолчанию'),
                      ),
                    );
                  }
                }
              },
              icon: const Icon(Icons.restart_alt_rounded, size: 18),
              label: const Text('Сбросить все настройки по умолчанию'),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// SHARED CLEAN BUILDING BLOCKS
// ============================================================================

class _GroupCaption extends StatelessWidget {
  final String title;
  final double topPadding;

  const _GroupCaption(this.title, {this.topPadding = 18});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(6, topPadding, 6, 8),
      child: StudioChromeText.auto(
        context,
        'settings',
        title,
        groupLabel: 'Заголовки разделов настроек',
        style: TextStyle(
          fontSize: 11.5,
          letterSpacing: 0.7,
          fontWeight: FontWeight.w800,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String keywords;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  const _MenuTile({
    required this.icon,
    required this.iconColor,
    this.keywords = '',
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 19, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StudioChromeText.auto(
                    context,
                    'menu',
                    title,
                    groupLabel: 'Пункты настроек',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),

              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: cs.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final IconData? icon;
  final String label;
  final Color color;

  const _StatusPill({
    this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
              child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          )),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 5,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SecurityItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _SecurityItem({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: MeshTheme.markFive),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: cs.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SelectChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SelectChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      visualDensity: VisualDensity.compact,
      label: Text(label, style: const TextStyle(fontSize: 12.5)),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}

class _BreakStepperRow extends StatelessWidget {
  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  const _BreakStepperRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  value == 0 ? 'Не показывать' : 'После $value-го урока',
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.remove_circle_outline_rounded),
            onPressed: value > 0 ? () => onChanged(value - 1) : null,
          ),
          SizedBox(
            width: 28,
            child: Text(
              value == 0 ? '—' : '$value',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add_circle_outline_rounded),
            onPressed: value < 10 ? () => onChanged(value + 1) : null,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// NAVIGATION BAR & AFTER-SCHOOL CUSTOMIZATION PAGE
// ============================================================================

class NavigationCustomizationPage extends StatelessWidget {
  final AppController ctrl;

  const NavigationCustomizationPage({super.key, required this.ctrl});

  bool _sameList(List<NavTabId> a, List<NavTabId> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;
        final activeTabs = s.navTabs;
        final inactiveTabs =
            NavTabId.values.where((t) => !activeTabs.contains(t)).toList();

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Нижняя панель и разделы',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              // Live preview of bottom NavigationBar
              const _GroupCaption('ПРЕДПРОСМОТР НИЖНЕЙ ПАНЕЛИ'),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                  child: Row(
                    children: List.generate(activeTabs.length, (i) {
                      final tab = activeTabs[i];
                      final meta = navTabMeta(tab);
                      final selected = i == 0;
                      return Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? cs.primaryContainer
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                selected ? meta.selectedIcon : meta.icon,
                                size: 20,
                                color:
                                    selected ? cs.primary : cs.onSurfaceVariant,
                              ),
                            ),
                            if (s.showNavLabels || selected) ...[
                              const SizedBox(height: 4),
                              Text(
                                meta.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: selected
                                      ? cs.primary
                                      : cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    }),
                  ),
                ),
              ),

              // Quick layout presets
              const _GroupCaption('ГОТОВЫЕ НАБОРЫ'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _SelectChip(
                        label: 'Как в МЭШ (5)',
                        selected:
                            _sameList(activeTabs, AppSettings.defaultNavTabs),
                        onTap: () =>
                            ctrl.applyNavPreset(AppSettings.defaultNavTabs),
                      ),
                      _SelectChip(
                        label: 'С событиями (5)',
                        selected: _sameList(
                          activeTabs,
                          AppSettings.eventsPresetNavTabs,
                        ),
                        onTap: () => ctrl.applyNavPreset(
                          AppSettings.eventsPresetNavTabs,
                        ),
                      ),
                      _SelectChip(
                        label: 'Все 6 вкладок',
                        selected: _sameList(activeTabs, NavTabId.values),
                        onTap: () => ctrl.applyNavPreset(NavTabId.values),
                      ),
                      _SelectChip(
                        label: 'Минимализм (3)',
                        selected: _sameList(
                          activeTabs,
                          AppSettings.compactPresetNavTabs,
                        ),
                        onTap: () => ctrl.applyNavPreset(
                          AppSettings.compactPresetNavTabs,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Active tabs with reorder & remove buttons
              _GroupCaption('НА НИЖНЕЙ ПАНЕЛИ (${activeTabs.length})'),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: List.generate(activeTabs.length, (i) {
                    final tab = activeTabs[i];
                    final meta = navTabMeta(tab);
                    final isLocked =
                        tab == NavTabId.profile || activeTabs.length <= 2;

                    return Column(
                      children: [
                        if (i > 0)
                          Divider(
                            height: 1,
                            indent: 54,
                            color: cs.outlineVariant,
                          ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: cs.primaryContainer,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  meta.selectedIcon,
                                  size: 18,
                                  color: cs.primary,
                                ),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      meta.label,
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      tab == NavTabId.profile
                                          ? 'Всегда включён для доступа к настройкам'
                                          : meta.description,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Сдвинуть левее',
                                icon: const Icon(
                                  Icons.keyboard_arrow_up_rounded,
                                  size: 21,
                                ),
                                onPressed:
                                    i > 0 ? () => ctrl.moveNavTab(i, -1) : null,
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Сдвинуть правее',
                                icon: const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 21,
                                ),
                                onPressed: i < activeTabs.length - 1
                                    ? () => ctrl.moveNavTab(i, 1)
                                    : null,
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: tab == NavTabId.profile
                                    ? 'Профиль нельзя скрыть'
                                    : 'Убрать с панели',
                                icon: Icon(
                                  tab == NavTabId.profile
                                      ? Icons.lock_outline_rounded
                                      : Icons.remove_circle_outline_rounded,
                                  size: 20,
                                  color: isLocked
                                      ? cs.onSurfaceVariant
                                          .withValues(alpha: 0.4)
                                      : cs.error,
                                ),
                                onPressed: isLocked
                                    ? null
                                    : () => ctrl.setNavTabEnabled(tab, false),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }),
                ),
              ),

              // Inactive tabs available to add
              if (inactiveTabs.isNotEmpty) ...[
                const _GroupCaption('ДОСТУПНО ДЛЯ ДОБАВЛЕНИЯ'),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: List.generate(inactiveTabs.length, (i) {
                      final tab = inactiveTabs[i];
                      final meta = navTabMeta(tab);
                      return Column(
                        children: [
                          if (i > 0)
                            Divider(
                              height: 1,
                              indent: 54,
                              color: cs.outlineVariant,
                            ),
                          ListTile(
                            leading: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHigh,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                meta.icon,
                                size: 18,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                            title: Text(
                              meta.label,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              meta.description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            trailing: FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                              ),
                              onPressed: () => ctrl.setNavTabEnabled(tab, true),
                              icon: const Icon(Icons.add_rounded, size: 16),
                              label: const Text(
                                'Добавить',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                        ],
                      );
                    }),
                  ),
                ),
              ],

              const _GroupCaption('ПОДПИСИ ВКЛАДОК'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Подписи всех вкладок снизу'),
                      subtitle: const Text(
                        'Если выключить — подписана только выбранная вкладка',
                      ),
                      value: s.showNavLabels,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showNavLabels: v)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================================
// APP PIN & ANDROID FINGERPRINT LOCK SETTINGS PAGE
// ============================================================================

class AppLockSettingsPage extends StatelessWidget {
  final AppController ctrl;

  const AppLockSettingsPage({super.key, required this.ctrl});

  static const List<({int sec, String label})> _timeoutOptions = [
    (sec: 0, label: 'Сразу'),
    (sec: 30, label: '30 сек'),
    (sec: 60, label: '1 мин'),
    (sec: 300, label: '5 мин'),
  ];

  Future<void> _togglePin(BuildContext context, bool enable) async {
    if (enable) {
      final created = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => PinFlowPage(ctrl: ctrl, mode: PinFlowMode.create),
        ),
      );
      if (created == true && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Код-пароль на вход включён')),
        );
      }
      return;
    }

    // Require verifying current PIN before disabling lock
    final verified = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => PinFlowPage(ctrl: ctrl, mode: PinFlowMode.verifyOnly),
      ),
    );
    if (verified == true) {
      final removed = await ctrl.disablePin();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(removed ? 'Код-пароль отключён' : 'Android не подтвердил удаление кода-пароля')),
        );
      }
    }
  }

  Future<void> _changePin(BuildContext context) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => PinFlowPage(ctrl: ctrl, mode: PinFlowMode.change),
      ),
    );
    if (changed == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Код-пароль успешно обновлён')),
      );
    }
  }

  Future<void> _toggleBiometric(BuildContext context, bool enable) async {
    final ok = await ctrl.toggleBiometricUnlock(enable);
    if (!context.mounted) return;
    if (enable && !ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ctrl.isBiometricSupported
                ? 'Подтверждение отпечатка отменено'
                : 'На устройстве не настроен сканер отпечатка пальца',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;
        final enabled = ctrl.isPinEnabled;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Код-пароль и биометрия',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      secondary: Icon(
                        enabled
                            ? Icons.lock_rounded
                            : Icons.lock_open_rounded,
                        color: enabled ? MeshTheme.markFive : cs.primary,
                      ),
                      title: const Text(
                        'Защищать вход кодом-паролем',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        enabled
                            ? 'При входе в приложение запрашивается ПИН'
                            : 'Дополнительная защита дневника как в официальном МЭШ',
                      ),
                      value: enabled,
                      onChanged: (v) => _togglePin(context, v),
                    ),
                    if (enabled) ...[
                      Divider(height: 1, color: cs.outlineVariant),
                      SwitchListTile(
                        secondary: Icon(
                          Icons.fingerprint_rounded,
                          color: ctrl.isBiometricSupported
                              ? cs.primary
                              : cs.onSurfaceVariant,
                        ),
                        title: const Text('Вход по отпечатку пальца'),
                        subtitle: Text(
                          ctrl.isBiometricSupported
                              ? 'Быстрая разблокировка через системный сканер Android'
                              : 'Нужна сильная биометрия Android. Иначе используйте ПИН.',
                        ),
                        value: s.biometricUnlockEnabled &&
                            ctrl.isBiometricSupported,
                        onChanged: ctrl.isBiometricSupported
                            ? (v) => _toggleBiometric(context, v)
                            : null,
                      ),
                      Divider(height: 1, color: cs.outlineVariant),
                      ListTile(
                        leading:
                            Icon(Icons.pin_outlined, color: cs.primary),
                        title: const Text(
                          'Изменить код-пароль',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        trailing:
                            const Icon(Icons.chevron_right_rounded, size: 20),
                        onTap: () => _changePin(context),
                      ),
                      Divider(height: 1, color: cs.outlineVariant),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Запрашивать код после сворачивания',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: _timeoutOptions.map((opt) {
                                return _SelectChip(
                                  label: opt.label,
                                  selected: s.autoLockSeconds == opt.sec,
                                  onTap: () => ctrl.updateSettings(
                                    s.copyWith(autoLockSeconds: opt.sec),
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                      Divider(height: 1, color: cs.outlineVariant),
                      ListTile(
                        leading: Icon(
                          Icons.phonelink_lock_rounded,
                          color: cs.onSurfaceVariant,
                        ),
                        title: const Text(
                          'Заблокировать приложение сейчас',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onTap: () => ctrl.lockAppNow(),
                      ),
                    ],
                  ],
                ),
              ),

              const _GroupCaption('КАК ХРАНИТСЯ КОД-ПАРОЛЬ'),
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(15),
                  child: Column(
                    children: [
                      _SecurityItem(
                        icon: Icons.enhanced_encryption_rounded,
                        title: 'Необратимый хэш PBKDF2-HMAC-SHA256',
                        subtitle:
                            'Сам ПИН-код нигде не сохраняется: вычисляется 256-битный ключ (210 000 итераций + случайная 256-битная соль), а буферы памяти сразу очищаются.',
                      ),
                      SizedBox(height: 12),
                      _SecurityItem(
                        icon: Icons.memory_rounded,
                        title: 'Аппаратный Android Keystore (AES-256-GCM)',
                        subtitle:
                            'Даже хэш и соль дополнительно зашифрованы отдельным неэкспортируемым ключом Android Keystore и исключены из резервных копий.',
                      ),
                      SizedBox(height: 12),
                      _SecurityItem(
                        icon: Icons.timer_outlined,
                        title: 'Защита от перебора и скрытие в недавних',
                        subtitle:
                            'Сравнение выполняется за константное время, после 5 ошибок включается нарастающая блокировка, а превью экрана скрывается (FLAG_SECURE).',
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================================
// GITHUB RELEASES AUTO-UPDATER STUB PAGE
// ============================================================================

class AppUpdatesPage extends StatefulWidget {
  final AppController ctrl;

  const AppUpdatesPage({super.key, required this.ctrl});

  @override
  State<AppUpdatesPage> createState() => _AppUpdatesPageState();
}

class _AppUpdatesPageState extends State<AppUpdatesPage> {
  bool _checking = false;

  String _statusPillLabel(UpdateCheckResult? last) {
    if (last == null) return 'Не проверялось';
    switch (last.status) {
      case UpdateCheckStatus.upToDate:
        return 'Актуально';
      case UpdateCheckStatus.updateAvailable:
        return 'Есть обновление';
      case UpdateCheckStatus.error:
        return 'Ошибка';
      case UpdateCheckStatus.notConfigured:
        return 'Заглушка';
    }
  }

  Color _statusPillColor(BuildContext context, UpdateCheckResult? last) {
    if (last == null) return MeshTheme.markThree;
    switch (last.status) {
      case UpdateCheckStatus.upToDate:
        return MeshTheme.markFive;
      case UpdateCheckStatus.updateAvailable:
        return Theme.of(context).colorScheme.primary;
      case UpdateCheckStatus.error:
        return MeshTheme.markTwo;
      case UpdateCheckStatus.notConfigured:
        return MeshTheme.markThree;
    }
  }

  // Only ever opens https:// links pinned to the GitHub release page or to
  // the APK asset on GitHub — nothing user-controlled, no other host.
  Future<void> _launchExternal(BuildContext context, String? url) async {
    final uri = Uri.tryParse(url ?? '');
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'github.com' ||
        uri.path.isEmpty) {
      _showSnack(context, 'Ссылка недоступна — попробуйте позже.');
      return;
    }
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) _showSnack(context, 'Не удалось открыть ссылку.');
    } catch (_) {
      _showSnack(context, 'Не удалось открыть ссылку.');
    }
  }

  void _showSnack(BuildContext context, String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _buildUpdateAvailableCard(
    ColorScheme cs,
    GitHubReleaseInfo release,
  ) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      Icons.system_update_alt_rounded,
                      color: cs.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Доступна новая версия',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'МЭШап ${release.version} · ${release.tagName}',
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (release.releaseNotes.trim().isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Что нового',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 170),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cs.surfaceVariant,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      release.releaseNotes,
                      style: TextStyle(fontSize: 12.5, height: 1.45),
                    ),
                  ),
                ),
              ],
              if (release.sha256Checksum != null) ...[
                const SizedBox(height: 12),
                _InfoRow(
                  label: 'Контрольная сумма SHA-256',
                  value: release.sha256Checksum!,
                ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _launchExternal(
                    context,
                    release.apkDownloadUrl,
                  ),
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: Text('Скачать APK (${release.version})'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () =>
                      _launchExternal(context, release.htmlUrl),
                  icon: const Icon(Icons.open_in_new_rounded, size: 17),
                  label: const Text('Открыть страницу релиза'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _runCheck() async {
    setState(() => _checking = true);
    await widget.ctrl.checkForAppUpdates();
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = widget.ctrl.settings;
        final last = widget.ctrl.lastUpdateCheck;
        final configured = AppUpdaterService.isRepositoryConfigured;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Обновления приложения',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: cs.primaryContainer,
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: Icon(
                              Icons.system_update_rounded,
                              color: cs.primary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'МЭШап ${AppUpdaterService.currentVersion}',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Сборка ${AppUpdaterService.currentBuildNumber} · Android APK',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _StatusPill(
                            label: _statusPillLabel(last),
                            color: _statusPillColor(context, last),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        last?.message ??
                            'Приложение проверяет GitHub Releases и предложит загрузить новую версию, когда она выйдет.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: cs.onSurfaceVariant,
                          height: 1.38,
                        ),
                      ),
                      if (last != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Проверено: ${MeshDateUtils.formatActualAsOf(last.checkedAt)}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: cs.primary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.tonalIcon(
                          onPressed: _checking ? null : _runCheck,
                          icon: _checking
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Проверить обновления'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              if (last?.status == UpdateCheckStatus.updateAvailable &&
                  last?.release != null)
                _buildUpdateAvailableCard(cs, last!.release!),

              const _GroupCaption('ПАРАМЕТРЫ АВТООБНОВЛЕНИЯ'),
              Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      title: const Text('Проверять обновления автоматически'),
                      subtitle: const Text(
                        'Уведомлять о выходе новой версии в GitHub Releases',
                      ),
                      value: s.autoCheckUpdates,
                      onChanged: (v) => widget.ctrl.updateSettings(
                        s.copyWith(autoCheckUpdates: v),
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Канал обновлений',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            children: [
                              _SelectChip(
                                label: 'Стабильный',
                                selected: s.updateChannel == 'stable',
                                onTap: () => widget.ctrl.updateSettings(
                                  s.copyWith(updateChannel: 'stable'),
                                ),
                              ),
                              _SelectChip(
                                label: 'Бета (тестовые сборки)',
                                selected: s.updateChannel == 'beta',
                                onTap: () => widget.ctrl.updateSettings(
                                  s.copyWith(updateChannel: 'beta'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    _InfoRow(
                      label: 'Источник релизов',
                      value: configured
                          ? 'github.com/${AppUpdaterService.publicGitHubRepo}'
                          : 'Публичный GitHub (не задан)',
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    const _InfoRow(
                      label: 'Проверка целостности',
                      value: 'HTTPS + SHA-256 + подпись APK',
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
