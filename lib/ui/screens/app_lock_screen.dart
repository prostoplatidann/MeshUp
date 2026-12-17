import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/mesh_theme.dart';
import '../../state/app_controller.dart';

/// Full-screen PIN + Android Fingerprint lock screen covering the entire app
/// whenever [AppController.isAppLocked] is active.
class AppLockScreen extends StatefulWidget {
  final AppController ctrl;

  const AppLockScreen({super.key, required this.ctrl});

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  int get _pinLength => widget.ctrl.pinLength;

  String _entered = '';
  bool _verifying = false;
  String? _errorText;
  int _lockoutSec = 0;
  Timer? _lockoutTimer;
  bool _autoPromptedBio = false;

  @override
  void initState() {
    super.initState();
    _initLockState();
  }

  @override
  void dispose() {
    _lockoutTimer?.cancel();
    super.dispose();
  }

  Future<void> _initLockState() async {
    final sec = await widget.ctrl.getPinLockoutSeconds();
    if (!mounted) return;
    if (sec > 0) {
      _startLockoutCountdown(sec);
    }
    if (!_autoPromptedBio && widget.ctrl.canUseBiometricUnlock) {
      _autoPromptedBio = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _triggerBiometric();
      });
    }
  }

  void _startLockoutCountdown(int seconds) {
    _lockoutTimer?.cancel();
    setState(() {
      _lockoutSec = seconds;
      _entered = '';
    });
    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_lockoutSec <= 1) {
        t.cancel();
        setState(() {
          _lockoutSec = 0;
          _errorText = null;
        });
      } else {
        setState(() => _lockoutSec--);
      }
    });
  }

  Future<void> _triggerBiometric() async {
    if (_verifying || !widget.ctrl.canUseBiometricUnlock) return;
    await widget.ctrl.unlockWithBiometric();
  }

  Future<void> _onDigit(String digit) async {
    if (_verifying || _lockoutSec > 0 || _entered.length >= _pinLength) return;
    unawaited(HapticFeedback.lightImpact());
    final next = '$_entered$digit';
    setState(() {
      _entered = next;
      _errorText = null;
    });
    if (next.length == _pinLength) {
      setState(() => _verifying = true);
      final res = await widget.ctrl.verifyPin(next, unlockOnSuccess: true);
      if (!mounted || res.ok) return;
      unawaited(HapticFeedback.heavyImpact());
      if (res.lockoutSec > 0) {
        _verifying = false;
        _startLockoutCountdown(res.lockoutSec);
      } else {
        final left = (5 - res.failedAttempts).clamp(1, 5);
        setState(() {
          _verifying = false;
          _entered = '';
          _errorText = res.failedAttempts >= 3
              ? 'Неверный код-пароль (до паузы осталось попыток: $left)'
              : 'Неверный код-пароль';
        });
      }
    }
  }

  void _onBackspace() {
    if (_verifying || _entered.isEmpty) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _entered = _entered.substring(0, _entered.length - 1);
    });
  }

  // This lock sits above the app Navigator. Never push recovery onto the
  // hidden diary stack (which might contain a lesson, profile or WebView).
  bool _confirmReset = false;

  String _formatCountdown(int totalSec) {
    final m = totalSec ~/ 60;
    final s = totalSec % 60;
    if (m <= 0) return '$s сек';
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final showBio = widget.ctrl.canUseBiometricUnlock;

    if (_confirmReset) {
      return Scaffold(
        body: _LockBackdrop(
          child: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: AlertDialog(
                  scrollable: true,
                  backgroundColor: cs.surfaceContainerHigh,
                  surfaceTintColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                    side: BorderSide(color: cs.outline),
                  ),
                  titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
                  contentPadding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
                  title: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: cs.error.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.lock_reset_rounded,
                          size: 19,
                          color: cs.error,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(child: Text('Сбросить код-пароль?')),
                    ],
                  ),
                  content: const Text(
                    'Приложение удалит сессию МЭШ, cookies встроенного браузера и офлайн-снимок дневника. Затем потребуется войти заново.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => setState(() => _confirmReset = false),
                      child: const Text('Отмена'),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: cs.error,
                        foregroundColor: cs.onError,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: widget.ctrl.forgotPinResetAll,
                      child: const Text('Выйти и сбросить'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: _LockBackdrop(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxHeight < 720;
              final tight = constraints.maxWidth < 340;
              final hPad = tight ? 16.0 : 24.0;
              final vPad = compact ? 10.0 : 16.0;
              final btnSize = compact ? 58.0 : 68.0;
              final rowGap = compact ? 4.0 : 7.0;
              final hasBanner = _errorText != null || _lockoutSec > 0;
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(hPad, vPad, hPad, vPad),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (constraints.maxHeight - vPad * 2)
                        .clamp(0.0, double.infinity),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _LockLogo(size: compact ? 60 : 72),
                      SizedBox(height: compact ? 10 : 16),
                      Text(
                        'Введите код-пароль',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: MeshFonts.display,
                          fontSize: compact ? 21 : 23,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                          height: 1.2,
                          color: cs.onSurface,
                        ),
                      ),
                      SizedBox(height: compact ? 8 : 10),
                      if (_lockoutSec > 0)
                        _LockNotice(
                          icon: Icons.timer_outlined,
                          text:
                              'Слишком много попыток. Повторите через ${_formatCountdown(_lockoutSec)}',
                          color: cs.error,
                        )
                      else if (_errorText != null)
                        _LockNotice(
                          icon: Icons.error_outline_rounded,
                          text: _errorText!,
                          color: cs.error,
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            'МЭШап защищён кодом доступа',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: MeshFonts.body,
                              fontSize: 13,
                              height: 1.35,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      SizedBox(height: compact ? 10 : 16),
                      _PinDotsCard(
                        child: _PinDotsIndicator(
                          length: _pinLength,
                          filled: _entered.length,
                          hasError: hasBanner,
                          busy: _verifying,
                        ),
                      ),
                      SizedBox(height: compact ? 12 : 22),
                      _NumericPinKeypad(
                        disabled: _verifying || _lockoutSec > 0,
                        onDigit: _onDigit,
                        onBackspace: _onBackspace,
                        buttonSize: btnSize,
                        rowGap: rowGap,
                        leftAction: showBio
                            ? _KeypadIconButton(
                                icon: Icons.fingerprint_rounded,
                                tooltip: 'Войти по отпечатку пальца',
                                color: cs.primary,
                                background:
                                    cs.primary.withValues(alpha: 0.14),
                                borderColor:
                                    cs.primary.withValues(alpha: 0.38),
                                onTap: _triggerBiometric,
                              )
                            : null,
                      ),
                      SizedBox(height: compact ? 6 : 12),
                      TextButton(
                        onPressed: _verifying
                            ? null
                            : () => setState(() => _confirmReset = true),
                        style: TextButton.styleFrom(
                          foregroundColor: cs.onSurfaceVariant,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          textStyle: const TextStyle(
                            fontFamily: MeshFonts.body,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        child: const Text('Забыли код-пароль?'),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// REUSABLE PIN SETUP / CHANGE / VERIFY PAGE (for Settings)
// ============================================================================

enum PinFlowMode {
  create, // Enter new PIN -> Confirm new PIN -> Save
  change, // Verify current PIN -> Enter new PIN -> Confirm -> Save
  verifyOnly, // Verify current PIN (or biometric) -> returns true
}

class PinFlowPage extends StatefulWidget {
  final AppController ctrl;
  final PinFlowMode mode;

  const PinFlowPage({
    super.key,
    required this.ctrl,
    required this.mode,
  });

  @override
  State<PinFlowPage> createState() => _PinFlowPageState();
}

class _PinFlowPageState extends State<PinFlowPage> {
  int get _pinLength => _step == 0 ? widget.ctrl.pinLength : 6;

  // 0 = verify existing, 1 = enter new, 2 = confirm new
  late int _step;
  String _firstNewPin = '';
  String _entered = '';
  bool _busy = false;
  String? _errorText;
  int _lockoutSec = 0;
  Timer? _lockoutTimer;

  @override
  void initState() {
    super.initState();
    _step = widget.mode == PinFlowMode.create ? 1 : 0;
  }

  @override
  void dispose() {
    _lockoutTimer?.cancel();
    super.dispose();
  }

  String get _appBarTitle {
    switch (widget.mode) {
      case PinFlowMode.create:
        return 'Установка кода-пароля';
      case PinFlowMode.change:
        return 'Смена кода-пароля';
      case PinFlowMode.verifyOnly:
        return 'Подтверждение';
    }
  }

  String get _headline {
    if (_step == 0) return 'Введите текущий код-пароль';
    if (_step == 1) return 'Придумайте 6-значный код';
    return 'Повторите новый код';
  }

  String get _subtitle {
    if (_step == 0) return 'Для изменения настроек безопасности';
    if (_step == 1) {
      return 'Код хэшируется алгоритмом PBKDF2-SHA256 и защищается Android Keystore';
    }
    return 'Введите те же 6 цифр ещё раз';
  }

  void _startLockout(int sec) {
    _lockoutTimer?.cancel();
    setState(() {
      _lockoutSec = sec;
      _entered = '';
    });
    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_lockoutSec <= 1) {
        t.cancel();
        setState(() {
          _lockoutSec = 0;
          _errorText = null;
        });
      } else {
        setState(() => _lockoutSec--);
      }
    });
  }

  Future<void> _onDigit(String d) async {
    if (_busy || _lockoutSec > 0 || _entered.length >= _pinLength) return;
    unawaited(HapticFeedback.lightImpact());
    final next = '$_entered$d';
    setState(() {
      _entered = next;
      _errorText = null;
    });
    if (next.length < _pinLength) return;

    if (_step == 0) {
      setState(() => _busy = true);
      final res = await widget.ctrl.verifyPin(next);
      if (!mounted) return;
      if (res.ok) {
        if (widget.mode == PinFlowMode.verifyOnly) {
          Navigator.of(context).pop(true);
          return;
        }
        setState(() {
          _busy = false;
          _step = 1;
          _entered = '';
          _errorText = null;
        });
      } else {
        unawaited(HapticFeedback.heavyImpact());
        if (res.lockoutSec > 0) {
          _busy = false;
          _startLockout(res.lockoutSec);
        } else {
          setState(() {
            _busy = false;
            _entered = '';
            _errorText = 'Неверный текущий код';
          });
        }
      }
      return;
    }

    if (_step == 1) {
      setState(() {
        _firstNewPin = next;
        _step = 2;
        _entered = '';
        _errorText = null;
      });
      return;
    }

    // Step 2: confirm new PIN
    if (next != _firstNewPin) {
      unawaited(HapticFeedback.heavyImpact());
      setState(() {
        _firstNewPin = '';
        _step = 1;
        _entered = '';
        _errorText = 'Коды не совпали — попробуйте снова';
      });
      return;
    }

    setState(() => _busy = true);
    final saved = await widget.ctrl.setupOrChangePin(next);
    _firstNewPin = '';
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _busy = false;
        _step = 1;
        _entered = '';
        _errorText = 'Не удалось сохранить код в защищённом хранилище';
      });
    }
  }

  void _onBackspace() {
    if (_busy || _entered.isEmpty) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() => _entered = _entered.substring(0, _entered.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final totalSteps = widget.mode == PinFlowMode.change
        ? 3
        : (widget.mode == PinFlowMode.create ? 2 : 1);
    final currentStep = widget.mode == PinFlowMode.create
        ? (_step - 1).clamp(0, 1)
        : _step.clamp(0, 2);
    final hasNotice = _lockoutSec > 0 || _errorText != null;
    final noticeText = _lockoutSec > 0
        ? 'Подождите $_lockoutSec сек перед следующей попыткой'
        : (_errorText ?? _subtitle);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _appBarTitle,
          style: const TextStyle(
            fontFamily: MeshFonts.display,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.2,
          ),
        ),
      ),
      body: _LockBackdrop(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxHeight < 680;
              final tight = constraints.maxWidth < 340;
              final hPad = tight ? 16.0 : 24.0;
              final vPad = compact ? 8.0 : 14.0;
              final btnSize = compact ? 56.0 : 66.0;
              final rowGap = compact ? 3.5 : 7.0;
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(hPad, vPad, hPad, vPad),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (constraints.maxHeight - vPad * 2)
                        .clamp(0.0, double.infinity),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: compact ? 54 : 64,
                        height: compact ? 54 : 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              cs.primary.withValues(alpha: 0.20),
                              cs.secondary.withValues(alpha: 0.14),
                            ],
                          ),
                          border: Border.all(
                            color: cs.primary.withValues(alpha: 0.30),
                          ),
                        ),
                        child: Icon(
                          Icons.lock_outline_rounded,
                          size: compact ? 25 : 29,
                          color: cs.primary,
                        ),
                      ),
                      SizedBox(height: compact ? 8 : 12),
                      _PinStepDots(
                        total: totalSteps,
                        current: currentStep,
                        activeColor: cs.primary,
                      ),
                      SizedBox(height: compact ? 8 : 12),
                      Text(
                        _headline,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: MeshFonts.display,
                          fontSize: compact ? 19 : 21,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                          height: 1.2,
                          color: cs.onSurface,
                        ),
                      ),
                      SizedBox(height: compact ? 6 : 8),
                      if (hasNotice)
                        _LockNotice(
                          icon: _lockoutSec > 0
                              ? Icons.timer_outlined
                              : Icons.error_outline_rounded,
                          text: noticeText,
                          color: cs.error,
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            noticeText,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: MeshFonts.body,
                              fontSize: 12.5,
                              height: 1.38,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      SizedBox(height: compact ? 10 : 18),
                      _PinDotsCard(
                        child: _PinDotsIndicator(
                          length: _pinLength,
                          filled: _entered.length,
                          hasError: hasNotice,
                          busy: _busy,
                        ),
                      ),
                      SizedBox(height: compact ? 10 : 20),
                      _NumericPinKeypad(
                        disabled: _busy || _lockoutSec > 0,
                        onDigit: _onDigit,
                        onBackspace: _onBackspace,
                        buttonSize: btnSize,
                        rowGap: rowGap,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// SHARED PIN KEYPAD & DOTS WIDGETS
// ============================================================================

/// Calm warm gradient backdrop shared by the lock screen and PIN flow.
class _LockBackdrop extends StatelessWidget {
  final Widget child;

  const _LockBackdrop({required this.child});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.alphaBlend(cs.primary.withValues(alpha: 0.08), cs.surface),
            cs.surface,
            Color.alphaBlend(cs.secondary.withValues(alpha: 0.05), cs.surface),
          ],
          stops: const [0.0, 0.45, 1.0],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -100,
            right: -80,
            child: IgnorePointer(
              child: Container(
                width: 250,
                height: 250,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      cs.secondary.withValues(alpha: 0.18),
                      cs.secondary.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -120,
            left: -90,
            child: IgnorePointer(
              child: Container(
                width: 290,
                height: 290,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      cs.primary.withValues(alpha: 0.12),
                      cs.primary.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(child: child),
        ],
      ),
    );
  }
}

class _LockLogo extends StatelessWidget {
  final double size;

  const _LockLogo({required this.size});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            cs.primary.withValues(alpha: 0.22),
            cs.secondary.withValues(alpha: 0.16),
          ],
        ),
        border: Border.all(color: cs.primary.withValues(alpha: 0.30)),
        boxShadow: [
          BoxShadow(
            color: cs.primary.withValues(alpha: 0.16),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipOval(
        child: Image.asset(
          'assets/icons/icon128.png',
          width: size - 8,
          height: size - 8,
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}

class _LockNotice extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;

  const _LockNotice({
    required this.icon,
    required this.text,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: MeshFonts.body,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.35,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PinDotsCard extends StatelessWidget {
  final Widget child;

  const _PinDotsCard({required this.child});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: cs.outlineVariant.withValues(alpha: 0.75),
          ),
        ),
        child: child,
      ),
    );
  }
}

