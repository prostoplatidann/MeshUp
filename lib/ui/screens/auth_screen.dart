import '../widgets/browser_file_policy.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../core/models/auth_session.dart';
import '../../core/services/native_bridge.dart';
import '../../core/utils/app_snack_bar.dart';
import '../../state/app_controller.dart';

class AuthScreen extends StatefulWidget {
  final AppController ctrl;

  const AuthScreen({super.key, required this.ctrl});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _busy = false;
  String? _errorText;

  Future<void> _openMosRuLogin() async {
    if (_busy) return;
    setState(() => _errorText = null);

    final session = await Navigator.of(context).push<AuthSession>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const _MosRuLoginPage(),
      ),
    );
    if (session == null || !mounted) return;

    // Wait one frame after route pop completes before triggering state transition.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;

    setState(() => _busy = true);
    try {
      await widget.ctrl.loginWithSession(session);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _errorText = 'Не удалось войти: $e';
        });
      }
    }
  }

  Future<void> _openManualTokenDialog() async {
    if (_busy) return;
    final tokenCtrl = TextEditingController();
    var obscure = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Вход по токену'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Вставьте JWT-токен (cookie aupd_token с school.mos.ru). '
                'Токен защищается ключом Android Keystore и используется для дневника и отдельных запросов к API Библиотеки МЭШ.',
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: tokenCtrl,
                obscureText: obscure,
                maxLines: 1,
                autocorrect: false,
                enableSuggestions: false,
                enableIMEPersonalizedLearning: false,
                decoration: InputDecoration(
                  hintText: 'eyJhbGciOi...',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: obscure ? 'Показать' : 'Скрыть',
                    icon: Icon(
                      obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () => setDialogState(() => obscure = !obscure),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Войти'),
            ),
          ],
        ),
      ),
    );
    final raw = tokenCtrl.text.trim();
    tokenCtrl.clear();
    tokenCtrl.dispose();

    if (ok != true || raw.isEmpty || !mounted) return;
    setState(() {
      _busy = true;
      _errorText = null;
    });
    try {
      final cleanToken = raw
          .replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '')
          .replaceAll('"', '')
          .trim();
      await widget.ctrl.loginWithSession(
        AuthSession(
          token: cleanToken,
          savedAtMs: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _errorText = 'Токен не принят: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Image.asset(
                        'assets/icons/icon128.png',
                        width: 84,
                        height: 84,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'МЭШап',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Удобный дневник МЭШ с функциями МЭШап',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 22),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: const [
                          _FeatureItem(
                            icon: Icons.calendar_today_rounded,
                            title: 'Привычное расписание + ЦДЗ',
                            subtitle:
                                'Учителя, замены, прямые ссылки, запуск ЦДЗ и баллы LRS',
                          ),
                          SizedBox(height: 12),
                          _FeatureItem(
                            icon: Icons.grade_rounded,
                            title: 'Хронологические и виртуальные оценки',
                            subtitle:
                                'Оценки по порядку, расчёт балла с весами и цели',
                          ),
                          SizedBox(height: 12),
                          _FeatureItem(
                            icon: Icons.restaurant_rounded,
                            title: 'Питание и баланс «Москвёнок»',
                            subtitle:
                                'Меню в выбранных переменах и в разделе «Школа»',
                          ),
                          SizedBox(height: 12),
                          _FeatureItem(
                            icon: Icons.tune_rounded,
                            title: 'Гибкая настройка интерфейса',
                            subtitle:
                                '6 тем, настройка подсветки оценок и имён файлов',
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_errorText != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cs.error.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: cs.error.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        _errorText!,
                        style: TextStyle(fontSize: 13, color: cs.error),
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    onPressed: _busy ? null : _openMosRuLogin,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: _busy
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: cs.onPrimary,
                            ),
                          )
                        : const Icon(Icons.login_rounded),
                    label: Text(
                      _busy ? 'Загружаем дневник...' : 'Войти через mos.ru',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => widget.ctrl.enterDemoMode(),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.play_circle_outline_rounded),
                    label: const Text(
                      'Открыть демо-режим',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: _busy ? null : _openManualTokenDialog,
                    child: Text(
                      'Войти по токену вручную',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Логин и пароль вводятся только на официальном сайте mos.ru. '
                    'Данные сессии хранятся локально на вашем устройстве.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FeatureItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _FeatureItem({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: cs.primary.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 19, color: cs.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MosRuLoginPage extends StatefulWidget {
  const _MosRuLoginPage();

  @override
  State<_MosRuLoginPage> createState() => _MosRuLoginPageState();
}

class _MosRuLoginPageState extends State<_MosRuLoginPage> {
  static const String _loginUrl = 'https://school.mos.ru/v3/auth/sudir/login';

  late final WebViewController _controller;
  int _progress = 0;
  String _lastUrl = _loginUrl;
  String _preExistingToken = '';
  bool _initialCookieSnapshotReady = false;
  bool _sawExternalAuthStep = false;
  bool _extracting = false;
  bool _captured = false;
  bool _detachingWebView = false;
  Timer? _pollTimer;

  static const List<String> _cookieProbeUrls = [
    'https://school.mos.ru/',
    'https://school.mos.ru/diary/',
    'https://school.mos.ru/diary/schedules/day',
    'https://school.mos.ru/v3/',
    'https://school.mos.ru/v2/',
    'https://school.mos.ru/api/',
    'https://school.mos.ru/portfolio/',
    'https://school.mos.ru/contests/',
  ];

  @override
  void initState() {
    super.initState();
    _snapshotInitialCookies();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (req) {
            final raw = req.url.trim();
            if (raw == 'about:blank') return NavigationDecision.navigate;
            final uri = Uri.tryParse(raw);
            if (uri == null || uri.scheme.toLowerCase() != 'https' || uri.port != 443 || uri.authority.contains('@')) {
              return NavigationDecision.prevent;
            }
            if (req.isMainFrame) {
              _noteMainFrameUrl(raw);
            }
            return _isAllowedAuthHost(uri.host)
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onProgress: (p) {
            if (mounted && !_detachingWebView) {
              setState(() => _progress = p);
            }
            if (p >= 70 && _isPostAuthMeshUrl(_lastUrl)) {
              _scheduleExtract(const Duration(milliseconds: 120));
            }
          },
          onUrlChange: (change) {
            final url = change.url?.trim() ?? '';
            if (url.isEmpty) return;
            _noteMainFrameUrl(url);
            // Catches React/SPA history.pushState & replaceState transitions
            // into school.mos.ru/diary/* where onPageFinished never re-fires!
            if (_isStrictMeshDiaryUrl(url)) {
              _scheduleExtract(const Duration(milliseconds: 180));
            }
          },
          onPageStarted: (url) {
            _noteMainFrameUrl(url);
            if (_isPostAuthMeshUrl(url)) {
              _scheduleExtract(const Duration(milliseconds: 220));
            }
          },
          onPageFinished: (url) {
            _noteMainFrameUrl(url);
            if (_isStrictMeshDiaryUrl(url)) {
              _scheduleExtract(const Duration(milliseconds: 200));
              // Follow-up check for async /v2/token/refresh XHR right after load
              _scheduleExtract(const Duration(milliseconds: 900));
            }
          },
        ),
      );
    loadWithoutFileAccess(_controller,Uri.parse(_loginUrl));

    // Unconditional periodic cookie + URL poll so OAuth 302 chains, SPA routes,
    // or delayed Set-Cookie writes can never leave the browser stuck on MESH.
    _pollTimer = Timer.periodic(const Duration(milliseconds: 850), (_) {
      _tryExtractSession(manual: false);
    });
  }

  Future<void> _snapshotInitialCookies() async {
    try {
      final initial = await NativeBridge.getAndroidCookies(_cookieProbeUrls)
          .timeout(const Duration(milliseconds: 900));
      final parsed = AuthSession.parseFromCookies(initial);
      if (parsed != null && !parsed.isExpired) {
        _preExistingToken = parsed.token;
      }
    } catch (_) {
    } finally {
      _initialCookieSnapshotReady = true;
    }
  }

  void _noteMainFrameUrl(String url) {
    if (url.isEmpty || url == 'about:blank') return;
    _lastUrl = url;
    final uri = Uri.tryParse(url);
    final host = uri?.host.toLowerCase() ?? '';
    if (host.contains('login.mos.ru') ||
        host.contains('gosuslugi.ru') ||
        url.toLowerCase().contains('/auth/sudir/callback') ||
        url.toLowerCase().contains('code=')) {
      _sawExternalAuthStep = true;
    }
  }

  void _scheduleExtract(Duration delay) {
    if (_captured || _detachingWebView) return;
    Future<void>.delayed(delay, () {
      if (mounted && !_captured && !_detachingWebView) {
        _tryExtractSession(manual: false);
      }
    });
  }

  static const List<String> _allowedAuthDomains = [
    'mos.ru',
    'gosuslugi.ru',
    'gu-st.ru',
    'vk.com',
    'vk.ru',
    'sber.ru',
    'sberbank.ru',
    'yandex.ru',
    'tbank.ru',
    'tinkoff.ru',
    'alfabank.ru',
    'max.ru',
  ];

  bool _isAllowedAuthHost(String rawHost) {
    final host = rawHost.toLowerCase().trim();
    if (host.isEmpty) return false;
    for (final d in _allowedAuthDomains) {
      if (host == d || host.endsWith('.$d')) return true;
    }
    return false;
  }

  bool _isStrictMeshDiaryUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme.toLowerCase() != 'https') return false;
    return uri.host == 'school.mos.ru' && uri.port == 443 && !uri.authority.contains('@');
  }

  bool _isPostAuthMeshUrl(String url) {
    if (!_isStrictMeshDiaryUrl(url)) return false;
    final uri = Uri.tryParse(url);
    final path = (uri?.path ?? '').toLowerCase();
    // Only exclude the bare initial /v3/auth/sudir/login initiator when no
    // OAuth code/callback is present yet; everything else on school.mos.ru
    // (/, /diary/*, /v3/auth/sudir/callback, ?code=...) is post-auth.
    if (path.contains('/auth/sudir/login') &&
        !(uri?.queryParameters.containsKey('code') ?? false)) {
      return false;
    }
    return true;
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  /// Single-flight, timeout-guarded, reentrancy-safe session extractor.
  /// Checks native Android `CookieManager` first (no JS-thread blocking), falls
  /// back to bounded `document.cookie` / `localStorage` inspection on MESH pages,
  /// and cleanly unmounts the WebView before popping back into MEShUp.
  Future<void> _tryExtractSession({required bool manual}) async {
    if (_captured || _extracting || _detachingWebView || !mounted) return;
    _extracting = true;

    try {
      // Refresh live main-frame URL from WebView in case an internal redirect
      // or SPA history change did not emit a navigation callback.
      var effectiveUrl = _lastUrl;
      try {
        final liveUrl = await _controller
            .currentUrl()
            .timeout(const Duration(milliseconds: 600));
        if (liveUrl != null && liveUrl.trim().isNotEmpty) {
          effectiveUrl = liveUrl.trim();
          _noteMainFrameUrl(effectiveUrl);
        }
      } catch (_) {}

      final probeUrls = <String>[
        ..._cookieProbeUrls,
        if (_isStrictMeshDiaryUrl(effectiveUrl) &&
            !_cookieProbeUrls.contains(effectiveUrl))
          effectiveUrl,
      ];

      final cookiesByUrl = <String, String>{};
      try {
        final nativeCookies = await NativeBridge.getAndroidCookies(probeUrls)
            .timeout(const Duration(milliseconds: 1400));
        cookiesByUrl.addAll(nativeCookies);
      } catch (_) {}

      if (_captured || !mounted) return;

      bool canAutoAccept(AuthSession s) {
        if (manual) return true;
        // Freshly issued token during this login flow -> accept immediately!
        if (_initialCookieSnapshotReady && s.token != _preExistingToken) {
          return true;
        }
        // Valid pre-existing SSO session that already landed on school.mos.ru -> accept!
        if (_isPostAuthMeshUrl(effectiveUrl)) return true;
        if (_sawExternalAuthStep && _isStrictMeshDiaryUrl(effectiveUrl)) {
          return true;
        }
        return false;
      }

      var parsed = AuthSession.parseFromCookies(cookiesByUrl);
      if (parsed != null && !parsed.isExpired && canAutoAccept(parsed)) {
        await _finishWithResult(parsed);
        return;
      }

      // Bounded JS fallback for non-HttpOnly document.cookie or SPA localStorage
      // tokens while on strict MESH diary origins.
      if (_isStrictMeshDiaryUrl(effectiveUrl)) {
        try {
          final jsRaw = await _controller
              .runJavaScriptReturningResult(
                '(function(){try{'
                'if(location.origin!=="https://school.mos.ru")return "";'
                'var c=document.cookie||"";'
                'var t="";'
                'try{t=localStorage.getItem("aupd_token")||localStorage.getItem("auth_token")||"";}catch(e){}'
                'if(t&&c.indexOf("aupd_token=")<0){c=(c?c+"; ":"")+"aupd_token="+t;}'
                'return c;'
                '}catch(e){return "";}})()',
              )
              .timeout(const Duration(milliseconds: 1100));
          var cleaned = jsRaw.toString().trim();
          if (cleaned.startsWith('"') && cleaned.endsWith('"') && cleaned.length >= 2) {
            cleaned = cleaned
                .substring(1, cleaned.length - 1)
                .replaceAll(r'\"', '"')
                .replaceAll(r'\\', r'\');
          }
          if (cleaned.isNotEmpty && cleaned != 'null') {
            cookiesByUrl['https://school.mos.ru/js'] = cleaned;
          }
        } catch (_) {}

        if (_captured || !mounted) return;
        parsed = AuthSession.parseFromCookies(cookiesByUrl);
        if (parsed != null && !parsed.isExpired && canAutoAccept(parsed)) {
          await _finishWithResult(parsed);
          return;
        }
      }

      if (manual && mounted) {
        showAppSnackBar(context,
          const SnackBar(
            content: Text(
              'Вход ещё не завершён — войдите в аккаунт mos.ru и дождитесь перехода в МЭШ',
            ),
          ),
        );
      }
    } finally {
      _extracting = false;
    }
  }

  Future<void> _finishWithResult(AuthSession? result) async {
    if (_captured || !mounted) return;
    _captured = true;
    _pollTimer?.cancel();

    // Dismiss soft keyboard cleanly before detaching Android WebView surface.
    FocusManager.instance.primaryFocus?.unfocus();
    final route = ModalRoute.of(context);
    setState(() => _detachingWebView = true);

    // Let Flutter remove the native Android WebView surface before popping the route.
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 60));

    if (!mounted) return;
    if (route != null && route.isActive) {
      if (route.isCurrent) {
        Navigator.of(context).pop(result);
      } else {
        Navigator.of(context).removeRoute(route);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _detachingWebView,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _finishWithResult(null);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.close_rounded),
            tooltip: 'Закрыть',
            onPressed: () => _finishWithResult(null),
          ),
          title: const Text(
            'Вход через mos.ru',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          actions: [
            if (!_detachingWebView)
              TextButton(
                onPressed: () => _tryExtractSession(manual: true),
                child: const Text('Готово'),
              ),
          ],
          bottom: !_detachingWebView && _progress > 0 && _progress < 100
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(2.5),
                  child: LinearProgressIndicator(value: _progress / 100),
                )
              : null,
        ),
        body: _detachingWebView
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    CircularProgressIndicator(strokeWidth: 2.5),
                    SizedBox(height: 14),
                    Text(
                      'Открываем дневник...',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              )
            : WebViewWidget(controller: _controller),
      ),
    );
  }
}
