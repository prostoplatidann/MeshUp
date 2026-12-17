import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/models/app_settings.dart';

/// Outcome of the goal editor: either an explicit goal or «use general goal».
class GoalEditorResult {
  final bool useGeneral;
  final SubjectGoal? goal;

  const GoalEditorResult.goal(SubjectGoal this.goal) : useGeneral = false;

  const GoalEditorResult.useGeneral()
      : useGeneral = true,
        goal = null;
}

/// Opens the bottom-sheet goal editor and returns the chosen result.
Future<GoalEditorResult?> showGoalEditorSheet(
  BuildContext context, {
  required String title,
  String subtitle = '',
  required SubjectGoal initial,
  bool allowInherit = false,
  String inheritLabel = 'Использовать общую цель',
}) {
  return showModalBottomSheet<GoalEditorResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => GoalEditorSheet(
      title: title,
      subtitle: subtitle,
      initial: initial,
      allowInherit: allowInherit,
      inheritLabel: inheritLabel,
      onSave: (result) => Navigator.pop(ctx, result),
      onCancel: () => Navigator.pop(ctx),
    ),
  );
}

/// Grade 3/4/5 selector with an explicit editable average threshold.
class GoalEditorSheet extends StatefulWidget {
  final String title;
  final String subtitle;
  final SubjectGoal initial;
  final bool allowInherit;
  final String inheritLabel;
  final ValueChanged<GoalEditorResult> onSave;
  final VoidCallback? onCancel;

  const GoalEditorSheet({
    super.key,
    required this.title,
    this.subtitle = '',
    required this.initial,
    this.allowInherit = false,
    this.inheritLabel = 'Использовать общую цель',
    required this.onSave,
    this.onCancel,
  });

  @override
  State<GoalEditorSheet> createState() => _GoalEditorSheetState();
}

class _GoalEditorSheetState extends State<GoalEditorSheet> {
  late int _grade;
  late final TextEditingController _thresholdCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _grade = widget.initial.grade.clamp(
      SubjectGoal.minGrade,
      SubjectGoal.maxGrade,
    );
    _thresholdCtrl = TextEditingController(
      text: widget.initial.threshold.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _thresholdCtrl.dispose();
    super.dispose();
  }

  void _selectGrade(int grade) {
    setState(() {
      _grade = grade;
      _thresholdCtrl.text =
          SubjectGoal.defaultThresholdForGrade(grade).toStringAsFixed(2);
      _error = null;
    });
  }

  void _submit() {
    final raw = _thresholdCtrl.text.trim().replaceAll(',', '.');
    final parsed = double.tryParse(raw);
    if (parsed == null ||
        parsed.isNaN ||
        parsed.isInfinite ||
        parsed < SubjectGoal.minThreshold - 1e-9 ||
        parsed > SubjectGoal.maxThreshold + 1e-9) {
      setState(() {
        _error = 'Порог должен быть от 2.50 до 5.00';
      });
      return;
    }
    widget.onSave(
      GoalEditorResult.goal(
        SubjectGoal.forGrade(_grade).copyWith(threshold: parsed),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: cs.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Закрыть',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: widget.onCancel ?? () => Navigator.pop(context),
                ),
              ],
            ),
            if (widget.subtitle.trim().isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                widget.subtitle,
                style: TextStyle(
                  fontSize: 13,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              'Целевая оценка',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: 3,
                  label: Text('3', key: ValueKey('goal-grade-3')),
                ),
                ButtonSegment(
                  value: 4,
                  label: Text('4', key: ValueKey('goal-grade-4')),
                ),
                ButtonSegment(
                  value: 5,
                  label: Text('5', key: ValueKey('goal-grade-5')),
                ),
              ],
              selected: {_grade},
              onSelectionChanged: (sel) {
                if (sel.isNotEmpty) _selectGrade(sel.first);
              },
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('goal-threshold-field'),
              controller: _thresholdCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: InputDecoration(
                labelText: 'Порог среднего балла',
                helperText: 'Для оценки 4 по умолчанию 3.50 — можно изменить',
                errorText: _error,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey('goal-save-button'),
              onPressed: _submit,
              child: const Text('Сохранить'),
            ),
            if (widget.allowInherit) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                key: const ValueKey('goal-inherit-button'),
                onPressed: () =>
                    widget.onSave(const GoalEditorResult.useGeneral()),
                child: Text(widget.inheritLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
