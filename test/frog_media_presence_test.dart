import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/features/frog_guide/companion/media_presence.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('ru.meshup/frog_media_presence');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('only readActive, boolean true and false, no input fields', () async {
    for (final expected in [true, false]) {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'readActive');
        expect(call.arguments, isNull);
        return expected;
      });
      expect(await readFrogMediaActive(), expected);
    }
  });

  test('unknown or unexpected response is null', () async {
    for (final unexpected in <Object?>[
      null,
      1,
      'true',
      {'active': true},
    ]) {
      messenger.setMockMethodCallHandler(channel, (_) async => unexpected);
      expect(await readFrogMediaActive(), isNull);
    }
  });

  test('unavailable plugin or native exception is null', () async {
    expect(await readFrogMediaActive(), isNull);
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'unavailable');
    });
    expect(await readFrogMediaActive(), isNull);
  });

  test('non-Android platform does not query channel', () async {
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (_) async {
      calls++;
      return true;
    });
    for (final platform in TargetPlatform.values.where(
      (p) => p != TargetPlatform.android,
    )) {
      debugDefaultTargetPlatformOverride = platform;
      expect(await readFrogMediaActive(), isNull);
    }
    expect(calls, 0);
  });
}
