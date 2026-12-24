enum FrogEmotion { calm, joyful, curious, kind }

enum FrogIntentAction { nod, look, hop, rest }

class FrogIntent {
  const FrogIntent(this.line, this.emotion, this.action);
  final String line;
  final FrogEmotion emotion;
  final FrogIntentAction action;
  static FrogIntent? parse(Object? v) {
    if (v is! Map ||
        v.length != 3 ||
        !v.keys.every((k) => const {'line', 'emotion', 'action'}.contains(k)))
      return null;
    final l = v['line'];
    if (l is! String ||
        l.trim().isEmpty ||
        l.runes.length > 220 ||
        RegExp(r'https?://|www\.|[\u0000-\u001f\u007f<>]', caseSensitive: false)
            .hasMatch(l)) return null;
    final e =
        FrogEmotion.values.where((x) => x.name == v['emotion']).firstOrNull;
    final a =
        FrogIntentAction.values.where((x) => x.name == v['action']).firstOrNull;
    return e == null || a == null ? null : FrogIntent(l.trim(), e, a);
  }
}

/// Explicit, local seed lessons. Dialogue does not promote guesses to facts.
class FrogKnowledge {
  static const facts = <({String term, String answer, String? source})>[
    (
      term: 'дроб',
      answer:
          'Знаменатель говорит, на сколько равных частей разрезали целое. Числитель показывает, сколько таких частей взяли. 3/4 пиццы больше половины: попробуй нарисовать четыре кусочка.',
      source: null
    ),
    (
      term: 'инерц',
      answer:
          'Если силы уравновешены, тело сохраняет скорость и направление. Когда автобус тормозит, пассажир по инерции продолжает двигаться вперёд.',
      source: null
    ),
    (
      term: 'фотосинт',
      answer:
          'Растение использует свет, чтобы из воды и углекислого газа получить органические вещества. При этом выделяется кислород. С чего бы ты начал опыт по сравнению листа на свету и в тени?',
      source: null
    ),
    (
      term: 'проект',
      answer:
          'Мини-проект на вечер: отмечай длину тени карандаша каждые полчаса. Запиши время, длину и погоду. Получится график, по которому можно проверить свою догадку.',
      source: null
    ),
    (
      term: 'олимпиад',
      answer:
          'В МЭШапе есть раздел «Олимпиады» с карточками и сайтами организаторов. Классы и сроки смотри в свежем положении конкретной олимпиады: я не буду угадывать дату.',
      source: 'https://rsr-olymp.ru/'
    ),
    (
      term: 'python',
      answer:
          'Попробуй нарисовать орнамент: turtle.forward(30), потом turtle.left(90). Четыре таких пары замкнут квадрат. С каким поворотом получится треугольник?',
      source: 'https://docs.python.org/3/library/turtle.html'
    ),
    (
      term: 'книг',
      answer:
          'Открой Читалку → Рекомендации и выбери интерес. Я покажу реальные находки каталога; скачать можно только доступное для этого издание.',
      source: null
    ),
  ];
  static ({String term, String answer, String? source})? known(String prompt) {
    final s = prompt.toLowerCase();
    final match = (s.contains('рюкзак') || s.contains('автобус')) &&
            (s.contains('тормож') || s.contains('остановк'))
        ? 'инерц'
        : s;
    return facts.where((x) => match.contains(x.term)).firstOrNull;
  }

  static FrogIntent reply(String prompt) {
    final s = prompt.toLowerCase();
    final hit = known(prompt);
    if (hit != null)
      return FrogIntent(hit.answer, FrogEmotion.curious, FrogIntentAction.look);
    if (s.contains('привет'))
      return const FrogIntent(
          'Привет! Нашла место между уроками. Что разбираем: дроби, инерцию или идею для своего проекта?',
          FrogEmotion.joyful,
          FrogIntentAction.hop);
    return const FrogIntent(
        'Этой темы нет в моей маленькой офлайн-подборке. Могу разобрать дроби, инерцию или фотосинтез, предложить проект и подсказать, где искать книги.',
        FrogEmotion.kind,
        FrogIntentAction.nod);
  }
}
