import 'package:flutter/material.dart';
import '../../core/models/olympiad_models.dart';
import '../../state/app_controller.dart';
import 'planner_recommendations.dart';

List<TrackedOlympiad> registrationDeadlines(
    List<TrackedOlympiad> items, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final deadlines = items.where((t) {
    final date = DateTime.tryParse(t.registrationDeadlineIso ?? '');
    return !t.completed && date != null && !date.isBefore(today);
  }).toList()
    ..sort((a, b) =>
        a.registrationDeadlineIso!.compareTo(b.registrationDeadlineIso!));
  return deadlines.take(3).toList();
}

Future<void> showPlannerOptions(
    BuildContext context, AppController ctrl) async {
  final choice = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
              child: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
                leading: const Icon(Icons.tune),
                title: const Text('Как подбирать олимпиады'),
                subtitle: const Text('Интересы, класс, вузы и история участия'),
                onTap: () => Navigator.pop(ctx, -1)),
            const Divider(),
            const ListTile(
                title: Text('Уведомления о баллах'),
                subtitle: Text(
                    'Проверяем при обновлении данных и возвращении в приложение. Колокольчик у результата включает уведомление для отдельного тура.')),
            for (final (i, label) in const [
              'Не сообщать',
              'Только первые баллы',
              'Первые баллы и изменения',
              'Только туры МЭШ в моём плане'
            ].indexed)
              ListTile(
                  selected: i == ctrl.settings.olympiadScoreAlerts,
                  leading: Icon(i == ctrl.settings.olympiadScoreAlerts
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off),
                  title: Text(label),
                  onTap: () => Navigator.pop(ctx, i)),
            if (!ctrl.settings.notificationsEnabled)
              const ListTile(
                  title: Text(
                      'Сначала включите уведомления в разделе «Мои события».')),
          ]))));
  if (choice == null || !context.mounted) return;
  if (choice < 0) {
    await editRecommendationPreferences(context, ctrl);
    return;
  }
  await ctrl
      .updateSettings(ctrl.settings.copyWith(olympiadScoreAlerts: choice));
  if (choice > 0 &&
      context.mounted &&
      !ctrl.isDemo &&
      ctrl.settings.notificationsEnabled &&
      !ctrl.osNotificationsGranted) {
    await ctrl.requestNotificationPermission();
  }
}
