import '../models/mesh_models.dart';
import '../utils/date_utils.dart';

class DemoData {
  static StudentProfile profile() {
    return const StudentProfile(
      profileId: 900001,
      role: 'student',
      firstName: 'Алексей',
      lastName: 'Смирнов',
      middleName: 'Дмитриевич',
      children: [
        ChildAccount(
          id: 900001,
          personId: 900001,
          contingentGuid: 'demo-guid-0001',
          firstName: 'Алексей',
          lastName: 'Смирнов',
          middleName: 'Дмитриевич',
          className: '9 «А»',
          classUnitId: 501,
          schoolName: 'ГБОУ Школа № 1502 «Энергия»',
        ),
      ],
    );
  }

  static Map<String, List<LessonItem>> weekLessons(DateTime anchor) {
    final monday = MeshDateUtils.mondayOf(anchor);
    final todayStr = MeshDateUtils.toIsoDate(DateTime.now());
    final tomorrowStr = MeshDateUtils.toIsoDate(DateTime.now().add(const Duration(days: 1)));

    List<LessonItem> buildDay(String dateIso, int dayIndex) {
      if (dayIndex >= 5) return [];
      if (dateIso == todayStr || dayIndex == 0) {
        return [
          LessonItem(
            id: 'demo_${dateIso}_1',
            subjectId: 101,
            subjectName: 'Алгебра',
            date: dateIso,
            startTime: '08:30',
            endTime: '09:15',
            room: 'Каб. 304',
            address: 'Основной корпус',
            teacherName: 'Волкова Елена Сергеевна',
            lessonTopic: 'Квадратичная функция и её график',
            homeworkText: '№ 245 (а, в), повторить теорию на https://uchi.ru/lessons/math-9',
            homeworkEntryId: 7001,
            homeworkEntryStudentId: 8001,
            materials: const [
              CdzMaterial(
                id: 'mat-alg-test',
                uuid: '11111111-1111-1111-1111-111111111101',
                title: 'Тест ЦДЗ: Графики парабол',
                type: 'test_spec_binding',
                actionId: 2,
                selectedMode: 'execute',
                launchUrl: 'https://uchebnik.mos.ru/',
              ),
              CdzMaterial(
                id: 'mat-alg-vid',
                uuid: '11111111-1111-1111-1111-111111111102',
                title: 'Видеоразбор: Вершина параболы',
                type: 'atomic_object',
                actionId: 1,
                selectedMode: 'learn',
                launchUrl: 'https://uchebnik.mos.ru/',
              ),
            ],
            lrsResults: const {
              '11111111-1111-1111-1111-111111111101': LrsResult(
                materialId: '11111111-1111-1111-1111-111111111101',
                status: 'passed',
                passed: true,
                correct: 9,
                total: 10,
                percent: 90,
                attempts: 1,
                durationSeconds: 312,
              ),
            },
            marks: [
              MarkItem(
                id: 'm101',
                subjectId: 101,
                subjectName: 'Алгебра',
                numericValue: 5,
                rawValue: '5',
                weight: 1.5,
                date: dateIso,
                controlFormName: 'Самостоятельная работа',
                comment: 'Отличное построение графика!',
              ),
            ],
            detailsLoaded: true,
          ),
          LessonItem(
            id: 'demo_${dateIso}_2',
            subjectId: 102,
            subjectName: 'Русский язык',
            date: dateIso,
            startTime: '09:25',
            endTime: '10:10',
            room: 'Каб. 212',
            address: 'Основной корпус',
            teacherName: 'Ганабова Оксана Анатольевна',
            isReplacement: true,
            lessonTopic: 'Сложноподчинённые предложения с несколькими придаточными',
            homeworkText: 'Упр. 184 письменно, заполнить приложенный рабочий лист.',
            homeworkEntryId: 7002,
            homeworkEntryStudentId: 8002,
            attachments: const [
              LessonAttachment(
                id: 'att1',
                name: 'Рабочий_лист_СПП.pdf',
                url: '',
              ),
            ],
            materials: const [
              CdzMaterial(
                id: 'mat-rus-test',
                uuid: '11111111-1111-1111-1111-111111111201',
                title: 'Тренажёр ЦДЗ: Знаки препинания в СПП',
                type: 'test_spec_binding',
                actionId: 2,
                selectedMode: 'execute',
                launchUrl: 'https://uchebnik.mos.ru/',
              ),
            ],
            detailsLoaded: true,
          ),
          LessonItem(
            id: 'demo_${dateIso}_3',
            subjectId: 103,
            subjectName: 'Физика',
            date: dateIso,
            startTime: '10:30',
            endTime: '11:15',
            room: 'Каб. 405',
            address: 'Основной корпус',
            teacherName: 'Гуляева Татьяна Владимировна',
            lessonTopic: 'Законы Ньютона. Равнодействующая сил',
            homeworkText: '§ 14–15, задачи 1–3 в конце параграфа.',
            homeworkEntryId: 7003,
            homeworkEntryStudentId: 8003,
            homeworkDone: true,
            detailsLoaded: true,
          ),
          LessonItem(
            id: 'demo_${dateIso}_4',
            subjectId: 104,
            subjectName: 'Английский язык',
            date: dateIso,
            startTime: '11:25',
            endTime: '12:10',
            room: 'Каб. 118',
            address: 'Основной корпус',
            teacherName: 'Морозова Дарья Игоревна',
            lessonTopic: 'Reported Speech & Modal Verbs',
            homeworkText: 'SB p. 48 ex. 4, повторить лексику модуля.',
            homeworkEntryId: 7004,
            homeworkEntryStudentId: 8004,
            materials: const [
              CdzMaterial(
                id: 'mat-eng-scen',
                uuid: '11111111-1111-1111-1111-111111111401',
                title: 'Сценарий урока: Reported Speech',
                type: 'lesson_template',
                actionId: 1,
                selectedMode: 'learn',
                launchUrl: 'https://uchebnik.mos.ru/',
              ),
            ],
            detailsLoaded: true,
          ),
          LessonItem(
            id: 'demo_${dateIso}_5',
            subjectId: 105,
            subjectName: 'История',
            date: dateIso,
            startTime: '12:30',
            endTime: '13:15',
            room: 'Каб. 207',
            address: 'Основной корпус',
            teacherName: 'Соколов Игорь Павлович',
            lessonTopic: 'Реформы 1860–1870-х годов',
            homeworkText: 'Таблица основных реформ в тетради.',
            detailsLoaded: true,
          ),
        ];
      }

      if (dateIso == tomorrowStr || dayIndex == 1) {
        return [
          LessonItem(
            id: 'demo_${dateIso}_1',
            subjectId: 106,
            subjectName: 'Информатика',
            date: dateIso,
            startTime: '08:30',
            endTime: '09:15',
            room: 'Каб. 310',
            teacherName: 'Никитин Артём Олегович',
            lessonTopic: 'Алгоритмы поиска и сортировки на Python',
            homeworkText: 'Решить задачи на https://informatics.msk.ru/',
            materials: const [
              CdzMaterial(
                id: 'mat-inf-test',
                uuid: '11111111-1111-1111-1111-111111111601',
                title: 'Проверочный тест ЦДЗ: Сортировка списков',
                type: 'test_spec_binding',
                actionId: 2,
                selectedMode: 'execute',
              ),
            ],
            lrsResults: const {
              '11111111-1111-1111-1111-111111111601': LrsResult(
                materialId: '11111111-1111-1111-1111-111111111601',
                status: 'passed',
                passed: false,
                correct: 5,
                total: 10,
                percent: 50,
              ),
            },
            detailsLoaded: true,
          ),
          LessonItem(
            id: 'demo_${dateIso}_2',
            subjectId: 107,
            subjectName: 'Геометрия',
            date: dateIso,
            startTime: '09:25',
            endTime: '10:10',
            room: 'Каб. 304',
            teacherName: 'Волкова Елена Сергеевна',
            lessonTopic: 'Метод координат на плоскости',
            homeworkText: '№ 936, № 940',
            detailsLoaded: true,
          ),
          LessonItem(
            id: 'demo_${dateIso}_3',
            subjectId: 108,
            subjectName: 'Химия',
            date: dateIso,
            startTime: '10:30',
            endTime: '11:15',
            room: 'Каб. 401',
            teacherName: 'Белова Наталья Викторовна',
            lessonTopic: 'Скорость химической реакции',
            homeworkText: '§ 12, подготовиться к практической работе',
            detailsLoaded: true,
          ),
          LessonItem(
            id: 'demo_${dateIso}_4',
            subjectId: 109,
            subjectName: 'Физкультура',
            date: dateIso,
            startTime: '11:25',
            endTime: '12:10',
            room: 'Спортзал',
            teacherName: 'Крылов Максим Андреевич',
            isCanceled: true,
            lessonTopic: 'Урок отменён',
            detailsLoaded: true,
          ),
        ];
      }

      return [
        LessonItem(
          id: 'demo_${dateIso}_1',
          subjectId: 101,
          subjectName: 'Алгебра',
          date: dateIso,
          startTime: '08:30',
          endTime: '09:15',
          room: 'Каб. 304',
          teacherName: 'Волкова Елена Сергеевна',
          homeworkText: 'Повторить формулы сокращённого умножения.',
          detailsLoaded: true,
        ),
        LessonItem(
          id: 'demo_${dateIso}_2',
          subjectId: 110,
          subjectName: 'Литература',
          date: dateIso,
          startTime: '09:25',
          endTime: '10:10',
          room: 'Каб. 212',
          teacherName: 'Ганабова Оксана Анатольевна',
          homeworkText: 'Выучить монолог Чацкого.',
          detailsLoaded: true,
        ),
        LessonItem(
          id: 'demo_${dateIso}_3',
          subjectId: 103,
          subjectName: 'Физика',
          date: dateIso,
          startTime: '10:30',
          endTime: '11:15',
          room: 'Каб. 405',
          teacherName: 'Гуляева Татьяна Владимировна',
          homeworkText: 'Лабораторная работа № 4.',
          detailsLoaded: true,
        ),
      ];
    }

    final map = <String, List<LessonItem>>{};
    for (var i = 0; i < 7; i++) {
      final d = monday.add(Duration(days: i));
      final iso = MeshDateUtils.toIsoDate(d);
      map[iso] = buildDay(iso, i);
    }
    return map;
  }