class _PinStepDots extends StatelessWidget {
  final int total;
  final int current;
  final Color activeColor;

  const _PinStepDots({
    required this.total,
    required this.current,
    required this.activeColor,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (total <= 1) return const SizedBox(height: 6);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < total; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == current ? 24 : 8,
            height: 6,
            decoration: BoxDecoration(
              color: i == current
                  ? activeColor
                  : (i < current
                      ? activeColor.withValues(alpha: 0.5)
                      : cs.outline.withValues(alpha: 0.6)),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
      ],
    );
  }
}

class _PinDotsIndicator extends StatelessWidget {
  final int length;
  final int filled;
  final bool hasError;
  final bool busy;

  const _PinDotsIndicator({
    required this.length,
    required this.filled,
    required this.hasError,
    required this.busy,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (busy) {
      return const SizedBox(
        height: 22,
        width: 22,
        child: CircularProgressIndicator(strokeWidth: 2.4),
      );
    }
    return SizedBox(
      height: 22,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(length, (i) {
          final active = i < filled;
          final color = hasError ? cs.error : cs.primary;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            margin: const EdgeInsets.symmetric(horizontal: 5),
            width: active ? 16 : 12,
            height: active ? 16 : 12,
            decoration: BoxDecoration(
              color: active ? color : cs.surfaceContainerHigh,
              shape: BoxShape.circle,
              border: Border.all(
                color: hasError
                    ? cs.error.withValues(alpha: active ? 0.0 : 0.55)
                    : (active ? color : cs.outline),
                width: 1.5,
              ),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.35),
                        blurRadius: 8,
                      ),
                    ]
                  : null,
            ),
          );
        }),
      ),
    );
  }
}

