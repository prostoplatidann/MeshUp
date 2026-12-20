part of '../olympiads_screen.dart';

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

    return StudioBlock(
      id: 'contest-${InteractionStyle.elementKey(contest.contestId)}',
      role: 'contest',
      label: contest.contestName,
      open: onTap,
      builder: (bg) => Material(
        color: bg ??
            (highlightLive
                ? Color.alphaBlend(MeshTheme.markFive.withValues(alpha: 0.05),
                    cs.surfaceContainer)
                : cs.surfaceContainer),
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
                    StudioText(
                      'status',
                      contest.statusLabel(now: now),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                    const Spacer(),
                    if (countdown != null)
                      StudioText(
                        'countdown',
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
                        child: StudioText(
                          'date',
                          dateStr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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
                StudioText(
                  'title',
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
                  StudioText(
                    'details',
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

    final card = StudioBlock(
      id: 'tracked-${InteractionStyle.elementKey(item.id)}',
      role: 'tracked',
      label: item.title,
      day: item.dateIso,
      open: onTap,
      builder: (bg) => Material(
        color: bg ?? (cs.surfaceContainer),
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
                            child: StudioText(
                              'title',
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
                            StudioText(
                              'countdown',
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
                                color:
                                    cs.onSurfaceVariant.withValues(alpha: 0.8)),
                            const SizedBox(width: 4),
                          ],
                          Expanded(
                            child: StudioText(
                              'details',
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
                        StudioText(
                          'registration',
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
                        StudioText(
                          'note',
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
    return dimmed ? Opacity(opacity: 0.68, child: card) : card;
  }
}

class _ResultCard extends StatelessWidget {
  final UnifiedOlympiadResult result;
  final double padding;
  final VoidCallback onTap;
  final AppController? scoreAlerts;

  const _ResultCard({
    required this.result,
    required this.padding,
    required this.onTap,
    this.scoreAlerts,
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

    return StudioBlock(
      id: 'result-${InteractionStyle.elementKey(result.key)}',
      role: 'result',
      label: result.title,
      day: result.dateIso,
      open: onTap,
      builder: (bg) => Material(
        color: bg ?? (cs.surfaceContainer),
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
                                child: StudioText(
                                  'status',
                                  result.score != null &&
                                          result.meshResult?.finalResult ==
                                              false
                                      ? 'Предварительные баллы'
                                      : result.isPendingReview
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
                                StudioText(
                                  'rank',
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
                          StudioText(
                            'title',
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
                    if (scoreAlerts case final ctrl?)
                      IconButton(
                        tooltip: ctrl.watchesOlympiadScore(result.contestId)
                            ? 'Отключить уведомление о баллах'
                            : 'Уведомить о первых баллах',
                        icon: Icon(ctrl.watchesOlympiadScore(result.contestId)
                            ? Icons.notifications_active_outlined
                            : Icons.notification_add_outlined),
                        onPressed: () async {
                          if (await ctrl.toggleOlympiadScoreWatch(result.contestId) ||
                              !context.mounted) return;
                          showAppSnackBar(
                            context,
                            const SnackBar(content: Text(
                              'Включи уведомления МЭШапа в приложении и в настройках Android.',
                            )),
                          );
                        },
                      ),
                    if (result.scoreLabel.isNotEmpty) ...[
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          StudioText(
                            'score',
                            result.scoreLabel,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: cs.onSurface,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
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
                  StudioText(
                    'details',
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

    return StudioBlock(
      id: 'reward-${InteractionStyle.elementKey(rw.id)}',
      role: 'reward',
      label: linked.olympiadTitle,
      day: linked.dateIso,
      open: onTap,
      builder: (bg) => Card(
        color: bg,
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
                      StudioText(
                        'title',
                        linked.olympiadTitle,
                        style: const TextStyle(
                          fontSize: 13.8,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        StudioText(
                          'details',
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
      ),
    );
  }
}

// ===================== OLYMPIAD DETAIL BOTTOM SHEET =====================
