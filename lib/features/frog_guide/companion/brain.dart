import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'knowledge.dart'
    show FrogEmotion, FrogIntent, FrogIntentAction, FrogKnowledge;
import 'models.dart' show frogModelChannel;

typedef FrogBrainReply = ({FrogIntent intent, bool generated});

class FrogPersonality {
  const FrogPersonality();
  bool requiresSource(String prompt) => RegExp(
          r'олимпиад|срок|дедлайн|расписан|оценк[аиу]|рекомендуй книг|скачать книг',
          caseSensitive: false)
      .hasMatch(prompt);
  // The actual Russian held-out pilot often echoed the question inside valid JSON.
  // Never label that as a useful generated answer. This is not a truth oracle.
  bool nonEcho(String question, String line) {
    List<String> words(String v) =>
        RegExp(r'[а-яёa-z0-9]+', caseSensitive: false)
            .allMatches(v.toLowerCase())
            .map((x) => x.group(0)!)
            .toList();
    final a = words(question), b = words(line);
    if (b.length < 2 || a.join(' ') == b.join(' ')) return false;
    final aa = a.toSet(), bb = b.toSet();
    return !(aa.length >= 4 &&
        bb.length >= 4 &&
        aa.intersection(bb).length / aa.union(bb).length > .84);
  }

  FrogIntent baseline(String prompt, Set<String> interests) {
    if (prompt.toLowerCase().contains('проект') &&
        interests.contains('Программирование')) {
      return const FrogIntent(
          'Мини-проект: сохрани три наблюдения о погоде и построй по ним простой график. Сначала придумай, как проверить, что программа не перепутала оси.',
          FrogEmotion.curious,
          FrogIntentAction.look);
    }
    return FrogKnowledge.reply(prompt);
  }
}

class FrogMemory {
  static const interests = {
    'Наука',
    'Приключения',
    'Поэзия',
    'Программирование',
    'Фантастика',
    'История'
  };
  static Future<Set<String>?> call(String mode, String owner,
      [Set<String> selected = const {}]) async {
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(owner) ||
        !const {'memoryGet', 'memorySet', 'memoryClear'}.contains(mode) ||
        !selected.every(interests.contains)) return null;
    try {
      final r = await frogModelChannel.invokeListMethod<Object?>(
          mode, {'owner': owner, 'values': selected.toList()});
      return r == null
          ? null
          : r.whereType<String>().where(interests.contains).toSet();
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

class FrogBrain {
  const FrogBrain();
  static const personality = FrogPersonality();
  Future<FrogBrainReply?> answer(
      String prompt, String owner, bool Function() current) async {
    if (!current()) return null;
    // Interests stay private. The generative worker gets only the new message,
    // never interests, student identity, grades, tokens, book text or history.
    final interests = await FrogMemory.call('memoryGet', owner) ?? <String>{};
    if (!current()) return null;
    final fallback = personality.baseline(prompt, interests);
    if (personality.requiresSource(prompt) ||
        FrogKnowledge.known(prompt) != null)
      return (intent: fallback, generated: false);
    try {
      final id = (await SharedPreferences.getInstance())
          .getString('frog.verified_model.v1');
      if (!current()) return null;
      if (const {'q06', 'q17', 'q4'}.contains(id)) {
        final bytes = await frogModelChannel.invokeMethod<Uint8List>('answer', {
          'owner': owner,
          'model': id,
          'message': prompt
        }).timeout(const Duration(seconds: 78));
        if (!current()) return null;
        if (bytes != null && bytes.isNotEmpty && bytes.length <= 1800) {
          final intent = FrogIntent.parse(jsonDecode(utf8.decode(bytes)));
          if (intent != null && personality.nonEcho(prompt, intent.line))
            return (intent: intent, generated: true);
        }
      }
    } on TimeoutException {
      if (current()) await stop();
    } catch (_) {
      /* No network fallback; malformed output cannot become a command. */
    }
    return current() ? (intent: fallback, generated: false) : null;
  }

  static Future<void> stop() async {
    try {
      await frogModelChannel.invokeMethod('cancel');
    } catch (_) {}
  }
}
