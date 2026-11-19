import '../../ui/studio/studio_block.dart';
import 'package:flutter/material.dart';
import '../../state/app_controller.dart';
import '../../ui/widgets/cdz_browser_sheet.dart';
import 'answer_target.dart';

class AnswerButton extends StatelessWidget {
  final AppController ctrl;
  final AnswerTarget target;
  const AnswerButton(this.ctrl, this.target, {super.key});
  @override
  Widget build(BuildContext context) {
    final role = ctrl.profile?.role ?? ctrl.session?.normalizedRole;
    final allowed = !ctrl.isDemo && ctrl.isAuthenticated && role == 'student';
    final label =
        target.hasAssignment ? 'Прикрепить файл к ДЗ' : 'Открыть урок в МЭШ';
    return Align(
        alignment: Alignment.centerLeft,
        child: StudioCaptionHit(
            'answer',
            label,
            target.hasAssignment
                ? 'action/attach-homework'
                : 'action/open-lesson',
            child: TextButton.icon(
                icon: const Icon(Icons.attach_file),
                label: StudioText('answer', label,
                    similar: target.hasAssignment
                        ? 'action/attach-homework'
                        : 'action/open-lesson'),
                onPressed: () async {
                  final owner = ctrl.dayOrderOwner;
                  final open = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                              title: Text(target.hasAssignment
                                  ? 'Ответ на домашнее задание'
                                  : 'Файлы урока'),
                              content: Text(!allowed
                                  ? (role == 'parent'
                                      ? 'Ответ с файлом может отправить только ученик. В родительском дневнике доступен просмотр.'
                                      : 'Для отправки нужен дневник ученика. В демонстрации файлы не отправляются.')
                                  : target.hasAssignment
                                      ? '${target.uri == AnswerTarget.assignments ? 'Выберите нужное задание. ' : ''}В системном браузере проверьте профиль ученика (может понадобиться вход). В официальной форме откройте «Домашнее задание» → «Добавить файл» или «Ответ → Редактировать». Выберите документ и сохраните ответ в МЭШ. Простое открытие или выбор файла ничего не подтверждает.'
                                      : 'МЭШ сама показывает доступные для этого урока действия. Если задания и кнопки «Добавить файл» нет, отправка отдельного материала от ученика не подтверждена.'),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.pop(c),
                                    child:
                                        Text(allowed ? 'Отмена' : 'Закрыть')),
                                if (allowed)
                                  FilledButton(
                                      onPressed: () => Navigator.pop(c, true),
                                      child: const Text('Открыть МЭШ'))
                              ]));
                  if (!context.mounted ||
                      !allowed ||
                      open != true ||
                      owner != ctrl.dayOrderOwner) return;
                  if (ctrl.isAuthenticated &&
                      !ctrl.isDemo &&
                      (ctrl.profile?.role ?? ctrl.session?.normalizedRole) ==
                          'student' &&
                      AnswerTarget.isOfficialForm(target.uri)) {
                    await launchExternalUrl(context, '${target.uri}');
                  }
                })));
  }
}
