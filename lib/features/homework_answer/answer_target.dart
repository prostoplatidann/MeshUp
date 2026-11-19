/// The web diary binds and submits the selected file. These are *navigation*
/// routes observed in the student diary, not guessed POST endpoints. Never
/// substitute a homework_entry_student_id for a lesson schedule item id.
class AnswerTarget {
  final Uri uri;
  final bool hasAssignment;
  const AnswerTarget._(this.uri, this.hasAssignment);
  static final assignments =
      Uri.https('school.mos.ru', '/diary/homeworks/homeworks');
  factory AnswerTarget.forLesson(String scheduleId,
      {String source = 'PLAN', bool hasAssignment = true}) {
    final suffix = switch (source.toUpperCase()) {
      'PLAN' || 'OO' => 'normal',
      'EC' => 'ec',
      _ => ''
    };
    final id = int.tryParse(scheduleId);
    return AnswerTarget._(
        id != null && id > 0 && suffix.isNotEmpty
            ? Uri.https(
                'school.mos.ru', '/diary/schedules/lesson/${id}_$suffix')
            : assignments,
        hasAssignment);
  }
  static bool canPick(Uri? u) =>
      u != null &&
      u.scheme == 'https' &&
      u.host == 'school.mos.ru' &&
      u.userInfo.isEmpty &&
      u.port == 443 &&
      u.path.startsWith('/diary/');
  static bool canNavigate(Uri? u) =>
      u != null &&
      u.scheme == 'https' &&
      u.userInfo.isEmpty &&
      u.port == 443 &&
      (u.host == 'mos.ru' || u.host.endsWith('.mos.ru'));
}
