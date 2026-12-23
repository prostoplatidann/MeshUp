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
        'Сижу на полях расписания. В строку звонка не влез.', FrogGesture.peek),
    FrogLine(
        'Лист с датами найден. Кажется, это не кувшинка.', FrogGesture.ponder),
  ],
  FrogCue.lessons: [
    FrogLine('Уроки на месте. Мне, пожалуйста, последний лист у окна.',
        FrogGesture.hop),
    FrogLine('Если открыть урок, там его карточка. А я тут закладкой.',
        FrogGesture.salute),
    FrogLine('Проложил маршрут по расписанию. Пересадка на кувшинке.',
        FrogGesture.peek),
  ],
  FrogCue.emptyDay: [
    FrogLine('На эту дату в расписании пока нет уроков. Посижу на полях.',
        FrogGesture.stretch),
    FrogLine('Строка для уроков пустая. Мой автограф туда не нужен.',
        FrogGesture.peek),
  ],
  FrogCue.weekend: [
    FrogLine('На календаре выходной. Кувшинка превращается в гамак.',
        FrogGesture.stretch),
    FrogLine('Выходной без уроков в расписании. У меня тихий ква.',
        FrogGesture.ponder),
  ],
  FrogCue.vacation: [
    FrogLine('В школьном календаре каникулы. Моя кувшинка теперь остров.',
        FrogGesture.hop),
    FrogLine('Каникулы отмечены в календаре. У меня тоже отпуск от прыжков.',
        FrogGesture.stretch),
    FrogLine('Каникулы по календарю. Открыт сезон горизонтального ква.',
        FrogGesture.salute),
  ],
  FrogCue.holiday: [
    FrogLine('По школьному календарю праздник. Надеваю нарядную кувшинку.',
        FrogGesture.salute),
    FrogLine('Праздничный день отмечен. Ква с маленьким бантиком.',
        FrogGesture.peek),
  ],
  FrogCue.calendar: [
    FrogLine('Учебный год на одном экране. Я помещаюсь в одну клеточку.',
        FrogGesture.peek),
    FrogLine('Календарь листается. Кувшинка, к сожалению, одностраничная.',
        FrogGesture.ponder),
  ],
});
const diaryBehavior = _LocalLines({
  FrogCue.grades: [
    FrogLine(
        'Открылся раздел оценок. Я тут закладка, не жюри.', FrogGesture.peek),
    FrogLine('Сижу у таблички. Никаких оценок от лягушки.', FrogGesture.ponder),
    FrogLine('Для прогноза есть калькулятор. Мои лапы в расчёте не участвуют.',
        FrogGesture.salute),
  ],
  FrogCue.gradeListGrew: [
    FrogLine(
        'Строчек с оценками стало больше. Заглядывать или нет — тебе решать.',
        FrogGesture.peek),
    FrogLine('Список оценок пополнился. Я только придержу страничку.',
        FrogGesture.salute),
  ],
  FrogCue.homework: [
    FrogLine('Своё «принести муху» в домашние задания не добавляю.',
        FrogGesture.ponder),
    FrogLine('Лежу между строчками заданий. Ничего за тебя не отмечаю.',
        FrogGesture.stretch),
    FrogLine('Открываю тетрадь. Там нарисован я. Ладно, это мой блокнот.',
        FrogGesture.peek),
  ],
});
const connectionBehavior = _LocalLines({
  FrogCue.waiting: [
    FrogLine('Ловлю сигнал. Пока поймал только комара.', FrogGesture.ponder),
    FrogLine('Дневник загружается. Я подожду на краешке листа.',
        FrogGesture.stretch),
  ],
  FrogCue.unavailable: [
    FrogLine(
        'Не всё загрузилось. Я посижу тихо, а сообщение дневника останется на месте.',
        FrogGesture.peek),
    FrogLine('Похоже, сейчас не всё доступно. Повторить можно позже.',
        FrogGesture.ponder),
  ],
});
FrogDirector localFrogDirector() {
  final quiet = FrogQuietPreference();
  return FrogDirector(
      modules: const [connectionBehavior, timetableBehavior, diaryBehavior],
      readHush: quiet.remaining,
      writeHush: quiet.save);
}
