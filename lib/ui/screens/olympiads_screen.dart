import '../../core/models/practice_grade.dart';
import '../widgets/practice_grade_picker.dart';
import 'dart:async';
import '../../features/olympiad_library/catalogue_topics.dart';
import '../../features/olympiad_library/library_screen.dart';
import 'package:flutter/material.dart';
import '../../core/models/olympiad_models.dart';
import '../../core/models/app_settings.dart';
import '../../core/services/mesh_api_client.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/app_snack_bar.dart';
import '../../core/utils/date_utils.dart';
import '../../state/app_controller.dart';
import '../studio/studio_host.dart';
import '../studio/studio_pick.dart';
import '../widgets/cdz_browser_sheet.dart';

part 'contest_portal.dart';

/// Opens a MESH `https://*.mos.ru` URL inside [CdzBrowserPage] with synced session cookies
/// (when in-app browser is enabled), and opens external URLs via [launchExternalUrl].
Future<void> openOlympiadUrl(
  BuildContext context,
  AppController ctrl, {
  required String url,
  required String title,
}) async {
  final safe = OlympiadParsing.sanitizeHttpUrl(url, allowBareDomain: true);
  if (safe.isEmpty) {
    if (context.mounted) {
      showAppSnackBar(context,
        const SnackBar(content: Text('Ссылка недоступна или имеет неверный формат')),
      );
    }
    return;
  }

  final uri = Uri.tryParse(safe);
  if (uri?.scheme == 'https' &&
      uri?.host == 'school.mos.ru' &&
      uri!.pathSegments.firstOrNull == 'contests') {
    final path = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (path.length == 1) {
      await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => ContestPortalScreen(ctrl: ctrl)));
      return;
    }
    if (path.length == 3 &&
        {'about', 'result'}.contains(path.last) &&
        OlympiadParsing.isSafePathSegmentId(path[1])) {
      final item = ctrl.olympiads.allMeshContests
          .where((c) => c.contestId == path[1])
          .firstOrNull;
      await showOlympiadDetailSheet(context, ctrl,
          contest: item ??
              OlympiadContestItem(contestId: path[1], contestName: title),
          resultPage: path.last == 'result');
      return;
    }
  }
  final isMeshHttps = uri != null && MeshApiClient.isTrustedMeshUri(uri);
  if (isMeshHttps && ctrl.settings.openCdzInApp && !ctrl.isDemo) {
    await ctrl.prepareMeshWebSession();
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => CdzBrowserPage(
          title: title,
          initialUrl: safe,
        ),
      ),
    );
    return;
  }

  if (!context.mounted) return;
  await launchExternalUrl(context, safe);
}

class OlympiadsScreen extends StatefulWidget {
  final AppController ctrl;
  final int initialTab; // 0 = Актуальные, 1 = Результаты (с наградами)

  const OlympiadsScreen({
    super.key,
    required this.ctrl,
    this.initialTab = 0,
  });

  @override
  State<OlympiadsScreen> createState() => _OlympiadsScreenState();
}

class _OlympiadsScreenState extends State<OlympiadsScreen> {
  late int _tabIndex;

  bool _showCompletedTracked = false;

  // Results filters (Tab 1)
  String _resultsYear = '';
  String _resultsSubject = '';

