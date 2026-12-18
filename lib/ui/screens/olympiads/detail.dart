part of '../olympiads_screen.dart';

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
        showAppSnackBar(
          context,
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
    final profileGrade = PracticeGrade.profile(ctrl.activeChild?.className),
        trialGrade = trialGradeOverride ?? profileGrade ?? 0;
    final trials = d == null
        ? const <String>[]
        : d.testContestUrls
            .where((url) => PracticeGrade.matches(
                trialGrade, d.trialGrades[url] ?? const []))
            .toList();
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

    final address =
        d?.address.isNotEmpty == true ? d!.address : (c?.place ?? '');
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
                  PracticeGradePicker(
                      selected: trialGrade,
                      profile: profileGrade,
                      onChanged: (v) => setState(() => trialGradeOverride = v)),
                  if (trials.isEmpty)
                    const Text(
                        'Нет пробных вариантов с такой отметкой класса. Для неразмеченных вариантов выберите «Класс не указан».'),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: List.generate(trials.length, (i) {
                      final url = trials[i];
                      final label = d.testContestUrls.length == 1
                          ? 'Открыть пробный тур'
                          : 'Пробный вариант ${d.testContestUrls.indexOf(url) + 1}';
                      return OutlinedButton.icon(
                        onPressed: () => openOlympiadUrl(
                          context,
                          ctrl,
                          url: url,
                          title: label,
                        ),
                        icon: const Icon(Icons.quiz_outlined, size: 17),
                        label: Text(
                            '$label · ${(d.trialGrades[url] ?? []).isEmpty ? 'класс не указан' : 'класс: ${d.trialGrades[url]!.join(', ')}'}'),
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
