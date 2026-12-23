/// A local app preference, not an account, analytics or notification setting.
enum FrogPresence {
  companion('Иногда рядом', 'Короткие появления и знакомство с приложением'),
  guideOnly('Только знакомство', 'Без контекстных появлений в дневнике'),
  off('Выключена', 'Без лягушки, анимаций и предложений знакомства');

  const FrogPresence(this.label, this.hint);
  final String label, hint;

  static FrogPresence decode(Object? raw) {
    if (raw == null) return companion; // Upgrade from beta.2.
    for (final item in values) {
      if (item.name == raw) return item;
    }
    return off; // Unknown future values must not accidentally turn it on.
  }
}
