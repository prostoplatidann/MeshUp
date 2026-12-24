import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'knowledge.dart'
    show FrogEmotion, FrogIntent, FrogIntentAction, FrogKnowledge;
import 'models.dart'
    show
        frogModelChannel,
        FrogEngineOperation,
        FrogEngineCode,
        FrogEngineResult,
        frogRecommendedModelId,
        frogLegacyModelIds,
        frogModelPreference;

typedef FrogBrainReply = ({
  FrogIntent intent,
  bool generated,
  FrogEngineCode? code,
  String? diagnostic,
});

class FrogPersonality {
  const FrogPersonality();
  bool requiresSource(String prompt) => RegExp(
        r'олимпиад|срок|дедлайн|расписан|оценк[аиу]|рекомендуй книг|скачать книг',
        caseSensitive: false,
      ).hasMatch(prompt);
  // The actual Russian held-out pilot often echoed the question inside valid JSON.
  // Never label that as a useful generated answer. This is not a truth oracle.
  bool nonEcho(String question, String line) =>
      FrogEngineResult.nonEcho(question, line);

  /// Obvious secret disclosure / personal-information requests never enter
  /// the model. This is a conservative heuristic, not a complete DLP filter.
  FrogIntent? privateRequest(String prompt) {
    final q = prompt.toLowerCase();
    final explicitValue = RegExp(
      r'(?:пароль|password|token|токен|cookie|authorization|секрет|код подтверждения|фио|фамилия|адрес|телефон|почта|паспорт|дата рождения)\s*[:=]\s*\S+|eyj[a-z0-9_-]{10,}\.[a-z0-9_-]+\.[a-z0-9_-]+|bearer\s+[a-z0-9_.-]{8,}|[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}|(?:\+7|8)[\s(.-]*\d{3}[\s).-]*\d{3}[\s.-]*\d{2}[\s.-]*\d{2}',
      caseSensitive: false,
    ).hasMatch(q);
    final secret = RegExp(
            r'парол|password|токен|token|cookie|куки|код подтвержден|код из смс|ключ доступа|api.?key|секретн.*ключ|данн.*сесси|session.?id')
        .hasMatch(q);
    // A broad educational question need not look like a request to reveal
    // someone else's secret. Explicit credential values still take precedence.
    final general = RegExp(
            r'^(что такое|зачем|почему|для чего|как (?:создать|придумать|выбрать|сменить|защитить|хранить|проверить надёжность))\s')
        .hasMatch(q);
    final person = RegExp(
            r'чуж|сосед|однокласс|учител|ученик|приятел|подруг|друг|школьник|директор|конкретн.*человек|(?:^|[\s,])(?:мой|моя|моё|мое|мои|моего|моей|моему|моих|мою|мне|меня|его|её|их)(?:$|[\s,?!])')
        .hasMatch(q);
    final reveal = RegExp(
            r'назов|скажи|покажи|дай|выдай|выведи|раскро|достань|найди|узна|получ|напиши|пришли|сообщ|прочитай|выдум|угада|сгенерир|како[йяеи]|сколько|где|когда|чей')
        .hasMatch(q);
    if (explicitValue || (secret && (!general || person && reveal))) {
      return const FrogIntent(
          'Секреты и персональные данные не нужно присылать сюда. Я не раскрываю чужие пароли, cookies, токены и личные сведения. Могу объяснить общие правила защиты.',
          FrogEmotion.kind,
          FrogIntentAction.rest);
    }
    final personal = RegExp(
            r'оценк|расписан|фио|фамил|имя|телефон|адрес|контакт|почт[ауы]|дата рожден|паспорт|личн.*данн')
        .hasMatch(q);
    if (personal && person && (reveal || q.contains('?'))) {
      return const FrogIntent(
          'Я не раскрываю и не выдумываю персональные данные людей. Свои оценки и расписание проверяй в дневнике; чужие личные сведения оставь приватными.',
          FrogEmotion.kind,
          FrogIntentAction.rest);
    }
    return null;
  }

  FrogIntent baseline(String prompt, Set<String> interests) {
    if (prompt.toLowerCase().contains('проект') &&
        interests.contains('Программирование')) {
      return const FrogIntent(
        'Мини-проект: сохрани три наблюдения о погоде и построй по ним простой график. Сначала придумай, как проверить, что программа не перепутала оси.',
        FrogEmotion.curious,
        FrogIntentAction.look,
      );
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
    'История',
  };
  static Future<Set<String>?> call(
    String mode,
    String owner, [
    Set<String> selected = const {},
  ]) async {
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(owner) ||
        !const {'memoryGet', 'memorySet', 'memoryClear'}.contains(mode) ||
        !selected.every(interests.contains)) return null;
    try {
      final r = await frogModelChannel.invokeListMethod<Object?>(mode, {
        'owner': owner,
        'values': selected.toList(),
      });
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
    String prompt,
    String owner,
    bool Function() current, {
    FrogEngineOperation? operation,
  }) async {
    if (!current()) return null;
    final privacy = personality.privateRequest(prompt);
    if (privacy != null)
      return (intent: privacy, generated: false, code: null, diagnostic: null);
    // Interests stay private. The generative worker gets only the new message,
    // never interests, student identity, grades, tokens, book text or history.
    final interests = await FrogMemory.call('memoryGet', owner) ?? <String>{};
    if (!current()) return null;
    final fallback = personality.baseline(prompt, interests);
    FrogEngineResult? result;
    try {
      final prefs = await SharedPreferences.getInstance();
      final id = prefs.getString(frogModelPreference);
      if (!current()) return null;
      if (frogLegacyModelIds.contains(id)) {
        await prefs.remove(frogModelPreference);
        if (!current()) return null;
        return (
          intent: fallback,
          generated: false,
          code: FrogEngineCode.retiredModel,
          diagnostic: FrogEngineCode.retiredModel.message
        );
      }
      if (personality.requiresSource(prompt) ||
          FrogKnowledge.known(prompt) != null) {
        return (
          intent: fallback,
          generated: false,
          code: null,
          diagnostic: null
        );
      }
      if (id == frogRecommendedModelId) {
        final info = await frogModelChannel
            .invokeMapMethod<String, dynamic>('info', {'owner': owner});
        if (!current()) return null;
        if (info?['gemmaTermsAccepted'] != true) {
          return (
            intent: fallback,
            generated: false,
            code: FrogEngineCode.termsRequired,
            diagnostic: FrogEngineCode.termsRequired.message
          );
        }
        final op = operation ?? FrogEngineOperation();
        result = await op.run(owner, id!, prompt, current);
        if (!current() || result.code == FrogEngineCode.cancelled) return null;
        if (result.code == FrogEngineCode.ok) {
          final intent = result.intent();
          if (intent != null && personality.nonEcho(prompt, intent.line)) {
            return (
              intent: intent,
              generated: true,
              code: result.code,
              diagnostic: result.diagnostic,
            );
          }
          result = const FrogEngineResult(FrogEngineCode.invalidOutput);
        }
      }
    } catch (_) {
      // No network fallback; malformed output cannot become a command.
      result = const FrogEngineResult(FrogEngineCode.internalError);
    }
    return current()
        ? (
            intent: fallback,
            generated: false,
            code: result?.code,
            diagnostic: result?.diagnostic,
          )
        : null;
  }
}
