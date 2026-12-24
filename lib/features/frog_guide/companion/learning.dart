import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/models/frog_presence.dart';
import '../../../state/app_controller.dart';
import '../../local_reader/reader_store.dart';

class FrogLearningPage extends StatefulWidget {
  const FrogLearningPage({super.key, required this.ctrl});
  final AppController ctrl;
  @override
  State<FrogLearningPage> createState() => _Learning();
}

class _Learning extends State<FrogLearningPage> with WidgetsBindingObserver {
  final search = TextEditingController();
  late final String? owner = readerOwnerForSession(widget.ctrl.session);
  bool foreground = true;
  var alternative = 0;
  late final Future<List<({String title, String subjects, Uri site})>> list =
      _organizers();
  static const materials =
      <({String subject, String title, String description, String url})>[
    (
      subject: 'Программирование',
      title: 'Python: черепашья графика',
      description:
          'Нарисуй квадрат, затем придумай, как изменить одну строку для треугольника.',
      url: 'https://docs.python.org/3/library/turtle.html'
    ),
    (
      subject: 'Физика',
      title: 'PhET: симуляции',
      description:
          'Меняй по одному параметру и до запуска запиши, что должно произойти.',
      url: 'https://phet.colorado.edu/ru/simulations/filter'
    ),
    (
      subject: 'Астрономия',
      title: 'NASA Space Place',
      description:
          'Материалы NASA на английском. Попробуй изобразить на бумаге движение фаз Луны.',
      url: 'https://spaceplace.nasa.gov/'
    ),
    (
      subject: 'Математика',
      title: 'GeoGebra: интерактивные материалы',
      description:
          'Построй две прямые и проверь, что изменится, если передвинуть только одну точку.',
      url: 'https://www.geogebra.org/materials'
    ),
  ];
  static Future<List<({String title, String subjects, Uri site})>>
      _organizers() async {
    final raw = jsonDecode(
        await rootBundle.loadString('assets/olympiads/organizers.json')) as Map;
    final out = <({String title, String subjects, Uri site})>[];
    for (final v in (raw['entries'] as List).whereType<Map>()) {
      final first = (v['sites'] as List)
          .whereType<String>()
          .map(Uri.tryParse)
          .whereType<Uri>()
          .where((u) =>
              u.scheme == 'https' &&
              u.host.isNotEmpty &&
              u.userInfo.isEmpty &&
              !u.hasPort)
          .firstOrNull;
      if (first != null && v['title'] is String && v['subjects'] is String)
        out.add((
          title: v['title'] as String,
          subjects: v['subjects'] as String,
          site: first
        ));
    }
    return out;
  }

  bool get valid =>
      mounted &&
      foreground &&
      owner != null &&
      owner == readerOwnerForSession(widget.ctrl.session) &&
      !widget.ctrl.isAppLocked &&
      widget.ctrl.signOut == SignOutState.idle &&
      widget.ctrl.settings.frogPresence == FrogPresence.companion;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.ctrl.addListener(update);
  }

  void update() {
    if (mounted) {
      if (!valid) search.clear();
      setState(() {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    foreground = s == AppLifecycleState.resumed;
    update();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.ctrl.removeListener(update);
    search.dispose();
    super.dispose();
  }

  Future<void> external(Uri site) async {
    if (!valid || site.scheme != 'https') return;
    final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: const Text('Открыть источник?'),
                content: Text('В браузере откроется ' +
                    site.host +
                    '. МЭШап не передаёт туда историю, оценки или поисковый запрос.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Отмена')),
                  TextButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Открыть'))
                ]));
    if (yes == true && valid)
      await launchUrl(site, mode: LaunchMode.externalApplication);
  }

  String onlyDate(String value) {
    final dt = DateTime.tryParse(value);
    return dt == null
        ? 'не указано'
        : dt.day.toString().padLeft(2, '0') +
            '.' +
            dt.month.toString().padLeft(2, '0') +
            '.' +
            dt.year.toString();
  }

  @override
  Widget build(BuildContext context) {
    final item = materials[alternative % materials.length],
        snap = widget.ctrl.olympiads;
    return Scaffold(
        appBar: AppBar(title: const Text('Куда углубиться')),
        body: !valid
            ? const Center(child: Text('Раздел закрыт'))
            : ListView(padding: const EdgeInsets.all(16), children: [
                Text(item.subject,
                    style: Theme.of(context).textTheme.labelLarge),
                Text(item.title, style: Theme.of(context).textTheme.titleLarge),
                Text(item.description),
                Wrap(children: [
                  TextButton(
                      onPressed: () => external(Uri.parse(item.url)),
                      child: const Text('Открыть материал')),
                  TextButton(
                      onPressed: () => setState(() => alternative++),
                      child: const Text('Что-нибудь ещё'))
                ]),
                const Divider(),
                Text('Олимпиады',
                    style: Theme.of(context).textTheme.titleLarge),
                const Text(
                    'Поиск среди названий и предметов на этом устройстве. Статический список организаторов не подтверждает, что регистрация открыта.'),
                TextField(
                    controller: search,
                    onChanged: (_) => setState(() {}),
                    maxLength: 90,
                    decoration: const InputDecoration(
                        labelText: 'Предмет или название')),
                FutureBuilder(
                    future: list,
                    builder: (c, ss) {
                      final q = search.text.trim().toLowerCase();
                      final hits = (ss.data ?? [])
                          .where((v) => (v.title + ' ' + v.subjects)
                              .toLowerCase()
                              .contains(q))
                          .toList();
                      if (ss.connectionState != ConnectionState.done)
                        return const LinearProgressIndicator();
                      if (hits.isEmpty)
                        return const Text(
                            'Ничего не найдено. Ни название, ни даты мы не будем угадывать.');
                      return Column(children: [
                        for (final v in hits
                            .skip(q.isEmpty ? alternative % hits.length : 0)
                            .take(4))
                          Builder(builder: (c) {
                            // No fuzzy cross-linking: exact official local catalogue title only.
                            final live = snap.catalogContests.where((x) =>
                                x.contestName.toLowerCase().trim() ==
                                v.title.toLowerCase().trim());
                            final card = live.length == 1 ? live.single : null;
                            final grades = card?.parallelIds
                                    .map(snap.dictionaries.parallelLabel)
                                    .where((s) => s.isNotEmpty)
                                    .join(', ') ??
                                '';
                            return Card(
                                child: ListTile(
                                    title: Text(v.title),
                                    subtitle: Text(v.subjects +
                                        '\n' +
                                        (card == null
                                            ? 'Сроки и классы: не подтверждены. Смотри положение организатора.'
                                            : 'Проведение: ' +
                                                onlyDate(card.startAt) +
                                                ' – ' +
                                                onlyDate(card.finishAt) +
                                                '. Это не срок регистрации.\nКлассы: ' +
                                                (grades.isEmpty
                                                    ? 'не указаны'
                                                    : grades)) +
                                        '\nОбновление данных о проведении: ' +
                                        (card == null || snap.syncedAtMs <= 0
                                            ? 'неизвестно'
                                            : onlyDate(DateTime
                                                    .fromMillisecondsSinceEpoch(
                                                        snap.syncedAtMs)
                                                .toIso8601String())) +
                                        '\n' +
                                        v.site.host),
                                    trailing: const Icon(Icons.open_in_new),
                                    onTap: () => external(v.site)));
                          })
                      ]);
                    }),
              ]));
  }
}
