import 'dart:async';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../core/models/auth_session.dart';
import '../../core/services/native_bridge.dart';
import '../../state/app_controller.dart';

class AuthScreen extends StatefulWidget {
  final AppController ctrl;

  const AuthScreen({super.key, required this.ctrl});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _busy = false;

  Future<void> _openMosRuLogin() async {
    final session = await Navigator.of(context).push<AuthSession>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const _MosRuLoginPage(),
      ),
    );
    if (session == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.ctrl.loginWithSession(session);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось войти: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openManualTokenDialog() async {
    final tokenCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Вход по токену'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Вставьте JWT-токен (cookie aupd_token или auth_token с school.mos.ru):',
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(ctx).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: tokenCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'eyJhbGciOi...',
                border: OutlineInputBorder(),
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
    );
    final raw = tokenCtrl.text.trim();
    tokenCtrl.dispose();

    if (ok != true || raw.isEmpty || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.ctrl.loginWithSession(
        AuthSession(
          token: raw.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), ''),
          savedAtMs: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Токен не принят: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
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
                        width: 86,
                        height: 86,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'МЭШап',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Быстрый и тёмный электронный дневник для Android',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 24),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: const [
                          _FeatureItem(
                            icon: Icons.calendar_today_rounded,
                            title: 'Умное расписание',
                            subtitle: 'Учителя, кликабельные замены, ЦДЗ и прямые ссылки в ДЗ',
                          ),
                          SizedBox(height: 12),
                          _FeatureItem(
                            icon: Icons.restaurant_rounded,
                            title: 'МЭШ Еда в переменах',
                            subtitle: 'Завтрак и обед показываются прямо в нужной перемене',
                          ),
                          SizedBox(height: 12),
                          _FeatureItem(
                            icon: Icons.calculate_rounded,
                            title: 'Виртуальные оценки',
                            subtitle: 'Калькулятор среднего балла и расчёт пятёрок до цели',
                          ),
                          SizedBox(height: 12),
                          _FeatureItem(
                            icon: Icons.download_done_rounded,
                            title: 'Умное сохранение файлов',
                            subtitle: 'Конструктор имён при скачивании материалов из ДЗ',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    onPressed: _busy ? null : _openMosRuLogin,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.login_rounded),
                    label: const Text(
                      'Войти через mos.ru',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => widget.ctrl.enterDemoMode(),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: const Icon(Icons.play_circle_outline_rounded),
                    label: const Text(
                      'Открыть демо-режим',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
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
                  const SizedBox(height: 10),
                  Text(
                    'Пароль вводится только на официальном сайте mos.ru. '
                    'Токен хранится локально на устройстве.',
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
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(height: 2),
              Text(subtitle, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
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
  bool _captured = false;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _progress = p);
          },
          onPageFinished: (url) {
            _tryExtractSession(url);
          },
          onNavigationRequest: (req) {
            if (req.url.contains('school.mos.ru') || req.url.contains('dnevnik.mos.ru')) {
              unawaited(_tryExtractSession(req.url));
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(_loginUrl));

    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _tryExtractSession('poll');
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _tryExtractSession(String triggerUrl) async {
    if (_captured || !mounted) return;

    final cookiesByUrl = <String, String>{};
    try {
      final nativeCookies = await NativeBridge.getAndroidCookies();
      cookiesByUrl.addAll(nativeCookies);
    } catch (_) {}

    try {
      final jsRaw = await _controller.runJavaScriptReturningResult('document.cookie');
      final cleaned = jsRaw.toString().replaceAll(RegExp(r'^"|"$'), '');
      if (cleaned.isNotEmpty && cleaned != 'null') {
        cookiesByUrl['https://school.mos.ru/js'] = cleaned;
      }
    } catch (_) {}

    final parsed = AuthSession.parseFromCookies(cookiesByUrl);
    if (parsed != null && !parsed.isExpired) {
      _captured = true;
      _pollTimer?.cancel();
      if (mounted) {
        Navigator.of(context).pop(parsed);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Вход через mos.ru',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        actions: [
          TextButton(
            onPressed: () => _tryExtractSession('manual'),
            child: const Text('Готово'),
          ),
        ],
        bottom: _progress > 0 && _progress < 100
            ? PreferredSize(
                preferredSize: const Size.fromHeight(3),
                child: LinearProgressIndicator(value: _progress / 100),
              )
            : null,
      ),
      body: WebViewWidget(controller: _controller),
    );
  }
}
