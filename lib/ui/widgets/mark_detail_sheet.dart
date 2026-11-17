import 'package:flutter/material.dart';
import '../../core/models/mesh_models.dart';
import '../../core/utils/date_utils.dart';
import '../../state/app_controller.dart';

Future<void> showMarkDetailSheet(
  BuildContext context,
  AppController ctrl,
  MarkItem mark,
) async {
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => MarkDetailSheet(ctrl: ctrl, mark: mark),
  );
}

class MarkDetailSheet extends StatefulWidget {
  final AppController ctrl;
  final MarkItem mark;

  const MarkDetailSheet({
    super.key,
    required this.ctrl,
    required this.mark,
  });

  @override
  State<MarkDetailSheet> createState() => _MarkDetailSheetState();
}

class _MarkDetailSheetState extends State<MarkDetailSheet> {
  MarkDetails? _details;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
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

  Color _markColor(BuildContext context, MarkItem m) {
    final cs = Theme.of(context).colorScheme;
    if (m.isPoint) return m.isPointExpired ? cs.error : Colors.amber;
    switch (m.numericValue) {
      case 5:
        return const Color(0xFF10B981);
      case 4:
        return cs.primary;
      case 3:
        return Colors.amber;
      case 2:
        return cs.error;
      default:
        return cs.secondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final m = widget.mark;
    final color = _markColor(context, m);
    final controlForm = (_details?.controlFormName.isNotEmpty ?? false)
        ? _details!.controlFormName
        : m.controlFormName;
    final comment = (_details?.comment.isNotEmpty ?? false) ? _details!.comment : m.comment;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: cs.outline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Row(
            children: [
              Container(
                width: 58,
                height: 58,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: color.withValues(alpha: 0.45)),
                ),
                child: Text(
                  m.displayText,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.subjectName.isNotEmpty ? m.subjectName : 'Оценка',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        if (m.date.isNotEmpty) MeshDateUtils.formatRuDate(m.date),
                        'Вес ×${m.weight % 1 == 0 ? m.weight.toInt() : m.weight}',
                        if (m.isExam) 'Итоговая/аттестация',
                      ].join(' · '),
                      style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (controlForm.isNotEmpty)
            _InfoRow(label: 'Форма контроля', value: controlForm),
          if (m.isPoint)
            _InfoRow(
              label: 'Статус точки',
              value: m.pointDate != null && m.pointDate!.isNotEmpty
                  ? (m.isPointExpired
                      ? 'Просрочена (${MeshDateUtils.formatRuDate(m.pointDate!)}) — считается как 2'
                      : 'Срок сдачи до ${MeshDateUtils.formatRuDate(m.pointDate!)}')
                  : 'Точка (не сдана вовремя)',
            ),
          if (_details?.previousValue != null)
            _InfoRow(
              label: 'История исправления',
              value: 'Было «${_details!.previousValue}» → стало «${m.displayText}»',
            ),
          if (comment.isNotEmpty) _InfoRow(label: 'Комментарий', value: comment),
          if (_loading) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(minHeight: 2),
          ],
          if (_details != null && _details!.classDistribution.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'ОЦЕНКИ КЛАССА ЗА ЭТУ РАБОТУ',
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
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 24,
                            child: Text(
                              '${d.markValue}',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 10,
                                backgroundColor: cs.surfaceContainerHigh,
                                color: d.markValue >= 4
                                    ? const Color(0xFF10B981)
                                    : (d.markValue == 3 ? Colors.amber : cs.error),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            width: 36,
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
