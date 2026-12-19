import 'browser_file_policy.dart';
import '../../core/services/mesh_api_client.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../core/models/mesh_models.dart';
import '../../core/models/olympiad_models.dart';
import '../../core/services/app_diagnostics.dart';
import '../../core/services/native_bridge.dart';
import '../../core/utils/app_snack_bar.dart';
import '../../state/app_controller.dart';

Future<void> launchExternalUrl(BuildContext context, String rawUrl) async {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) return;
  final safe = OlympiadParsing.sanitizeHttpUrl(trimmed, allowBareDomain: true);
  if (safe.isEmpty) return;
  final uri = Uri.tryParse(safe);
  if (uri == null) return;
  try {
    final launched = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
    if (!launched) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  } catch (_) {
    if (context.mounted) {
      showAppSnackBar(context,
        SnackBar(content: Text('Не удалось открыть ссылку в браузере')),
      );
    }
  }
}

Future<void> openCdzMaterial(
  BuildContext context,
  AppController ctrl, {
  required CdzMaterial material,
  int? homeworkEntryId,
  LessonItem? lessonToRefreshLrs,
}) async {
  final messenger = ScaffoldMessenger.of(context);

  String? url;
  try {
    url = await ctrl.resolveCdzLaunchUrl(
      material,
      homeworkEntryId: homeworkEntryId ?? material.homeworkEntryId,
      parentLesson: lessonToRefreshLrs,
    );
  } catch (e) {
    if (context.mounted) {
      showAppSnackBarOn(messenger,
        SnackBar(content: Text('Не удалось запустить материал: $e')),
      );
    }
    return;
  }

  if (url == null || url.isEmpty) {
    if (context.mounted) {
      showAppSnackBarOn(messenger,
        const SnackBar(
          content: Text(
            'Не удалось получить подписанную ссылку ЦДЗ. Попробуйте обновить урок.',
          ),
        ),
      );
    }
    return;
  }

  if (!context.mounted) return;
  if (ctrl.settings.openCdzInApp && !ctrl.isDemo && MeshApiClient.isTrustedMeshUri(Uri.parse(url))) {
    await Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => CdzBrowserPage(
          title: material.title,
          initialUrl: url!,
        ),
      ),
    );
  } else {
    await launchExternalUrl(context, url);
  }

  if (lessonToRefreshLrs != null && material.isTest) {
    await ctrl.refreshLessonLrs(lessonToRefreshLrs);
  }
}

/// Opens an optional authenticated MESH section (`school.mos.ru` / `uchebnik.mos.ru`)
/// inside the session-synced in-app browser (or external browser if configured).
Future<void> openMeshSectionUrl(
  BuildContext context,
  AppController ctrl, {
  required String title,
  required String url,
}) async {
  final safe = OlympiadParsing.sanitizeHttpUrl(url);
  if (safe.isEmpty) return;
  final session = ctrl.session;
  if (session == null || ctrl.isDemo) {
    if (context.mounted) {
      showAppSnackBar(context,
        SnackBar(
          content: Text(
            'Раздел «$title» открывается после входа в аккаунт МЭШ.',
          ),
        ),
      );
    }
    return;
  }
  await NativeBridge.syncSessionCookies(
    token: session.token,
    cookieHeader: session.cookieHeader,
  );
  if (!context.mounted) return;
  if (ctrl.settings.openCdzInApp && MeshApiClient.isTrustedMeshUri(Uri.parse(safe))) {
    await Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => CdzBrowserPage(title: title, initialUrl: safe),
      ),
    );
  } else {
    await launchExternalUrl(context, safe);
  }
}

/// Last child of a native section, never a replacement for its content/error state.
class NativeWebFallbackFooter extends StatelessWidget {
  final AppController ctrl;
  final String url;
  final String label;
  final Future<void> Function()? onReturn;
  const NativeWebFallbackFooter(
      {super.key,
      required this.ctrl,
      required this.url,
      this.onReturn,
      this.label = 'Не хватает данных? Открыть страницу в МЭШ'});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        if (!ctrl.settings.showWebFallbackLink || url.isEmpty)
          return const SizedBox.shrink();
        return Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Center(
                child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor:
                    Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              onPressed: () async {
                await openMeshSectionUrl(context, ctrl, title: 'Веб-версия МЭШ', url: url);
                if (context.mounted) await onReturn?.call();
              },
              icon: const Icon(Icons.open_in_browser, size: 17),
              label: Text(label, textAlign: TextAlign.center),
            )));
      });
}

