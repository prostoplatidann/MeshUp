import 'package:flutter/foundation.dart';
import 'scenarios/scenarios.dart';
import 'progress_store.dart';

enum FrogPhase { hidden, offer, step, notes, farewell }

class FrogController extends ChangeNotifier {
  FrogController(this.store, this.version);
  final FrogProgressStore store;
  final String version;
  GuideHistory? history;
  FrogPhase phase = FrogPhase.hidden;
  GuideTour tour = tours['intro']!;
  int index = 0, _epoch = 0;
  bool closing = false;
  String notes = '', offerText = '';
  GuideStep get step => tour.steps[index];
  bool get busy => phase != FrogPhase.hidden;
  bool _live(int epoch) => !closing && epoch == _epoch;
  Future<void> automatic({required Future<String> Function() readNotes}) async {
    if (store.demo || busy) return;
    final epoch = ++_epoch;
    final h = await store.load();
    if (!_live(epoch) || busy) return;
    history = h;
    final oldVersion = h.version;
    if (!h.offered.contains('intro') &&
        !h.done.contains('intro') &&
        !h.declined.contains('intro')) {
      _offer('intro', 'Привет! Показать, что здесь есть?');
      return;
    }
    if (oldVersion == version || oldVersion.isEmpty) return;
    h.version = version;
    h.seenVersions.add(version);
    store.save(h);
    final id = versionTours[version];
    if (id != null && !h.offered.contains(id)) {
      _offer(id, 'Появилось кое-что новое. Показать?');
      return;
    }
    final content = await readNotes();
    if (!_live(epoch) || content.isEmpty || busy) return;
    notes = content;
    offerText = 'Что нового в версии $version?';
    phase = FrogPhase.offer;
    notifyListeners();
  }

  void _offer(String id, String text) {
    tour = tours[id]!;
    index = 0;
    notes = '';
    offerText = text;
    history!.offered.add(id);
    history!.version = version;
    history!.seenVersions.add(version);
    store.save(history!);
    phase = FrogPhase.offer;
    notifyListeners();
  }

  Future<void> manual(String id, {bool resume = false}) async {
    final epoch = ++_epoch;
    final h = await store.load();
    if (!_live(epoch)) return;
    history = h;
    final pick = resume ? h.active : id;
    tour = tours[pick] ?? tours['intro']!;
    final saved = resume ? tour.steps.indexWhere((s) => s.id == h.step) : -1;
    index = saved < 0 ? 0 : saved;
    notes = '';
    _start();
  }

  void accept() {
    if (phase != FrogPhase.offer) return;
    if (notes.isNotEmpty) {
      phase = FrogPhase.notes;
      notifyListeners();
      return;
    }
    index = 0;
    _start();
  }

  void _start() {
    final h = history!;
    h.version = version;
    h.seenVersions.add(version);
    h.offered.add(tour.id);
    h.declined.remove(tour.id);
    phase = FrogPhase.step;
    _checkpoint();
    notifyListeners();
  }

  void _checkpoint() {
    history!
      ..active = tour.id
      ..step = step.id;
    store.save(history!);
  }

  void advance() {
    if (phase != FrogPhase.step) return;
    if (index + 1 >= tour.steps.length) {
      final h = history!;
      h.done.add(tour.id);
      h.active = '';
      h.step = '';
      store.save(h);
      phase = FrogPhase.farewell;
    } else {
      index++;
      _checkpoint();
    }
    notifyListeners();
  }

  void action(String event) {
    if (phase != FrogPhase.step) return;
    if (step.event == event) {
      advance();
      return;
    }
    // An unsolicited tab change is the user's choice. Preserve the last step, don't chase them.
    if (event.startsWith('navigation.')) pause();
  }

  void decline() {
    if (!busy) return;
    if (notes.isEmpty) {
      final h = history!;
      h.declined.add(tour.id);
      h.active = '';
      h.step = '';
      store.save(h);
    }
    pause();
  }

  void pause() {
    _epoch++;
    if (phase != FrogPhase.hidden) {
      phase = FrogPhase.hidden;
      notifyListeners();
    }
  }

  Future<void> reset() async {
    final e = ++_epoch;
    final h = await store.load();
    if (!_live(e)) return;
    h.seenVersions.clear();
    h.done.clear();
    h.declined.clear();
    h.offered.clear();
    h.version = '';
    h.active = '';
    h.step = '';
    history = h;
    store.save(h);
    pause();
  }

  @override
  void dispose() {
    closing = true;
    _epoch++;
    super.dispose();
  }
}
