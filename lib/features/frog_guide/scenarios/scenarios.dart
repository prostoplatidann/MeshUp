/// The guide only references semantic targets. It never invokes a diary action.
class GuideStep {
  const GuideStep(this.id, this.text,
      {this.target, this.event, this.pose = 'point_side'});
  final String id, text, pose;
  final String? target, event;
}

class GuideTour {
  const GuideTour(this.id, this.steps);
  final String id;
  final List<GuideStep> steps;
}

const scheduleNav = GuideStep(
    'goSchedule', 'Открой расписание в нижней панели.',
    target: 'navigation.schedule', event: 'navigation.schedule');
const homeworkNav = GuideStep('goHomework', 'Открой домашние задания.',
    target: 'navigation.homeworks', event: 'navigation.homeworks');
const marksNav = GuideStep(
    'goMarks', 'Открой оценки. Посмотрим, где считать средний балл.',
    target: 'navigation.marks', event: 'navigation.marks');
const schoolNav = GuideStep('goSchool', 'Открой раздел «Школа».',
    target: 'navigation.school', event: 'navigation.school');
const profileNav = GuideStep(
    'goProfile', 'Открой профиль: здесь настройки дневника.',
    target: 'navigation.profile', event: 'navigation.profile');
const finish = GuideStep(
    'done', 'Готово. Теперь можно пользоваться приложением!',
    pose: 'happy');
const appearance = GuideStep('appearance',
    'Раскрой раздел «Внешний вид». Здесь можно настроить интерфейс.',
    target: 'settings.appearanceGroup', event: 'settings.appearanceGroup');
const tours = {
  'intro': GuideTour('intro', [
    scheduleNav,
    GuideStep('lesson', 'Нажми на урок. Здесь можно посмотреть подробности.',
        target: 'schedule.lesson', event: 'lesson.open'),
    GuideStep('lessonDetails',
        'В карточке бывают материалы, задания и оценки. Закрой карточку, чтобы продолжить.',
        target: 'lesson.details', event: 'lesson.back', pose: 'point_up'),
    homeworkNav,
    GuideStep('hwFilters',
        'Здесь собраны домашние задания. Фильтры помогают найти нужные.',
        target: 'homework.filters'),
    marksNav,
    GuideStep('average', 'Здесь средний балл за выбранный период.',
        target: 'marks.average'),
    GuideStep('calcHint',
        'Эта кнопка открывает калькулятор виртуальных оценок. Он не меняет отметки учителя.',
        target: 'marks.calculator'),
    schoolNav,
    GuideStep('olympiads', 'Открой олимпиады: здесь есть свой план и каталог.',
        target: 'school.olympiads', event: 'olympiads.open'),
    GuideStep('plan',
        'Это план олимпиад. Кнопка вверху открывает подбор и фильтры. Ничего включать не нужно. Вернись назад.',
        target: 'olympiads.filters', event: 'olympiads.back', pose: 'point_up'),
    profileNav,
    GuideStep('settings',
        'Почти всё здесь можно настроить под себя. В разделе «Внешний вид» есть оформление, вкладки и жесты.',
        target: 'settings.appearanceGroup'),
    finish
  ]),
  'calculator': GuideTour('calculator', [
    marksNav,
    GuideStep('calculator',
        'Нажми на плюс у предмета, чтобы открыть его калькулятор.',
        target: 'marks.calculator', event: 'calculator.open'),
    GuideStep('virtual',
        'Здесь выбирают оценку и вес для прогноза. Пример добавлять не нужно.',
        target: 'marks.virtual', pose: 'thinking'),
    GuideStep('calcDone', 'Готово. Настоящие оценки остались прежними.',
        pose: 'happy')
  ]),
  'interface': GuideTour('interface', [
    profileNav,
    appearance,
    GuideStep('palette', 'Здесь меняют тему, шрифт и вид карточек.',
        target: 'settings.palette'),
    GuideStep(
        'gestures', 'Здесь настраивают действия жестов и правила подписей.',
        target: 'settings.gestures'),
    GuideStep('tabs',
        'Здесь меняют порядок и видимость вкладок. Можно оставить всё как есть.',
        target: 'settings.tabs'),
    finish
  ]),
  'release-picker': GuideTour('release-picker', [
    profileNav,
    GuideStep('updates', 'Раскрой раздел «Приложение и аккаунт».',
        target: 'settings.updatesGroup', event: 'settings.updatesGroup'),
    GuideStep('history',
        'В «Обновлениях приложения» теперь можно выбрать версию и прочитать её изменения. Скачивать ничего не нужно.',
        target: 'settings.updateLink'),
    finish
  ]),
};

/// Hand-author entries with real features only. Unknown versions show their notes.
const versionTours = {'1.11.1-beta.1': 'release-picker'};