class WebFallbackSwitch extends StatelessWidget {
  final AppController ctrl;
  const WebFallbackSwitch({super.key, required this.ctrl});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SwitchListTile(
      secondary: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: cs.primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(
          Icons.open_in_browser_rounded,
          size: 19,
          color: cs.primary,
        ),
      ),
      contentPadding: const EdgeInsets.fromLTRB(14, 4, 10, 4),
      title: Text(
        'Показывать ссылку на веб-версию МЭШ внизу экранов',
        style: TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
          color: cs.onSurface,
          height: 1.25,
        ),
      ),
      subtitle: Text(
        'Кнопка «Открыть в МЭШ» под списками разделов',
        style: TextStyle(
          fontSize: 12,
          color: cs.onSurfaceVariant,
          height: 1.3,
        ),
      ),
      value: ctrl.settings.showWebFallbackLink,
      onChanged: (v) =>
          ctrl.updateSettings(ctrl.settings.copyWith(showWebFallbackLink: v)),
    );
  }
}

class CdzBrowserPage extends StatefulWidget {
  final String title;
  final String initialUrl;


  const CdzBrowserPage({
    super.key,
    required this.title,
    required this.initialUrl,
  });

  @override
  State<CdzBrowserPage> createState() => _CdzBrowserPageState();
}

class _CdzBrowserPageState extends State<CdzBrowserPage> {
  late final WebViewController _controller;
  int _progress = 0;
  String _currentUrl = '';
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.initialUrl;
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (req) {
            final raw = req.url.trim();
            if (raw == 'about:blank') return NavigationDecision.navigate;
            final uri = Uri.tryParse(raw);
            if (uri == null || !MeshApiClient.isTrustedMeshUri(uri) || uri.origin != Uri.parse(widget.initialUrl).origin) {
              if (mounted && req.isMainFrame && uri != null && MeshApiClient.safeHttps(uri)) launchExternalUrl(context, raw);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onProgress: (p) {
            if (mounted && !_closing) setState(() => _progress = p);
          },
          onPageStarted: (url) {
            if (mounted && !_closing) setState(() => _currentUrl = url);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame != false) {
              AppDiagnostics.instance.recordWebViewError(error.errorCode,
                  signIn: false);
            }
          },
          onPageFinished: (url) {
            if (mounted && !_closing) setState(() => _currentUrl = url);
          },
        ),
      );
    final uri = Uri.tryParse(widget.initialUrl);
    if (uri != null && MeshApiClient.isTrustedMeshUri(uri)) loadWithoutFileAccess(_controller,uri);
  }

  Future<void> _safeClose() async {
    if (_closing || !mounted) return;
    final route = ModalRoute.of(context);
    setState(() => _closing = true);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted && route != null && route.isActive && route.isCurrent) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final host = Uri.tryParse(_currentUrl)?.host ?? 'uchebnik.mos.ru';

    return PopScope(
      canPop: _closing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _safeClose();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.close_rounded),
            tooltip: 'Закрыть',
            onPressed: _safeClose,
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              Text(
                host,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'Обновить',
              onPressed: _closing ? null : () => _controller.reload(),
            ),
            IconButton(
              icon: const Icon(Icons.open_in_browser_rounded),
              tooltip: 'Открыть в браузере',
              onPressed: () => launchExternalUrl(context, _currentUrl),
            ),
          ],
          bottom: !_closing && _progress > 0 && _progress < 100
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(2.5),
                  child: LinearProgressIndicator(value: _progress / 100),
                )
              : null,
        ),
        body: _closing
            ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
            : WebViewWidget(controller: _controller),
      ),
    );
  }
}
