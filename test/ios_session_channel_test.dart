import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_ios_session/meshup_ios_session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const chan = MeshUpIosSession.channel;
  tearDown(() => messenger.setMockMethodCallHandler(chan, null));

  test('Keychain contract: replace, read, twice erase; no Android channel',
      () async {
    String? value;
    messenger.setMockMethodCallHandler(chan, (call) async {
      switch (call.method) {
        case 'read':
          return value;
        case 'write':
          value = call.arguments['payload'] as String;
          return true;
        case 'erase':
          value = null;
          return true;
        default:
          throw MissingPluginException();
      }
    });
    expect(await MeshUpIosSession.read(), isNull);
    expect(await MeshUpIosSession.write('fixture-only'), isTrue);
    expect(await MeshUpIosSession.write('second'), isTrue);
    expect(await MeshUpIosSession.read(), 'second');
    await MeshUpIosSession.erase();
    await MeshUpIosSession.erase();
    expect(await MeshUpIosSession.read(), isNull);
  });
  test('native failure is not an empty vault or a confirmed wipe', () async {
    messenger.setMockMethodCallHandler(
        chan,
        (_) async =>
            throw PlatformException(code: 'session_store_unavailable'));
    await expectLater(
        MeshUpIosSession.read(), throwsA(isA<PlatformException>()));
    await expectLater(
        MeshUpIosSession.erase(), throwsA(isA<PlatformException>()));
    messenger.setMockMethodCallHandler(chan, (_) async => false);
    await expectLater(MeshUpIosSession.erase(), throwsStateError);
  });
}
