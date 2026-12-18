import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/models/practice_grade.dart';
import '../../state/app_controller.dart';
import 'catalogue_topics.dart';
import 'library_controller.dart';
import 'library_models.dart';
import 'organizer_card.dart';

String? _owner(AppController c) {
  if (c.isDemo) return 'demo';
  final profile = c.profile, child = c.activeChild;
  if (!c.isAuthenticated || profile == null || child == null) return null;
  return '${profile.profileId}.${child.id}';
}

const _signals = {
  'grade': 'Практика для моего класса',
  'interests': 'Любимые предметы',
  'direction': 'Направление',
  'university': 'Вуз в названии или адресе сайта',
  'history': 'Предметы прошлых участий',
  'awards': 'Предметы с наградами',
};

class RecommendationPreferences {
  final interests = <String>{};
  final enabled = _signals.keys.toSet();
  String direction = '', university = '';
  String encode() => jsonEncode({
        'interests': interests.toList(),
        'enabled': enabled.toList(),
        'direction': direction,
        'university': university
      });
  static RecommendationPreferences decode(String? raw) {
    final p = RecommendationPreferences();
    if (raw == null) return p;
    try {
      final data = jsonDecode(raw) as Map;
      if (data['interests'] is List)
        p.interests.addAll((data['interests'] as List).whereType<String>());
      if (data['enabled'] is List) p.enabled.retainAll(data['enabled'] as List);
      if (CatalogueTopics.directions.containsKey(data['direction']))
        p.direction = data['direction'] as String;
      if (data['university'] is String)
        p.university = data['university'] as String;
      return p;
    } on FormatException {
      return RecommendationPreferences();
    } on TypeError {
      return RecommendationPreferences();
    }
  }
}

typedef Recommendation = ({Organizer source, int score, List<String> reasons});
List<Recommendation> rankOrganizers(
    Iterable<Organizer> sources, RecommendationPreferences p,
    {int? grade,
    Set<String> history = const {},
    Set<String> awards = const {}}) {
  final ranked = <Recommendation>[];
  final university = p.university.toLowerCase().trim();
  for (final source in sources) {
    final tags = CatalogueTopics.subjects(source);
    final reasons = <String>[];
    int score = 0;
    void add(String key, int weight, String reason) {
      if (p.enabled.contains(key)) {
        score += weight;
        reasons.add(reason);
      }
    }

    final interests = tags.intersection(p.interests);
    if (interests.isNotEmpty)
      add('interests', 5, 'Интересы · ${interests.join(', ')}');
    if (university.length >= 2 &&
        (source.title.toLowerCase().contains(university) ||
            source.sites.any((s) => s.host.contains(university))))
      add('university', 5, 'В названии или домене · ${p.university}');
    if (CatalogueTopics.groups(source).contains(p.direction))
      add('direction', 3, p.direction);
    if (grade != null &&
        source.references.any((r) =>
            r.practice &&
            r.kind == PublicationKind.material &&
            r.grades.contains(grade)))
      add('grade', 3, 'Задания для $grade класса');
    final wins = tags.intersection(awards);
    final past = tags.intersection(history);
    if (wins.isNotEmpty) add('awards', 3, 'Награды · ${wins.join(', ')}');
    if (past.isNotEmpty) add('history', 2, 'Участие · ${past.join(', ')}');
    if (score > 0) ranked.add((source: source, score: score, reasons: reasons));
  }
  return ranked
    ..sort((a, b) => a.score == b.score
        ? a.source.title.compareTo(b.source.title)
        : b.score.compareTo(a.score));
}

String _key(String owner) => 'meshup.recommendations.v1.$owner';
final _revision = ValueNotifier<int>(0);
Future<RecommendationPreferences> _read(String owner) async =>
    RecommendationPreferences.decode(
        (await SharedPreferences.getInstance()).getString(_key(owner)));
Future<void> editRecommendationPreferences(
    BuildContext context, AppController ctrl) async {
  final owner = _owner(ctrl);
  if (owner == null) return;
  final p = await _read(owner);
  if (!context.mounted || _owner(ctrl) != owner) return;
  final subjects = CatalogueTopics.directions.values
      .expand((s) => s)
      .toSet()
      .toList()
    ..sort();
  final save = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => ListenableBuilder(
          listenable: ctrl,
          builder: (ctx, _) {
            if (_owner(ctrl) != owner)
              return const SafeArea(
                  child: ListTile(
                      title: Text(
                          'Профиль изменился. Откройте настройки заново.')));
            return StatefulBuilder(
                builder: (ctx, update) => FractionallySizedBox(
                    heightFactor: .9,
                    child: ListView(
                        padding: EdgeInsets.fromLTRB(18, 16, 18,
                            24 + MediaQuery.viewInsetsOf(ctx).bottom),
                        children: [
                          Row(children: [
                            Expanded(
                                child: Text('Подбор олимпиад',
                                    style: Theme.of(ctx).textTheme.titleLarge)),
                            TextButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Сохранить'))
                          ]),
                          const Text(
                              'Выбор хранится на этом устройстве отдельно для каждого ученика.'),
                          DropdownButtonFormField<String>(
                              initialValue: p.direction,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                  labelText: 'Направление'),
                              items: [
                                const DropdownMenuItem(
                                    value: '', child: Text('Любое')),
                                for (final d in CatalogueTopics.directions.keys)
                                  DropdownMenuItem(value: d, child: Text(d))
                              ],
                              onChanged: (v) =>
                                  update(() => p.direction = v ?? '')),
                          TextFormField(
                              initialValue: p.university,
                              maxLength: 64,
                              decoration: const InputDecoration(
                                  labelText: 'Вуз или домен сайта',
                                  hintText: 'МФТИ или mipt.ru',
                                  helperText:
                                      'Ищем совпадение текста. Льготы и условия участия проверяйте у организатора.',
                                  helperMaxLines: 4),
                              onChanged: (v) => p.university = v.trim()),
                          ExpansionTile(
                              tilePadding: EdgeInsets.zero,
                              title: Text('Предметы · ${p.interests.length}'),
                              children: [
                                Wrap(spacing: 6, children: [
                                  for (final s in subjects)
                                    FilterChip(
                                        label: Text(s),
                                        selected: p.interests.contains(s),
                                        onSelected: (v) => update(() {
                                              if (v) {
                                                p.interests.add(s);
                                              } else {
                                                p.interests.remove(s);
                                              }
                                            }))
                                ])
                              ]),
                          const SizedBox(height: 10),
                          Text('Что учитывать',
                              style: Theme.of(ctx).textTheme.titleMedium),
                          for (final entry in _signals.entries)
                            SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(entry.value),
                                value: p.enabled.contains(entry.key),
                                onChanged: (v) => update(() {
                                      if (v) {
                                        p.enabled.add(entry.key);
                                      } else {
                                        p.enabled.remove(entry.key);
                                      }
                                    })),
                          FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('Сохранить подбор')),
                        ])));
          }));
  if (save != true || _owner(ctrl) != owner) return;
  try {
    final prefs = await SharedPreferences.getInstance();
    if (_owner(ctrl) != owner) return;
    if (!await prefs.setString(_key(owner), p.encode()))
      throw StateError('write');
    _revision.value++;
  } catch (_) {
    if (context.mounted)
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Не удалось сохранить подбор')));
  }
}