  // Awards filter (Tab 2)
  bool _includeParticipantCerts = false;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTab.clamp(0, 1);
    if (!widget.ctrl.isDemo &&
        widget.ctrl.olympiads.syncedAtMs == 0 &&
        !widget.ctrl.isOlympiadsLoading) {
      unawaited(widget.ctrl.refreshOlympiads());
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.ctrl,
      builder: (context, _) {
        final ctrl = widget.ctrl;
        final cs = Theme.of(context).colorScheme;
        final snap = ctrl.olympiads;
        final now = DateTime.now();

        final ongoing = snap.ongoingContests(now: now);
        final activeTracked = ctrl.activeTrackedOlympiads;
        final allResults = snap.buildUnifiedResults(now: now);
        final pendingReviewCount =
            allResults.where((r) => r.isPendingReview).length;
        final rewards = snap.linkedRewards;
        final activeCount = ongoing.length + activeTracked.length;

        return Scaffold(
          appBar: AppBar(
            title: ChromeTitle(ctrl, 'olympiads', 'Олимпиады',
                style: const TextStyle(
                    fontSize: 19, fontWeight: FontWeight.w800)),
            actions: [
              IconButton(
                tooltip: 'Добавить событие с напоминанием',
                icon: const Icon(Icons.add_alert_outlined, size: 22),
                onPressed: () => showTrackedOlympiadEditorSheet(context, ctrl),
              ),
              IconButton(
                tooltip: 'Обновить',
                icon: const Icon(Icons.refresh_rounded, size: 22),
                onPressed: ctrl.isOlympiadsLoading
                    ? null
                    : () => ctrl.refreshOlympiads(),
              ),
              const SizedBox(width: 2),
            ],
            bottom: ctrl.isOlympiadsLoading
                ? const PreferredSize(
                    preferredSize: Size.fromHeight(2.2),
                    child: LinearProgressIndicator(),
                  )
                : null,
          ),
          body: StudioHost(
            ctrl: ctrl,
            area: 'olympiads',
            local: [
              for (final (i, label) in const [
                'Актуальные',
                'Результаты'
              ].indexed)
                StudioAction('tab.$i', 'Вкладка «$label»',
                    () => setState(() => _tabIndex = i), priority: 96),
            ],
            onUnboundSwipe: (side) => setState(() => _tabIndex =
                (_tabIndex + (side == SwipeSide.left ? 1 : -1)).clamp(0, 1)),
            child: Column(
            children: [
              // Quiet tonal 2-segment switcher: Актуальные | Результаты
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _TopTabChip(
                          ctrl: ctrl,
                          part: 'tab-0',
                          label: 'Актуальные',
                          badge: activeCount > 0 ? '$activeCount' : null,
                          dotColor:
                              ongoing.isNotEmpty ? MeshTheme.markFive : null,
                          selected: _tabIndex == 0,
                          onTap: () => setState(() => _tabIndex = 0),
                        ),
                      ),
                      Expanded(
                        child: _TopTabChip(
                          ctrl: ctrl,
                          part: 'tab-1',
                          label: 'Результаты',
                          badge: allResults.isNotEmpty
                              ? '${allResults.length}'
                              : null,
                          dotColor: pendingReviewCount > 0
                              ? MeshTheme.markThree
                              : null,
                          selected: _tabIndex == 1,
                          onTap: () => setState(() => _tabIndex = 1),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () => ctrl.refreshOlympiads(),
                  child: switch (_tabIndex) {
                    0 => _buildActiveTab(context, now, ongoing, activeTracked),
                    _ => _buildResultsTab(context, allResults, rewards),
                  },
                ),
              ),
            ],
          ),
        ),
        );
      },
    );
  }

  // ===================== TAB 0: АКТУАЛЬНЫЕ =====================

  Widget _buildActiveTab(
    BuildContext context,
    DateTime now,
    List<OlympiadContestItem> ongoing,
    List<TrackedOlympiad> activeTracked,
  ) {
    final ctrl = widget.ctrl;
    final cs = Theme.of(context).colorScheme;
    final snap = ctrl.olympiads;
    final dict = snap.dictionaries;
    final pad = ctrl.settings.compactCards ? 12.0 : 14.0;
    final upcoming = snap.upcomingContests(now: now);
    final allTracked = ctrl.trackedOlympiads;
    final archivedTracked = allTracked.where((t) => !t.isActive(now: now)).toList()
      ..sort((a, b) => b.dateIso.compareTo(a.dateIso));

    final needNotifPerm = !ctrl.isDemo &&
        ctrl.settings.notificationsEnabled &&
        !ctrl.osNotificationsGranted &&
        activeTracked.any((t) => t.reminderEnabled);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 34),
      children: [
        _folderSection(context, cs),

        if (ctrl.isOfflineBanner && snap.syncedAt != null)
          _SyncNoticeBanner(
            icon: Icons.cloud_off_rounded,
            text:
                'Офлайн-режим · данные олимпиад на ${MeshDateUtils.formatActualAsOf(snap.syncedAt!)}',
            accent: MeshTheme.markThree,
          ),

        if (ctrl.olympiadsError != null && !snap.hasAnyData)
          _SyncNoticeBanner(
            icon: Icons.info_outline_rounded,
            text: ctrl.olympiadsError!,
            accent: cs.primary,
          ),

        if (needNotifPerm &&
            ctrl.settings.showsBadge(DiaryBadge.olympiadNotifications))
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: MeshTheme.markThree.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: MeshTheme.markThree.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.notifications_paused_rounded,
                    size: 19,
                    color: MeshTheme.markThree,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Разрешите уведомления Android, чтобы не пропустить старт олимпиад',
                      style: TextStyle(fontSize: 12.5, height: 1.3),
                    ),
                  ),
                  TextButton(
                    onPressed: ctrl.requestNotificationPermission,
                    child: const Text('Разрешить'),
                  ),
                ],
              ),
            ),
          ),

        // 1. УЖЕ ИДЁТ
        if (ctrl.settings.showOlympiadLive && ongoing.isNotEmpty) ...[
          _SectionRow(
            title: 'Идёт сейчас',
            trailing: '${ongoing.length}',
            accentColor: MeshTheme.markFive,
          ),
          ...ongoing.map(
            (c) => Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: _ContestCard(
                contest: c,
                dict: dict,
                now: now,
                padding: pad,
                highlightLive: true,
                isTracked: ctrl.isMeshContestTracked(c.contestId),
                onTap: () => showOlympiadDetailSheet(
                  context,
                  ctrl,
                  contest: c,
                ),
                onToggleTrack: () => _handlePinContest(context, c, dict),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],

        if (ctrl.settings.showOlympiadTracker) ...[
          // 2. МОИ ОТСЛЕЖИВАЕМЫЕ (внешние и закреплённые МЭШ + напоминания)
          _SectionRow(
            title: 'Мои олимпиады',
            trailing: activeTracked.isEmpty ? null : '${activeTracked.length}',
          ),
          if (activeTracked.isEmpty)
            const _EmptyHint(
              icon: Icons.bookmark_add_outlined,
              text:
                  'Пока пусто. Добавьте олимпиаду кнопкой сверху или включите напоминание в карточке тура.',
            )
          else
            ...activeTracked.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _TrackedOlympiadCard(
                  item: item,
                  now: now,
                  padding: pad,
                  onTap: () => showTrackedOlympiadEditorSheet(
                    context,
                    ctrl,
                    existing: item,
                  ),
                  onToggleDone: (v) =>
                      ctrl.toggleTrackedOlympiadCompleted(item.id, v),
                  onOpenLink: item.safeUrl.isNotEmpty
                      ? () => openOlympiadUrl(
                            context,
                            ctrl,
                            url: item.safeUrl,
                            title: item.title,
                          )
                      : null,
                ),
              ),
            ),

          if (archivedTracked.isNotEmpty) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                onPressed: () => setState(
                  () => _showCompletedTracked = !_showCompletedTracked,
                ),
                icon: Icon(
                  _showCompletedTracked
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 18,
                ),
                label: Text(
                  'Прошедшие и выполненные (${archivedTracked.length})',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
            if (_showCompletedTracked)
              ...archivedTracked.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _TrackedOlympiadCard(
                    item: item,
                    now: now,
                    padding: pad,
                    dimmed: true,
                    onTap: () => showTrackedOlympiadEditorSheet(
                      context,
                      ctrl,
                      existing: item,
                    ),
                    onToggleDone: (v) =>
                        ctrl.toggleTrackedOlympiadCompleted(item.id, v),
                    onOpenLink: item.safeUrl.isNotEmpty
                        ? () => openOlympiadUrl(
                              context,
                              ctrl,
                              url: item.safeUrl,
                              title: item.title,
                            )
                        : null,
                  ),
                ),
              ),
          ],
        ],
        // 3. ПРЕДСТОЯЩИЕ В МЭШ
        if (ctrl.settings.showOlympiadUpcoming && upcoming.isNotEmpty) ...[
          const SizedBox(height: 14),
          _SectionRow(title: 'Скоро в МЭШ', trailing: '${upcoming.length}'),
          ...upcoming.take(8).map(
                (c) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _ContestCard(
                    contest: c,
                    dict: dict,
                    now: now,
                    padding: pad,
                    isTracked: ctrl.isMeshContestTracked(c.contestId),
                    onTap: () => showOlympiadDetailSheet(
                      context,
                      ctrl,
                      contest: c,
                    ),
                    onToggleTrack: () => _handlePinContest(context, c, dict),
                  ),
                ),
              ),
        ],

        NativeWebFallbackFooter(
            ctrl: ctrl, url: 'https://school.mos.ru/contests'),
      ],
    );
  }

  // ===================== TAB 0: КАТАЛОГ-ПАПКИ =====================

  /// Catalogue entry point: one horizontal strip of compact tiles instead of a
  /// stack of full-width rows, so live olympiads stay above the fold.
  Widget _folderSection(BuildContext context, ColorScheme cs) {
    final ctrl = widget.ctrl;
    final snap = ctrl.olympiads;
    final directions = CatalogueTopics.directions;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const _SectionRow(title: 'Каталог', trailing: '60 олимпиад перечня РСОШ'),
      SizedBox(
        height: 86,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 2),
          children: [
            _FolderTile(
              icon: Icons.star_rounded,
              accent: MeshTheme.markThree,
              title: 'Избранные',
              subtitle: 'со звёздочкой',
              onTap: () => openOlympiadLibrary(context, ctrl, favorites: true),
            ),
            for (final name in directions.keys)
              _FolderTile(
                icon: _folderIcon(name),
                accent: cs.primary,
                title: name,
                subtitle: '${directions[name]!.length} предметов',
                onTap: () =>
                    openOlympiadLibrary(context, ctrl, direction: name),
              ),
            _FolderTile(
              icon: Icons.public,
              accent: cs.primary,
              title: 'Портал МЭШ',
              subtitle: 'туры и результаты',
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => ContestPortalScreen(ctrl: ctrl))),
            ),
          ],
        ),
      ),
      if (ctrl.settings.showOlympiadDocuments && snap.effectiveDocs.isNotEmpty)
        _DocumentsRow(docs: snap.effectiveDocs),
      const SizedBox(height: 4),
    ]);
  }

  IconData _folderIcon(String direction) => switch (direction) {
        'Физмат и технологии' => Icons.functions_rounded,
        'Естественные науки' => Icons.biotech_rounded,
        'Гуманитарные и языки' => Icons.translate_rounded,
        'Общество и экономика' => Icons.account_balance_rounded,
        'Спорт и безопасность' => Icons.health_and_safety_rounded,
        'Искусство и дизайн' => Icons.palette_rounded,
        _ => Icons.folder_rounded,
      };

  void _handlePinContest(
    BuildContext context,
    OlympiadContestItem contest,
    OlympiadDictionaries dict,
  ) {
    final existing = widget.ctrl.trackedForMeshContest(contest.contestId);
    if (existing != null) {
      showTrackedOlympiadEditorSheet(
        context,
        widget.ctrl,
        existing: existing,
      );
      return;
    }
    final draft = TrackedOlympiad.fromMeshContest(contest, dict);
    showTrackedOlympiadEditorSheet(
      context,
      widget.ctrl,
      prefill: draft,
    );
  }

  // ===================== TAB 1: РЕЗУЛЬТАТЫ =====================

  Widget _buildResultsTab(
    BuildContext context,
    List<UnifiedOlympiadResult> allResults,
    List<LinkedOlympiadReward> rewards,
  ) {
    final ctrl = widget.ctrl;
    final cs = Theme.of(context).colorScheme;
    final pad = ctrl.settings.compactCards ? 12.0 : 14.0;

    // Награды переехали из отдельной подвкладки в начало «Результатов».
    final highAwards = rewards.where((r) => r.reward.isHighAward).toList();
    final participantCerts =
        rewards.where((r) => !r.reward.isHighAward).toList();
    final visibleRewards = _includeParticipantCerts ? rewards : highAwards;

    final years = <String>{
      for (final r in allResults)
        if (r.academicYear.isNotEmpty) r.academicYear,
    }.toList()
      ..sort((a, b) => b.compareTo(a));

    final subjects = <String>{
      for (final r in allResults)
        if (r.subject.isNotEmpty) r.subject,
    }.toList()
      ..sort();

    final filtered = allResults.where((r) {
      if (_resultsYear.isNotEmpty && r.academicYear != _resultsYear) {
        return false;
      }
      if (_resultsSubject.isNotEmpty && r.subject != _resultsSubject) {
        return false;
      }
      return true;
    }).toList();

    final highCount = allResults.where((r) => r.isHighAward).length;
    final pendingCount = allResults.where((r) => r.isPendingReview).length;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 34),
      children: [
        // НАГРАДЫ: дипломы и сертификаты из портфолио МЭШ.
        const _SectionRow(title: 'НАГРАДЫ'),
        if (rewards.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilterChip(
                  label: Text('Дипломы (${highAwards.length})'),
                  selected: !_includeParticipantCerts,
                  onSelected: (_) =>
                      setState(() => _includeParticipantCerts = false),
                ),
                FilterChip(
                  label: Text(
                    '+ Участник (${participantCerts.length})',
                  ),
                  selected: _includeParticipantCerts,
                  onSelected: (v) =>
                      setState(() => _includeParticipantCerts = v),
                ),
              ],
            ),
          ),
        if (visibleRewards.isEmpty)
          _EmptyStateCard(
            icon: Icons.emoji_events_outlined,
            title: highAwards.isEmpty && participantCerts.isNotEmpty
                ? 'Дипломов победителя и призёра пока нет'
                : 'Награды пока не опубликованы',
            subtitle: highAwards.isEmpty && participantCerts.isNotEmpty
                ? 'В портфолио МЭШ есть сертификаты участника (${participantCerts.length}) — включите переключатель «+ Участник» выше.'
                : 'Дипломы победителя, призёра и похвальные грамоты из портфолио МЭШ появятся здесь автоматически.',
          )
        else
          ...visibleRewards.map(
            (linked) => Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: _RewardCard(
                linked: linked,
                padding: pad,
                cs: cs,
                onTap: linked.event != null
                    ? () {
                        final unified = ctrl.olympiads
                            .buildUnifiedResults()
                            .where(
                              (u) => u.portfolioEvent?.id == linked.event!.id,
                            )
                            .toList();
                        if (unified.isNotEmpty) {
                          showOlympiadDetailSheet(
                            context,
                            ctrl,
                            unifiedResult: unified.first,
                            contest: unified.first.contest,
                          );
                        }
                      }
                    : null,
                onOpenFile: (file) => openOlympiadUrl(
                  context,
                  ctrl,
                  url: file.url,
                  title: file.name,
                ),
              ),
            ),
          ),
        const SizedBox(height: 18),

        if (allResults.isNotEmpty) ...[
          // Compact summary row
          Row(
            children: [
              Expanded(
                child: _MiniMetricTile(
                  value: '${allResults.length}',
                  label: 'Участий',
                  accent: cs.primary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MiniMetricTile(
                  value: '$highCount',
                  label: 'Дипломов',
                  accent: MeshTheme.markFive,
                ),
              ),
              if (pendingCount > 0) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: _MiniMetricTile(
                    value: '$pendingCount',
                    label: 'На проверке',
                    accent: MeshTheme.markThree,
                  ),
                ),
              ],
            ],
          ),
          if (years.length > 1 || subjects.length > 1) ...[
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (years.length > 1)
                    _FilterDropdownPill(
                      label:
                          _resultsYear.isEmpty ? 'Все годы' : _resultsYear,
                      active: _resultsYear.isNotEmpty,
                      onTap: () => _pickSimpleOption(
                        context,
                        title: 'Учебный год',
                        current: _resultsYear,
                        options: [
                          const ('', 'Все учебные годы'),
                          for (final y in years) (y, y),
                        ],
                        onSelected: (v) => setState(() => _resultsYear = v),
                      ),
                    ),
                  if (years.length > 1 && subjects.length > 1)
                    const SizedBox(width: 7),
                  if (subjects.length > 1)
                    _FilterDropdownPill(
                      label: _resultsSubject.isEmpty
                          ? 'Все предметы'
                          : _resultsSubject,
                      active: _resultsSubject.isNotEmpty,
                      onTap: () => _pickSimpleOption(
                        context,
                        title: 'Предмет',
                        current: _resultsSubject,
                        options: [
                          const ('', 'Все предметы'),
                          for (final s in subjects) (s, s),
                        ],
                        onSelected: (v) => setState(() => _resultsSubject = v),
                      ),
                    ),
                  if (_resultsYear.isNotEmpty ||
                      _resultsSubject.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => setState(() {
                        _resultsYear = '';
                        _resultsSubject = '';
                      }),
                      child: const Text(
                        'Сбросить',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
        ],

        if (filtered.isEmpty)
          _EmptyStateCard(
            icon: Icons.leaderboard_outlined,
            title: allResults.isEmpty
                ? 'Результатов пока нет'
                : 'Нет результатов за выбранный фильтр',
            subtitle: allResults.isEmpty
                ? (ctrl.isOlympiadsLoading
                    ? 'Загружаем историю олимпиад и баллы из МЭШ…'
                    : 'Здесь появятся баллы, разбор заданий, туры и статусы проверки олимпиад ВсОШ и МОШ.')
                : 'Сбросьте фильтр по году или предмету, чтобы увидеть все олимпиады.',
          )
        else
          ...filtered.map(
            (res) => Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: _ResultCard(
                result: res,
                padding: pad,
                onTap: () => showOlympiadDetailSheet(
                  context,
                  ctrl,
                  unifiedResult: res,
                  contest: res.contest,
                ),
              ),
            ),
          ),
        NativeWebFallbackFooter(
            ctrl: ctrl, url: 'https://school.mos.ru/contests'),
      ],
    );
  }

  Future<void> _pickSimpleOption(
    BuildContext context, {
    required String title,
    required String current,
    required List<(String, String)> options,
    required ValueChanged<String> onSelected,
  }) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.62,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: options.length,
                    itemBuilder: (ctx, i) {
                      final (val, label) = options[i];
                      final selected = val == current;
                      return ListTile(
                        dense: true,
                        title: Text(
                          label,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected ? cs.primary : cs.onSurface,
                          ),
                        ),
                        trailing: selected
                            ? Icon(Icons.check_rounded, color: cs.primary)
                            : null,
                        onTap: () => Navigator.of(ctx).pop(val),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (picked != null && mounted) {
      onSelected(picked);
    }
  }
}

