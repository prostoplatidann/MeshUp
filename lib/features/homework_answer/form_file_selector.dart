import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../../core/services/native_bridge.dart';
import 'answer_target.dart';

/// Installed only for an explicitly opened student answer form. Android
/// delivers a user-selected content URI to the official page, not file bytes,
/// storage permission or an arbitrary path to Dart.
Future<void> enableAnswerPicker(
    WebViewController web, BuildContext context) async {
  final android = web.platform;
  if (android is! AndroidWebViewController) return;
  await android.setOnShowFileSelector((params) async {
    if (!context.mounted || params.mode == FileSelectorMode.save) return [];
    final before = await web.currentUrl();
    if (!context.mounted || !AnswerTarget.canPick(Uri.tryParse(before ?? '')))
      return [];
    try {
      final files = await NativeBridge.pickAnswerDocuments(
          multiple: params.mode == FileSelectorMode.openMultiple,
          types: params.acceptTypes);
      if (!context.mounted || files.isEmpty || await web.currentUrl() != before)
        return [];
      return files;
    } catch (_) {
      if (context.mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Не удалось открыть выбор файла. Можно открыть форму в браузере.')));
      return [];
    }
  });
}
