import '../widgets/browser_file_policy.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../core/models/auth_session.dart';
import '../../core/services/app_diagnostics.dart';
import '../../core/theme/mesh_theme.dart';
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

    AuthSession? session;
    try {
      final route = MaterialPageRoute<AuthSession>(
        fullscreenDialog: true,
        builder: (_) => const _MosRuLoginPage(),
      );
      final navigator = Navigator.of(context);
      session = await widget.ctrl.withWebView(() async {
        final captured = await navigator.push(route);
        await route.completed;
        return captured;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _errorText = 'Не удалось очистить cookies. Повтори вход.');
      }
      return;
    }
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
      builder: (ctx) {
        final dcs = Theme.of(ctx).colorScheme;
        return StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            backgroundColor: dcs.surfaceContainerHigh,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: BorderSide(color: dcs.outline),
            ),
            titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
            contentPadding: const EdgeInsets.fromLTRB(22, 0, 22, 4),
            title: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: dcs.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(Icons.key_rounded, size: 18, color: dcs.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Вход по токену',
                    style: TextStyle(
                      fontFamily: MeshFonts.display,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                      color: dcs.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Вставьте JWT-токен (cookie aupd_token с school.mos.ru). '
                  'Токен защищается ключом Android Keystore и используется для дневника и отдельных запросов к API Библиотеки МЭШ.',
                  style: TextStyle(
                    fontFamily: MeshFonts.body,
                    fontSize: 13,
                    height: 1.4,
                    color: dcs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: tokenCtrl,
                  obscureText: obscure,
                  maxLines: 1,
                  autocorrect: false,
                  enableSuggestions: false,
                  enableIMEPersonalizedLearning: false,
                  decoration: InputDecoration(
                    hintText: 'eyJhbGciOi...',
                    fillColor: dcs.surfaceContainerLow,
                    prefixIcon: const Icon(Icons.vpn_key_outlined, size: 19),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: dcs.outline),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: dcs.outline),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: dcs.primary, width: 1.5),
                    ),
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
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Войти'),
              ),
            ],
          ),
        );
      },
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
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.alphaBlend(cs.primary.withValues(alpha: 0.10), cs.surface),
              cs.surface,
              Color.alphaBlend(cs.secondary.withValues(alpha: 0.06), cs.surface),
            ],
            stops: const [0.0, 0.45, 1.0],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: -90,
              right: -70,
              child: IgnorePointer(
                child: Container(
                  width: 240,
                  height: 240,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        cs.secondary.withValues(alpha: 0.20),
                        cs.secondary.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -110,
              left: -80,
              child: IgnorePointer(
                child: Container(
                  width: 280,
                  height: 280,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        cs.primary.withValues(alpha: 0.14),
                        cs.primary.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(30),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  cs.primary.withValues(alpha: 0.24),
                                  cs.secondary.withValues(alpha: 0.18),
                                ],
                              ),
                              border: Border.all(
                                color: cs.primary.withValues(alpha: 0.32),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: cs.primary.withValues(
                                    alpha: isDark ? 0.20 : 0.14,
                                  ),
                                  blurRadius: 26,
                                  offset: const Offset(0, 10),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(25),
                              child: Image.asset(
                                'assets/icons/icon128.png',
                                width: 84,
                                height: 84,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'МЭШап',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: MeshFonts.display,
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.6,
                            height: 1.12,
                            color: cs.onSurface,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Удобный дневник МЭШ с функциями МЭШап',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: MeshFonts.body,
                            fontSize: 15,
                            height: 1.35,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 22),
                        Container(
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: cs.outlineVariant.withValues(alpha: 0.7),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.18 : 0.05,
                                ),
                                blurRadius: 20,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              _FeatureItem(
                                icon: Icons.calendar_today_rounded,
                                accent: cs.primary,
                                title: 'Привычное расписание + ЦДЗ',
                                subtitle:
                                    'Учителя, замены, прямые ссылки, запуск ЦДЗ и баллы LRS',
                              ),
                              _featureDivider(cs),
                              _FeatureItem(
                                icon: Icons.grade_rounded,
                                accent: cs.secondary,
                                title: 'Хронологические и виртуальные оценки',
                                subtitle:
                                    'Оценки по порядку, расчёт балла с весами и цели',
                              ),
                              _featureDivider(cs),
                              _FeatureItem(
                                icon: Icons.restaurant_rounded,
                                accent: cs.tertiary,
                                title: 'Питание и баланс «Москвёнок»',
                                subtitle:
                                    'Меню в выбранных переменах и в разделе «Школа»',
                              ),
                              _featureDivider(cs),
                              _FeatureItem(
                                icon: Icons.tune_rounded,
                                accent: cs.primary,
                                title: 'Гибкая настройка интерфейса',
                                subtitle:
                                    '6 тем, настройка подсветки оценок и имён файлов',
                              ),
                            ],
                          ),
                        ),
                        if (_errorText != null) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
                            decoration: BoxDecoration(
                              color: cs.error.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: cs.error.withValues(alpha: 0.30),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.error_outline_rounded,
                                  size: 19,
                                  color: cs.error,
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Text(
                                    _errorText!,
                                    style: TextStyle(
                                      fontFamily: MeshFonts.body,
                                      fontSize: 13,
                                      height: 1.35,
                                      fontWeight: FontWeight.w500,
                                      color: cs.error,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 22),
                        FilledButton.icon(
                          onPressed: _busy ? null : _openMosRuLogin,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 16,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            textStyle: const TextStyle(
                              fontFamily: MeshFonts.display,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.1,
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
                              : const Icon(Icons.login_rounded, size: 21),
                          label: Text(
                            _busy ? 'Загружаем дневник...' : 'Войти через mos.ru',
                          ),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => widget.ctrl.enterDemoMode(),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 15,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            side: BorderSide(
                              color: cs.onSurfaceVariant.withValues(alpha: 0.35),
                            ),
                            backgroundColor: cs.surfaceContainerLow.withValues(
                              alpha: 0.55,
                            ),
                            foregroundColor: cs.onSurface,
                            textStyle: const TextStyle(
                              fontFamily: MeshFonts.body,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          icon: const Icon(
                            Icons.play_circle_outline_rounded,
                            size: 21,
                          ),
                          label: const Text('Открыть демо-режим'),
                        ),
                        const SizedBox(height: 6),
                        TextButton(
                          onPressed: _busy ? null : _openManualTokenDialog,
                          style: TextButton.styleFrom(
                            foregroundColor: cs.onSurfaceVariant,
                            textStyle: const TextStyle(
                              fontFamily: MeshFonts.body,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          child: const Text('Войти по токену вручную'),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerLow.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: cs.outlineVariant.withValues(alpha: 0.55),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: cs.tertiary.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Icon(
                                  Icons.lock_outline_rounded,
                                  size: 16,
                                  color: cs.tertiary,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Логин и пароль вводятся только на официальном сайте mos.ru. '
                                  'Данные сессии хранятся локально на вашем устройстве.',
                                  style: TextStyle(
                                    fontFamily: MeshFonts.body,
                                    fontSize: 12,
                                    height: 1.4,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _featureDivider(ColorScheme cs) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Divider(
          height: 1,
          thickness: 1,
          color: cs.outlineVariant.withValues(alpha: 0.55),
        ),
      );
}

class _FeatureItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color? accent;

  const _FeatureItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = accent ?? cs.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color.withValues(alpha: 0.22)),
            ),
            child: Icon(icon, size: 19, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: MeshFonts.display,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    height: 1.25,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontFamily: MeshFonts.body,
                    fontSize: 12.5,
                    height: 1.38,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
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
          onWebResourceError: (error) {
            if (error.isForMainFrame != false) {
              AppDiagnostics.instance.recordWebViewError(error.errorCode,
                  signIn: true);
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
            style: TextStyle(
              fontFamily: MeshFonts.display,
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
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
                  children: [
                    const CircularProgressIndicator(strokeWidth: 2.5),
                    const SizedBox(height: 14),
                    Text(
                      'Открываем дневник...',
                      style: TextStyle(
                        fontFamily: MeshFonts.display,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              )
            : WebViewWidget(controller: _controller),
      ),
    );
  }
}
