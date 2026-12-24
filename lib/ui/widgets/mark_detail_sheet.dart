import '../../features/frog_guide/companion/world.dart';
import 'package:flutter/material.dart';

import '../../core/models/mesh_models.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../state/app_controller.dart';
import 'mark_badge.dart';
import '../../core/models/frog_presence.dart';
import '../../features/frog_guide/companion/events.dart';
import '../../features/frog_guide/companion/lane.dart';

int _markOpenPulse = 0;

Future<void> showMarkDetailSheet(
  BuildContext context,
  AppController ctrl,
  MarkItem mark, {
  FrogPlace origin = FrogPlace.grades,
}) async {
  assert(origin == FrogPlace.grades || origin == FrogPlace.schedule);
  final pulse = ++_markOpenPulse;
  await showModalBottomSheet(
    context: context,
    routeSettings: RouteSettings(name: '/frog/mark', arguments: origin),
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) =>
        MarkDetailSheet(ctrl: ctrl, mark: mark, origin: origin, pulse: pulse),
  );
}

class MarkDetailSheet extends StatefulWidget {
  final AppController ctrl;
  final MarkItem mark;
  final FrogPlace origin;
  final int pulse;

  const MarkDetailSheet({
    super.key,
    required this.ctrl,
    required this.mark,
    this.origin = FrogPlace.grades,
    this.pulse = 1,
  });

  @override
  State<MarkDetailSheet> createState() => _MarkDetailSheetState();
}

class _MarkDetailSheetState extends State<MarkDetailSheet>
    with WidgetsBindingObserver {
  MarkDetails? _details;
  bool _loading = true;
  bool _reactionCancelled = false;
  bool get _enabled {
    final ctrl = widget.ctrl, prefs = ctrl.settings;
    return ctrl.isAuthenticated &&
        !ctrl.isAppLocked &&
        ctrl.signOut == SignOutState.idle &&
        prefs.frogPresence == FrogPresence.companion &&
        prefs.frogLife.gradeReactions &&
        !prefs.frogLife.quiet;
  }

  // The actual mark is normalized here, before crossing the frog boundary.
  // Never send values, subjects, comments, teacher names, or distributions.
  FrogCue? get _cue {
    final mark = widget.mark;
    final o = widget.ctrl.settings.frogLife;
    if (mark.isPoint || !o.openMarks || !o.eventsAllowed(widget.origin.name))
      return null;
    if (mark.numericValue != null && !o.respondsValue(mark.numericValue!))
      return null;
    if (mark.isVirtual)
      return o.virtualMarks ? FrogCue.virtualMarkOpened : null;
    return switch (mark.numericValue) {
      5 => FrogCue.gradeDetailJoy,
      4 => FrogCue.gradeDetailWarm,
      3 => FrogCue.gradeDetailSteady,
      2 || 1 => FrogCue.gradeDetailSupport,
      _ => null,
    };
  }

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _reactionCancelled = !_enabled ||
        (lifecycle != null && lifecycle != AppLifecycleState.resumed);
    widget.ctrl.addListener(_checkReaction);
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  void _checkReaction() {
    if (mounted && !_reactionCancelled && !_enabled)
      setState(() => _reactionCancelled = true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (mounted && !_reactionCancelled && state != AppLifecycleState.resumed)
      setState(() => _reactionCancelled = true);
  }

  @override
  void dispose() {
    widget.ctrl.removeListener(_checkReaction);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load() async {
    final det = await widget.ctrl.loadMarkDetails(widget.mark);
    if (mounted) {
      setState(() {
        _details = det;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final settings = widget.ctrl.settings;
    final m = widget.mark;
    final controlForm = (_details?.controlFormName.isNotEmpty ?? false)
        ? _details!.controlFormName
        : m.controlFormName;
    final comment =
        (_details?.comment.isNotEmpty ?? false) ? _details!.comment : m.comment;
    final topic = _details?.lessonTopic ?? '';
    final teacher = _details?.teacherName ?? '';

    final cue = _cue;
    final react = cue != null && !_reactionCancelled && _enabled;
    final content = SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: cs.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            FrogPlatform(FrogPlatformKind.mark, 'opened-mark-header',
                child: Row(
                  children: [
                    MarkTileBadge(
                      mark: m,
                      settings: settings.copyWith(showUnitWeight: true),
                      size: 56,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            m.subjectName.isNotEmpty ? m.subjectName : 'Оценка',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            [
                              if (m.date.isNotEmpty)
                                MeshDateUtils.formatRuDate(m.date),
                              'Вес ×${m.weight}',
                              if (m.isExam) 'Контрольная / аттестация',
                            ].join(' · '),
                            style: TextStyle(
                              fontSize: 13,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                )),
            if (react) ...[
              FrogCaption(place: widget.origin, surface: FrogSurface.mark),
            ],
            const SizedBox(height: 16),
            if (controlForm.isNotEmpty)
              _InfoRow(label: 'Форма контроля', value: controlForm),
            if (topic.isNotEmpty) _InfoRow(label: 'Тема урока', value: topic),
            if (teacher.isNotEmpty) _InfoRow(label: 'Учитель', value: teacher),
            if (m.isPoint)
              _InfoRow(
                label: 'Статус точки',
                value: m.pointDate != null && m.pointDate!.isNotEmpty
                    ? (m.isPointExpired
                        ? 'Просрочена (${MeshDateUtils.formatRuDate(m.pointDate!)}) — учитывается как 2'
                        : 'Срок исправления до ${MeshDateUtils.formatRuDate(m.pointDate!)}')
                    : 'Точка (работа не сдана вовремя)',
              ),
            if (_details?.previousValue != null)
              _InfoRow(
                label: 'История исправления',
                value:
                    'Было «${_details!.previousValue}» → стало «${m.displayText}»',
              ),
            if (comment.isNotEmpty)
              _InfoRow(label: 'Комментарий учителя', value: comment),
            if (_loading) ...[
              const SizedBox(height: 10),
              const LinearProgressIndicator(minHeight: 2),
            ],
            if (_details != null && _details!.classDistribution.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                'ОЦЕНКИ КЛАССА ЗА РАБОТУ',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 0.7,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Builder(
                builder: (_) {
                  final total = _details!.classDistribution
                      .fold<int>(0, (acc, d) => acc + d.count)
                      .clamp(1, 9999);
                  return Column(
                    children: _details!.classDistribution.map((d) {
                      final ratio = d.count / total;
                      Color barColor = cs.primary;
                      if (settings.colorizeMarks) {
                        if (d.markValue == 5) {
                          barColor = MeshTheme.markFive;
                        } else if (d.markValue == 4) {
                          barColor = cs.primary;
                        } else if (d.markValue == 3) {
                          barColor = MeshTheme.markThree;
                        } else {
                          barColor = MeshTheme.markTwo;
                        }
                      }
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 24,
                              child: Text(
                                '${d.markValue}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: ratio,
                                  minHeight: 9,
                                  backgroundColor: cs.surfaceContainerHigh,
                                  color: barColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            SizedBox(
                              width: 34,
                              child: Text(
                                '${d.count}',
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
    if (!react) return content;
    return FrogRoamingBody(
        ctrl: widget.ctrl,
        place: widget.origin,
        surface: FrogSurface.mark,
        uiCue: cue,
        uiPulse: widget.pulse,
        child: content);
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
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}
