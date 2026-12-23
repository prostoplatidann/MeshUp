import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/models/practice_grade.dart';
import '../../state/app_controller.dart';
import '../../core/services/account_privacy.dart';
import 'catalogue_topics.dart';
import 'library_controller.dart';
import 'library_models.dart';
import 'organizer_card.dart';
import 'olympiad_benefits.dart';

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
  final generation = AccountPrivacy.generation;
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
    if (_owner(ctrl) != owner || generation != AccountPrivacy.generation) return;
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

enum _DiscoveryMode {
  feed('Лента', Icons.view_agenda_outlined),
  swipe('Свайпы', Icons.swipe_outlined),
  catalog('Каталог', Icons.search);

  const _DiscoveryMode(this.label, this.icon);
  final String label;
  final IconData icon;
}

enum _OlympiadGoal {
  any('Любая цель'),
  admission('Поступление'),
  interest('Для интереса'),
  prizes('Призы');

  const _OlympiadGoal(this.label);
  final String label;
}

class _PicksState extends State<_Picks> {
  late final load = (_catalogue(), _read(widget.owner)).wait;

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: load,
    builder: (context, state) {
      if (state.hasError) {
        return const ListTile(title: Text('Не удалось загрузить каталог'));
      }
      if (!state.hasData) return const LinearProgressIndicator();
      final (sources, preferences) = state.requireData;
      final ctrl = widget.ctrl;
      final results = ctrl.olympiads.buildUnifiedResults();
      final ranked = rankOrganizers(
        sources,
        preferences,
        grade: PracticeGrade.profile(ctrl.activeChild?.className),
        history: {for (final r in results) r.subject.trim().toLowerCase()},
        awards: {
          for (final r in results)
            if (r.isHighAward) r.subject.trim().toLowerCase(),
        },
      );
      final known = ranked.map((r) => r.source.id).toSet();
      final entries = [
        ...ranked,
        for (final source in sources)
          if (!known.contains(source.id))
            (source: source, score: 0, reasons: <String>[]),
      ];
      final matches = ranked.length;
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      return Card(
        color: colors.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.explore_outlined,
                    color: colors.onPrimaryContainer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Найти олимпиаду',
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: colors.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Настроить интересы',
                    onPressed: () =>
                        editRecommendationPreferences(context, ctrl),
                    icon: const Icon(Icons.tune),
                    color: colors.onPrimaryContainer,
                  ),
                ],
              ),
              Text(
                matches > 0
                    ? 'Подобрано для тебя: $matches · В каталоге: ${sources.length}'
                    : 'В каталоге: ${sources.length} · Настрой интересы для личного подбора',
                style: TextStyle(color: colors.onPrimaryContainer),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final mode in _DiscoveryMode.values)
                    FilledButton.tonalIcon(
                      icon: Icon(mode.icon, size: 18),
                      label: Text(mode.label),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              _Discovery(ctrl, widget.owner, entries, mode),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _Discovery extends StatefulWidget {
  const _Discovery(this.ctrl, this.owner, this.entries, this.initialMode);
  final AppController ctrl;
  final String owner;
  final List<Recommendation> entries;
  final _DiscoveryMode initialMode;

  @override
  State<_Discovery> createState() => _DiscoveryState();
}

class _DiscoveryState extends State<_Discovery> {
  late var mode = widget.initialMode;
  var goal = _OlympiadGoal.any;
  var query = '';
  var subject = '';
  var current = 0;
  final pages = PageController();
  final scroll = ScrollController();
  late final subjects =
      widget.entries
          .expand((r) => CatalogueTopics.subjects(r.source))
          .toSet()
          .toList()
        ..sort();

  @override
  void dispose() {
    pages.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _update(VoidCallback change) {
    if (pages.hasClients) pages.jumpToPage(0);
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {
      change();
      current = 0;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Подбор олимпиад'),
      actions: [
        IconButton(
          tooltip: 'Льготы, уровни и награды',
          icon: const Icon(Icons.info_outline),
          onPressed: () => showOlympiadBenefits(context),
        ),
      ],
    ),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: widget.ctrl,
        builder: (context, _) {
          if (_owner(widget.ctrl) != widget.owner) {
            return const Center(child: Text('Профиль изменился'));
          }
          final entries = widget.entries.where((r) {
            final source = r.source;
            if (subject.isNotEmpty &&
                !CatalogueTopics.subjects(source).contains(subject))
              return false;
            final searchable = '${source.title} ${source.subjects}'
                .toLowerCase()
                .replaceAll('ё', 'е');
            return query.split(RegExp(r'\s+')).every(searchable.contains) &&
                (goal != _OlympiadGoal.admission ||
                    source.id == 'vsosh' || source.id.startsWith('rsosh-2026-'));
          }).toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final option in _DiscoveryMode.values)
                          ChoiceChip(
                            label: Text(option.label),
                            avatar: Icon(option.icon, size: 18),
                            selected: mode == option,
                            onSelected: (_) => _update(() {
                              if (option != _DiscoveryMode.catalog) query = '';
                              mode = option;
                            }),
                          ),
                      ],
                    ),
                    if (mode == _DiscoveryMode.catalog) ...[
                      const SizedBox(height: 6),
                      TextField(
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          labelText: 'Название или предмет',
                        ),
                        onChanged: (value) => _update(
                          () => query = value.trim().toLowerCase().replaceAll(
                            'ё',
                            'е',
                          ),
                        ),
                      ),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            value: subject,
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('Все предметы'),
                              ),
                              for (final name in subjects)
                                DropdownMenuItem(
                                  value: name,
                                  child: Text(
                                    name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (value) =>
                                _update(() => subject = value ?? ''),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButton<_OlympiadGoal>(
                            isExpanded: true,
                            value: goal,
                            items: [
                              for (final option in _OlympiadGoal.values)
                                DropdownMenuItem(
                                  value: option,
                                  child: Text(option.label),
                                ),
                            ],
                            onChanged: (value) => _update(
                              () => goal = value ?? _OlympiadGoal.any,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (goal == _OlympiadGoal.prizes)
                      TextButton(
                        onPressed: () => showOlympiadBenefits(context),
                        child: const Text('Как проверить денежные призы'),
                      ),
                    if (goal == _OlympiadGoal.interest)
                      const Text(
                        'Выбери любимый предмет. В карточке можно открыть задания и условия участия.',
                      ),
                    Text(
                      'Найдено: ${entries.length}',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: entries.isEmpty
                    ? const Center(
                        child: Text('Попробуй другой предмет или запрос'),
                      )
                    : mode == _DiscoveryMode.swipe
                    ? Column(
                        children: [
                          Expanded(
                            child: PageView.builder(
                              controller: pages,
                              itemCount: entries.length,
                              onPageChanged: (index) =>
                                  setState(() => current = index),
                              itemBuilder: (_, index) => SingleChildScrollView(
                                padding: const EdgeInsets.all(16),
                                child: _card(entries[index], featured: true),
                              ),
                            ),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton(
                                tooltip: 'Предыдущая олимпиада',
                                onPressed: current > 0
                                    ? () => pages.previousPage(
                                        duration: const Duration(
                                          milliseconds: 220,
                                        ),
                                        curve: Curves.easeOut,
                                      )
                                    : null,
                                icon: const Icon(Icons.chevron_left),
                              ),
                              Text('${current + 1} из ${entries.length}'),
                              IconButton(
                                tooltip: 'Следующая олимпиада',
                                onPressed: current + 1 < entries.length
                                    ? () => pages.nextPage(
                                        duration: const Duration(
                                          milliseconds: 220,
                                        ),
                                        curve: Curves.easeOut,
                                      )
                                    : null,
                                icon: const Icon(Icons.chevron_right),
                              ),
                            ],
                          ),
                        ],
                      )
                    : ListView.builder(
                        controller: scroll,
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                        itemCount: entries.length,
                        itemBuilder: (_, i) => _card(
                          entries[i],
                          compact: mode == _DiscoveryMode.catalog,
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    ),
  );

  Widget _card(
    Recommendation item, {
    bool compact = false,
    bool featured = false,
  }) {
    final source = item.source;
    final levels = source.profileLevels.values.toSet().toList()..sort();
    final details = [
      if (source.subjects.isNotEmpty) source.subjects,
      if (levels.isNotEmpty) 'Уровни по профилям: ${levels.join(', ')}',
      if (!compact) ...item.reasons,
    ];
    void open() => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _Detail(widget.ctrl, widget.owner, source.id),
      ),
    );
    final info = Text(
      details.join('\n'),
      maxLines: featured ? null : 4,
      overflow: featured ? null : TextOverflow.ellipsis,
    );
    if (compact) {
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        title: Text(source.title),
        subtitle: details.isEmpty ? null : info,
        trailing: const Icon(Icons.chevron_right),
        onTap: open,
      );
    }
    final theme = Theme.of(context);
    return Card(
      color: featured
          ? theme.colorScheme.secondaryContainer
          : theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (featured) ...[
              Icon(
                Icons.emoji_events_outlined,
                size: 40,
                color: theme.colorScheme.secondary,
              ),
              const SizedBox(height: 12),
            ],
            Text(
              source.title,
              style: featured
                  ? theme.textTheme.headlineSmall
                  : theme.textTheme.titleMedium,
            ),
            if (details.isNotEmpty) ...[const SizedBox(height: 8), info],
            const SizedBox(height: 8),
            FilledButton.tonal(onPressed: open, child: const Text('Подробнее')),
          ],
        ),
      ),
    );
  }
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
                            if (source.profileLevels.isNotEmpty)
                              TextButton.icon(
                                icon: const Icon(Icons.info_outline),
                                label: const Text('Льготы и уровни'),
                                onPressed: () => showOlympiadBenefits(context,
                                  profileLevels: source.profileLevels),
                              ),
                            OrganizerCard(library, source,
                                initiallyExpanded: true)
                          ]);
                    });
              })));
}