// ===================== REUSABLE CARDS & PILLS =====================

class _TopTabChip extends StatelessWidget {
  final AppController ctrl;
  final String part;
  final String label;
  final String? badge;
  final Color? dotColor;
  final bool selected;
  final VoidCallback onTap;

  const _TopTabChip({
    required this.ctrl,
    required this.part,
    required this.label,
    this.badge,
    this.dotColor,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: selected ? cs.surfaceContainerHighest : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9.5),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (dotColor != null) ...[
                Container(
                  width: 6.5,
                  height: 6.5,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
              ],
              Flexible(
                child: StudioChromeText(
                  ctrl,
                  'olympiads',
                  part,
                  label,
                  allLabel: 'Верхние вкладки «Олимпиад»',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: MeshFonts.body,
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? cs.primary : cs.onSurfaceVariant,
                  ),
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: 4),
                Text(
                  badge!,
                  style: TextStyle(
                    fontFamily: MeshFonts.mono,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: selected
                        ? cs.primary
                        : cs.onSurfaceVariant.withValues(alpha: 0.78),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionRow extends StatelessWidget {
  final String title;
  final Color? accentColor;
  final String? trailing;

  const _SectionRow({
    required this.title,
    this.accentColor,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
      child: Row(
        children: [
          if (accentColor != null) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: accentColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 7),
          ],
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 7),
            Text(
              trailing!,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: cs.onSurfaceVariant.withValues(alpha: 0.85),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Compact catalogue tile: icon, name, count — 148 dp wide in a horizontal strip.
class _FolderTile extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _FolderTile({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: SizedBox(
        width: 150,
        child: Material(
          color: cs.surfaceContainer,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(icon, size: 19, color: accent),
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Quiet inline hint used instead of a full card when a list is empty.
class _EmptyHint extends StatelessWidget {
  final IconData icon;
  final String text;

  const _EmptyHint({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: cs.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One quiet row that opens the official portals/documents in a bottom sheet.
class _DocumentsRow extends StatelessWidget {
  final List<OlympiadRegulatoryDoc> docs;

  const _DocumentsRow({required this.docs});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openSheet(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                Icon(Icons.description_outlined,
                    size: 17, color: cs.onSurfaceVariant),
                const SizedBox(width: 9),
                const Expanded(
                  child: Text(
                    'Порталы и документы',
                    style:
                        TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  '${docs.length}',
                  style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                ),
                Icon(Icons.chevron_right_rounded,
                    size: 18, color: cs.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openSheet(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: Text(
                'Порталы и документы',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                ),
              ),
            ),
            for (final doc in docs)
              ListTile(
                dense: true,
                leading: Icon(Icons.description_outlined,
                    size: 18, color: cs.primary),
                title: Text(
                  doc.name,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600),
                ),
                trailing: Icon(Icons.open_in_new_rounded,
                    size: 16, color: cs.onSurfaceVariant),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  launchExternalUrl(context, doc.link);
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _SyncNoticeBanner extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color accent;

  const _SyncNoticeBanner({
    required this.icon,
    required this.text,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: accent.withValues(alpha: 0.32)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 17, color: accent),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(fontSize: 12, height: 1.32),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterDropdownPill extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _FilterDropdownPill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: active ? cs.primaryContainer : cs.surfaceContainer,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(11, 6.5, 7, 6.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active ? cs.primary.withValues(alpha: 0.5) : cs.outline,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                  color: active ? cs.primary : cs.onSurface,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.arrow_drop_down_rounded,
                size: 18,
                color: active ? cs.primary : cs.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SmallBadge extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;

  const _SmallBadge({
    required this.text,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.34)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            text,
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

class _MiniMetricTile extends StatelessWidget {
  final String value;
  final String label;
  final Color accent;

  const _MiniMetricTile({
    required this.value,
    required this.label,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: accent,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyStateCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _EmptyStateCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        child: Column(
          children: [
            Icon(
              icon,
              size: 34,
              color: cs.onSurfaceVariant.withValues(alpha: 0.65),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                color: cs.onSurfaceVariant,
                height: 1.38,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color _statusAccent(
  OlympiadLiveState state,
  String statusCode,
  ColorScheme cs,
) {
  if (OlympiadParsing.isPendingResultsCode(statusCode)) {
    return MeshTheme.markThree;
  }
  switch (state) {
    case OlympiadLiveState.ongoing:
      return MeshTheme.markFive;
    case OlympiadLiveState.upcoming:
      return cs.primary;
    case OlympiadLiveState.finished:
      return cs.onSurfaceVariant;
  }
}

Color _rewardAccent(RewardRankKind? kind, ColorScheme cs) {
  switch (kind) {
    case RewardRankKind.winner:
      return const Color(0xFFF59E0B);
    case RewardRankKind.awardee:
      return MeshTheme.markFive;
    case RewardRankKind.commendation:
      return cs.primary;
    case RewardRankKind.participant:
    case RewardRankKind.other:
    case null:
      return cs.onSurfaceVariant;
  }
}

class _ContestCard extends StatelessWidget {
  final OlympiadContestItem contest;
  final OlympiadDictionaries dict;
  final DateTime now;
  final double padding;
  final bool highlightLive;
  final bool isTracked;
  final VoidCallback onTap;
  final VoidCallback? onToggleTrack;

  const _ContestCard({
    required this.contest,
    required this.dict,
    required this.now,
    required this.padding,
    this.highlightLive = false,
    this.isTracked = false,
    required this.onTap,
    this.onToggleTrack,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final state = contest.liveState(now: now);
    final statusColor = _statusAccent(state, contest.statusCode, cs);
    final subject = contest.primarySubject(dict);
    final stage = contest.stageLabel(dict);
    final parallels = contest.parallelsLabel(dict);
    final dateStr = contest.dateRangeLabel;
    final countdown = state == OlympiadLiveState.upcoming
        ? _contestCountdown(contest, now)
        : null;
    final countdownHot = countdown == 'сегодня' || countdown == 'завтра';

    final metaParts = <String>[
      if (subject.isNotEmpty) subject,
      if (stage.isNotEmpty) stage,
      if (parallels.isNotEmpty) parallels,
      if (contest.place.isNotEmpty) contest.place,
    ];

    return Material(
      color: highlightLive
          ? Color.alphaBlend(
              MeshTheme.markFive.withValues(alpha: 0.05), cs.surfaceContainer)
          : cs.surfaceContainer,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(padding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    contest.statusLabel(now: now),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                  const Spacer(),
                  if (countdown != null)
                    Text(
                      countdown,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: countdownHot
                            ? MeshTheme.markThree
                            : cs.onSurfaceVariant,
                      ),
                    )
                  else if (dateStr.isNotEmpty)
                    Flexible(
                      child: Text(
                        dateStr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  if (onToggleTrack != null)
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: onToggleTrack,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(6, 2, 0, 2),
                        child: Icon(
                          isTracked
                              ? Icons.notifications_active_rounded
                              : Icons.notification_add_outlined,
                          size: 18,
                          color: isTracked ? cs.primary : cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                contest.contestName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  height: 1.28,
                ),
              ),
              if (metaParts.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  metaParts.join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.8,
                    height: 1.3,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// «сегодня» / «завтра» / «через 3 дн.» for a contest that has not started yet.
String? _contestCountdown(OlympiadContestItem contest, DateTime now) {
  final iso = contest.startAt;
  if (iso.isEmpty) return null;
  final dt = DateTime.tryParse(iso);
  if (dt == null) return null;
  final start = DateTime(dt.year, dt.month, dt.day);
  final today = DateTime(now.year, now.month, now.day);
  final days = start.difference(today).inDays;
  if (days < 0) return null;
  if (days == 0) return 'сегодня';
  if (days == 1) return 'завтра';
  if (days <= 7) return 'через $days дн.';
  return null;
}

class _TrackedOlympiadCard extends StatelessWidget {
  final TrackedOlympiad item;
  final DateTime now;
  final double padding;
  final bool dimmed;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggleDone;
  final VoidCallback? onOpenLink;

  const _TrackedOlympiadCard({
    required this.item,
    required this.now,
    required this.padding,
    this.dimmed = false,
    required this.onTap,
    required this.onToggleDone,
    this.onOpenLink,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final countdown = item.countdownLabel(now: now);
    final isUrgent = countdown == 'Сегодня' || countdown == 'Завтра';
    final badgeColor = dimmed
        ? cs.onSurfaceVariant
        : (isUrgent ? MeshTheme.markThree : cs.primary);

    final meta = <String>[
      '${MeshDateUtils.formatDayMonthShort(item.dateIso)}, ${item.timeRangeLabel}',
      if (item.subject.isNotEmpty) item.subject,
      if (item.stage.isNotEmpty) item.stage,
      if (item.place.isNotEmpty) item.place,
    ];

    final regIso = item.registrationDeadlineIso ?? '';
    final todayIso = MeshDateUtils.toIsoDate(now);
    final showReg =
        !dimmed && regIso.isNotEmpty && regIso.compareTo(todayIso) >= 0;

    return Opacity(
      opacity: dimmed ? 0.68 : 1.0,
      child: Material(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.all(padding),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 24,
                  height: 24,
                  child: Checkbox(
                    value: item.completed,
                    visualDensity: VisualDensity.compact,
                    onChanged: (v) => onToggleDone(v ?? false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                height: 1.28,
                                decoration: item.completed
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                          ),
                          if (countdown.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Text(
                              countdown,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: badgeColor,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          if (item.reminderEnabled && !item.completed) ...[
                            Icon(Icons.notifications_active_outlined,
                                size: 12,
                                color: cs.onSurfaceVariant.withValues(
                                    alpha: 0.8)),
                            const SizedBox(width: 4),
                          ],
                          Expanded(
                            child: Text(
                              meta.join(' · '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.8,
                                height: 1.3,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (showReg) ...[
                        const SizedBox(height: 3),
                        Text(
                          'Регистрация до ${MeshDateUtils.formatDayMonthShort(regIso)}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: MeshTheme.markThree,
                          ),
                        ),
                      ],
                      if (item.note.trim().isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          item.note.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.8,
                            height: 1.3,
                            color: cs.onSurfaceVariant.withValues(alpha: 0.85),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (onOpenLink != null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints.tightFor(width: 30, height: 30),
                    tooltip: 'Открыть сайт олимпиады',
                    icon: Icon(
                      Icons.open_in_new_rounded,
                      size: 17,
                      color: cs.onSurfaceVariant,
                    ),
                    onPressed: onOpenLink,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  final UnifiedOlympiadResult result;
  final double padding;
  final VoidCallback onTap;

  const _ResultCard({
    required this.result,
    required this.padding,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tours = result.tourBreakdown;
    final breakdown = result.meshResult?.score;
    final rewardColor = _rewardAccent(result.rewardKind, cs);

    final meta = <String>[
      if (result.subject.isNotEmpty) result.subject,
      if (result.stage.isNotEmpty) result.stage,
      if (result.parallelLabel.isNotEmpty) result.parallelLabel,
      if (result.dateIso.isNotEmpty) MeshDateUtils.formatRuDate(result.dateIso),
    ];

    return Material(
      color: cs.surfaceContainer,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(padding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: result.isPendingReview
                                    ? MeshTheme.markThree
                                    : rewardColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                result.isPendingReview
                                    ? result.statusLabel
                                    : result.rewardBadge,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: result.isPendingReview
                                      ? MeshTheme.markThree
                                      : rewardColor,
                                ),
                              ),
                            ),
                            if ((result.meshResult?.rank ?? 0) > 0) ...[
                              const SizedBox(width: 8),
                              Text(
                                '${result.meshResult!.rank} место',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          result.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            height: 1.28,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (result.scoreLabel.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          result.scoreLabel,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: cs.onSurface,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text(
                          'баллы',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
              if (meta.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  meta.join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.8,
                    height: 1.3,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],

              // Multi-tour score chips (studentportfolioweb olympiadResult[])
              if (tours.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: tours
                      .map(
                        (t) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4.5,
                          ),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${t.shortTourLabel}: ${t.scoreLabel}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],

              // Compact task breakdown bar (constuweb passed / partial / wrong)
              if (breakdown != null && breakdown.hasTaskBreakdown) ...[
                const SizedBox(height: 10),
                _TaskSegmentedBar(breakdown: breakdown, compact: true),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TaskSegmentedBar extends StatelessWidget {
  final OlympiadScoreBreakdown breakdown;
  final bool compact;

  const _TaskSegmentedBar({
    required this.breakdown,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final total = breakdown.effectiveTotalTasks;
    if (total <= 0) return const SizedBox.shrink();
    final passed = breakdown.passedCount;
    final partial = breakdown.partialPassedCount;
    final wrong = breakdown.wrongCount;
    final skipped = breakdown.unansweredCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: compact ? 6 : 8,
            child: Row(
              children: [
                if (passed > 0)
                  Expanded(
                    flex: passed,
                    child: Container(color: MeshTheme.markFive),
                  ),
                if (partial > 0)
                  Expanded(
                    flex: partial,
                    child: Container(color: MeshTheme.markThree),
                  ),
                if (wrong > 0)
                  Expanded(
                    flex: wrong,
                    child: Container(color: MeshTheme.markTwo),
                  ),
                if (skipped > 0)
                  Expanded(
                    flex: skipped,
                    child: Container(color: cs.surfaceContainerHighest),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            _LegendDot(
              color: MeshTheme.markFive,
              label: 'Верно: $passed',
            ),
            if (partial > 0 || !compact)
              _LegendDot(
                color: MeshTheme.markThree,
                label: 'Частично: $partial',
              ),
            _LegendDot(
              color: MeshTheme.markTwo,
              label: 'Неверно: $wrong',
            ),
            if (skipped > 0)
              _LegendDot(
                color: cs.onSurfaceVariant,
                label: 'Без ответа: $skipped',
              ),
          ],
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _RewardCard extends StatelessWidget {
  final LinkedOlympiadReward linked;
  final double padding;
  final ColorScheme cs;
  final VoidCallback? onTap;
  final ValueChanged<OlympiadFileRef> onOpenFile;

  const _RewardCard({
    required this.linked,
    required this.padding,
    required this.cs,
    this.onTap,
    required this.onOpenFile,
  });

  @override
  Widget build(BuildContext context) {
    final rw = linked.reward;
    final accent = _rewardAccent(rw.rankKind, cs);
    final meta = <String>[
      if (linked.subject.isNotEmpty) linked.subject,
      if (linked.stageLabel.isNotEmpty)
        linked.stageLabel
      else if (rw.levelReward.isNotEmpty)
        rw.levelReward,
      if (linked.scoreLabel.isNotEmpty) 'Баллы: ${linked.scoreLabel}',
      if (linked.dateIso.isNotEmpty) MeshDateUtils.formatRuDate(linked.dateIso),
      if (rw.rewardNumber.isNotEmpty) '№ ${rw.rewardNumber}',
    ];

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(padding),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  rw.isHighAward
                      ? Icons.emoji_events_rounded
                      : Icons.workspace_premium_outlined,
                  size: 20,
                  color: accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SmallBadge(text: rw.badgeLabel, color: accent),
                    const SizedBox(height: 6),
                    Text(
                      linked.olympiadTitle,
                      style: const TextStyle(
                        fontSize: 13.8,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                      ),
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        meta.join(' · '),
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (rw.fileReferences.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: rw.fileReferences
                            .map(
                              (f) => ActionChip(
                                visualDensity: VisualDensity.compact,
                                avatar: const Icon(
                                  Icons.file_present_rounded,
                                  size: 15,
                                ),
                                label: Text(
                                  f.name,
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                onPressed: () => onOpenFile(f),
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ===================== OLYMPIAD DETAIL BOTTOM SHEET =====================

Future<void> showOlympiadDetailSheet(
  BuildContext context,
  AppController ctrl, {
  OlympiadContestItem? contest,
  UnifiedOlympiadResult? unifiedResult,
  bool? resultPage,
}) async {
  final joined = unifiedResult ??
      ctrl.olympiads
          .buildUnifiedResults()
          .where((r) => r.contestId == contest?.contestId)
          .firstOrNull;
  await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _OlympiadDetailSheet(
            ctrl: ctrl,
            contest: contest,
            unifiedResult: joined,
            resultPage: resultPage ?? unifiedResult != null,
          )));
}

class _OlympiadDetailSheet extends StatefulWidget {
  final AppController ctrl;
  final OlympiadContestItem? contest;
  final UnifiedOlympiadResult? unifiedResult;

  final bool resultPage;
  const _OlympiadDetailSheet({
    required this.resultPage,
    required this.ctrl,
    this.contest,
    this.unifiedResult,
  });

  @override
  State<_OlympiadDetailSheet> createState() => _OlympiadDetailSheetState();
}

class _OlympiadDetailSheetState extends State<_OlympiadDetailSheet> {
  OlympiadContestDetail? _detail;
  bool _loadingDetail = false;
  bool _openingDetailsUrl = false;
  int? trialGradeOverride;
  late bool resultPage = widget.resultPage;

  String get _contestId {
    final c = widget.contest;
    if (c != null && c.isMeshContest) return c.contestId;
    final r = widget.unifiedResult;
    if (r != null && OlympiadParsing.isSafePathSegmentId(r.contestId)) {
      return r.contestId;
    }
    return '';
  }

  @override
  void initState() {
    super.initState();
    final cid = _contestId;
    if (cid.isNotEmpty) {
      _detail = widget.ctrl.olympiads.cachedDetails[cid];
      _fetchDetail(cid);
    }
  }

  Future<void> _fetchDetail(String cid, {bool force = false}) async {
    setState(() => _loadingDetail = true);
    final loaded = await widget.ctrl.loadContestDetail(cid, force: force);
    if (!mounted) return;
    setState(() {
      if (loaded != null) _detail = loaded;
      _loadingDetail = false;
    });
  }

  Future<void> _openGradedWork(OlympiadResultModel res) async {
    if (_openingDetailsUrl) return;
    setState(() => _openingDetailsUrl = true);
    try {
      final url = await widget.ctrl.resolveOlympiadDetailsLink(
        contestId: res.contestId.isNotEmpty ? res.contestId : _contestId,
        resultId: res.resultId,
        detailsUrl: res.detailsUrl,
      );
      if (!mounted) return;
      if (url == null || url.isEmpty) {
        showAppSnackBar(context,
          const SnackBar(content: Text('Ссылка на разбор пока недоступна')),
        );
        return;
      }
      await openOlympiadUrl(
        context,
        widget.ctrl,
        url: url,
        title: 'Разбор работы',
      );
    } finally {
      if (mounted) setState(() => _openingDetailsUrl = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ctrl = widget.ctrl;
    final dict = ctrl.olympiads.dictionaries;
    final d = _detail;
    final profileGrade=PracticeGrade.profile(ctrl.activeChild?.className),trialGrade=trialGradeOverride??profileGrade??0;
    final trials=d==null?const <String>[]:d.testContestUrls.where((url)=>PracticeGrade.matches(trialGrade,d.trialGrades[url]??const [])).toList();
    final c = widget.contest;
    final ur = widget.unifiedResult;
    final pf = ur?.portfolioEvent;
    final res = d?.result ?? ur?.meshResult;
    final part = d?.participant;
    final appeal = d?.appealConfig;
    final now = DateTime.now();

    final title = d?.contestName.isNotEmpty == true
        ? d!.contestName
        : (ur?.title ?? c?.contestName ?? 'Олимпиада');

    final statusCode = d?.statusCode.isNotEmpty == true
        ? d!.statusCode
        : (ur?.statusCode ?? c?.statusCode ?? '');
    final startAt = d?.startAt.isNotEmpty == true
        ? d!.startAt
        : (c?.startAt ?? pf?.effectiveDateRaw ?? '');
    final finishAt = d?.finishAt.isNotEmpty == true
        ? d!.finishAt
        : (c?.finishAt ?? pf?.participatedTo ?? '');
    final liveState = OlympiadParsing.classifyState(
      startAt: startAt,
      finishAt: finishAt,
      statusCode: statusCode,
      now: now,
    );
    final statusText = OlympiadParsing.formatStatusLabel(statusCode, liveState);
    final statusColor = _statusAccent(liveState, statusCode, cs);

    final subject = ur?.subject.isNotEmpty == true
        ? ur!.subject
        : (d != null && d.subjectIds.isNotEmpty
            ? dict.subjectLabel(d.subjectIds.first)
            : (c?.primarySubject(dict) ??
                OlympiadParsing.inferSubjectFromTitle(title)));
    final stage = d != null && d.stageCode.isNotEmpty
        ? dict.stageLabel(d.stageCode)
        : (ur?.stage.isNotEmpty == true
            ? ur!.stage
            : (c?.stageLabel(dict) ?? ''));
    final level = d != null && d.levelCode.isNotEmpty
        ? dict.levelLabel(d.levelCode)
        : (ur?.level ?? '');
    final parallels = d != null && d.parallelIds.isNotEmpty
        ? dict.formatParallels(d.parallelIds)
        : (ur?.parallelLabel.isNotEmpty == true
            ? ur!.parallelLabel
            : (c?.parallelsLabel(dict) ?? ''));

    final rewardText = res != null && res.rewardLabel(dict).isNotEmpty
        ? res.rewardLabel(dict)
        : (ur?.rewardBadge ?? '');
    final rewardKind = res != null
        ? (res.isWinner
            ? RewardRankKind.winner
            : (res.isAwardee
                ? RewardRankKind.awardee
                : (res.isCommendation
                    ? RewardRankKind.commendation
                    : (rewardText.isNotEmpty
                        ? RewardRankKind.participant
                        : null))))
        : ur?.rewardKind;

    final parsedDesc = d != null
        ? d.parsedDescription
        : (pf != null && pf.description.isNotEmpty
            ? DraftJsContent.parse(pf.description)
            : const DraftJsContent(plainText: ''));

    final address = d?.address.isNotEmpty == true
        ? d!.address
        : (c?.place ?? '');
    final dateRange = MeshDateUtils.formatDateRangeRu(startAt, finishAt);
    final scoreLabel = res?.score?.scoreLabel.isNotEmpty == true
        ? res!.score!.scoreLabel
        : (ur?.scoreLabel ?? '');
    final tours = pf?.tourBreakdown ?? const [];

    final webUrl = _contestId.isNotEmpty
        ? 'https://school.mos.ru/contests/$_contestId/${resultPage ? 'result' : 'about'}'
        : '';
    final organizer = [d?.organizer, pf?.organizators, c?.organizerLabel]
        .whereType<String>()
        .where((s) => s.isNotEmpty)
        .firstOrNull;
    final percent = res?.score?.scorePercent ?? ur?.scorePercent;
    final launchUri = Uri.tryParse(d?.launchUrl ?? '');
    bool tourActive() => OlympiadParsing.isTourActive(
        startAt: startAt,
        finishAt: finishAt,
        statusCode: statusCode,
        passingState: part?.passingState ?? '');
    final canTrack = liveState != OlympiadLiveState.finished;
    final trackedExisting =
        _contestId.isNotEmpty ? ctrl.trackedForMeshContest(_contestId) : null;

    return Scaffold(
        appBar: AppBar(
            title: Text(resultPage ? 'Результат олимпиады' : 'Об олимпиаде')),
        body: RefreshIndicator(
            onRefresh: () => _fetchDetail(_contestId, force: true),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 2, 18, 28),
              children: [
                if (_loadingDetail)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: LinearProgressIndicator(minHeight: 2),
                  ),

                Wrap(spacing: 8, children: [
                  for (final (value, label) in const [
                    (false, 'Об олимпиаде'),
                    (true, 'Результаты')
                  ])
                    ChoiceChip(
                        label: Text(label),
                        selected: resultPage == value,
                        onSelected: (_) => setState(() => resultPage = value))
                ]),
                if (!_loadingDetail &&
                    d == null &&
                    c?.isMeshContest == true &&
                    !ctrl.isDemo)
                  const Text(
                      'Подробности не получены. Потяните вниз, чтобы повторить.'),
                // Status & award badges
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _SmallBadge(text: statusText, color: statusColor),
                    if (rewardText.isNotEmpty)
                      _SmallBadge(
                        text: rewardText,
                        icon: rewardKind == RewardRankKind.winner ||
                                rewardKind == RewardRankKind.awardee
                            ? Icons.emoji_events_rounded
                            : null,
                        color: _rewardAccent(rewardKind, cs),
                      ),
                    if (d?.teamContest == true)
                      _SmallBadge(text: 'Командная', color: cs.primary),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w800,
                    height: 1.28,
                  ),
                ),

                // Metadata chips
                const SizedBox(height: 10),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    if (subject.isNotEmpty)
                      _MetaPill(Icons.book_outlined, subject),
                    if (stage.isNotEmpty) _MetaPill(Icons.flag_outlined, stage),
                    if (level.isNotEmpty && level != 'Вне перечня')
                      _MetaPill(Icons.military_tech_outlined, level),
                    if (parallels.isNotEmpty)
                      _MetaPill(Icons.groups_outlined, parallels),
                    if (dateRange.isNotEmpty)
                      _MetaPill(Icons.event_outlined, dateRange),
                  ],
                ),

                if (!resultPage &&
                    (address.isNotEmpty || organizer != null)) ...[
                  const SizedBox(height: 10),
                  if (address.isNotEmpty)
                    Text(
                      'Место проведения: $address',
                      style:
                          TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                    ),
                  if (organizer != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        'Организатор: $organizer',
                        style: TextStyle(
                            fontSize: 12.5, color: cs.onSurfaceVariant),
                      ),
                    ),
                ],

                if (!resultPage && d != null) ...[
                  if (d.recommendation.isNotEmpty)
                    SelectableText(
                        'Рекомендация: ${DraftJsContent.parse(d.recommendation).plainText}'),
                  if (d.coverage.isNotEmpty)
                    Text('Территория участия: ${d.coverage}'),
                  if (d.registrationFrom.isNotEmpty ||
                      d.registrationTo.isNotEmpty)
                    Text(
                        'Регистрация: ${MeshDateUtils.formatDateRangeRu(d.registrationFrom, d.registrationTo)}'),
                  if (part?.registeredAt.isNotEmpty == true)
                    Text(
                        'Вы зарегистрировались: ${MeshDateUtils.formatDateRangeRu(part!.registeredAt)}'),
                  if (d.duration.isNotEmpty)
                    Text('Длительность тура: ${d.duration} мин'),
                  if (d.entryCode.isNotEmpty)
                    SelectableText('Код участия: ${d.entryCode}'),
                ],
                if (resultPage &&
                    !_loadingDetail &&
                    res == null &&
                    scoreLabel.isEmpty)
                  ListTile(
                      leading: const Icon(Icons.hourglass_empty),
                      title: Text(d?.resultUnavailable == true ||
                              d == null &&
                                  c?.isMeshContest == true &&
                                  !ctrl.isDemo
                          ? 'Не удалось получить результат для выбранного ученика'
                          : 'Результат пока не опубликован')),
                // Score & task breakdown block
                if (resultPage && (scoreLabel.isNotEmpty || res != null)) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainer,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: cs.outline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    res?.finalResult == false
                                        ? 'ПРЕДВАРИТЕЛЬНЫЙ РЕЗУЛЬТАТ'
                                        : 'РЕЗУЛЬТАТ',
                                    style: TextStyle(
                                      fontSize: 11,
                                      letterSpacing: 0.6,
                                      fontWeight: FontWeight.w800,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    scoreLabel.isNotEmpty
                                        ? '$scoreLabel баллов'
                                        : 'Баллы уточняются',
                                    style: TextStyle(
                                      fontSize: 21,
                                      fontWeight: FontWeight.w800,
                                      color: cs.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (res?.rank != null && res!.rank! > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: cs.primaryContainer,
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Text(
                                  'Место #${res.rank}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: cs.primary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (res != null &&
                            (res.participationLabel(dict).isNotEmpty ||
                                res.durationMinutes != null)) ...[
                          const SizedBox(height: 6),
                          Text(
                            [
                              if (res.participationLabel(dict).isNotEmpty)
                                res.participationLabel(dict),
                              if (res.durationMinutes != null)
                                'Время выполнения: ${MeshDateUtils.pluralMinutes(res.durationMinutes!)}',
                            ].join(' · '),
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (res != null &&
                            res.participationJustification.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            res.participationJustification,
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (percent != null)
                          Text(
                              '${(percent * 100).toStringAsFixed(1)} % от максимума'),
                        for (final t
                            in res?.tasks ?? const <OlympiadTaskScore>[])
                          ListTile(
                              dense: true,
                              title: Text(t.title),
                              subtitle: Text([
                                t.status,
                                if (t.points != null)
                                  '${t.points}${t.maximum == null ? '' : ' / ${t.maximum}'} б.'
                              ].where((s) => s.isNotEmpty).join(' · '))),
                        if (res?.score != null &&
                            res!.score!.hasTaskBreakdown) ...[
                          const SizedBox(height: 12),
                          _TaskSegmentedBar(breakdown: res.score!),
                        ],
                        if (res != null &&
                            (res.detailsUrl.isNotEmpty ||
                                res.resultId.isNotEmpty)) ...[
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.tonalIcon(
                              onPressed: _openingDetailsUrl
                                  ? null
                                  : () => _openGradedWork(res),
                              icon: _openingDetailsUrl
                                  ? const SizedBox(
                                      width: 15,
                                      height: 15,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
                                  : const Icon(Icons.fact_check_outlined,
                                      size: 18),
                              label: const Text('Посмотреть разбор и ответы'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],

                // Multi-tour scores from portfolio
                if (resultPage && tours.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainer,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: cs.outline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'БАЛЛЫ ПО ТУРАМ',
                          style: TextStyle(
                            fontSize: 11,
                            letterSpacing: 0.6,
                            fontWeight: FontWeight.w800,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...tours.map((t) {
                          final pct = (t.contestScore != null &&
                                  t.maxContestScore != null &&
                                  t.maxContestScore! > 0)
                              ? (t.contestScore! / t.maxContestScore!)
                                  .clamp(0.0, 1.0)
                              : null;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        t.tourLabel,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      t.scoreLabel,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: cs.primary,
                                      ),
                                    ),
                                  ],
                                ),
                                if (pct != null) ...[
                                  const SizedBox(height: 4),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: pct,
                                      minHeight: 5,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ],

                // Participant registration state (when no result yet)
                if (part != null &&
                    (!resultPage || res == null) &&
                    part.passingStateLabel.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainer,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: cs.outline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.person_outline_rounded,
                              size: 18,
                              color: cs.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                part.passingStateLabel,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (part.checkResultsLink.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          TextButton.icon(
                            onPressed: () => openOlympiadUrl(
                              context,
                              ctrl,
                              url: part.checkResultsLink,
                              title: 'Проверить результаты',
                            ),
                            icon:
                                const Icon(Icons.open_in_new_rounded, size: 16),
                            label: const Text('Проверить результаты'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],

                if (resultPage && ur?.linkedReward != null)
                  _RewardCard(
                      linked: LinkedOlympiadReward(
                          reward: ur!.linkedReward!, event: pf),
                      padding: 12,
                      cs: cs,
                      onOpenFile: (f) => openOlympiadUrl(context, ctrl,
                          url: f.url, title: f.name)),
                // Appeal info
                if (resultPage && appeal != null && appeal.hasAnyInfo) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainer,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: cs.outline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.gavel_rounded,
                              size: 17,
                              color: appeal.isAppealWindowOpen(now: now)
                                  ? MeshTheme.markThree
                                  : cs.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'Апелляция',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (appeal.effectiveDeadline.isNotEmpty)
                              _SmallBadge(
                                text: appeal.isAppealWindowOpen(now: now)
                                    ? 'Приём открыт'
                                    : 'Приём завершён',
                                color: appeal.isAppealWindowOpen(now: now)
                                    ? MeshTheme.markThree
                                    : cs.onSurfaceVariant,
                              ),
                          ],
                        ),
                        if (appeal.effectiveDeadline.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            OlympiadParsing.tryParseTimestamp(
                                      appeal.effectiveDeadline,
                                    ) !=
                                    null
                                ? 'Подача до: ${MeshDateUtils.formatActualAsOf(OlympiadParsing.tryParseTimestamp(appeal.effectiveDeadline)!)}'
                                : 'Срок подачи: ${appeal.effectiveDeadline}',
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (appeal.conclusionDeadline.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            'Рассмотрение: ${appeal.conclusionDeadline}',
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (appeal.statement.isNotEmpty)
                          Text('Обращение: ${appeal.statement}'),
                        if (appeal.conclusion.isNotEmpty)
                          Text('Решение: ${appeal.conclusion}'),
                        if (appeal.appealStatus.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Статус обращения: ${appeal.appealStatus}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: cs.primary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],

                // Draft.js rich description + entityMap links
                if (!resultPage && !parsedDesc.isEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'О МЕРОПРИЯТИИ',
                    style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 0.6,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (parsedDesc.plainText.isNotEmpty)
                    SelectableText(
                      parsedDesc.plainText,
                      style: TextStyle(
                        fontSize: 13.3,
                        height: 1.44,
                        color: cs.onSurface,
                      ),
                    ),
                  if (parsedDesc.links.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: parsedDesc.links
                          .map(
                            (lnk) => ActionChip(
                              visualDensity: VisualDensity.compact,
                              avatar: const Icon(Icons.link_rounded, size: 16),
                              label: Text(
                                lnk.label,
                                style: const TextStyle(fontSize: 12),
                              ),
                              onPressed: () => openOlympiadUrl(
                                context,
                                ctrl,
                                url: lnk.url,
                                title: lnk.label,
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ],

                if (!resultPage && d != null && d.regulation.isNotEmpty) ...[
                  const Text('Регламент'),
                  SelectableText(DraftJsContent.parse(d.regulation).plainText),
                  for (final link in DraftJsContent.parse(d.regulation).links)
                    TextButton(
                        onPressed: () => openOlympiadUrl(context, ctrl,
                            url: link.url, title: link.label),
                        child: Text(link.label))
                ],
                // Practice / trial tasks
                if (!resultPage &&
                    d != null &&
                    d.testContestUrls.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    'ПРОБНЫЕ ЗАДАНИЯ И ПОДГОТОВКА',
                    style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 0.6,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  PracticeGradePicker(selected:trialGrade,profile:profileGrade,onChanged:(v)=>setState(()=>trialGradeOverride=v)),
                  if(trials.isEmpty)const Text('Нет пробных вариантов с такой отметкой класса. Для неразмеченных вариантов выберите «Класс не указан».'),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: List.generate(trials.length, (i) {
                      final url = trials[i];
                      final label = d.testContestUrls.length == 1
                          ? 'Открыть пробный тур'
                          : 'Пробный вариант ${d.testContestUrls.indexOf(url)+1}';
                      return OutlinedButton.icon(
                        onPressed: () => openOlympiadUrl(
                          context,
                          ctrl,
                          url: url,
                          title: label,
                        ),
                        icon: const Icon(Icons.quiz_outlined, size: 17),
                        label: Text('$label · ${(d.trialGrades[url]??[]).isEmpty?'класс не указан':'класс: ${d.trialGrades[url]!.join(', ')}'}'),
                      );
                    }),
                  ),
                ],

                // Bottom action buttons
                if (!resultPage && canTrack) ...[
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      if (canTrack)
                        OutlinedButton.icon(
                          onPressed: () {
                            final sourceContest = c ??
                                OlympiadContestItem(
                                  contestId: _contestId,
                                  contestName: title,
                                  startAt: startAt,
                                  finishAt: finishAt,
                                  subjectIds: d?.subjectIds ?? const [],
                                  stageCode: d?.stageCode ?? '',
                                  place: address,
                                );
                            if (trackedExisting == null) {
                              ctrl
                                  .saveTrackedOlympiad(
                                      TrackedOlympiad.fromMeshContest(
                                          sourceContest, dict))
                                  .then((_) {
                                if (mounted) setState(() {});
                              });
                            } else {
                              showTrackedOlympiadEditorSheet(context, ctrl,
                                  existing: trackedExisting);
                            }
                          },
                          icon: Icon(
                            trackedExisting != null
                                ? Icons.notifications_active_rounded
                                : Icons.notification_add_outlined,
                            size: 18,
                          ),
                          label: Text(
                            trackedExisting != null
                                ? 'Настроить напоминание'
                                : 'Отслеживать и напомнить',
                          ),
                        ),
                      if (tourActive() &&
                          launchUri != null &&
                          MeshApiClient.isTrustedMeshUri(launchUri) &&
                          !ctrl.isDemo)
                        FilledButton.icon(
                            onPressed: () {
                              if (!tourActive()) {
                                setState(() {});
                                return;
                              }
                              openMeshSectionUrl(context, ctrl,
                                  title: 'Онлайн-тур',
                                  url: launchUri.toString());
                            },
                            icon: const Icon(Icons.play_arrow),
                            label: const Text('Перейти к выполнению тура')),
                    ],
                  ),
                ],
                NativeWebFallbackFooter(
                    ctrl: ctrl,
                    url: webUrl,
                    label: 'Открыть на портале МЭШ (веб-версия)'),
              ],
            )));
  }
}

class _MetaPill extends StatelessWidget {
  final IconData icon;
  final String text;

  const _MetaPill(this.icon, this.text);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: cs.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(
            text,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

// ===================== ADD / EDIT TRACKED OLYMPIAD SHEET =====================

Future<void> showTrackedOlympiadEditorSheet(
  BuildContext context,
  AppController ctrl, {
  TrackedOlympiad? existing,
  TrackedOlympiad? prefill,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _TrackedOlympiadEditorSheet(
      ctrl: ctrl,
      existing: existing,
      prefill: prefill,
    ),
  );
}

class _TrackedOlympiadEditorSheet extends StatefulWidget {
  final AppController ctrl;
  final TrackedOlympiad? existing;
  final TrackedOlympiad? prefill;

  const _TrackedOlympiadEditorSheet({
    required this.ctrl,
    this.existing,
    this.prefill,
  });

  @override
  State<_TrackedOlympiadEditorSheet> createState() =>
      _TrackedOlympiadEditorSheetState();
}

class _TrackedOlympiadEditorSheetState
    extends State<_TrackedOlympiadEditorSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _subjectCtrl;
  late final TextEditingController _stageCtrl;
  late final TextEditingController _placeCtrl;
  late final TextEditingController _urlCtrl;
  late final TextEditingController _noteCtrl;

  late DateTime _date;
  late TimeOfDay _startTime;
  TimeOfDay? _endTime;
  DateTime? _regDeadline;
  late bool _reminderEnabled;
  late int _reminderMinutes;
  String? _errorText;
  bool _saving = false;

  TimeOfDay _parseTod(String raw, TimeOfDay fallback) {
    final mins = MeshDateUtils.minutesFromHhMm(raw);
    if (mins == null) return fallback;
    return TimeOfDay(hour: (mins ~/ 60) % 24, minute: mins % 60);
  }

  String _fmtTod(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    final src = widget.existing ?? widget.prefill;
    _titleCtrl = TextEditingController(text: src?.title ?? '');
    _subjectCtrl = TextEditingController(text: src?.subject ?? '');
    _stageCtrl = TextEditingController(text: src?.stage ?? '');
    _placeCtrl = TextEditingController(text: src?.place ?? '');
    _urlCtrl = TextEditingController(text: src?.url ?? '');
    _noteCtrl = TextEditingController(text: src?.note ?? '');

    _date = (src != null ? MeshDateUtils.tryParseIso(src.dateIso) : null) ??
        MeshDateUtils.dateOnly(DateTime.now().add(const Duration(days: 1)));
    _startTime = _parseTod(
      src?.startTime ?? '10:00',
      const TimeOfDay(hour: 10, minute: 0),
    );
    _endTime = (src != null && src.endTime.isNotEmpty)
        ? _parseTod(src.endTime, const TimeOfDay(hour: 13, minute: 0))
        : null;
    _regDeadline = (src?.registrationDeadlineIso != null &&
            src!.registrationDeadlineIso!.isNotEmpty)
        ? MeshDateUtils.tryParseIso(src.registrationDeadlineIso!)
        : null;
    _reminderEnabled = src?.reminderEnabled ?? true;
    _reminderMinutes = src?.reminderMinutesBefore ?? 1440;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _subjectCtrl.dispose();
    _stageCtrl.dispose();
    _placeCtrl.dispose();
    _urlCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year - 1, 1, 1),
      lastDate: DateTime(now.year + 3, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() => _date = MeshDateUtils.dateOnly(picked));
    }
  }

  Future<void> _pickRegDeadline() async {
    final now = DateTime.now();
    final initial = _regDeadline ?? _date;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1, 1, 1),
      lastDate: DateTime(now.year + 3, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() => _regDeadline = MeshDateUtils.dateOnly(picked));
    }
  }

  Future<void> _pickTime({required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart
          ? _startTime
          : (_endTime ??
              TimeOfDay(hour: (_startTime.hour + 2) % 24, minute: 0)),
    );
    if (picked != null && mounted) {
      setState(() {
        if (isStart) {
          _startTime = picked;
        } else {
          _endTime = picked;
        }
      });
    }
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _errorText = 'Введите название олимпиады');
      return;
    }

    final rawUrl = _urlCtrl.text.trim();
    var cleanUrl = '';
    if (rawUrl.isNotEmpty) {
      cleanUrl =
          OlympiadParsing.sanitizeHttpUrl(rawUrl, allowBareDomain: true);
      if (cleanUrl.isEmpty) {
        setState(
          () => _errorText =
              'Укажите корректную ссылку http:// или https:// (либо оставьте поле пустым)',
        );
        return;
      }
    }

    setState(() {
      _errorText = null;
      _saving = true;
    });

    final base = widget.existing ?? widget.prefill;
    final entry = TrackedOlympiad(
      id: widget.existing?.id ??
          base?.id ??
          'trk_${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      subject: _subjectCtrl.text.trim().isNotEmpty
          ? _subjectCtrl.text.trim()
          : OlympiadParsing.inferSubjectFromTitle(title),
      stage: _stageCtrl.text.trim(),
      dateIso: MeshDateUtils.toIsoDate(_date),
      startTime: _fmtTod(_startTime),
      endTime: _endTime != null ? _fmtTod(_endTime!) : '',
      registrationDeadlineIso:
          _regDeadline != null ? MeshDateUtils.toIsoDate(_regDeadline!) : null,
      place: _placeCtrl.text.trim(),
      url: cleanUrl,
      note: _noteCtrl.text.trim(),
      meshContestId: base?.meshContestId,
      reminderEnabled: _reminderEnabled,
      reminderMinutesBefore: _reminderMinutes,
      completed: widget.existing?.completed ?? false,
    );

    await widget.ctrl.saveTrackedOlympiad(entry);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final ex = widget.existing;
    if (ex == null) return;
    await widget.ctrl.deleteTrackedOlympiad(ex.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final viewInsets = MediaQuery.of(context).viewInsets.bottom;
    final isEdit = widget.existing != null;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    isEdit
                        ? 'Редактировать олимпиаду'
                        : 'Отслеживать олимпиаду',
                    style: const TextStyle(
                      fontSize: 17.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (isEdit)
                  IconButton(
                    tooltip: 'Удалить',
                    icon: Icon(Icons.delete_outline_rounded, color: cs.error),
                    onPressed: _saving ? null : _delete,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _titleCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Название олимпиады *',
                hintText: 'Напр.: «Физтех», «Высшая проба», ВсОШ, МОШ',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _subjectCtrl,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Предмет',
                      hintText: 'Математика',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _stageCtrl,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Этап / тур',
                      hintText: 'Отборочный',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: TrackedOlympiad.stagePresets
                    .map(
                      (st) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ActionChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            st,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          onPressed: () => setState(() => _stageCtrl.text = st),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            const SizedBox(height: 12),

            // Date & time selectors
            Row(
              children: [
                Expanded(
                  flex: 5,
                  child: OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_today_rounded, size: 16),
                    label: Text(
                      MeshDateUtils.formatRuDate(MeshDateUtils.toIsoDate(_date)),
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 4,
                  child: OutlinedButton.icon(
                    onPressed: () => _pickTime(isStart: true),
                    icon: const Icon(Icons.schedule_rounded, size: 16),
                    label: Text(
                      _fmtTod(_startTime),
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 4,
                  child: OutlinedButton(
                    onPressed: () => _pickTime(isStart: false),
                    child: Text(
                      _endTime != null ? 'до ${_fmtTod(_endTime!)}' : '+ конец',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Optional registration deadline
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickRegDeadline,
                    icon: const Icon(Icons.how_to_reg_outlined, size: 17),
                    label: Text(
                      _regDeadline != null
                          ? 'Дедлайн регистрации: ${MeshDateUtils.formatRuDate(MeshDateUtils.toIsoDate(_regDeadline!))}'
                          : 'Указать дедлайн регистрации (необязательно)',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                if (_regDeadline != null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Убрать дедлайн',
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => setState(() => _regDeadline = null),
                  ),
              ],
            ),

            const SizedBox(height: 10),
            TextField(
              controller: _placeCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Площадка или формат',
                hintText: 'Онлайн / школа / вуз, аудитория',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _urlCtrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Ссылка на сайт олимпиады',
                hintText: 'https://...',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _noteCtrl,
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Заметка',
                hintText: 'Что взять с собой, длительность тура, код участника…',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),

            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Напомнить уведомлением',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              subtitle: _regDeadline != null && _reminderEnabled
                  ? const Text(
                      'Напомним о дедлайне регистрации и начале тура',
                      style: TextStyle(fontSize: 12),
                    )
                  : null,
              value: _reminderEnabled,
              onChanged: (v) => setState(() => _reminderEnabled = v),
            ),
            if (_reminderEnabled)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: TrackedOlympiad.reminderPresets
                    .map(
                      (m) => ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          TrackedOlympiad.formatReminderLabel(m),
                          style: const TextStyle(fontSize: 12),
                        ),
                        selected: _reminderMinutes == m,
                        onSelected: (_) =>
                            setState(() => _reminderMinutes = m),
                      ),
                    )
                    .toList(),
              ),

            if (_errorText != null) ...[
              const SizedBox(height: 10),
              Text(
                _errorText!,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: cs.error,
                ),
              ),
            ],

            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.check_rounded, size: 19),
                label: Text(isEdit ? 'Сохранить изменения' : 'Сохранить'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