Future<List<Organizer>> _catalogue() async {
  final json =
      jsonDecode(await rootBundle.loadString(LibraryController.assetPath))
          as Map;
  return (json['entries'] as List).map(Organizer.parse).nonNulls.toList();
}

class PlannerRecommendations extends StatelessWidget {
  final AppController ctrl;
  const PlannerRecommendations({super.key, required this.ctrl});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([ctrl, _revision]),
      builder: (context, _) {
        final owner = _owner(ctrl);
        if (owner == null) return const SizedBox.shrink();
        return _Picks(ctrl, owner, key: ValueKey('$owner.${_revision.value}'));
      });
}

class _Picks extends StatefulWidget {
  final AppController ctrl;
  final String owner;
  const _Picks(this.ctrl, this.owner, {super.key});
  @override
  State<_Picks> createState() => _PicksState();
}

class _PicksState extends State<_Picks> {
  late final load = (_catalogue(), _read(widget.owner)).wait;
  bool expanded = false;
  @override
  Widget build(BuildContext context) => FutureBuilder(
      future: load,
      builder: (context, state) {
        if (state.hasError)
          return const ListTile(title: Text('Не удалось загрузить подборку'));
        if (!state.hasData) return const LinearProgressIndicator();
        final (sources, p) = state.requireData;
        final ctrl = widget.ctrl;
        final results = ctrl.olympiads.buildUnifiedResults();
        final picks = rankOrganizers(sources, p,
            grade: PracticeGrade.profile(ctrl.activeChild?.className),
            history: {
              for (final r in results) r.subject.trim().toLowerCase()
            },
            awards: {
              for (final r in results)
                if (r.isHighAward) r.subject.trim().toLowerCase()
            });
        return Card(
            child: Column(children: [
          ListTile(
              title: const Text('Для вас'),
              trailing: IconButton(
                  tooltip: 'Настроить подбор',
                  icon: const Icon(Icons.tune),
                  onPressed: () =>
                      editRecommendationPreferences(context, ctrl))),
          if (picks.isEmpty)
            ListTile(
                title: Text(p.enabled.isEmpty
                    ? 'Подбор выключен'
                    : 'Нет совпадений. Выберите интересы или направление.'),
                onTap: () => editRecommendationPreferences(context, ctrl)),
          for (final r in picks.take(expanded ? 10 : 3))
            ListTile(
                title: Text(r.source.title),
                subtitle: Text(r.reasons.join(' • ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  if (_owner(ctrl) != widget.owner) return;
                  final owner = widget.owner;
                  Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => _Detail(ctrl, owner, r.source.id)));
                }),
          if (picks.length > 3)
            TextButton(
                onPressed: () => setState(() => expanded = !expanded),
                child: Text(expanded ? 'Свернуть' : 'Показать ещё')),
        ]));
      });
}

class _Detail extends StatefulWidget {
  final AppController ctrl;
  final String owner, id;
  const _Detail(this.ctrl, this.owner, this.id);
  @override
  State<_Detail> createState() => _DetailState();
}

class _DetailState extends State<_Detail> {
  late final library = LibraryController(widget.owner);
  late final load = _load();
  Future<void> _load() async {
    await library.init();
    if (!mounted || _owner(widget.ctrl) != widget.owner) return;
    final source = library.sources[widget.id];
    if (source != null) library.refresh(source);
  }

  @override
  void dispose() {
    library.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Олимпиада')),
      body: SafeArea(
          child: ListenableBuilder(
              listenable: Listenable.merge([widget.ctrl, library]),
              builder: (context, _) {
                if (_owner(widget.ctrl) != widget.owner)
                  return const Center(child: Text('Профиль изменился'));
                return FutureBuilder(
                    future: load,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done)
                        return const Center(child: CircularProgressIndicator());
                      final source = library.sources[widget.id];
                      if (source == null || snapshot.hasError)
                        return const Center(
                            child: Text('Не удалось открыть карточку'));
                      return ListView(
                          padding: const EdgeInsets.all(14),
                          children: [
                            OrganizerCard(library, source,
                                initiallyExpanded: true)
                          ]);
                    });
              })));
}