  static List<HomeworkItem> homeworks() {
    final today = DateTime.now();
    final tomorrow = MeshDateUtils.toIsoDate(today.add(const Duration(days: 1)));
    final dayAfter = MeshDateUtils.toIsoDate(today.add(const Duration(days: 2)));
    final todayStr = MeshDateUtils.toIsoDate(today);

    return [
      HomeworkItem(
        id: 'hw_1',
        homeworkEntryStudentId: 8001,
        homeworkEntryId: 7001,
        subjectId: 101,
        subjectName: 'Алгебра',
        description: '№ 245 (а, в), пройти тест ЦДЗ и повторить теорию на https://uchi.ru/lessons/math-9',
        assignedDate: todayStr,
        dueDate: tomorrow,
        isDone: false,
        teacherName: 'Волкова Елена Сергеевна',
        materials: const [
          CdzMaterial(
            id: 'mat-alg-test',
            uuid: '11111111-1111-1111-1111-111111111101',
            title: 'Тест ЦДЗ: Графики парабол',
            type: 'test_spec_binding',
            actionId: 2,
            selectedMode: 'execute',
          ),
        ],
      ),
      HomeworkItem(
        id: 'hw_2',
        homeworkEntryStudentId: 8002,
        homeworkEntryId: 7002,
        subjectId: 102,
        subjectName: 'Русский язык',
        description: 'Упр. 184 письменно, заполнить рабочий лист.',
        assignedDate: todayStr,
        dueDate: tomorrow,
        isDone: false,
        teacherName: 'Ганабова Оксана Анатольевна',
        attachments: const [
          LessonAttachment(id: 'att1', name: 'Рабочий_лист_СПП.pdf', url: ''),
        ],
      ),
      HomeworkItem(
        id: 'hw_3',
        homeworkEntryStudentId: 8003,
        homeworkEntryId: 7003,
        subjectId: 103,
        subjectName: 'Физика',
        description: '§ 14–15, задачи 1–3 в конце параграфа.',
        assignedDate: todayStr,
        dueDate: dayAfter,
        isDone: true,
        teacherName: 'Гуляева Татьяна Владимировна',
      ),
      HomeworkItem(
        id: 'hw_4',
        homeworkEntryStudentId: 8006,
        homeworkEntryId: 7006,
        subjectId: 106,
        subjectName: 'Информатика',
        description: 'Задачи на сортировку списков: https://informatics.msk.ru/ + ЦДЗ',
        assignedDate: todayStr,
        dueDate: tomorrow,
        isDone: false,
        teacherName: 'Никитин Артём Олегович',
        materials: const [
          CdzMaterial(
            id: 'mat-inf-test',
            uuid: '11111111-1111-1111-1111-111111111601',
            title: 'Проверочный тест ЦДЗ: Сортировка списков',
            type: 'test_spec_binding',
            actionId: 2,
            selectedMode: 'execute',
          ),
        ],
      ),
    ];
  }

