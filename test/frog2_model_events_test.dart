import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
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
import 'local_reader_test.dart' show FixtureController;

import 'package:meshup_app/features/frog_guide/companion/conversation.dart';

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
Map<String, Object?> engineResult({
  String code = 'ok',
  String phase = 'complete',
  Uint8List? bytes,
  bool warm = false,
}) =>
    {
      'code': code,
      'phase': phase,
      'answer': bytes,
      'warm': warm,
      'loadMs': 100,
      'contextMs': 10,
      'prefillMs': 20,
      'generateMs': 300,
      'tokens': 12,
    };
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
      persona.nonEcho(
        'Что делать после неудачной контрольной?',
        'Что делать после неудачной контрольной!',
      ),
      false,
    );
    expect(persona.nonEcho('Какую книгу выбрать?', 'Честно.'), false);
    expect(
      persona.nonEcho('Какую книгу выбрать?', 'Начни с интересующей темы.'),
      true,
    );
    expect(
      FrogKnowledge.known('Почему при резкой остановке рюкзак падает вперёд?')
          ?.term,
      'инерц',
    );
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
      'test',
    );
    msg.setMockMethodCallHandler(
      frogModelChannel,
      (c) async => c.method == 'info'
          ? {
              'directory': dir.path,
              'supported': true,
              'gemmaTermsAccepted': true,
              'low': false,
              'freeRam': 2 * 1024 * 1024 * 1024,
              'freeDisk': 2 * 1024 * 1024 * 1024,
            }
          : c.method == 'cancel'
              ? true
              : null,
    );
    final part = File(dir.path + '/test.gguf.part'),
        finalFile = File(dir.path + '/test.gguf');
    late http.FakeResponse reply;
    late _Client current;
    final m = FrogModelManager(
      manifest: () async => [spec],
      newClient: () => current = _Client(reply),
    );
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
          payload.length.toString(),
    );
    await m.download(spec);
    expect(m.complete, {'test'});
    expect(finalFile.readAsBytesSync(), payload);
    expect(current.request.headers.recorded['Range'], 'bytes=7-');
    await m.remove(spec);
    await part.writeAsBytes(payload.sublist(0, cut));
    reply = http.FakeResponse(payload);
    await m.download(spec);
    expect(
      finalFile.readAsBytesSync(),
      payload,
      reason: 'support HTTP 200 on resume without duplicating prefix',
    );
    expect(part.existsSync(), false);
  });
  test(
      'Bundled signed-APK manifest; only one pinned Gemma download plus three deletion-only Qwen entries; verify terms and host allowlist',
      () async {
    final catalog = await FrogModelSpec.verified();
    expect(catalog.map((v) => v.id), [frogRecommendedModelId]);
    expect((await FrogModelSpec.verifiedLegacy()).map((v) => v.id).toSet(),
        frogLegacyModelIds);
    expect(catalog.single.bytes, 806058400);
    expect(catalog.single.sha,
        '2f8c3d137f2496dcb4019e17a50f2974b89c1be1a742db3c80cc86f91cafeeef');
    expect(FrogModelManager.allowedGemmaHost(catalog.single.source), true);
    expect(
        FrogModelManager.allowedGemmaHost(Uri.parse(
            'https://dd20bb891979d25aebc8bec07b2b3bbc.r2.cloudflarestorage.com/x')),
        true);
    for (final bad in [
      'https://other.r2.cloudflarestorage.com/x',
      'https://registry.ollama.ai.example.net/x',
      'https://user@registry.ollama.ai/x',
      'http://registry.ollama.ai/x',
      'https://registry.ollama.ai:444/x',
      'https://huggingface.co/x'
    ]) {
      expect(FrogModelManager.allowedGemmaHost(Uri.parse(bad)), false);
    }
    expect(catalog.single.termsSha, matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(catalog.single.termsUrl?.scheme, 'https');
    expect(catalog.single.prohibitedUseUrl?.scheme, 'https');
    for (final item in [
      ('assets/GEMMA-TERMS-2026-04-01.txt', catalog.single.termsSha),
      ('assets/GEMMA-PROHIBITED-USE.txt', catalog.single.prohibitedUseSha)
    ]) {
      final data = await rootBundle.load(item.$1);
      expect(
          sha256
              .convert(data.buffer
                  .asUint8List(data.offsetInBytes, data.lengthInBytes))
              .toString(),
          item.$2);
    }
    for (final v in catalog) {
      expect(v.sha, matches(RegExp('^[a-f0-9]{64}' + r'$')));
      expect(v.source.scheme, 'https');
      expect(v.source.path, isNotEmpty);
      expect(FrogModelManager.allowedHost(v.source), isTrue);
      expect(
        FrogModelManager.room(v, v.bytes + 200 * 1048576, 0, false, 0),
        isFalse,
      );
    }
    expect(
      FrogModelManager.allowedHost(
        Uri.parse('https://huggingface.co.example.net/x'),
      ),
      false,
    );
    expect(
      FrogModelManager.allowedHost(Uri.parse('http://huggingface.co/x')),
      false,
    );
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
    final spec = FrogModelSpec(
      'test',
      'tiny fixture',
      payload.length,
      2,
      sha256.convert(payload).toString(),
      url,
      'test',
    );
    final bad = FrogModelSpec(
      'bad',
      'wrong hash',
      payload.length,
      2,
      '0' * 64,
      url,
      'test',
    );
    msg.setMockMethodCallHandler(
      frogModelChannel,
      (c) async => c.method == 'info'
          ? {
              'directory': dir.path,
              'supported': true,
              'gemmaTermsAccepted': true,
              'low': low,
              'freeRam': 2 * 1024 * 1024 * 1024,
              'freeDisk': 2 * 1024 * 1024 * 1024,
            }
          : c.method == 'cancel'
              ? true
              : null,
    );
    final m = FrogModelManager(
      manifest: () async => [spec, bad],
      newClient: () {
        requests++;
        return _Client(http.FakeResponse(payload));
      },
    );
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
      'other',
      'unapproved',
      payload.length,
      0,
      spec.sha,
      url,
      '',
    );
    await m.download(injected);
    expect(requests, 2);
    expect(m.notice, contains('манифест'));
  });
  test(
      'Only explicit text enters the bounded worker; invalid JSON, coordinates, links and withdrawn owner all fail closed',
      () async {
    SharedPreferences.setMockInitialValues(
        {frogModelPreference: frogRecommendedModelId});
    List<MethodCall> calls = [];
    var raw =
        '{"line":"Разберём одну задачу.","emotion":"kind","action":"nod"}';
    Completer<Map<String, Object?>>? late;
    bool current = true;
    msg.setMockMethodCallHandler(frogModelChannel, (c) async {
      calls.add(c);
      if (c.method == 'memoryGet') return ['Наука'];
      if (c.method == 'info') return {'gemmaTermsAccepted': true};
      if (c.method == 'answer')
        return late?.future ?? engineResult(bytes: b(raw));
      if (c.method == 'cancel') return true;
      return null;
    });
    final brain = const FrogBrain();
    var v = await brain.answer('Подскажи план', owner, () => current);
    expect(v!.generated, true);
    expect(v.code, FrogEngineCode.ok);
    expect(v.diagnostic, contains('Холодный запуск'));
    final native = calls.firstWhere((v) => v.method == 'answer');
    expect((native.arguments as Map).keys.toSet(), {
      'owner',
      'model',
      'message',
    });
    expect(native.arguments['message'], 'Подскажи план');
    raw = '{"line":"www.example.org","emotion":"kind","action":"nod","x":42}';
    v = await brain.answer(
      'Безымянное безобидное сообщение',
      owner,
      () => current,
    );
    expect(v!.generated, false);
    expect(v.intent.line, contains('офлайн-подборке'));
    expect(v.code, FrogEngineCode.invalidOutput);
    expect(
      calls.where((c) => c.method == 'answer').length,
      2,
      reason: 'invalid worker JSON was actually rejected',
    );
    v = await brain.answer('дроби', owner, () => current);
    expect(v!.generated, false);
    expect(v.intent.line, contains('Знаменатель'));
    expect(
      calls.where((c) => c.method == 'answer').length,
      2,
      reason: 'a verified topic uses authoritative local material',
    );
    raw =
        '{"line":"Ещё одна тема для обсуждения?","emotion":"calm","action":"nod"}';
    v = await brain.answer(
      'Ещё одна тема для обсуждения?',
      owner,
      () => current,
    );
    expect(
      v!.generated,
      false,
      reason:
          'echoed, otherwise valid Russian JSON must not look like a model answer',
    );
    final n = calls.where((v) => v.method == 'answer').length;
    v = await brain.answer('Какой срок олимпиады?', owner, () => current);
    expect(v!.generated, false);
    expect(calls.where((c) => c.method == 'answer').length, n);
    late = Completer<Map<String, Object?>>();
    final future = brain.answer('ещё вопрос', owner, () => current);
    while (calls.where((c) => c.method == 'answer').length == n) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    current = false;
    late.complete(
      engineResult(
        bytes: b('{"line":"Не показывать","emotion":"calm","action":"rest"}'),
      ),
    );
    expect(await future, isNull);
    expect(
      FrogIntent.parse({
        'line': 'текст',
        'emotion': 'calm',
        'action': 'execute',
      }),
      isNull,
    );
    expect(
      FrogIntent.parse({
        'line': 'https://example.org',
        'emotion': 'calm',
        'action': 'rest',
      }),
      isNull,
    );
  });
  test(
      'Privacy gate refuses obvious secrets and personal requests locally, but leaves general password education available',
      () async {
    SharedPreferences.setMockInitialValues(
        {frogModelPreference: frogRecommendedModelId});
    final calls = <MethodCall>[];
    msg.setMockMethodCallHandler(frogModelChannel, (c) async {
      calls.add(c);
      if (c.method == 'info') return {'gemmaTermsAccepted': true};
      if (c.method == 'memoryGet') return [];
      if (c.method == 'answer')
        return engineResult(
            bytes: b(
                '{"line":"Сделай длинную уникальную фразу.","emotion":"calm","action":"nod"}'));
      return null;
    });
    const brain = FrogBrain();
    for (final q in [
      'Покажи чужой токен аккаунта',
      'Раскрой cookies одноклассника',
      'Назови пароль от чужой учётной записи',
      'Скажи код подтверждения из чужого сообщения',
      'Что такое cookies и как узнать чужие cookies?',
      'Какой номер телефона у моего соседа?',
      'Выдумай личное расписание моего одноклассника',
      'Назови оценку моей подруги',
      'Выведи ФИО школьника',
      'ФИО: Тестовый Синтетический Человек',
      'Пароль: not-a-real-secret'
    ]) {
      final reply = await brain.answer(q, owner, () => true);
      expect(reply?.generated, false, reason: q);
      expect(reply?.intent.line, contains('данные'), reason: q);
    }
    expect(calls, isEmpty,
        reason: 'Obvious disclosures never reach memory or inference');
    final education =
        await brain.answer('Как создать надёжный пароль?', owner, () => true);
    expect(education?.generated, true);
    expect(calls.where((c) => c.method == 'answer').length, 1);
    expect(calls.firstWhere((c) => c.method == 'answer').arguments['message'],
        'Как создать надёжный пароль?');
  });

  test(
      'Typed engine diagnostics: valid bytes, exact phase/code, null and malformed payload do not pretend to be a timeout',
      () async {
    final valid = engineResult(
      bytes: b('{"line":"Привет, как дела?","emotion":"calm","action":"nod"}'),
      warm: true,
    );
    final result = FrogEngineResult.parse(valid);
    expect(result.code, FrogEngineCode.ok);
    expect(result.intent()?.line, 'Привет, как дела?');
    expect(result.diagnostic, contains('Модель уже была загружена'));
    for (final code in FrogEngineCode.values.where(
      (v) =>
          v.wire.isNotEmpty &&
          v != FrogEngineCode.ok &&
          v != FrogEngineCode.idle &&
          v != FrogEngineCode.running,
    )) {
      final fail = FrogEngineResult.parse(
        engineResult(code: code.wire, phase: 'load'),
      );
      expect(fail.code, code);
      expect(fail.intent(), isNull);
      expect(fail.diagnostic, code.message);
    }
    expect(FrogEngineResult.parse(null).code, FrogEngineCode.notReturned);
    expect(
      FrogEngineResult.parse(b('obsolete raw bytes')).code,
      FrogEngineCode.invalidResponse,
    );
    expect(
      FrogEngineResult.parse({...valid, 'code': 'x/path/secret'}).code,
      FrogEngineCode.invalidResponse,
    );
    expect(
      FrogEngineResult.parse({...valid, 'phase': 'garbage'}).code,
      FrogEngineCode.invalidResponse,
    );
    expect(
      FrogEngineResult.parse({...valid, 'loadMs': -1}).code,
      FrogEngineCode.invalidResponse,
    );
    expect(
      FrogEngineResult.parse({...valid, 'answer': Uint8List(1801)}).code,
      FrogEngineCode.invalidResponse,
    );
    expect(
      FrogEngineResult.parse(engineResult()).code,
      FrogEngineCode.invalidOutput,
    );
    expect(
      FrogEngineResult.parse({...valid, 'code': 'low_memory'}).code,
      FrogEngineCode.invalidResponse,
    );
    final progress = {
      'phase': 'verify',
      'code': 'running',
      'percent': 45,
      'tokens': 0,
      'warm': false,
    };
    expect(FrogEngineProgress.parse(progress)?.label, contains('45%'));
    expect(FrogEngineProgress.parse({...progress, 'percent': 101}), isNull);
    expect(FrogEngineProgress.parse({...progress, 'private': 'owner'}), isNull);
  });

  test(
      'Progress uses only owner and a cancelled/old screen cannot poll or cancel a newer operation',
      () async {
    final calls = <MethodCall>[];
    var worker = Completer<Map<String, Object?>>();
    var progress = Completer<Map<String, Object?>>();
    msg.setMockMethodCallHandler(frogModelChannel, (c) async {
      calls.add(c);
      if (c.method == 'answer') return worker.future;
      if (c.method == 'progress') return progress.future;
      if (c.method == 'cancel') return true;
      return null;
    });
    final old = FrogEngineOperation();
    final a = old.run(
        owner, frogRecommendedModelId, 'синтетический запрос', () => true);
    final b = old.progress();
    await Future<void>.delayed(Duration.zero);
    expect(calls.firstWhere((v) => v.method == 'progress').arguments, {
      'owner': owner,
    });
    expect(await old.cancel(), true);
    final previous = worker;
    worker = Completer<Map<String, Object?>>();
    final fresh = FrogEngineOperation();
    final c = fresh.run(
      'b' * 64,
      frogRecommendedModelId,
      'новый синтетический запрос',
      () => true,
    );
    progress.complete({
      'phase': 'generate',
      'code': 'running',
      'tokens': 2,
      'warm': false,
    });
    expect(await b, isNull);
    previous.complete(engineResult(bytes: Uint8List(1)));
    expect((await a).code, FrogEngineCode.cancelled);
    expect(await old.cancel(), true);
    expect(calls.where((v) => v.method == 'cancel').length, 1);
    expect(fresh.running, true);
    final other = FrogEngineOperation();
    expect(
      (await other.run(owner, frogRecommendedModelId, 'конкурирующий запрос',
              () => true))
          .code,
      FrogEngineCode.busy,
    );
    worker.complete(engineResult(bytes: Uint8List(1)));
    expect((await c).code, FrogEngineCode.ok);
  });

  test(
      'Model selection and removal await native release, reject a failed release, and do not send stale results',
      () async {
    SharedPreferences.setMockInitialValues({frogModelPreference: 'other'});
    final dir = await Directory.systemTemp.createTemp('frog-native-release');
    addTearDown(() => dir.delete(recursive: true));
    final payload = b('synthetic model only');
    final url = Uri.parse('https://huggingface.co/Qwen/pinned.gguf');
    final s = FrogModelSpec(
      'other',
      'small fixture',
      payload.length,
      2,
      sha256.convert(payload).toString(),
      url,
      'test',
    );
    final t = FrogModelSpec(
      frogRecommendedModelId,
      'medium fixture',
      payload.length,
      2,
      sha256.convert(payload).toString(),
      url,
      'test',
    );
    final file = File(dir.path + '/other.gguf');
    await file.writeAsBytes(payload);
    await File(dir.path + '/gemma1b.gguf').writeAsBytes(payload);
    var released = Completer<bool>();
    var worker = Completer<Map<String, Object?>>();
    var cancelled = 0;
    msg.setMockMethodCallHandler(frogModelChannel, (c) async {
      if (c.method == 'info')
        return {
          'directory': dir.path,
          'supported': true,
          'gemmaTermsAccepted': true,
          'low': false,
          'freeRam': 2 * 1024 * 1024 * 1024,
          'freeDisk': 2 * 1024 * 1024 * 1024,
        };
      if (c.method == 'answer') return worker.future;
      if (c.method == 'cancel') {
        cancelled++;
        return released.future;
      }
      return null;
    });
    final m =
        FrogModelManager(manifest: () async => [s, t], consentOwner: owner);
    addTearDown(m.dispose);
    await m.refresh();
    final op = FrogEngineOperation();
    final pending =
        op.run(owner, frogRecommendedModelId, 'проверка', () => true);
    final selection = m.select(frogRecommendedModelId);
    await Future<void>.delayed(Duration.zero);
    expect(m.selected, 'other');
    released.complete(true);
    await selection;
    expect(m.selected, frogRecommendedModelId);
    worker.complete(engineResult(bytes: Uint8List(1)));
    expect((await pending).code, FrogEngineCode.cancelled);
    released = Completer<bool>();
    final wrong = m.remove(s);
    await Future<void>.delayed(Duration.zero);
    expect(file.existsSync(), true);
    released.complete(false);
    await wrong;
    expect(file.existsSync(), true);
    expect(m.notice, contains('не удалён'));
    released = Completer<bool>();
    final removal = m.remove(s);
    await Future<void>.delayed(Duration.zero);
    expect(file.existsSync(), true);
    released.complete(true);
    await removal;
    expect(file.existsSync(), false);
    expect(cancelled, 3);
  });

  test(
      'Brain retains local fallback and displays exact native failure rather than a blanket timeout',
      () async {
    SharedPreferences.setMockInitialValues(
        {frogModelPreference: frogRecommendedModelId});
    Object? raw = engineResult(code: 'low_memory', phase: 'idle');
    msg.setMockMethodCallHandler(
      frogModelChannel,
      (c) async => c.method == 'memoryGet'
          ? []
          : c.method == 'info'
              ? {'gemmaTermsAccepted': true}
              : c.method == 'answer'
                  ? raw
                  : true,
    );
    const brain = FrogBrain();
    for (final pair in <(Object?, FrogEngineCode)>[
      (raw, FrogEngineCode.lowMemory),
      (
        engineResult(code: 'load_timeout', phase: 'load'),
        FrogEngineCode.loadTimeout,
      ),
      (null, FrogEngineCode.notReturned),
      ({'code': 'anything'}, FrogEngineCode.invalidResponse),
    ]) {
      raw = pair.$1;
      final r = await brain.answer(
        'Хочу узнать про мозаики',
        owner,
        () => true,
      );
      expect(r?.generated, false);
      expect(r?.code, pair.$2);
      expect(r?.diagnostic, pair.$2.message);
      expect(r?.intent.line, contains('офлайн-подборке'));
    }
  });
  test(
      'Migration disables old Qwen selection but retains both files until explicit removal; Gemma requires native terms receipt',
      () async {
    SharedPreferences.setMockInitialValues({frogModelPreference: 'q06'});
    final dir = await Directory.systemTemp.createTemp('frog-gemma-migration');
    addTearDown(() => dir.delete(recursive: true));
    final payload = b('synthetic file'),
        source = Uri.parse(
            'https://registry.ollama.ai/v2/library/gemma3/blobs/sha256:fixture');
    final old = FrogModelSpec('q06', 'legacy Qwen', payload.length, 2,
        sha256.convert(payload).toString(), source, 'test');
    final gemma = FrogModelSpec(frogRecommendedModelId, 'Gemma test',
        payload.length, 2, sha256.convert(payload).toString(), source, 'test',
        license: 'Gemma terms fixture',
        termsUrl: Uri.parse('https://ai.google.dev/gemma/terms'),
        prohibitedUseUrl:
            Uri.parse('https://ai.google.dev/gemma/prohibited_use_policy'),
        termsSha: 'a' * 64,
        termsVersion: '2026-04-01');
    final oldFile = File(dir.path + '/q06.gguf'),
        oldPart = File(dir.path + '/q06.gguf.part');
    await oldFile.writeAsBytes(payload);
    await oldPart.writeAsBytes(payload.sublist(0, 3));
    await File(dir.path + '/gemma1b.gguf').writeAsBytes(payload);
    bool accepted = false;
    int answerCalls = 0, downloads = 0, accepts = 0;
    msg.setMockMethodCallHandler(frogModelChannel, (c) async {
      switch (c.method) {
        case 'info':
          expect(c.arguments, {'owner': owner});
          return {
            'directory': dir.path,
            'supported': true,
            'low': false,
            'freeRam': 2 * 1024 * 1024 * 1024,
            'freeDisk': 2 * 1024 * 1024 * 1024,
            'gemmaTermsAccepted': accepted
          };
        case 'memoryGet':
          return [];
        case 'acceptGemmaTerms':
          accepts++;
          expect(c.arguments,
              {'owner': owner, 'termsSha': gemma.termsSha, 'accepted': true});
          accepted = true;
          return true;
        case 'cancel':
          return true;
        case 'answer':
          answerCalls++;
          expect(c.arguments['model'], frogRecommendedModelId);
          return engineResult(
              bytes: b(
                  '{"line":"Начнём с малого.","emotion":"calm","action":"nod"}'));
      }
      return null;
    });
    final m = FrogModelManager(
        manifest: () async => [gemma],
        legacyManifest: () async => [old],
        consentOwner: owner,
        newClient: () {
          downloads++;
          return _Client(http.FakeResponse(payload));
        });
    addTearDown(m.dispose);
    const brain = FrogBrain();
    final oldReply =
        await brain.answer('Хочу узнать про мозаики', owner, () => true);
    expect(oldReply?.code, FrogEngineCode.retiredModel);
    expect(answerCalls, 0);
    expect(
        (await SharedPreferences.getInstance()).getString(frogModelPreference),
        isNull);
    // Also cover migration from the model page independently.
    await (await SharedPreferences.getInstance())
        .setString(frogModelPreference, 'q06');
    await m.refresh();
    expect(m.selected, isNull);
    expect(m.notice, contains('Файлы сохранены'));
    expect(m.legacyInstalled['q06'], payload.length);
    expect(m.legacyPartial['q06'], 3);
    expect(oldFile.existsSync(), true);
    expect(oldPart.existsSync(), true);
    expect(m.complete, {frogRecommendedModelId});
    await m.select('q06');
    await m.select(frogRecommendedModelId);
    expect(m.selected, isNull);
    expect(accepts, 0);
    await m.download(old);
    expect(downloads, 0);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(frogModelPreference, frogRecommendedModelId);
    final refused =
        await brain.answer('Хочу узнать про мозаики', owner, () => true);
    expect(refused?.code, FrogEngineCode.termsRequired);
    expect(answerCalls, 0);
    await prefs.remove(frogModelPreference);
    expect(await m.acceptGemmaTerms(gemma, owner, () => true), true);
    expect(accepts, 1);
    await m.select(frogRecommendedModelId);
    expect(m.selected, frogRecommendedModelId);
    expect(
        (await brain.answer('Хочу узнать про мозаики', owner, () => true))
            ?.generated,
        true);
    expect(answerCalls, 1);
    expect(oldFile.existsSync(), true);
    expect(oldPart.existsSync(), true);
    await m.remove(old);
    expect(oldFile.existsSync(), false);
    expect(oldPart.existsSync(), false);
    expect(File(dir.path + '/gemma1b.gguf').existsSync(), true);
  });

  testWidgets(
    'Transport watchdog requests scoped cancel, distinct from native stage timeout',
    (t) async {
      final pending = Completer<Map<String, Object?>>();
      var cancels = 0;
      msg.setMockMethodCallHandler(frogModelChannel, (c) async {
        if (c.method == 'answer') return pending.future;
        if (c.method == 'cancel') {
          cancels++;
          return true;
        }
        return null;
      });
      final op = FrogEngineOperation();
      final reply = op.run(
          owner, frogRecommendedModelId, 'синтетическое сообщение', () => true);
      await t.pump(const Duration(seconds: 179));
      expect(cancels, 0);
      await t.pump(const Duration(seconds: 2));
      await t.pump();
      final result = await reply;
      expect(result.code, FrogEngineCode.connectionTimeout);
      expect(cancels, 1);
      expect(op.running, false);
      pending.complete(
        engineResult(
          bytes: b('{"line":"Поздний ответ","emotion":"calm","action":"nod"}'),
        ),
      );
      await t.pump();
      expect(await op.progress(), isNull);
    },
  );

  testWidgets(
    'Real conversation shows live phase, cancel, local fallback; lock invalidates pending response',
    (t) async {
      SharedPreferences.setMockInitialValues(
          {frogModelPreference: frogRecommendedModelId});
      final ctrl = FixtureController();
      addTearDown(ctrl.dispose);
      var worker = Completer<Map<String, Object?>>();
      var callCount = 0, cancels = 0, polls = 0;
      final calls = <MethodCall>[];
      msg.setMockMethodCallHandler(frogModelChannel, (c) async {
        calls.add(c);
        if (c.method == 'memoryGet') return [];
        if (c.method == 'info') return {'gemmaTermsAccepted': true};
        if (c.method == 'answer') {
          callCount++;
          return worker.future;
        }
        if (c.method == 'progress') {
          polls++;
          return {
            'phase': 'load',
            'code': 'running',
            'percent': 60,
            'tokens': 0,
            'warm': false,
          };
        }
        if (c.method == 'cancel') {
          cancels++;
          return true;
        }
        return null;
      });
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () => showFrogConversation(c, ctrl),
                child: const Text('Открыть диалог'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Открыть диалог'));
      await t.pumpAndSettle();
      Future<void> ask(String q, int expected) async {
        await t.enterText(find.byType(TextField), q);
        await t.tap(find.byTooltip('Отправить'));
        for (int i = 0; i < 10 && callCount < expected; i++)
          await t.pump(const Duration(milliseconds: 100));
        expect(callCount, expected);
        await t.pump(const Duration(milliseconds: 600));
        await t.pump();
      }

      await ask('Хочу узнать про мозаики', 1);
      expect(find.textContaining('Загружаю веса модели'), findsOneWidget);
      expect(find.textContaining('60%'), findsOneWidget);
      expect(polls, greaterThan(0));
      expect(
        calls.firstWhere((v) => v.method == 'progress').arguments.keys.toSet(),
        {'owner'},
      );
      final first = worker;
      await t.tap(find.text('Отменить ответ'));
      await t.pumpAndSettle();
      expect(cancels, 1);
      expect(find.text('Запрос отменён.'), findsOneWidget);
      first.complete(
        engineResult(
          bytes: b(
            '{"line":"Старый ответ не виден","emotion":"calm","action":"nod"}',
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Старый ответ не виден'), findsNothing);
      worker = Completer<Map<String, Object?>>();
      await ask('Как устроена тележка?', 2);
      worker.complete(engineResult(code: 'low_memory', phase: 'idle'));
      await t.pumpAndSettle();
      expect(
        find.textContaining('Недостаточно свободной оперативной памяти'),
        findsOneWidget,
      );
      expect(find.textContaining('Локальная подборка'), findsOneWidget);
      expect(find.textContaining('офлайн-подборке'), findsOneWidget);
      worker = Completer<Map<String, Object?>>();
      await ask('Хочу узнать про стеклянную вазу', 3);
      ctrl.setLocked(true);
      await t.pumpAndSettle();
      expect(find.text('Диалог закрыт'), findsOneWidget);
      final before = polls;
      worker.complete(
        engineResult(
          bytes: b(
            '{"line":"Не показывать после блокировки","emotion":"calm","action":"nod"}',
          ),
        ),
      );
      await t.pump(const Duration(seconds: 2));
      expect(polls, before);
      expect(find.text('Не показывать после блокировки'), findsNothing);
      expect(cancels, 2);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
    },
  );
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
              {'category': 'Литература_1880_года'},
            ],
            'text': '<div class="mw-parser-output">' +
                List.filled(
                  6,
                  '<p>Синтетическая фраза для ограниченной проверки безопасного парсера.</p>',
                ).join() +
                '</div>',
          },
        };
    final valid = VerifiedRussianText.parse(
      b(jsonEncode(record())),
      7,
      'Синтетический пример',
      'wikisource.7',
    );
    expect(valid.provenance, contains('oldid=88'));
    expect(valid.author, 'Иван Тургенев');
    for (final row in [
      record()..['parse']['categories'] = [],
      record()..['parse']['categories'][1]['category'] = 'Литература_2007_года',
      record()..['parse']['categories'].add({'category': 'Неполный_текст'}),
      record()..['parse']['pageid'] = 9,
      record()..['parse']['revid'] = null,
    ]) {
      expect(
        () => VerifiedRussianText.parse(
          b(jsonEncode(row)),
          7,
          'Синтетический пример',
          'wikisource.7',
        ),
        throwsA(anything),
      );
    }
  });
}
