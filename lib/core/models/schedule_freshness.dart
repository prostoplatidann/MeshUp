import 'mesh_models.dart';
import '../utils/date_utils.dart';

/// Coarse ephemeral stamp only. The recipient cannot recover lesson identities,
/// times, subjects, school dates or replacement/cancellation details.
typedef ScheduleFreshStamp = ({
  int epoch,
  int dayToken,
  int revision,
  int? previousRevision,
  bool changed,
});

typedef _Clue = ({
  int day,
  int start,
  int end,
  bool replacement,
  bool canceled
});

/// One bounded, currently selected week of RAW successful server evidence.
/// Never serialized or read from the offline diary/details cache. No requests.
class ScheduleFreshness {
  int _request = 0, _epoch = 0, _revision = 0;
  String? _week;
  Map<int, _Clue>? _rows;
  Set<int> _changedDays = {};
  int? _previousRevision;

  int begin() => ++_request;

  void invalidate() {
    _request++;
    _epoch++;
    _week = null;
    _rows = null;
    _changedDays = {};
    _previousRevision = null;
  }

  static int? _minute(String value) {
    final parts = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(value);
    if (parts == null) return null;
    return int.parse(parts[1]!) * 60 + int.parse(parts[2]!);
  }

  void commit(int ticket, DateTime firstDay, List<LessonItem> events) {
    // An older overlapping request can overwrite UI data; never compare it
    // with a newer official observation.
    if (ticket != _request) {
      invalidate();
      return;
    }
    final week = MeshDateUtils.toIsoDate(firstDay);
    final days = {
      for (int i = 0; i < 7; i++)
        MeshDateUtils.toIsoDate(firstDay.add(Duration(days: i))): i,
    };
    final next = <int, _Clue>{};
    for (final l in events) {
      if (l.source != 'PLAN') continue;
      final id = l.sourceId.trim();
      final day = days[l.date],
          start = _minute(l.startTime),
          end = _minute(l.endTime);
      final key = Object.hash(id, l.source);
      if (!l.officialTimetableEvidence ||
          !RegExp(r'^[1-9]\d{0,19}$').hasMatch(id) ||
          day == null ||
          start == null ||
          end == null ||
          end <= start ||
          next.containsKey(key) ||
          next.length >= 512) {
        invalidate();
        return;
      }
      next[key] = (
        day: day,
        start: start,
        end: end,
        replacement: l.isReplacement,
        canceled: l.isCanceled
      );
    }
    if (next.isEmpty) {
      invalidate();
      return;
    }
    final before = _rows;
    final comparable = _week == week &&
        before != null &&
        before.length == next.length &&
        next.keys.every(before.containsKey);
    _changedDays = {};
    _previousRevision = null;
    if (comparable) {
      _previousRevision = _revision;
      for (final entry in next.entries) {
        final old = before[entry.key]!, current = entry.value;
        // A disappearing row or reset false flag is ambiguous (partial API
        // response/detail differences), not proof of cancellation.
        if (old.day != current.day ||
            old.start != current.start ||
            old.end != current.end ||
            (!old.replacement && current.replacement) ||
            (!old.canceled && current.canceled)) {
          _changedDays.add(old.day);
          _changedDays.add(current.day);
        }
      }
    } else {
      _epoch++;
    }
    _revision++;
    _week = week;
    _rows = next;
  }

  ScheduleFreshStamp? stamp(DateTime day, int selectionRevision) {
    if (_week != MeshDateUtils.toIsoDate(MeshDateUtils.mondayOf(day)) ||
        _rows == null) {
      return null;
    }
    final index = day.weekday - DateTime.monday;
    return (
      epoch: _epoch,
      dayToken: selectionRevision * 7 + index,
      revision: _revision,
      previousRevision: _previousRevision,
      changed: _changedDays.contains(index)
    );
  }
}
