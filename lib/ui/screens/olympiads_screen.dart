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

import '../../features/olympiad_library/planner_recommendations.dart';
import '../../features/olympiad_library/planner_options.dart';
part 'contest_portal.dart';
part 'olympiads/controls.dart';
part 'olympiads/cards.dart';
part 'olympiads/detail.dart';
part 'olympiads/tracked_editor.dart';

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
      showAppSnackBar(
        context,
        const SnackBar(
            content: Text('Ссылка недоступна или имеет неверный формат')),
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
        DateTime.now().millisecondsSinceEpoch -
                widget.ctrl.olympiads.syncedAtMs >
            300000 &&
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
                style:
                    const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            actions: [
              IconButton(
                  tooltip: 'Подбор и уведомления',
                  icon: const Icon(Icons.tune_rounded),
                  onPressed: () => showPlannerOptions(context, ctrl)),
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
              for (final (i, label) in const ['Мой план', 'Результаты'].indexed)
                StudioAction('tab.$i', 'Вкладка «$label»',
                    () => setState(() => _tabIndex = i),
                    priority: 96),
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
                            label: 'Мой план',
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
                      0 =>
                        _buildActiveTab(context, now, ongoing, activeTracked, allResults),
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
    List<UnifiedOlympiadResult> allResults,
  ) {
    final ctrl = widget.ctrl;
    final cs = Theme.of(context).colorScheme;
    final snap = ctrl.olympiads;
    final dict = snap.dictionaries;
    final pad = ctrl.settings.compactCards ? 12.0 : 14.0;
    final upcoming = snap.upcomingContests(now: now);
    final allTracked = ctrl.trackedOlympiads;
    final archivedTracked = allTracked
        .where((t) => !t.isActive(now: now))
        .toList()
      ..sort((a, b) => b.dateIso.compareTo(a.dateIso));

    final needNotifPerm = !ctrl.isDemo &&
        ctrl.settings.notificationsEnabled &&
        !ctrl.osNotificationsGranted &&
        activeTracked.any((t) => t.reminderEnabled);

    return ListView(
      key: const PageStorageKey('olympiad-plan'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 34),
      children: [
        for (final result in allResults
            .where((r) => r.score != null && r.meshResult?.finalResult == false)
            .take(2))
          Card(
              child: ListTile(
                  title: Text(result.title,
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: const Text('Предварительные баллы'),
                  trailing: Text(result.scoreLabel,
                      style: Theme.of(context).textTheme.titleMedium),
                  onTap: () => showOlympiadDetailSheet(context, ctrl,
                      unifiedResult: result, contest: result.contest))),
        if (ctrl.settings.showOlympiadTracker)
          for (final deadline in registrationDeadlines(activeTracked, now))
            ListTile(
                leading: const Icon(Icons.event_available_outlined),
                title: Text(deadline.title,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle:
                    Text('Регистрация до ${deadline.registrationDeadlineIso}'),
                onTap: () => showTrackedOlympiadEditorSheet(context, ctrl,
                    existing: deadline)),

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
            OutlinedButton.icon(
                onPressed: () => showTrackedOlympiadEditorSheet(context, ctrl),
                icon: const Icon(Icons.add),
                label: const Text('Добавить олимпиаду'))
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
        PlannerRecommendations(ctrl: ctrl),
        const SizedBox(height: 12),
        _folderSection(context, cs),
        // 3. ПРЕДСТОЯЩИЕ В МЭШ
        if (ctrl.settings.showOlympiadUpcoming && upcoming.isNotEmpty) ...[
          const SizedBox(height: 14),
          _SectionRow(title: 'Скоро в МЭШ', trailing: '${upcoming.length}'),
          ...upcoming.map(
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
      key: const PageStorageKey('olympiad-results'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 34),
      children: [
        // НАГРАДЫ: дипломы и сертификаты из портфолио МЭШ.
        ExpansionTile(
          title: Text('Награды · ${rewards.length}'),
          tilePadding: EdgeInsets.zero,
          children: [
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
                                  (u) =>
                                      u.portfolioEvent?.id == linked.event!.id,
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
          ],
        ),
        const SizedBox(height: 8),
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
                      label: _resultsYear.isEmpty ? 'Все годы' : _resultsYear,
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
