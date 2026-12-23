import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/services/account_privacy.dart';
import 'library_models.dart';
import 'public_source_client.dart';

/// One instance per open pupil library. Only subscriptions trigger feed sync on
/// entry; viewing the catalogue never fans out requests to every organizer.
class LibraryController extends ChangeNotifier {
  final String owner;
  final PublicSourceClient publicClient;
  final Future<String> Function() asset;
  LibraryController(this.owner,
      {PublicSourceClient? client, Future<String> Function()? asset})
      : publicClient = client ?? PublicSourceClient(),
        asset = asset ?? _loadAsset;
  static const assetPath = 'assets/olympiads/organizers.json';
  static Future<String> _loadAsset() => rootBundle.loadString(assetPath);
  String get _key => 'meshup.publicOlympiads.v1.$owner';
  late SharedPreferences _prefs;
  String season = '';
  final int _generation = AccountPrivacy.generation;
  bool ready = false, _disposed = false;
  bool get _alive => !_disposed && _generation == AccountPrivacy.generation;
  final sources = <String, Organizer>{},
      favorites = <String>{},
      following = <String>{},
      extraPages = <String, List<SourcePage>>{};
  final cache = <String, PageSnapshot>{}, errors = <String, String>{};
  final _jobs = <String, Future<void>>{};
  List<SourcePage> pages(Organizer s) => {
        for (final p in [...s.pages, ...?extraPages[s.id]]) p.key: p
      }.values.toList();
  String _pageKey(Organizer s, SourcePage p) => '${s.id}|${p.key}';
  bool busy(Organizer s) => _jobs.containsKey(s.id);
  PageSnapshot? snapshot(Organizer s, SourcePage p) => cache[_pageKey(s, p)];
  String? error(Organizer s, SourcePage p) => errors[_pageKey(s, p)];

  Future<void> init() async {
    final data = jsonDecode(await asset()) as Map;
    season = '${data['season']}';
    for (final s in (data['entries'] as List).map(Organizer.parse).nonNulls) {
      sources[s.id] = s;
    }
    _prefs = await SharedPreferences.getInstance();
    if (!_alive) return;
    Map read(String key) {
      try {
        return jsonDecode(_prefs.getString(key) ?? '{}') as Map;
      } catch (_) {
        return {};
      }
    }

    final state = read(_key);
    for (final s in (state['own'] is List ? state['own'] as List : const [])
        .map(Organizer.parse)
        .nonNulls
        .where((s) => s.personal)
        .take(50)) {
      sources[s.id] = s;
    }
    if (state['favorites'] is List)
      favorites.addAll((state['favorites'] as List)
          .whereType<String>()
          .where(sources.containsKey));
    if (state['following'] is List)
      following.addAll((state['following'] as List)
          .whereType<String>()
          .where(sources.containsKey));
    if (state['pages'] is Map) {
      for (final e in (state['pages'] as Map).entries) {
        if (sources.containsKey(e.key) && e.value is List)
          extraPages[e.key as String] =
              (e.value as List).map(SourcePage.parse).nonNulls.take(6).toList();
      }
    }
    for (final s in sources.values) {
      final saved = read('$_key.cache.${s.id}');
      for (final p in pages(s)) {
        final item = PageSnapshot.parse(saved[p.key]);
        if (item != null) cache[_pageKey(s, p)] = item;
      }
    }
    ready = true;
    notifyListeners();
    unawaited(refreshFollowing());
  }

  Future<void> _save() async {
    if (!_alive) return;
    notifyListeners();
    await _prefs.setString(
        _key,
        jsonEncode({
          'favorites': favorites.toList(),
          'following': following.toList(),
          'own': sources.values
              .where((s) => s.personal)
              .map((s) => s.toJson())
              .toList(),
          'pages': extraPages
              .map((id, l) => MapEntry(id, l.map((p) => p.toJson()).toList()))
        }));
  }

  Future<void> favorite(Organizer s, bool value) async {
    if (!ready || !_alive || !sources.containsKey(s.id)) return;
    if (value) {
      favorites.add(s.id);
    } else {
      favorites.remove(s.id);
    }
    await _save(); // bookmarking never fetches or subscribes
  }

  Future<void> follow(Organizer s, bool value) async {
    if (value) {
      following.add(s.id);
    } else {
      following.remove(s.id);
    }
    await _save();
    if (value && _alive) await refresh(s);
  }

  Future<void> saveOwn(Organizer s) async {
    if (!_alive ||
        !s.personal ||
        !sources.containsKey(s.id) &&
            sources.values.where((e) => e.personal).length >= 50) return;
    sources[s.id] = s;
    following.add(s.id);
    await _save();
    await refresh(s, force: true);
  }

  Future<void> setExtra(Organizer s, List<SourcePage> extra) async {
    extraPages[s.id] = extra;
    await _save();
    await refresh(s, force: true);
  }

  Future<void> removeOwn(Organizer s) async {
    if (!s.personal) return;
    sources.remove(s.id);
    favorites.remove(s.id);
    following.remove(s.id);
    extraPages.remove(s.id);
    cache.removeWhere((k, _) => k.startsWith('${s.id}|'));
    errors.removeWhere((k, _) => k.startsWith('${s.id}|'));
    await _save();
    await _prefs.remove('$_key.cache.${s.id}');
  }

  Future<void> refreshFollowing({bool force = false}) async {
    final list = following.map((id) => sources[id]).nonNulls.toList();
    for (var i = 0; _alive && i < list.length; i += 3) {
      await Future.wait(
          list.skip(i).take(3).map((s) => refresh(s, force: force)));
    }
  }

  Future<void> refresh(Organizer s, {bool force = false}) async {
    if (!_alive || sources[s.id] != s) return;
    final existing = _jobs[s.id];
    if (existing != null) {
      await existing;
      if (force && _alive) await refresh(s);
      return;
    }
    final selected = pages(s).where((p) {
      final at = snapshot(s, p)?.checked;
      return force ||
          at == null ||
          error(s, p) != null ||
          DateTime.now().difference(at) > const Duration(hours: 2);
    }).toList();
    if (selected.isEmpty) return;
    Future<void> sync() async {
      for (final p in selected) {
        if (!_alive || sources[s.id] != s) return;
        final key = _pageKey(s, p);
        try {
          final rows = await publicClient.load(p);
          if (!_alive ||
              sources[s.id] != s ||
              !pages(s).any((e) => e.key == p.key)) return;
          if (rows.isEmpty && (cache[key]?.entries.isNotEmpty ?? false))
            throw const FormatException(
                'На странице больше не видны публикации');
          cache[key] = PageSnapshot(DateTime.now(), rows);
          errors.remove(key);
        } catch (e) {
          if (_alive)
            errors[key] = e is FormatException && e.source == null
                ? 'Не удалось прочитать источник. Проверьте страницу у организатора.'
                : 'Источник недоступен. Повторите позже.';
        }
      }
      if (_alive && sources[s.id] == s)
        await _prefs.setString(
            '$_key.cache.${s.id}',
            jsonEncode({
              for (final p in pages(s))
                if (snapshot(s, p) != null) p.key: snapshot(s, p)!.toJson()
            }));
    }

    final job = sync().whenComplete(() {
      _jobs.remove(s.id);
      if (_alive) notifyListeners();
    });
    _jobs[s.id] = job;
    notifyListeners();
    await job;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
