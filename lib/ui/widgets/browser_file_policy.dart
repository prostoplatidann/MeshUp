import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

/// Android's callback does not authenticate the originating frame. Embedded
/// pages, including login and subframes, are never granted a file. The browser
/// owned by the OS handles the official attachment form instead.
Future<void> loadWithoutFileAccess(WebViewController web, Uri url) async {
  final android = web.platform;
  if (android is AndroidWebViewController)
    await android.setOnShowFileSelector((_) async => const <String>[]);
  await web.loadRequest(url);
}
