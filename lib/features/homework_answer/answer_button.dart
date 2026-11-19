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
    final label = target.hasAssignment
        ? 'Прикрепить файл к ответу в МЭШ'
        : 'Открыть урок в МЭШ';
    return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
            icon: const Icon(Icons.attach_file),
            label: Text(label),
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
                                  ? '${target.uri == AnswerTarget.assignments ? 'Выберите нужное задание. ' : ''}В официальной форме откройте «Домашнее задание» → «Добавить файл» или «Ответ → Редактировать». Выберите документ и сохраните ответ в МЭШ. Простое открытие или выбор файла ничего не подтверждает.'
                                  : 'МЭШ сама показывает доступные для этого урока действия. Если задания и кнопки «Добавить файл» нет, отправка отдельного материала от ученика не подтверждена.'),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(c),
                                child: Text(allowed ? 'Отмена' : 'Закрыть')),
                            if (allowed)
                              FilledButton(
                                  onPressed: () => Navigator.pop(c, true),
                                  child: const Text('Открыть МЭШ'))
                          ]));
              if (!context.mounted ||
                  !allowed ||
                  open != true ||
                  owner != ctrl.dayOrderOwner) return;
              if (!ctrl.settings.openCdzInApp) {
                await launchExternalUrl(context, '${target.uri}');
                return;
              }
              await ctrl.prepareMeshWebSession();
              if (!context.mounted ||
                  owner != ctrl.dayOrderOwner ||
                  !ctrl.isAuthenticated) return;
              await Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => ListenableBuilder(
                      listenable: ctrl,
                      builder: (c, _) => owner == ctrl.dayOrderOwner &&
                              !ctrl.isDemo &&
                              ctrl.isAuthenticated
                          ? CdzBrowserPage(
                              title: label,
                              initialUrl: '${target.uri}',
                              answerForm: true)
                          : const Scaffold(
                              body:
                                  Center(child: Text('Профиль изменился'))))));
              if (context.mounted &&
                  owner == ctrl.dayOrderOwner &&
                  ctrl.isAuthenticated) await ctrl.refreshAll();
            }));
  }
}