  static List<SubjectMarksSummary> subjectMarks() {
    final futurePoint = MeshDateUtils.toIsoDate(DateTime.now().add(const Duration(days: 5)));
    return [
      SubjectMarksSummary(
        subjectId: 101,
        subjectName: 'Алгебра',
        serverAverage: 4.44,
        marks: const [
          MarkItem(id: 'm1', subjectId: 101, subjectName: 'Алгебра', numericValue: 5, rawValue: '5', weight: 1.5, date: '2026-11-14', controlFormName: 'Самостоятельная работа', comment: 'Аккуратное решение'),
          MarkItem(id: 'm2', subjectId: 101, subjectName: 'Алгебра', numericValue: 4, rawValue: '4', weight: 2.0, date: '2026-11-08', controlFormName: 'Контрольная работа'),
          MarkItem(id: 'm3', subjectId: 101, subjectName: 'Алгебра', numericValue: 4, rawValue: '4', weight: 1.0, date: '2026-10-28', controlFormName: 'Ответ на уроке'),
          MarkItem(id: 'm4', subjectId: 101, subjectName: 'Алгебра', numericValue: 5, rawValue: '5*', weight: 1.0, date: '2026-10-19', hasCorrection: true, controlFormName: 'Исправленная точка'),
        ],
        periods: const [
          SubjectPeriodInfo(title: '1 триместр', average: 4.44),
        ],
      ),
      SubjectMarksSummary(
        subjectId: 102,
        subjectName: 'Русский язык',
        serverAverage: 4.60,
        marks: [
          const MarkItem(id: 'm5', subjectId: 102, subjectName: 'Русский язык', numericValue: 5, rawValue: '5', weight: 2.0, date: '2026-11-11', controlFormName: 'Диктант'),
          const MarkItem(id: 'm6', subjectId: 102, subjectName: 'Русский язык', numericValue: 4, rawValue: '4', weight: 1.0, date: '2026-11-03', controlFormName: 'Работа с текстом'),
          MarkItem(id: 'm7', subjectId: 102, subjectName: 'Русский язык', numericValue: 0, rawValue: '•', weight: 1.0, date: '2026-11-15', isPoint: true, pointDate: futurePoint, controlFormName: 'Сочинение (срок до сдачи)'),
          const MarkItem(id: 'm8', subjectId: 102, subjectName: 'Русский язык', numericValue: 5, rawValue: '5', weight: 1.5, date: '2026-10-20', controlFormName: 'Тест'),
        ],
      ),
      const SubjectMarksSummary(
        subjectId: 103,
        subjectName: 'Физика',
        serverAverage: 4.75,
        marks: [
          MarkItem(id: 'm9', subjectId: 103, subjectName: 'Физика', numericValue: 5, rawValue: '5', weight: 2.0, date: '2026-11-12', controlFormName: 'Контрольная работа'),
          MarkItem(id: 'm10', subjectId: 103, subjectName: 'Физика', numericValue: 4, rawValue: '4', weight: 1.0, date: '2026-11-04', controlFormName: 'Лабораторная'),
          MarkItem(id: 'm11', subjectId: 103, subjectName: 'Физика', numericValue: 5, rawValue: '5', weight: 1.0, date: '2026-10-25', controlFormName: 'Опрос'),
        ],
      ),
      const SubjectMarksSummary(
        subjectId: 104,
        subjectName: 'Английский язык',
        serverAverage: 4.33,
        marks: [
          MarkItem(id: 'm12', subjectId: 104, subjectName: 'Английский язык', numericValue: 4, rawValue: '4', weight: 1.5, date: '2026-11-10', controlFormName: 'Аудирование'),
          MarkItem(id: 'm13', subjectId: 104, subjectName: 'Английский язык', numericValue: 5, rawValue: '5', weight: 1.0, date: '2026-11-02', controlFormName: 'Словарный диктант'),
          MarkItem(id: 'm14', subjectId: 104, subjectName: 'Английский язык', numericValue: 4, rawValue: '4', weight: 1.0, date: '2026-10-21', controlFormName: 'Диалог'),
        ],
      ),
      const SubjectMarksSummary(
        subjectId: 106,
        subjectName: 'Информатика',
        serverAverage: 5.00,
        finalMark: '5',
        marks: [
          MarkItem(id: 'm15', subjectId: 106, subjectName: 'Информатика', numericValue: 5, rawValue: '5', weight: 2.0, date: '2026-11-12', controlFormName: 'Практикум Python'),
          MarkItem(id: 'm16', subjectId: 106, subjectName: 'Информатика', numericValue: 5, rawValue: '5', weight: 1.0, date: '2026-10-29', controlFormName: 'Тест ЦДЗ'),
        ],
      ),
      const SubjectMarksSummary(
        subjectId: 109,
        subjectName: 'Физкультура',
        finalMark: 'З',
        marks: [
          MarkItem(id: 'm17', subjectId: 109, subjectName: 'Физкультура', numericValue: null, rawValue: 'З', weight: 1.0, date: '2026-11-10', controlFormName: 'Нормативы'),
        ],
      ),
    ];
  }

