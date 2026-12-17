part of '../settings_screen.dart';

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
