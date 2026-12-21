import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:file_selector/file_selector.dart' as picker;
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/services/ios_settings_files.dart';
import 'package:share_plus/share_plus.dart' show ShareResultStatus;

void main() {
  const bundle = SettingsBackupBundle(
      appVersion: 'test', exportedAt: 'test', settings: AppSettings());
  const anchor = Rect.fromLTWH(10, 22, 160, 44);
  test('bounded JSON round trip; exports settings, not a diary or session',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('meshup-open-test-');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/options.json');
    await file.writeAsString(bundle.toPrettyJson());
    // file_selector_ios returns a path-backed XFile, not XFile.fromData.
    final picked = await IosSettingsFiles.read(picker.XFile(file.path));
    expect(picked.name, 'options.json');
    expect(SettingsBackupBundle.parse(picked.content).settings.toJson(),
        bundle.settings.toJson());
    expect(jsonDecode(picked.content).keys.toSet(), {
      'app',
      'format',
      'schemaVersion',
      'appVersion',
      'exportedAt',
      'settings'
    });
  });
  test('rejects malformed UTF-8 and >2 MiB without parsing', () async {
    for (final bytes in [
      Uint8List.fromList([0xff]),
      Uint8List(SettingsBackupBundle.maxJsonLength + 1)
    ]) {
      await expectLater(IosSettingsFiles.read(picker.XFile.fromData(bytes)),
          throwsFormatException);
    }
  });
  for (final status in ShareResultStatus.values) {
    test('preserves share result $status, iPad anchor and cleans up', () async {
      final dir =
          await Directory.systemTemp.createTemp('meshup-transport-test-');
      addTearDown(() => dir.delete(recursive: true));
      final result = await IosSettingsFiles.export(bundle,
          origin: anchor,
          tempRoot: () async => dir,
          present: (file, origin) async {
            expect(origin, anchor);
            expect(
                SettingsBackupBundle.parse(await file.readAsString())
                    .appVersion,
                'test');
            return status;
          });
      expect(result, status);
      expect(await dir.list().toList(), isEmpty);
    });
  }
  test('share failure is not success; temporary copy still removed', () async {
    final dir = await Directory.systemTemp.createTemp('meshup-transport-test-');
    addTearDown(() => dir.delete(recursive: true));
    await expectLater(
        IosSettingsFiles.export(bundle,
            origin: anchor,
            tempRoot: () async => dir,
            present: (_, __) async => throw StateError('fixture')),
        throwsStateError);
    expect(await dir.list().toList(), isEmpty);
  });
}
