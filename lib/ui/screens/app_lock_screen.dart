import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  Future<void> _onForgotPin() async {
    final cs = Theme.of(context).colorScheme;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Сбросить код-пароль?'),
        content: const Text(
          'В целях безопасности при сбросе ПИН-кода приложение выйдет из аккаунта '
          'mos.ru и удалит локальный кэш. Потребуется войти заново.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: cs.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Выйти и сбросить'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.ctrl.forgotPinResetAll();
    }
  }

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

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            children: [
              const Spacer(flex: 2),
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Image.asset(
                  'assets/icons/icon128.png',
                  width: 56,
                  height: 56,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Введите код-пароль',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 36,
                child: Center(
                  child: _lockoutSec > 0
                      ? Text(
                          'Слишком много попыток. Повторите через ${_formatCountdown(_lockoutSec)}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: cs.error,
                          ),
                        )
                      : (_errorText != null
                          ? Text(
                              _errorText!,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: cs.error,
                              ),
                            )
                          : Text(
                              widget.ctrl.profile?.activeChild?.shortName ??
                                  'МЭШап защищён кодом доступа',
                              style: TextStyle(
                                fontSize: 13,
                                color: cs.onSurfaceVariant,
                              ),
                            )),
                ),
              ),
              const SizedBox(height: 18),
              _PinDotsIndicator(
                length: _pinLength,
                filled: _entered.length,
                hasError: _errorText != null || _lockoutSec > 0,
                busy: _verifying,
              ),
              const Spacer(flex: 2),
              _NumericPinKeypad(
                disabled: _verifying || _lockoutSec > 0,
                onDigit: _onDigit,
                onBackspace: _onBackspace,
                leftAction: showBio
                    ? _KeypadIconButton(
                        icon: Icons.fingerprint_rounded,
                        tooltip: 'Войти по отпечатку пальца',
                        color: cs.primary,
                        onTap: _triggerBiometric,
                      )
                    : null,
              ),
              const SizedBox(height: 14),
              TextButton(
                onPressed: _onForgotPin,
                child: Text(
                  'Забыли код-пароль?',
                  style: TextStyle(
                    fontSize: 13,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
              const Spacer(),
            ],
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
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _appBarTitle,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            children: [
              const Spacer(),
              Icon(Icons.lock_outline_rounded, size: 38, color: cs.primary),
              const SizedBox(height: 14),
              Text(
                _headline,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _lockoutSec > 0
                    ? 'Подождите $_lockoutSec сек перед следующей попыткой'
                    : (_errorText ?? _subtitle),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: _errorText != null || _lockoutSec > 0
                      ? FontWeight.w600
                      : FontWeight.w400,
                  color: _errorText != null || _lockoutSec > 0
                      ? cs.error
                      : cs.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 24),
              _PinDotsIndicator(
                length: _pinLength,
                filled: _entered.length,
                hasError: _errorText != null || _lockoutSec > 0,
                busy: _busy,
              ),
              const Spacer(flex: 2),
              _NumericPinKeypad(
                disabled: _busy || _lockoutSec > 0,
                onDigit: _onDigit,
                onBackspace: _onBackspace,
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// SHARED PIN KEYPAD & DOTS WIDGETS
// ============================================================================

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
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(length, (i) {
        final active = i < filled;
        final color = hasError
            ? cs.error
            : (active ? cs.primary : cs.surfaceContainerHighest);
        return AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          margin: const EdgeInsets.symmetric(horizontal: 10),
          width: active ? 16 : 14,
          height: active ? 16 : 14,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: active ? null : Border.all(color: cs.outline, width: 1.5),
          ),
        );
      }),
    );
  }
}

class _NumericPinKeypad extends StatelessWidget {
  final bool disabled;
  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final Widget? leftAction;

  const _NumericPinKeypad({
    required this.disabled,
    required this.onDigit,
    required this.onBackspace,
    this.leftAction,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget rowOf(List<Widget> children) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: children,
        ),
      );
    }

    Widget numBtn(String d) {
      return SizedBox(
        width: 72,
        height: 72,
        child: Material(
          color: cs.surfaceContainerHigh,
          shape: CircleBorder(side: BorderSide(color: cs.outline)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: disabled ? null : () => onDigit(d),
            child: Center(
              child: Text(
                d,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: disabled ? cs.onSurfaceVariant : cs.onSurface,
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
              width: 72,
              height: 72,
              child: leftAction ?? const SizedBox.shrink(),
            ),
            numBtn('0'),
            SizedBox(
              width: 72,
              height: 72,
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

  const _KeypadIconButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Center(child: Icon(icon, size: 28, color: color)),
      ),
    );
  }
}
