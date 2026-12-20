import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../state/app_controller.dart';
import '../models/mesh_models.dart';
import '../utils/date_utils.dart';

enum WidgetRule { none, rising, atLeast, below }

class WidgetAverage {
  final String day;
  final double value;
  const WidgetAverage(this.day, this.value);
}

List<WidgetAverage> widgetAverages(List<MarkItem> marks) {
  final ordered = marks.where((mark) {
    return !mark.isVirtual &&
        mark.countableValue != null &&
        DateTime.tryParse(MeshDateUtils.normalizeIsoDate(mark.date)) != null;
  }).toList()
    ..sort(MarkItem.compareChronological);
  var weightedSum = 0;
  var weights = 0;
  final byDay = <String, WidgetAverage>{};
  for (final mark in ordered) {
    weightedSum += mark.countableValue! * mark.weight;
    weights += mark.weight;
    if (weights > 0) {
      final day = MeshDateUtils.toIsoDate(DateTime.parse(MeshDateUtils.normalizeIsoDate(mark.date)));
      byDay[day] = WidgetAverage(day, weightedSum / weights);
    }
  }
  return byDay.values.toList(growable: false);
}

class HomeWidgetConfig {
  final bool enabled;
  final int? subject;
  final String title, whenTrue, whenFalse;
  final WidgetRule rule;
  final double threshold;

  const HomeWidgetConfig({
    this.enabled = false,
    this.subject,
    this.title = '',
    this.whenTrue = '',
    this.whenFalse = '',
    this.rule = WidgetRule.none,
    this.threshold = 4,
  });

  factory HomeWidgetConfig.fromJson(Map<String, dynamic> data) =>
      HomeWidgetConfig(
        enabled: data['enabled'] == true,
        subject: data['subject'] as int?,
        title: data['title'] as String? ?? '',
        whenTrue: data['yes'] as String? ?? '',
        whenFalse: data['no'] as String? ?? '',
        rule: WidgetRule.values.asNameMap()[data['rule']] ?? WidgetRule.none,
        threshold: (data['threshold'] as num?)?.toDouble() ?? 4,
      );

  String get encoded => jsonEncode({
        'enabled': enabled,
        'subject': subject,
        'title': title,
        'yes': whenTrue,
        'no': whenFalse,
        'rule': rule.name,
        'threshold': threshold,
      });

  String caption(List<WidgetAverage> values) {
    if (values.isEmpty || rule == WidgetRule.none) return title;
    final value = values.last.value;
    final condition = switch (rule) {
      WidgetRule.none => null,
      WidgetRule.rising =>
        values.length < 2 ? null : value > values[values.length - 2].value,
      WidgetRule.atLeast => value >= threshold,
      WidgetRule.below => value < threshold,
    };
    final chosen = condition == null ? '' : (condition ? whenTrue : whenFalse);
    return chosen.isEmpty ? title : chosen;
  }
}

class HomeWidgets {
  static const _channel = MethodChannel('meshup/home-widgets');
  static const _prefKey = 'home_widgets_v1';
  static String? _lastPayload;
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<HomeWidgetConfig> read() async {
    final stored = (await SharedPreferences.getInstance()).getString(_prefKey);
    if (stored == null) return const HomeWidgetConfig();
    try {
      return HomeWidgetConfig.fromJson(
          jsonDecode(stored) as Map<String, dynamic>);
    } on FormatException {
      return const HomeWidgetConfig();
    } on TypeError {
      return const HomeWidgetConfig();
    }
  }

  static Future<void> save(HomeWidgetConfig config, AppController ctrl) async {
    await (await SharedPreferences.getInstance())
        .setString(_prefKey, config.encoded);
    await publish(ctrl);
  }

  static Future<bool> pin(String kind) async =>
      await _channel.invokeMethod<bool>('pin', kind) ?? false;

  static Future<void> publish(AppController ctrl) async {
    if (!supported || !ctrl.initialized) return;
    try {
      final config = await read();
      final payload =
          config.enabled && ctrl.isAuthenticated && !ctrl.isPinEnabled
              ? _snapshot(ctrl, config, DateTime.now())
              : '';
      if (payload == _lastPayload) return;
      _lastPayload = payload;
      await _channel.invokeMethod<void>('publish', payload);
    } on MissingPluginException {
      // Flutter tests and non-Android shells have no widget host.
    } on PlatformException {
      _lastPayload = null;
      // Retry on the next diary refresh or when the app returns to foreground.
    }
  }

  static String _snapshot(
      AppController ctrl, HomeWidgetConfig config, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final schedule = <String, List<String>>{};
    for (var i = 0; i < 7; i++) {
      final date = MeshDateUtils.toIsoDate(
          DateTime(today.year, today.month, today.day + i));
      final lessons = ctrl
          .lessonsForDate(date)
          .where((lesson) => !lesson.isCanceled)
          .toList()
        ..sort((a, b) => a.startTime.compareTo(b.startTime));
      if (lessons.isNotEmpty) {
        schedule[date] = lessons
            .take(4)
            .map((lesson) => '${lesson.startTime}   ${lesson.subjectName}')
            .toList();
      }
    }
    final marks = [
      for (final subject in ctrl.subjects)
        for (final mark in subject.allChronologicalMarks)
          if (!mark.isVirtual) (subject: subject.subjectName, mark: mark),
    ]..sort((a, b) => b.mark.date.compareTo(a.mark.date));
    final subject = ctrl.subjects
        .where((subject) => subject.subjectId == config.subject)
        .firstOrNull;
    final points = widgetAverages(
        subject?.activePeriod(now)?.marks ?? subject?.marks ?? const []);
    final graph = points.length > 50
        ? List.generate(
            50, (i) => points[(i * (points.length - 1) / 49).round()])
        : points;
    return jsonEncode({
      'schedule': schedule,
      'marks': [
        for (final entry in marks.take(4))
          '${entry.mark.displayText}   ${entry.subject}',
      ],
      'caption': config.caption(points),
      'subject': subject?.subjectName ?? '',
      'points': [
        for (final p in graph) [p.day, p.value]
      ],
    });
  }
}
