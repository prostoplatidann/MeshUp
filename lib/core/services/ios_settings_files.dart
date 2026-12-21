import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:file_selector/file_selector.dart' as picker;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/app_settings.dart';
import 'native_bridge.dart';

/// iOS settings documents only. No account session, cookies or diary snapshot.
class IosSettingsFiles {
  static const _jsonType = picker.XTypeGroup(
    label: 'JSON',
    extensions: ['json'],
    uniformTypeIdentifiers: ['public.json'],
  );

  static Future<PickedTextFile?> pick() async {
    final file = await picker.openFile(acceptedTypeGroups: [_jsonType]);
    if (file == null) return null;
    return read(file);
  }

  /// Bound bytes before decoding; don't trust a provider's length metadata.
  static Future<PickedTextFile> read(picker.XFile file) async {
    const limit = SettingsBackupBundle.maxJsonLength;
    if (await file.length() > limit) {
      throw const FormatException('Файл настроек больше 2 МиБ.');
    }
    final buffer = BytesBuilder(copy: false);
    await for (final chunk in file.openRead()) {
      if (buffer.length + chunk.length > limit) {
        throw const FormatException('Файл настроек больше 2 МиБ.');
      }
      buffer.add(chunk);
    }
    return PickedTextFile(
        name: file.name, content: utf8.decode(buffer.takeBytes()));
  }

  static Future<ShareResultStatus> export(
    SettingsBackupBundle bundle, {
    required Rect origin,
    Future<Directory> Function() tempRoot = getTemporaryDirectory,
    Future<ShareResultStatus> Function(XFile file, Rect origin)? present,
  }) async {
    final data = utf8.encode(bundle.toPrettyJson());
    if (data.length > SettingsBackupBundle.maxJsonLength) {
      throw const FormatException(
          'Экспорт больше 2 МиБ. Снимите часть флажков.');
    }
    if (origin.isEmpty) {
      throw StateError('Не найдена кнопка для меню экспорта.');
    }
    final dir = await (await tempRoot()).createTemp('meshup-backup-');
    try {
      final file = File('${dir.path}/MEShUp-settings.json');
      await file.writeAsBytes(data, flush: true);
      final xfile = XFile(file.path, mimeType: 'application/json');
      return present != null
          ? await present(xfile, origin)
          : (await Share.shareXFiles([xfile], sharePositionOrigin: origin))
              .status;
    } finally {
      // iOS's activity view resolves after completion/dismissal, not at launch.
      await dir.delete(recursive: true);
    }
  }
}