  static Map<String, List<MealComplex>> meals(DateTime anchor) {
    final monday = MeshDateUtils.mondayOf(anchor);
    final complexes = const [
      MealComplex(
        id: 'demo_bf',
        name: 'Горячий завтрак',
        kind: 'breakfast',
        priceRub: 145.50,
        calories: 380,
        dishes: [
          MealDish(name: 'Омлет запечённый с сыром', weightGram: 160, calories: 220),
          MealDish(name: 'Булочка сдобная', weightGram: 50, calories: 110),
          MealDish(name: 'Чай с лимоном', weightGram: 200, calories: 50),
        ],
      ),
      MealComplex(
        id: 'demo_ln',
        name: 'Комплексный обед',
        kind: 'lunch',
        priceRub: 238.00,
        calories: 640,
        dishes: [
          MealDish(name: 'Салат из свежей капусты', weightGram: 100, calories: 75),
          MealDish(name: 'Борщ со сметаной', weightGram: 250, calories: 170),
          MealDish(name: 'Котлета куриная + рис', weightGram: 240, calories: 345),
          MealDish(name: 'Компот из ягод', weightGram: 200, calories: 50),
        ],
      ),
    ];

    final out = <String, List<MealComplex>>{};
    for (var i = 0; i < 5; i++) {
      out[MeshDateUtils.toIsoDate(monday.add(Duration(days: i)))] = complexes;
    }
    return out;
  }

  static MealBalance mealBalance() => const MealBalance(
        balanceRub: 465.50,
        dailyLimitRub: 350.00,
        cardId: '770042198',
      );
}
