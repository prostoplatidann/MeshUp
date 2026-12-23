/// Invalidate old UI/network completions synchronously when the user leaves.
abstract final class AccountPrivacy {
  static int _generation = 0;
  static int get generation => _generation;
  static void invalidate() => _generation++;
  static bool ownsPreference(String key) =>
      key.startsWith('meshup.publicOlympiads.v1.') ||
      key.startsWith('meshup.recommendations.v1.');
}
