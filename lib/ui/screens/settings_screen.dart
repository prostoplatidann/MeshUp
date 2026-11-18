import 'package:flutter/material.dart';
import '../../core/models/app_settings.dart';
import '../../core/models/mesh_models.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/filename_formatter.dart';
import '../../state/app_controller.dart';
import '../widgets/cdz_browser_sheet.dart';
import '../widgets/mark_badge.dart';

/// Clean, structured «Профиль» hub: Account card + categorized settings sub-pages.
class SettingsScreen extends StatelessWidget {
  final AppController ctrl;

  const SettingsScreen({super.key, required this.ctrl});

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => page),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    if (ctrl.isDemo) {
      await ctrl.logout();
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Выйти из аккаунта?'),
        content: const Text(
          'Зашифрованная сессия mos.ru, cookies встроенного браузера и локальный '
          'офлайн-кэш будут полностью удалены с устройства. Настройки оформления сохранятся.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Выйти'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ctrl.logout();
    }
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
    return ctrl.settings.hideInRecents
        ? '$base · Защита экрана'
        : '$base · Только *.mos.ru';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = ctrl.settings;
    final prof = ctrl.profile;
    final child = prof?.activeChild;
    final synced = ctrl.lastSyncedAt;

    final classAndSchool = [
      if (child != null && child.className.isNotEmpty) '${child.className} класс',
      if (child != null && child.schoolShortName.isNotEmpty)
        child.schoolShortName
      else if (child != null && child.schoolName.isNotEmpty)
        child.schoolName,
    ].join(' · ');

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
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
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
                              if (classAndSchool.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  classAndSchool,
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
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  _StatusPill(
                                    label: _roleLabel(),
                                    color: cs.primary,
                                  ),
                                  if (!ctrl.isDemo && synced != null)
                                    _StatusPill(
                                      icon: ctrl.isOfflineBanner
                                          ? Icons.cloud_off_rounded
                                          : Icons.check_circle_outline_rounded,
                                      label: ctrl.isOfflineBanner
                                          ? 'Офлайн · ${MeshDateUtils.formatSyncCompact(synced)}'
                                          : MeshDateUtils.formatSyncCompact(
                                              synced,
                                            ),
                                      color: ctrl.isOfflineBanner
                                          ? MeshTheme.markThree
                                          : MeshTheme.markFive,
                                    ),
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
                if (prof != null && prof.children.length > 1) ...[
                  Divider(height: 1, color: cs.outlineVariant),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Активный дневник ребёнка',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: List.generate(prof.children.length, (idx) {
                            final ch = prof.children[idx];
                            final label = ch.className.isNotEmpty
                                ? '${ch.shortName} · ${ch.className}'
                                : ch.shortName;
                            return ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                label,
                                style: const TextStyle(fontSize: 12.5),
                              ),
                              selected: idx == prof.selectedChildIndex,
                              onSelected: (_) => ctrl.selectChild(idx),
                            );
                          }),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          // 2. Main settings categories
          const _GroupCaption('НАСТРОЙКИ'),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                _MenuTile(
                  icon: Icons.palette_outlined,
                  iconColor: cs.primary,
                  title: 'Оформление и интерфейс',
                  subtitle: _appearanceSummary(s),
                  onTap: () => _open(
                    context,
                    AppearanceSettingsPage(ctrl: ctrl),
                  ),
                ),
                Divider(height: 1, indent: 60, color: cs.outlineVariant),
                _MenuTile(
                  icon: Icons.calendar_today_rounded,
                  iconColor: const Color(0xFF0EA5E9),
                  title: 'Расписание и ЦДЗ',
                  subtitle: _scheduleSummary(s),
                  onTap: () => _open(
                    context,
                    ScheduleSettingsPage(ctrl: ctrl),
                  ),
                ),
                Divider(height: 1, indent: 60, color: cs.outlineVariant),
                _MenuTile(
                  icon: Icons.star_rounded,
                  iconColor: MeshTheme.markThree,
                  title: 'Оценки и калькулятор',
                  subtitle: _marksSummary(s),
                  onTap: () => _open(
                    context,
                    MarksSettingsPage(ctrl: ctrl),
                  ),
                ),
                Divider(height: 1, indent: 60, color: cs.outlineVariant),
                _MenuTile(
                  icon: Icons.restaurant_rounded,
                  iconColor: MeshTheme.markFive,
                  title: 'Питание «МЭШ Еда»',
                  subtitle: _foodSummary(s.food),
                  onTap: () => _open(
                    context,
                    FoodSettingsPage(ctrl: ctrl),
                  ),
                ),
                Divider(height: 1, indent: 60, color: cs.outlineVariant),
                _MenuTile(
                  icon: Icons.drive_file_rename_outline_rounded,
                  iconColor: const Color(0xFF8B5CF6),
                  title: 'Скачивание файлов',
                  subtitle: _filenameSummary(s.filename),
                  onTap: () => _open(
                    context,
                    FilenameSettingsPage(ctrl: ctrl),
                  ),
                ),
              ],
            ),
          ),

          // 3. Offline cache & session security
          const _GroupCaption('ДАННЫЕ И БЕЗОПАСНОСТЬ'),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                _MenuTile(
                  icon: ctrl.isOfflineBanner
                      ? Icons.cloud_off_rounded
                      : Icons.cloud_done_outlined,
                  iconColor: ctrl.isOfflineBanner
                      ? MeshTheme.markThree
                      : const Color(0xFF06B6D4),
                  title: 'Офлайн-кэш и данные',
                  subtitle: _cacheSummary(),
                  onTap: () => _open(
                    context,
                    OfflineCachePage(ctrl: ctrl),
                  ),
                ),
                Divider(height: 1, indent: 60, color: cs.outlineVariant),
                _MenuTile(
                  icon: Icons.verified_user_outlined,
                  iconColor: MeshTheme.markFive,
                  title: 'Безопасность сессии',
                  subtitle: _securitySummary(),
                  onTap: () => _open(
                    context,
                    SecuritySettingsPage(ctrl: ctrl),
                  ),
                ),
              ],
            ),
          ),

          // 4. Account & About
          const _GroupCaption('АККАУНТ И ПРИЛОЖЕНИЕ'),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                _MenuTile(
                  icon: Icons.badge_outlined,
                  iconColor: cs.primary,
                  title: 'Аккаунт и учебный профиль',
                  subtitle: child?.schoolShortName.isNotEmpty == true
                      ? '${_roleLabel()} · ${child!.schoolShortName}'
                      : 'Данные ученика, школа, кружки и подгруппы',
                  onTap: () => _open(context, AccountDetailsPage(ctrl: ctrl)),
                ),
                Divider(height: 1, indent: 60, color: cs.outlineVariant),
                _MenuTile(
                  icon: Icons.info_outline_rounded,
                  iconColor: cs.onSurfaceVariant,
                  title: 'О приложении «МЭШап»',
                  subtitle: 'Версия 1.2.0 · возможности и планы',
                  onTap: () => _open(context, AboutMeshUpPage(ctrl: ctrl)),
                ),
                Divider(height: 1, indent: 60, color: cs.outlineVariant),
                _MenuTile(
                  icon: ctrl.isDemo
                      ? Icons.login_rounded
                      : Icons.logout_rounded,
                  iconColor: ctrl.isDemo ? cs.primary : cs.error,
                  title: ctrl.isDemo
                      ? 'Войти в аккаунт mos.ru'
                      : 'Выйти из аккаунта',
                  titleColor: ctrl.isDemo ? cs.primary : cs.error,
                  showChevron: false,
                  onTap: () => _confirmLogout(context),
                ),
              ],
            ),
          ),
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
              foregroundColor: Colors.white,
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
                          _StatusPill(
                            label: ctrl.isDemo
                                ? 'Демо-режим'
                                : (isParent
                                    ? 'Аккаунт родителя'
                                    : 'Аккаунт ученика'),
                            color: cs.primary,
                          ),
                          if (child != null && child.className.isNotEmpty)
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
                                  color:
                                      selected ? Colors.white : cs.onSurface,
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
                                  ? const Icon(
                                      Icons.check_rounded,
                                      size: 18,
                                      color: Colors.white,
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
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Подписи всех вкладок снизу'),
                      subtitle: const Text(
                        'Если выключить — подписана только текущая вкладка',
                      ),
                      value: s.showNavLabels,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showNavLabels: v)),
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
                        'Открывать расписание, ДЗ, оценки и меню без интернета с пометкой о дате актуальности',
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
                        title: 'Передача строго на *.mos.ru по HTTPS',
                        subtitle:
                            'Токен и cookies никогда не отправляются на сторонние сайты и автоматически убираются при внешних перенаправлениях.',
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
                      Divider(height: 1, color: cs.outlineVariant),
                      ListTile(
                        leading: Icon(
                          Icons.gpp_bad_outlined,
                          color: cs.error,
                        ),
                        title: Text(
                          'Завершить сессию и стереть данные',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: cs.error,
                          ),
                        ),
                        subtitle: const Text(
                          'Мгновенно удалит зашифрованный токен, все cookies и офлайн-кэш',
                          style: TextStyle(fontSize: 12),
                        ),
                        onTap: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Стереть сессию и данные?'),
                              content: const Text(
                                'Зашифрованный токен mos.ru, cookies WebView и офлайн-кэш будут полностью удалены с устройства.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('Отмена'),
                                ),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: cs.error,
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('Удалить и выйти'),
                                ),
                              ],
                            ),
                          );
                          if (ok == true && context.mounted) {
                            Navigator.of(context).popUntil((r) => r.isFirst);
                            await ctrl.logout();
                          }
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
                    'Версия 1.2.0',
                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Удобный и быстрый клиент «Дневника МЭШ» с тёмными и светлой '
                    'темами, офлайн-кэшем, запуском ЦДЗ, калькулятором оценок, '
                    'меню в переменах и умным именованием файлов.',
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
                    Icons.emoji_events_outlined,
                    color: cs.primary,
                  ),
                  title: const Text(
                    'Раздел «Олимпиады»',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Этапы ВсОШ и МОШ, расписание туров, результаты и дипломы',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                Divider(height: 1, color: cs.outlineVariant),
                ListTile(
                  leading: Icon(
                    Icons.dashboard_customize_outlined,
                    color: cs.primary,
                  ),
                  title: const Text(
                    'Настройка расположения кнопок',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Индивидуальный порядок вкладок и быстрых действий',
                    style: TextStyle(fontSize: 12),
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
      child: Text(
        title,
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
  final String title;
  final String? subtitle;
  final Color? titleColor;
  final bool showChevron;
  final VoidCallback onTap;

  const _MenuTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    this.titleColor,
    this.showChevron = true,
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
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: titleColor ?? cs.onSurface,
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
            if (showChevron) ...[
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: cs.onSurfaceVariant,
              ),
            ],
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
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
