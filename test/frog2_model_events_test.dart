import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:meshup_app/features/frog_guide/companion/brain.dart';
import 'package:meshup_app/features/frog_guide/companion/knowledge.dart';
import 'package:meshup_app/features/frog_guide/companion/models.dart';
import 'package:meshup_app/features/frog_guide/companion/event_bus.dart';
import 'package:meshup_app/features/frog_guide/companion/events.dart';
import 'package:meshup_app/core/models/frog_presence.dart';
import 'package:meshup_app/features/book_catalog/verified_russian.dart';
import 'book_catalog_http_test.dart' as http;

class _Client extends http.FakeClient {
  _Client(super.response);
  @override
  set autoUncompress(bool value) {}
  @override
  set connectionTimeout(Duration? value) {}
}

class _RangeHeaders extends http.FakeHeaders {
  _RangeHeaders(this.range);
  final String range;
  @override
  String? value(String name) =>
      name.toLowerCase() == 'content-range' ? range : null;
}

class _Range extends http.FakeResponse {
  _Range(List<int> bytes, String range)
      : _h = _RangeHeaders(range),
        super(bytes, statusCode: 206);
  final _RangeHeaders _h;
  @override
  http.FakeHeaders get headers => _h;
}

Uint8List b(String v) => Uint8List.fromList(utf8.encode(v));
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final msg = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final owner = 'a' * 64;
  tearDown(() => msg.setMockMethodCallHandler(frogModelChannel, null));
  test(
      'Actual pilot failure: structurally valid but echoed Russian responses are rejected; a small verifiable physics topic uses knowledge',
      () {
    const persona = FrogPersonality();
    expect(
        persona.nonEcho('Что делать после неудачной контрольной?',
            'Что делать после неудачной контрольной!'),
        false);
    expect(persona.nonEcho('Какую книгу выбрать?', 'Честно.'), false);
    expect(
        persona.nonEcho('Какую книгу выбрать?', 'Начни с интересующей темы.'),
        true);
    expect(
        FrogKnowledge.known('Почему при резкой остановке рюкзак падает вперёд?')
            ?.term,
        'инерц');
  });
  test(
      'Resume checks HTTP range before appending, rehashes the full installed file; server ignoring range restarts safely',
      () async {
    SharedPreferences.setMockInitialValues({});
    final dir = await Directory.systemTemp.createTemp('frog-verified-range');
    addTearDown(() => dir.delete(recursive: true));
    final payload = b('GGUF synthetic bytes, not neural weights'), cut = 7;
    final spec = FrogModelSpec(
        'test',
        'tiny',
        payload.length,
        2,
        sha256.convert(payload).toString(),
        Uri.parse('https://huggingface.co/Qwen/pinned.gguf'),
        'test');
    msg.setMockMethodCallHandler(
        frogModelChannel,
        (c) async => c.method == 'info'
            ? {
                'directory': dir.path,
                'supported': true,
                'low': false,
                'freeRam': 2 * 1024 * 1024 * 1024,
                'freeDisk': 2 * 1024 * 1024 * 1024
              }
            : null);
    final part = File(dir.path + '/test.gguf.part'),
        finalFile = File(dir.path + '/test.gguf');
    late http.FakeResponse reply;
    late _Client current;
    final m = FrogModelManager(
        manifest: () async => [spec],
        newClient: () => current = _Client(reply));
    addTearDown(m.dispose);
    await part.writeAsBytes(payload.sublist(0, cut));
    reply = _Range(payload.sublist(cut), 'bytes 8-10/11');
    await m.download(spec);
    expect(m.complete, isEmpty);
    expect(part.readAsBytesSync(), payload.sublist(0, cut));
    expect(finalFile.existsSync(), false);
    reply = _Range(
        payload.sublist(cut),
        'bytes ' +
            cut.toString() +
            '-' +
            (payload.length - 1).toString() +
            '/' +
            payload.length.toString());
    await m.download(spec);
    expect(m.complete, {'test'});
    expect(finalFile.readAsBytesSync(), payload);
    expect(current.request.headers.recorded['Range'], 'bytes=7-');
    await m.remove(spec);
    await part.writeAsBytes(payload.sublist(0, cut));
    reply = http.FakeResponse(payload);
    await m.download(spec);
    expect(finalFile.readAsBytesSync(), payload,
        reason: 'support HTTP 200 on resume without duplicating prefix');
    expect(part.existsSync(), false);
  });
  test(
      'Bundled signed-APK manifest; only 3 pinned public data files; changed bytes or low RAM are never accepted as complete',
      () async {
    final catalog = await FrogModelSpec.verified();
    expect(catalog.map((v) => v.id), ['q06', 'q17', 'q4']);
    for (final v in catalog) {
      expect(v.sha, matches(RegExp('^[a-f0-9]{64}' + r'$')));
      expect(v.source.scheme, 'https');
      expect(v.source.path, endsWith('.gguf'));
      expect(FrogModelManager.allowedHost(v.source), isTrue);
      expect(FrogModelManager.room(v, v.bytes + 200 * 1048576, 0, false, 0),
          isFalse);
    }
    expect(
        FrogModelManager.allowedHost(
            Uri.parse('https://huggingface.co.example.net/x')),
        false);
    expect(FrogModelManager.allowedHost(Uri.parse('http://huggingface.co/x')),
        false);
  });
  test(
      'Actual manager with tiny deterministic byte stream: atomic verified install, enable, delete, bad hash removed and low-memory fail closed',
      () async {
    SharedPreferences.setMockInitialValues({});
    final dir = await Directory.systemTemp.createTemp('frog-mdl');
    addTearDown(() => dir.delete(recursive: true));
    bool low = false;
    var requests = 0;
    final payload = b('GGUF-fixture-for-file-integrity-not-a-neural-network'),
        url = Uri.parse('https://huggingface.co/Qwen/pinned.gguf');
    final spec = FrogModelSpec('test', 'tiny fixture', payload.length, 2,
        sha256.convert(payload).toString(), url, 'test');
    final bad = FrogModelSpec(
        'bad', 'wrong hash', payload.length, 2, '0' * 64, url, 'test');
    msg.setMockMethodCallHandler(
        frogModelChannel,
        (c) async => c.method == 'info'
            ? {
                'directory': dir.path,
                'supported': true,
                'low': low,
                'freeRam': 2 * 1024 * 1024 * 1024,
                'freeDisk': 2 * 1024 * 1024 * 1024
              }
            : null);
    final m = FrogModelManager(
        manifest: () async => [spec, bad],
        newClient: () {
          requests++;
          return _Client(http.FakeResponse(payload));
        });
    addTearDown(m.dispose);
    await m.download(spec);
    expect(m.complete, {spec.id});
    expect(File(dir.path + '/test.gguf').readAsBytesSync(), payload);
    expect(File(dir.path + '/test.gguf.part').existsSync(), false);
    await m.select(spec.id);
    expect(m.selected, 'test');
    await m.remove(spec);
    expect(m.complete, isEmpty);
    expect(m.selected, isNull);
    await m.download(bad);
    expect(m.complete, isEmpty);
    expect(File(dir.path + '/bad.gguf.part').existsSync(), false);
    expect(m.notice, contains('хеш'));
    low = true;
    await m.download(spec);
    expect(requests, 2);
    expect(m.notice, contains('недостаточно'));
    final injected = FrogModelSpec(
        'other', 'unapproved', payload.length, 0, spec.sha, url, '');
    await m.download(injected);
    expect(requests, 2);
    expect(m.notice, contains('манифест'));
  });
  test(
      'Only explicit text enters the bounded worker; invalid JSON, coordinates, links and withdrawn owner all fail closed',
      () async {
    SharedPreferences.setMockInitialValues({'frog.verified_model.v1': 'q17'});
    List<MethodCall> calls = [];
    var raw =
        '{"line":"Разберём одну задачу.","emotion":"kind","action":"nod"}';
    Completer<Uint8List>? late;
    bool current = true;
    msg.setMockMethodCallHandler(frogModelChannel, (c) async {
      calls.add(c);
      if (c.method == 'memoryGet') return ['Наука'];
      if (c.method == 'answer') return late?.future ?? b(raw);
      return null;
    });
    final brain = const FrogBrain();
    var v = await brain.answer('Подскажи план', owner, () => current);
    expect(v!.generated, true);
    final native = calls.firstWhere((v) => v.method == 'answer');
    expect(
        (native.arguments as Map).keys.toSet(), {'owner', 'model', 'message'});
    expect(native.arguments['message'], 'Подскажи план');
    raw = '{"line":"www.example.org","emotion":"kind","action":"nod","x":42}';
    v = await brain.answer(
        'Безымянное безобидное сообщение', owner, () => current);
    expect(v!.generated, false);
    expect(v.intent.line, contains('офлайн-подборке'));
    expect(calls.where((c) => c.method == 'answer').length, 2,
        reason: 'invalid worker JSON was actually rejected');
    v = await brain.answer('дроби', owner, () => current);
    expect(v!.generated, false);
    expect(v.intent.line, contains('Знаменатель'));
    expect(calls.where((c) => c.method == 'answer').length, 2,
        reason: 'a verified topic uses authoritative local material');
    raw =
        '{"line":"Ещё одна тема для обсуждения?","emotion":"calm","action":"nod"}';
    v = await brain.answer(
        'Ещё одна тема для обсуждения?', owner, () => current);
    expect(v!.generated, false,
        reason:
            'echoed, otherwise valid Russian JSON must not look like a model answer');
    final n = calls.where((v) => v.method == 'answer').length;
    v = await brain.answer('Какой срок олимпиады?', owner, () => current);
    expect(v!.generated, false);
    expect(calls.where((c) => c.method == 'answer').length, n);
    late = Completer<Uint8List>();
    final future = brain.answer('ещё вопрос', owner, () => current);
    while (calls.where((c) => c.method == 'answer').length == n) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    current = false;
    late.complete(
        b('{"line":"Не показывать","emotion":"calm","action":"rest"}'));
    expect(await future, isNull);
    expect(
        FrogIntent.parse(
            {'line': 'текст', 'emotion': 'calm', 'action': 'execute'}),
        isNull);
    expect(
        FrogIntent.parse({
          'line': 'https://example.org',
          'emotion': 'calm',
          'action': 'rest'
        }),
        isNull);
  });
  test(
      'Coarse observations respect grade category, modality, same owner only and independent section bits',
      () {
    const bus = FrogEventBus();
    FrogLifeOptions o = const FrogLifeOptions();
    bool allows(FrogCue c) => bus.accepts((place: FrogPlace.grades, cue: c), o);
    expect(allows(FrogCue.gradeDetailJoy), true);
    o = o.copyWith(openMarks: false);
    expect(allows(FrogCue.gradeDetailJoy), false);
    expect(allows(FrogCue.gradeJoy), true);
    o = o.copyWith(openMarks: true, gradeValues: 1 << 2);
    expect(allows(FrogCue.gradeDetailJoy), false);
    expect(allows(FrogCue.gradeDetailSupport), true);
    o = o.withFeature('grades', 'events', false);
    expect(allows(FrogCue.gradeDetailSupport), false);
    expect(o.eventsAllowed('schedule'), true);
    o = o
        .withFeature('reader', 'jumps', false)
        .withFeature('homework', 'presence', false);
    expect(o.jumpsAllowed('reader'), false);
    expect(o.presenceAllowed('homework'), false);
    expect(FrogLifeOptions.decode(o.toJson()), o);
    final d = FrogDeltaTracker();
    expect(d.grades(1, {2: 4}, {7: 3.2}), isNull);
    expect(d.grades(1, {2: 5}, {7: 3.4}), FrogCue.gradeChanged);
    expect(d.grades(2, {2: 1}, {7: 1}), isNull);
    expect(d.grades(2, {2: 1}, {7: 1.6}), FrogCue.performanceImproved);
    expect(d.homework(2, {2}, assignedToday: {2}), isNull);
    expect(d.homework(2, {2, 3}, assignedToday: {3}), FrogCue.homeworkNew);
    expect(d.time('2026-12-24', 499, 500, 700), isNull);
    expect(d.time('2026-12-24', 500, 500, 700), FrogCue.dayStarted);
  });
  test(
      'Russian source: reject unverified author, modern edition, fragment, wrong ID or missing revision; attach actual oldid',
      () {
    Map<String, dynamic> record() => {
          'parse': <String, dynamic>{
            'pageid': 7,
            'revid': 88,
            'title': 'Синтетический пример',
            'categories': [
              {'category': 'Проза_Ивана_Сергеевича_Тургенева'},
              {'category': 'Литература_1880_года'}
            ],
            'text': '<div class="mw-parser-output">' +
                List.filled(6,
                        '<p>Синтетическая фраза для ограниченной проверки безопасного парсера.</p>')
                    .join() +
                '</div>'
          }
        };
    final valid = VerifiedRussianText.parse(
        b(jsonEncode(record())), 7, 'Синтетический пример', 'wikisource.7');
    expect(valid.provenance, contains('oldid=88'));
    expect(valid.author, 'Иван Тургенев');
    for (final row in [
      record()..['parse']['categories'] = [],
      record()..['parse']['categories'][1]['category'] = 'Литература_2007_года',
      record()..['parse']['categories'].add({'category': 'Неполный_текст'}),
      record()..['parse']['pageid'] = 9,
      record()..['parse']['revid'] = null
    ]) {
      expect(
          () => VerifiedRussianText.parse(
              b(jsonEncode(row)), 7, 'Синтетический пример', 'wikisource.7'),
          throwsA(anything));
    }
  });
}