class _NumericPinKeypad extends StatelessWidget {
  final bool disabled;
  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final Widget? leftAction;
  final double buttonSize;
  final double rowGap;

  const _NumericPinKeypad({
    required this.disabled,
    required this.onDigit,
    required this.onBackspace,
    this.leftAction,
    this.buttonSize = 68,
    this.rowGap = 7,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget rowOf(List<Widget> children) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: rowGap),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: children,
        ),
      );
    }

    Widget numBtn(String d) {
      return SizedBox(
        width: buttonSize,
        height: buttonSize,
        child: Material(
          color: cs.surfaceContainerHigh,
          shape: CircleBorder(
            side: BorderSide(color: cs.outline.withValues(alpha: 0.55)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: disabled ? null : () => onDigit(d),
            splashColor: cs.primary.withValues(alpha: 0.14),
            highlightColor: cs.primary.withValues(alpha: 0.07),
            child: Center(
              child: Text(
                d,
                style: TextStyle(
                  fontFamily: MeshFonts.display,
                  fontSize: buttonSize * 0.40,
                  fontWeight: FontWeight.w700,
                  height: 1,
                  color: disabled
                      ? cs.onSurfaceVariant.withValues(alpha: 0.45)
                      : cs.onSurface,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 310),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          rowOf([numBtn('1'), numBtn('2'), numBtn('3')]),
          rowOf([numBtn('4'), numBtn('5'), numBtn('6')]),
          rowOf([numBtn('7'), numBtn('8'), numBtn('9')]),
          rowOf([
            SizedBox(
              width: buttonSize,
              height: buttonSize,
              child: leftAction ?? const SizedBox.shrink(),
            ),
            numBtn('0'),
            SizedBox(
              width: buttonSize,
              height: buttonSize,
              child: _KeypadIconButton(
                icon: Icons.backspace_outlined,
                tooltip: 'Стереть',
                color: cs.onSurfaceVariant,
                onTap: disabled ? null : onBackspace,
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

class _KeypadIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback? onTap;
  final Color? background;
  final Color? borderColor;

  const _KeypadIconButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
    this.background,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: background ?? Colors.transparent,
        shape: CircleBorder(
          side: borderColor != null
              ? BorderSide(color: borderColor!)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: const CircleBorder(),
          splashColor: cs.primary.withValues(alpha: 0.14),
          highlightColor: cs.primary.withValues(alpha: 0.07),
          onTap: onTap,
          child: Center(
            child: Icon(
              icon,
              size: 26,
              color: onTap == null
                  ? color.withValues(alpha: 0.45)
                  : color,
            ),
          ),
        ),
      ),
    );
  }
}
