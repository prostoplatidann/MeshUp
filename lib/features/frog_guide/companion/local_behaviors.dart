import 'behavior.dart';
import 'events.dart';
import 'quiet_preference.dart';

class _LocalLines implements FrogBehavior {
  const _LocalLines(this.byCue);
  final Map<FrogCue, List<FrogLine>> byCue;
  @override
  List<FrogLine> propose(FrogEvent e) => byCue[e.cue] ?? const [];
}

const timetableBehavior = _LocalLines({
  FrogCue.timetable: [
    FrogLine(
      'Сижу на полях расписания. В строку звонка не влез.',
      FrogGesture.peek,
    ),
    FrogLine(
      'Лист с датами найден. Кажется, это не кувшинка.',
      FrogGesture.ponder,
    ),
  ],
  FrogCue.lessons: [
    FrogLine(
      'Уроки на месте. Мне, пожалуйста, последний лист у окна.',
      FrogGesture.hop,
    ),
    FrogLine(
      'Если открыть урок, там его карточка. А я тут закладкой.',
      FrogGesture.salute,
    ),
    FrogLine(
      'Проложил маршрут по расписанию. Пересадка на кувшинке.',
      FrogGesture.peek,
    ),
  ],
  FrogCue.longDay: [
    FrogLine(
      'Многосерийный учебный день. Перемены — наши титры.',
      FrogGesture.stretch,
    ),
    FrogLine(
      'Расписание уровня босс. Идём по одному уроку, без спидрана.',
      FrogGesture.salute,
    ),
  ],
  FrogCue.shortDay: [
    FrogLine(
      'В этом дне совсем немного уроков. Кувшинка уже ждёт.',
      FrogGesture.happyHop,
    ),
    FrogLine(
      'Короткое расписание. Может, останется время на любимое дело.',
      FrogGesture.happy,
    ),
  ],
  FrogCue.scheduleChanged: [
    FrogLine(
      'В обновлённом расписании есть изменение. Можно спокойно проверить уроки.',
      FrogGesture.ponder,
    ),
    FrogLine(
      'Расписание обновилось, и кое-что поменялось. Загляни, когда удобно.',
      FrogGesture.surprised,
    ),
  ],
  FrogCue.scheduleGap: [
    FrogLine(
      'В расписании есть длинная пауза. Самое время немного перевести дух.',
      FrogGesture.rest,
    ),
    FrogLine(
      'Между уроками нашлось окно. Можно выбрать, чем его занять.',
      FrogGesture.read,
    ),
  ],
  FrogCue.peAfterLunch: [
    FrogLine(
      'После обеденной перемены — физкультура. Мои лапы уже на разминке.',
      FrogGesture.stretch,
    ),
    FrogLine(
      'Физкультура стоит сразу после обеденной перемены. У меня вместо эстафеты прыжки.',
      FrogGesture.hop,
    ),
  ],
  FrogCue.emptyDay: [
    FrogLine(
      'На эту дату в расписании пока нет уроков. Посижу на полях.',
      FrogGesture.stretch,
    ),
    FrogLine(
      'Строка для уроков пустая. Мой автограф туда не нужен.',
      FrogGesture.peek,
    ),
  ],
  FrogCue.weekend: [
    FrogLine(
      'На календаре выходной. Кувшинка превращается в гамак.',
      FrogGesture.stretch,
    ),
    FrogLine(
      'Выходной без уроков в расписании. Сегодня можно отдохнуть.',
      FrogGesture.ponder,
    ),
  ],
  FrogCue.vacation: [
    FrogLine(
      'В школьном календаре каникулы. Моя кувшинка теперь остров.',
      FrogGesture.hop,
    ),
    FrogLine(
      'Каникулы отмечены в календаре. У меня тоже отпуск от прыжков.',
      FrogGesture.stretch,
    ),
    FrogLine(
      'Каникулы по календарю. Открыт сезон лежания на кувшинке.',
      FrogGesture.salute,
    ),
  ],
  FrogCue.holiday: [
    FrogLine(
      'По школьному календарю праздник. Надеваю нарядную кувшинку.',
      FrogGesture.salute,
    ),
    FrogLine(
      'Праздничный день отмечен. Сегодня я в маленьком бантике.',
      FrogGesture.peek,
    ),
  ],
  FrogCue.calendar: [
    FrogLine(
      'Учебный год на одном экране. Я помещаюсь в одну клеточку.',
      FrogGesture.peek,
    ),
    FrogLine(
      'Календарь листается. Кувшинка, к сожалению, одностраничная.',
      FrogGesture.ponder,
    ),
  ],
});
const diaryBehavior = _LocalLines({
  FrogCue.bookAdded: [
    FrogLine('На полке пополнение. Закладку оставим тебе.', FrogGesture.happy),
    FrogLine('У новой книги нашлось своё место.', FrogGesture.peek),
  ],
  FrogCue.bookSearch: [
    FrogLine('Я проверю корешки, а ты — название.', FrogGesture.peek),
    FrogLine('Ищу вместе с тобой. Вон сколько корешков.', FrogGesture.ponder),
  ],
  FrogCue.bookRecommendation: [
    FrogLine('Если не зацепит, попробуем ещё одну книгу.', FrogGesture.ponder),
    FrogLine('Не подошло? Есть и другие страницы.', FrogGesture.peek),
  ],
  FrogCue.bookFinished: [
    FrogLine('Финиш! Можно посидеть на последней точке.', FrogGesture.happyHop),
    FrogLine(
        'Можно закрыть обложку. Закладка тоже отдыхает.', FrogGesture.rest),
  ],
  FrogCue.readingLong: [
    FrogLine(
        'Я подержу страницу, если захочешь размяться.', FrogGesture.stretch),
    FrogLine('Заняла маленький уголок. Текст оставлю тебе.', FrogGesture.rest),
  ],
  FrogCue.virtualMarkOpened: [
    FrogLine(
        'Черновая оценка: считаем «что, если». В дневнике ничего не поменялось.',
        FrogGesture.ponder),
    FrogLine('Это пока примерка в калькуляторе, не настоящая отметка.',
        FrogGesture.ponder),
  ],
  FrogCue.subjectOpened: [
    FrogLine('Посмотрим на предмет целиком, не только на одну цифру.',
        FrogGesture.peek),
    FrogLine('К этой теме подпрыгну поближе.', FrogGesture.hop),
  ],
  FrogCue.averageChanged: [
    FrogLine(
        'Средний балл обновился. Это ориентир, не ярлык.', FrogGesture.ponder),
    FrogLine('Среднее теперь другое. Откроем подробности, если нужны.',
        FrogGesture.peek),
  ],
  FrogCue.performanceImproved: [
    FrogLine('Средний по предмету подрос. Маленький прыжок тоже считается.',
        FrogGesture.happyHop),
    FrogLine('Вижу движение вверх. Можно отметить маленький шаг.',
        FrogGesture.happy),
  ],
  FrogCue.gradeChanged: [
    FrogLine('У знакомой оценки новое значение. Можно посмотреть подробности.',
        FrogGesture.peek),
    FrogLine('Запись в дневнике изменилась. Сверимся с карточкой.',
        FrogGesture.ponder),
  ],
  FrogCue.homeworkNew: [
    FrogLine('В знакомом списке появилось задание, назначенное сегодня.',
        FrogGesture.peek),
    FrogLine(
        'В списке появилось задание. Дадим ему строчку.', FrogGesture.peek),
  ],
  FrogCue.homeworkOpened: [
    FrogLine('Давай найдём в условии первое действие.', FrogGesture.ponder),
    FrogLine('Разберём условия по одному, если понадобится.', FrogGesture.peek),
  ],
  FrogCue.homeworkDue: [
    FrogLine(
        'В списке есть незакрытое задание на сегодня. Выбирай, с чего начать.',
        FrogGesture.ponder),
    FrogLine('В списке есть срок на сегодня. Выберем одно дело за раз.',
        FrogGesture.ponder),
  ],
  FrogCue.noHomework: [
    FrogLine('В этом списке пока пусто. Спешить некуда.', FrogGesture.rest),
    FrogLine('В проверенном списке сейчас нет заданий.', FrogGesture.peek),
  ],
  FrogCue.dayStarted: [
    FrogLine('По расписанию начался первый урок. Не буду отвлекать.',
        FrogGesture.salute),
    FrogLine(
        'По расписанию начался первый урок. Не отвлекаю.', FrogGesture.salute),
  ],
  FrogCue.dayFinished: [
    FrogLine('Последний урок по расписанию закончился. Лапы на выход!',
        FrogGesture.depart),
    FrogLine('У последнего урока прозвенел расчётный звонок. Отдыхаем.',
        FrogGesture.stretch),
  ],
  FrogCue.networkLost: [
    FrogLine('Дневник перешёл в офлайн. Будем смотреть, что уже сохранено.',
        FrogGesture.ponder),
    FrogLine('Связь пропала. Сохранённые страницы остались рядом.',
        FrogGesture.ponder),
  ],
  FrogCue.networkRestored: [
    FrogLine('Дневник снова онлайн. Я на своём месте.', FrogGesture.peek),
    FrogLine(
        'Связь вернулась. Можно снова обновить дневник.', FrogGesture.peek),
  ],
  FrogCue.grades: [
    FrogLine(
      'Открылся раздел оценок. Я тут закладка, не жюри.',
      FrogGesture.peek,
    ),
    FrogLine('Сижу у таблички. Никаких оценок от лягушки.', FrogGesture.ponder),
    FrogLine(
      'Для прогноза есть калькулятор. Мои лапы в расчёте не участвуют.',
      FrogGesture.salute,
    ),
  ],
  FrogCue.gradeListGrew: [
    FrogLine(
      'Строчек с оценками стало больше. Заглядывать или нет — тебе решать.',
      FrogGesture.peek,
    ),
    FrogLine(
      'Список оценок пополнился. Я только придержу страничку.',
      FrogGesture.salute,
    ),
  ],
  FrogCue.gradeJoy: [
    FrogLine('Вот это повод улыбнуться! Я за тебя рад.', FrogGesture.happyHop),
    FrogLine('Праздничный прыжок с моей кувшинки!', FrogGesture.happyHop),
  ],
  FrogCue.gradeWarm: [
    FrogLine(
      'Хорошая новость. Надеюсь, у тебя есть повод гордиться собой.',
      FrogGesture.happy,
    ),
    FrogLine(
      'Получилось! Можно на секунду выдохнуть и улыбнуться.',
      FrogGesture.happy,
    ),
  ],
  FrogCue.gradeSteady: [
    FrogLine(
      'Если захочешь разобраться, начни с одного вопроса. А я посижу рядом.',
      FrogGesture.idle,
    ),
    FrogLine(
      'Один результат не определяет твой путь. Я рядом.',
      FrogGesture.idle,
    ),
  ],
  FrogCue.gradeSupport: [
    FrogLine(
      'Если нужна пауза, можно просто выдохнуть. Я побуду тихо рядом.',
      FrogGesture.rest,
    ),
    FrogLine(
      'Не обязательно со всем справляться прямо сейчас. Можно вернуться позже.',
      FrogGesture.rest,
    ),
  ],
  FrogCue.gradeDetailJoy: [
    FrogLine(
      'У меня вспыхнул внутренний фейерверк. Без спецэффектов!',
      FrogGesture.happyHop,
    ),
    FrogLine('Вот повод улыбнуться.', FrogGesture.happy),
  ],
  FrogCue.gradeDetailWarm: [
    FrogLine('Хороший результат. Я рядом.', FrogGesture.happy),
    FrogLine('Можно спокойно посмотреть подробности.', FrogGesture.happy),
  ],
  FrogCue.gradeDetailSteady: [
    FrogLine('Посмотрим спокойно, без спешки.', FrogGesture.ponder),
    FrogLine('Один результат не определяет всё.', FrogGesture.idle),
  ],
  FrogCue.gradeDetailSupport: [
    FrogLine('Если хочется, сделай паузу. Я рядом.', FrogGesture.rest),
    FrogLine('Не обязательно решать всё сразу.', FrogGesture.rest),
  ],
  FrogCue.tabOpened: [
    FrogLine('Телепортировался. Лапы на месте.', FrogGesture.hop),
    FrogLine('Осваиваю новый берег.', FrogGesture.salute),
  ],
  FrogCue.dayBrowsed: [
    FrogLine('Перелистнули день. Машина времени на лапках.', FrogGesture.hop),
    FrogLine('Смена декораций!', FrogGesture.peek),
  ],
  FrogCue.homeworkChecked: [
    FrogLine('Галочка! Маленький ритуал большого мира.', FrogGesture.happyHop),
    FrogLine('Кажется, настало время потянуть лапки.', FrogGesture.stretch),
  ],
  FrogCue.readerPageTurned: [
    FrogLine('Читаем дальше в своём темпе.', FrogGesture.read),
    FrogLine('Не спешим.', FrogGesture.read),
  ],
  FrogCue.readerCatalogOpened: [
    FrogLine('Выбираем, что почитать.', FrogGesture.ponder),
    FrogLine('Сколько интересного впереди.', FrogGesture.happy),
  ],
  FrogCue.lessonOpened: [
    FrogLine(
      'Карточку закрыли. Я снова устраиваюсь на полях.',
      FrogGesture.ponder,
    ),
    FrogLine('Вернулись к расписанию. Можно не спешить.', FrogGesture.idle),
  ],
  FrogCue.calculatorOpened: [
    FrogLine(
      'Это место для расчётов, не для соревнования.',
      FrogGesture.ponder,
    ),
    FrogLine(
      'Можно поэкспериментировать с прогнозом. Решение всё равно за тобой.',
      FrogGesture.idle,
    ),
  ],
  FrogCue.readerOpened: [
    FrogLine(
      'Устраиваюсь поудобнее. Почитаем в своём темпе.',
      FrogGesture.read,
    ),
    FrogLine(
      'Я тоже открыл книжку. Не буду отвлекать от твоей.',
      FrogGesture.read,
    ),
  ],
  FrogCue.chapterCompleted: [
    FrogLine(
      'Главу можно закрыть. Если хочется, отдохни немного.',
      FrogGesture.happy,
    ),
    FrogLine(
      'Ещё одна глава позади. Я оставлю закладку и потихоньку отдохну.',
      FrogGesture.read,
    ),
  ],
  FrogCue.homework: [
    FrogLine(
      'Своё «принести муху» в домашние задания не добавляю.',
      FrogGesture.ponder,
    ),
    FrogLine(
      'Лежу между строчками заданий. Ничего за тебя не отмечаю.',
      FrogGesture.stretch,
    ),
    FrogLine(
      'Открываю тетрадь. Там нарисован я. Ладно, это мой блокнот.',
      FrogGesture.peek,
    ),
  ],
});
const connectionBehavior = _LocalLines({
  FrogCue.appStart: [
    FrogLine('Нашла свободный край. Чем займёмся?', FrogGesture.peek),
    FrogLine('Привет. Карточку подержу лапкой.', FrogGesture.ponder)
  ],
  FrogCue.appResume: [
    FrogLine('Снова здесь. Куда теперь?', FrogGesture.peek),
    FrogLine('Нашла знакомое место на экране.', FrogGesture.ponder)
  ],
  FrogCue.themeChanged: [
    FrogLine('Свет поменялся. Всё ещё вижу свою карточку.', FrogGesture.peek),
    FrogLine('Новый свет, прежняя кувшинка.', FrogGesture.ponder)
  ],
  FrogCue.orientationChanged: [
    FrogLine('Держусь за край. Пейзаж повернулся.', FrogGesture.peek),
    FrogLine('Так, где теперь верх? Ага, вот.', FrogGesture.ponder)
  ],
  FrogCue.mediaStarted: [
    FrogLine('Кажется, играет музыка. Наушники на месте.', FrogGesture.peek),
    FrogLine('Вижу активный медиапоток. Молчу в такт.', FrogGesture.ponder)
  ],
  FrogCue.mediaStopped: [
    FrogLine('Возвращаю наушники в карман.', FrogGesture.peek),
    FrogLine('Пауза. Пока посижу тихо.', FrogGesture.ponder)
  ],
  FrogCue.idleLong: [
    FrogLine('Заняла маленький угол. Остальное место твоё.', FrogGesture.peek),
    FrogLine('Край карточки оказался удобным.', FrogGesture.ponder)
  ],
  FrogCue.waiting: [
    FrogLine('Ловлю сигнал. Пока поймал только комара.', FrogGesture.ponder),
    FrogLine(
      'Дневник загружается. Я подожду на краешке листа.',
      FrogGesture.stretch,
    ),
  ],
  FrogCue.unavailable: [
    FrogLine(
      'Не всё загрузилось. Я посижу тихо, а сообщение дневника останется на месте.',
      FrogGesture.peek,
    ),
    FrogLine(
      'Похоже, сейчас не всё доступно. Повторить можно позже.',
      FrogGesture.ponder,
    ),
  ],
});
FrogDirector localFrogDirector() {
  final quiet = FrogQuietPreference();
  return FrogDirector(
    modules: const [connectionBehavior, timetableBehavior, diaryBehavior],
    readHush: quiet.remaining,
    writeHush: quiet.save,
  );
}
