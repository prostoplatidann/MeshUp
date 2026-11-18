import '../models/mesh_models.dart';
import '../utils/date_utils.dart';

class DemoData {
  static StudentProfile profile() {
    return const StudentProfile(
      profileId: 900001,
      userId: 500001,
      role: 'student',
      firstName: 'Алексей',
      lastName: 'Смирнов',
      middleName: 'Дмитриевич',
      birthDate: '2009-05-14',
      profileGuid: 'demo-guid-0000-0000-000000000001',
      children: [
        ChildAccount(
          id: 900001,
          contingentGuid: 'demo-guid-0000-0000-000000000001',
          firstName: 'Алексей',
          lastName: 'Смирнов',
          middleName: 'Дмитриевич',
          birthDate: '2009-05-14',
          className: '11 «А»',
          classUnitId: 501,
          schoolId: 1502,
          schoolName: 'ГБОУ Школа № 1502 «Энергия»',
          schoolShortName: 'Школа № 1502',
          schoolCounty: 'ВАО, Москва',
          contractId: 4081205,
          groups: [
            StudentSectionInfo(id: 1, name: 'Инженерный профиль · Физика'),
            StudentSectionInfo(id: 2, name: 'Информатика (подгруппа 1)'),
            StudentSectionInfo(id: 3, name: 'Английский язык (профильный)'),
          ],
          sections: [
            StudentSectionInfo(id: 10, name: 'Олимпиадное программирование'),
            StudentSectionInfo(id: 11, name: 'Практикум по робототехнике'),
          ],
        ),
      ],
    );
  }

  static Map<String, List<LessonItem>> weekLessons(DateTime anchor) {
    final monday = MeshDateUtils.mondayOf(anchor);
    final todayStr = MeshDateUtils.toIsoDate(DateTime.now());

    List<LessonItem> buildDay(String dateIso, int dayIndex) {
      if (dayIndex >= 5) return const [];
      if (dateIso == todayStr || dayIndex == 0) {
        return [
          LessonItem(
            id: 'demo_${dateIso}_1',
            sourceId: '1001',
            subjectId: 101,
            subjectName: 'Алгебра и начала анализа',
            date: dateIso,
            startTime: '08:30',
            endTime: '09:15',
            room: 'каб. 304',
            address: 'Основной корпус',
            teacherName: 'Волкова Елена Сергеевна',
            lessonTopic: 'Производная сложной функции и исследование графиков',
            egeTasks: const ['7', '12'],
            homeworkText:
                '№ 245 (а, в), разобрать подборку https://math-ege.sdamgia.ru/test?theme=73',
            homeworkEntryId: 7001,
            homeworkEntryStudentId: 8001,
            hwCountExecute: 1,
            hwCountLearn: 1,
            materials: const [
              CdzMaterial(
                id: 'mat-alg-test',
                uuid: '11111111-1111-1111-1111-111111111101',
                title: 'Тест ЦДЗ: Производная и касательная',
                type: 'test_spec_binding',
                actionId: 1,
                actionName: 'Выполнить',
                selectedMode: 'execute',
                launchUrl: 'https://uchebnik.mos.ru/',
              ),
              CdzMaterial(
                id: 'mat-alg-vid',
                uuid: '11111111-1111-1111-1111-111111111102',
                title: 'Видеоразбор: Экстремумы функции',
                type: 'atomic_object',
                actionId: 2,
                actionName: 'Изучить',
                selectedMode: 'learn',
                viewUrl: 'https://uchebnik.mos.ru/',
              ),
            ],
            lrsResults: const {
              '11111111-1111-1111-1111-111111111101': LrsResult(
                materialId: '11111111-1111-1111-1111-111111111101',
                status: 'completed',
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
                subjectName: 'Алгебра и начала анализа',
                numericValue: 5,
                rawValue: '5',
                weight: 2,
                date: dateIso,
                controlFormName: 'Самостоятельная работа',
                comment: 'Отличное решение задач повышенной сложности!',
              ),
            ],
            detailsLoaded: true,
          ),
          LessonItem(
            id: 'demo_${dateIso}_2',
            sourceId: '1002',
            subjectId: 102,
            subjectName: 'Русский язык',
            date: dateIso,
            startTime: '09:25',
            endTime: '10:10',
            room: 'каб. 24',
            address: 'Основной корпус',
            teacherName: 'Ганабова Оксана Анатольевна',
            isReplacement: true,
            lessonTopic: 'Паронимы и речевые нормы. Подготовка к заданию № 5 ЕГЭ',
            egeTasks: const ['5', '27'],
            homeworkText:
                'Выполнить разбор 10 заданий тестовой части https://rus-ege.sdamgia.ru/test?theme=351 и заполнить рабочий лист.',
            homeworkEntryId: 7002,
            homeworkEntryStudentId: 8002,
            hwCountExecute: 1,
            attachments: const [
              LessonAttachment(
                id: 'att1',
                name: 'Рабочий_лист_паронимы.pdf',
                url: '',
              ),
            ],
            materials: const [
              CdzMaterial(
                id: 'mat-rus-test',
                uuid: '11111111-1111-1111-1111-111111111201',
                title: 'Тренажёр ЦДЗ: Лексические нормы',
                type: 'test_spec_binding',
                actionId: 1,
                actionName: 'Выполнить',
                selectedMode: 'execute',
                launchUrl: 'https://uchebnik.mos.ru/',
              ),
            ],
            detailsLoaded: true,
          ),
          LessonItem(
            id: 'demo_${dateIso}_3',
            sourceId: '1003',
            subjectId: 103,
            subjectName: 'Информатика',
            date: dateIso,
            startTime: '10:30',
            endTime: '11:15',
            room: 'каб. 35',
            address: 'Основной корпус',
            teacherName: 'Морозов Андрей Викторович',
            courseLessonType: 'THEMATIC_TEST',
            lessonTopic: 'Динамическое программирование и графы',
            homeworkText: 'Разобрать задачи № 23 и № 26 из демоверсии.',
            homeworkEntryId: 7003,
            homeworkEntryStudentId: 8003,
            homeworkDone: true,
            detailsLoaded: true,
          ),
          LessonItem(
            id: 'demo_${dateIso}_4',
            sourceId: '1004',
            subjectId: 104,
            subjectName: 'Физика',
            date: dateIso,
            startTime: '11:25',
            endTime: '12:10',
            room: 'каб. 46',
            address: 'Основной корпус',
            teacherName: 'Гуляева Татьяна Владимировна',
            lessonTopic: 'Электромагнитная индукция. Закон Фарадея',
            homeworkText: 'Обработать лабораторную работу с катушкой индуктивности.',
            homeworkEntryId: 7004,
            homeworkEntryStudentId: 8004,
            attachments: const [
              LessonAttachment(
                id: 'att2',
                name: '11_лаб_индукция.pdf',
                url: '',
              ),
            ],
            marks: [
              MarkItem(
                id: 'm104',
                subjectId: 104,
                subjectName: 'Физика',
                numericValue: 4,
                rawValue: '4',
                weight: 1,
                date: dateIso,
                controlFormName: 'Устный ответ',
              ),
            ],
            detailsLoaded: true,
          ),
          LessonItem(
            id: 'demo_${dateIso}_5',
            sourceId: '1005',
            subjectId: 105,
            subjectName: 'Английский язык',
            date: dateIso,
            startTime: '12:30',
            endTime: '13:15',
            room: 'каб. 211',
            address: 'Основной корпус',
            teacherName: 'Соколова Мария Игоревна',
            lessonTopic: 'Science & Technology · Essay Structure',
            homeworkText: 'Написать эссе (200–250 слов) по графику на стр. 68.',
            homeworkEntryId: 7005,
            homeworkEntryStudentId: 8005,
            detailsLoaded: true,
          ),
          LessonItem(
            id: 'demo_${dateIso}_6',
            sourceId: '1006',
            subjectId: 106,
            subjectName: 'История',
            date: dateIso,
            startTime: '13:25',
            endTime: '14:10',
            room: 'каб. 118',
            address: 'Основной корпус',
            teacherName: 'Орлов Сергей Николаевич',
            lessonTopic: 'Экономическое развитие во второй половине XX века',
            homeworkText: '§ 22, подготовить тезисы по хронологии.',
            homeworkEntryId: 7006,
            homeworkEntryStudentId: 8006,
            homeworkDone: true,
            detailsLoaded: true,
          ),
        ];
      }

      return [
        LessonItem(
          id: 'demo_${dateIso}_1',
          sourceId: '2001',
          subjectId: 107,
          subjectName: 'Геометрия',
          date: dateIso,
          startTime: '08:30',
          endTime: '09:15',
          room: 'каб. 304',
          teacherName: 'Волкова Елена Сергеевна',
          lessonTopic: 'Объём пирамиды и конуса',
          homeworkText: '№ 684, 686 (чертёж в тетради).',
          homeworkEntryId: 7101,
          homeworkEntryStudentId: 8101,
          detailsLoaded: true,
        ),
        LessonItem(
          id: 'demo_${dateIso}_2',
          sourceId: '2002',
          subjectId: 108,
          subjectName: 'Литература',
          date: dateIso,
          startTime: '09:25',
          endTime: '10:10',
          room: 'каб. 24',
          teacherName: 'Ганабова Оксана Анатольевна',
          lessonTopic: 'Поэзия Серебряного века',
          homeworkText: 'Выучить одно стихотворение по выбору.',
          homeworkEntryId: 7102,
          homeworkEntryStudentId: 8102,
          detailsLoaded: true,
        ),
        LessonItem(
          id: 'demo_${dateIso}_3',
          sourceId: '2003',
          subjectId: 103,
          subjectName: 'Информатика',
          date: dateIso,
          startTime: '10:30',
          endTime: '11:15',
          room: 'каб. 35',
          teacherName: 'Морозов Андрей Викторович',
          lessonTopic: 'Рекурсивные алгоритмы и мемоизация',
          homeworkText: 'Пройти цифровой тест по заданию № 16.',
          homeworkEntryId: 7103,
          homeworkEntryStudentId: 8103,
          hwCountExecute: 1,
          materials: const [
            CdzMaterial(
              id: 'mat-inf',
              uuid: '11111111-1111-1111-1111-111111111301',
              title: 'ЦДЗ: Рекурсия (ЕГЭ № 16)',
              type: 'test_spec_binding',
              actionId: 1,
              actionName: 'Выполнить',
              selectedMode: 'execute',
              launchUrl: 'https://uchebnik.mos.ru/',
            ),
          ],
          detailsLoaded: true,
        ),
        LessonItem(
          id: 'demo_${dateIso}_4',
          sourceId: '2004',
          subjectId: 109,
          subjectName: 'Обществознание',
          date: dateIso,
          startTime: '11:25',
          endTime: '12:10',
          room: 'каб. 119',
          teacherName: 'Орлов Сергей Николаевич',
          lessonTopic: 'Финансовые институты и банковская система',
          homeworkText: 'Составить сложный план по теме § 12.',
          homeworkEntryId: 7104,
          homeworkEntryStudentId: 8104,
          detailsLoaded: true,
        ),
        LessonItem(
          id: 'demo_${dateIso}_5',
          sourceId: '2005',
          subjectId: 104,
          subjectName: 'Физика',
          date: dateIso,
          startTime: '12:30',
          endTime: '13:15',
          room: 'каб. 46',
          teacherName: 'Гуляева Татьяна Владимировна',
          lessonTopic: 'Решение задач на электромагнитные колебания',
          homeworkText: 'Сборник Демидовой: вариант 7, № 21–24.',
          homeworkEntryId: 7105,
          homeworkEntryStudentId: 8105,
          detailsLoaded: true,
        ),
        LessonItem(
          id: 'demo_${dateIso}_6_ec',
          sourceId: '2006',
          source: 'EC',
          subjectId: 101,
          subjectName: 'Практикум по решению олимпиадных задач',
          date: dateIso,
          startTime: '14:15',
          endTime: '15:00',
          room: 'каб. 214',
          teacherName: 'Соколова Елена Викторовна',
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
    final now = DateTime.now();
    final today = MeshDateUtils.toIsoDate(now);
    final tomorrow = MeshDateUtils.toIsoDate(now.add(const Duration(days: 1)));
    final inTwoDays = MeshDateUtils.toIsoDate(now.add(const Duration(days: 2)));
    final inThreeDays =
        MeshDateUtils.toIsoDate(now.add(const Duration(days: 3)));

    return [
      HomeworkItem(
        id: '8002',
        homeworkEntryStudentId: 8002,
        homeworkEntryId: 7002,
        subjectId: 102,
        subjectName: 'Русский язык',
        description:
            'Выполнить разбор 10 заданий тестовой части https://rus-ege.sdamgia.ru/test?theme=351 и заполнить рабочий лист.',
        dueDate: tomorrow,
        teacherName: 'Ганабова Оксана Анатольевна',
        attachments: const [
          LessonAttachment(
            id: 'att1',
            name: 'Рабочий_лист_паронимы.pdf',
            url: '',
          ),
        ],
        materials: const [
          CdzMaterial(
            id: 'mat-rus-test',
            uuid: '11111111-1111-1111-1111-111111111201',
            title: 'Тренажёр ЦДЗ: Лексические нормы',
            type: 'test_spec_binding',
            actionId: 1,
            actionName: 'Выполнить',
            selectedMode: 'execute',
            launchUrl: 'https://uchebnik.mos.ru/',
          ),
        ],
      ),
      HomeworkItem(
        id: '8001',
        homeworkEntryStudentId: 8001,
        homeworkEntryId: 7001,
        subjectId: 101,
        subjectName: 'Алгебра и начала анализа',
        description:
            '№ 245 (а, в), разобрать подборку https://math-ege.sdamgia.ru/test?theme=73',
        dueDate: tomorrow,
        teacherName: 'Волкова Елена Сергеевна',
        materials: const [
          CdzMaterial(
            id: 'mat-alg-test',
            uuid: '11111111-1111-1111-1111-111111111101',
            title: 'Тест ЦДЗ: Производная и касательная',
            type: 'test_spec_binding',
            actionId: 1,
            actionName: 'Выполнить',
            selectedMode: 'execute',
            launchUrl: 'https://uchebnik.mos.ru/',
          ),
          CdzMaterial(
            id: 'mat-alg-vid',
            uuid: '11111111-1111-1111-1111-111111111102',
            title: 'Видеоразбор: Экстремумы функции',
            type: 'atomic_object',
            actionId: 2,
            actionName: 'Изучить',
            selectedMode: 'learn',
            viewUrl: 'https://uchebnik.mos.ru/',
          ),
        ],
      ),
      HomeworkItem(
        id: '8004',
        homeworkEntryStudentId: 8004,
        homeworkEntryId: 7004,
        subjectId: 104,
        subjectName: 'Физика',
        description:
            'Обработать лабораторную работу с катушкой индуктивности, оформить погрешности.',
        dueDate: inTwoDays,
        teacherName: 'Гуляева Татьяна Владимировна',
        attachments: const [
          LessonAttachment(
            id: 'att2',
            name: '11_лаб_индукция.pdf',
            url: '',
          ),
        ],
      ),
      HomeworkItem(
        id: '8103',
        homeworkEntryStudentId: 8103,
        homeworkEntryId: 7103,
        subjectId: 103,
        subjectName: 'Информатика',
        description: 'Пройти цифровой тест по рекурсивным алгоритмам (ЕГЭ № 16).',
        dueDate: inThreeDays,
        teacherName: 'Морозов Андрей Викторович',
        materials: const [
          CdzMaterial(
            id: 'mat-inf',
            uuid: '11111111-1111-1111-1111-111111111301',
            title: 'ЦДЗ: Рекурсия (ЕГЭ № 16)',
            type: 'test_spec_binding',
            actionId: 1,
            actionName: 'Выполнить',
            selectedMode: 'execute',
            launchUrl: 'https://uchebnik.mos.ru/',
          ),
        ],
      ),
      HomeworkItem(
        id: '8006',
        homeworkEntryStudentId: 8006,
        homeworkEntryId: 7006,
        subjectId: 106,
        subjectName: 'История',
        description: '§ 22, подготовить тезисы по хронологии.',
        dueDate: today,
        isDone: true,
        teacherName: 'Орлов Сергей Николаевич',
      ),
    ];
  }

  /// Strict chronological marks (oldest -> newest) with integer-only MESH weights (1, 2, 3).
  static List<SubjectMarksSummary> subjects() {
    const algMarks = [
      MarkItem(
        id: '1',
        subjectId: 101,
        subjectName: 'Алгебра и начала анализа',
        numericValue: 4,
        rawValue: '4',
        weight: 1,
        date: '2026-09-12',
        controlFormName: 'Домашнее задание',
      ),
      MarkItem(
        id: '2',
        subjectId: 101,
        subjectName: 'Алгебра и начала анализа',
        numericValue: 5,
        rawValue: '5',
        weight: 2,
        date: '2026-09-26',
        controlFormName: 'Самостоятельная работа',
      ),
      MarkItem(
        id: '3',
        subjectId: 101,
        subjectName: 'Алгебра и начала анализа',
        numericValue: 4,
        rawValue: '4',
        weight: 3,
        date: '2026-10-15',
        isExam: true,
        controlFormName: 'Контрольная работа',
        comment: 'Небольшая арифметическая неточность в № 5',
      ),
      MarkItem(
        id: '4',
        subjectId: 101,
        subjectName: 'Алгебра и начала анализа',
        numericValue: 5,
        rawValue: '5',
        weight: 1,
        date: '2026-10-29',
        controlFormName: 'Работа на уроке',
      ),
      MarkItem(
        id: '5',
        subjectId: 101,
        subjectName: 'Алгебра и начала анализа',
        numericValue: 5,
        rawValue: '5',
        weight: 2,
        date: '2026-11-14',
        controlFormName: 'Самостоятельная работа',
        comment: 'Безупречное построение графика',
      ),
    ];

    const rusMarks = [
      MarkItem(
        id: '10',
        subjectId: 102,
        subjectName: 'Русский язык',
        numericValue: 4,
        rawValue: '4',
        weight: 1,
        date: '2026-09-18',
        controlFormName: 'Словарный диктант',
      ),
      MarkItem(
        id: '11',
        subjectId: 102,
        subjectName: 'Русский язык',
        numericValue: 5,
        rawValue: '5',
        weight: 2,
        date: '2026-10-08',
        controlFormName: 'Сочинение',
      ),
      MarkItem(
        id: '12',
        subjectId: 102,
        subjectName: 'Русский язык',
        numericValue: 4,
        rawValue: '4',
        weight: 1,
        date: '2026-10-24',
        hasCorrection: true,
        controlFormName: 'Тест ЦДЗ',
        comment: 'Исправлено с 3',
      ),
      MarkItem(
        id: '13',
        subjectId: 102,
        subjectName: 'Русский язык',
        numericValue: 0,
        rawValue: '•',
        weight: 1,
        date: '2026-11-12',
        isPoint: true,
        pointDate: '2026-11-28',
        controlFormName: 'Письменная работа',
        comment: 'Донести разбор до 28 ноября',
      ),
    ];

    const infMarks = [
      MarkItem(
        id: '20',
        subjectId: 103,
        subjectName: 'Информатика',
        numericValue: 5,
        rawValue: '5',
        weight: 1,
        date: '2026-09-15',
        controlFormName: 'Практическая работа',
      ),
      MarkItem(
        id: '21',
        subjectId: 103,
        subjectName: 'Информатика',
        numericValue: 5,
        rawValue: '5',
        weight: 2,
        date: '2026-10-10',
        controlFormName: 'Диагностическая работа',
      ),
      MarkItem(
        id: '22',
        subjectId: 103,
        subjectName: 'Информатика',
        numericValue: 5,
        rawValue: '5',
        weight: 3,
        date: '2026-11-06',
        isExam: true,
        controlFormName: 'Контрольная работа',
      ),
    ];

    const physMarks = [
      MarkItem(
        id: '30',
        subjectId: 104,
        subjectName: 'Физика',
        numericValue: 3,
        rawValue: '3',
        weight: 1,
        date: '2026-09-20',
        controlFormName: 'Физический диктант',
      ),
      MarkItem(
        id: '31',
        subjectId: 104,
        subjectName: 'Физика',
        numericValue: 4,
        rawValue: '4',
        weight: 2,
        date: '2026-10-11',
        controlFormName: 'Лабораторная работа',
      ),
      MarkItem(
        id: '32',
        subjectId: 104,
        subjectName: 'Физика',
        numericValue: 4,
        rawValue: '4',
        weight: 2,
        date: '2026-10-30',
        controlFormName: 'Самостоятельная работа',
      ),
      MarkItem(
        id: '33',
        subjectId: 104,
        subjectName: 'Физика',
        numericValue: 5,
        rawValue: '5',
        weight: 1,
        date: '2026-11-15',
        controlFormName: 'Устный ответ',
      ),
    ];

    const engMarks = [
      MarkItem(
        id: '40',
        subjectId: 105,
        subjectName: 'Английский язык',
        numericValue: 5,
        rawValue: '5',
        weight: 1,
        date: '2026-09-22',
        controlFormName: 'Лексический зачёт',
      ),
      MarkItem(
        id: '41',
        subjectId: 105,
        subjectName: 'Английский язык',
        numericValue: 4,
        rawValue: '4',
        weight: 2,
        date: '2026-10-18',
        controlFormName: 'Аудирование',
      ),
      MarkItem(
        id: '42',
        subjectId: 105,
        subjectName: 'Английский язык',
        numericValue: 5,
        rawValue: '5',
        weight: 2,
        date: '2026-11-10',
        controlFormName: 'Эссе',
      ),
    ];

    SubjectPeriodInfo semi1(List<MarkItem> m, double avg, String trend) =>
        SubjectPeriodInfo(
          title: '1 полугодие',
          average: avg,
          dynamicTrend: trend,
          startIso: '2026-09-01',
          endIso: '2026-12-30',
          marks: m,
        );

    SubjectPeriodInfo semi2() => const SubjectPeriodInfo(
          title: '2 полугодие',
          startIso: '2027-01-09',
          endIso: '2027-05-26',
        );

    return [
      SubjectMarksSummary(
        subjectId: 101,
        subjectName: 'Алгебра и начала анализа',
        serverAverage: 4.56,
        dynamicTrend: 'UP',
        marks: algMarks,
        periods: [semi1(algMarks, 4.56, 'UP'), semi2()],
      ),
      SubjectMarksSummary(
        subjectId: 102,
        subjectName: 'Русский язык',
        serverAverage: 4.50,
        dynamicTrend: 'UP',
        marks: rusMarks,
        periods: [semi1(rusMarks, 4.50, 'UP'), semi2()],
      ),
      SubjectMarksSummary(
        subjectId: 103,
        subjectName: 'Информатика',
        serverAverage: 5.00,
        dynamicTrend: 'UP',
        marks: infMarks,
        periods: [semi1(infMarks, 5.00, 'UP'), semi2()],
      ),
      SubjectMarksSummary(
        subjectId: 104,
        subjectName: 'Физика',
        serverAverage: 4.00,
        dynamicTrend: 'UP',
        marks: physMarks,
        periods: [semi1(physMarks, 4.00, 'UP'), semi2()],
      ),
      SubjectMarksSummary(
        subjectId: 105,
        subjectName: 'Английский язык',
        serverAverage: 4.60,
        dynamicTrend: 'UP',
        marks: engMarks,
        periods: [semi1(engMarks, 4.60, 'UP'), semi2()],
      ),
    ];
  }

  static Map<String, List<MealComplex>> weekMeals(DateTime anchor) {
    final monday = MeshDateUtils.mondayOf(anchor);
    final map = <String, List<MealComplex>>{};
    for (var i = 0; i < 5; i++) {
      final iso = MeshDateUtils.toIsoDate(monday.add(Duration(days: i)));
      map[iso] = const [
        MealComplex(
          id: 'bf1',
          name: 'Завтрак 5–11 кл.',
          kind: 'breakfast',
          priceRub: 142.0,
          calories: 515,
          dishes: [
            MealDish(
              name: 'Сырники творожные запечённые с ягодным соусом',
              weightGram: 150,
              calories: 320,
            ),
            MealDish(
              name: 'Какао с молоком горячее',
              weightGram: 200,
              calories: 135,
            ),
            MealDish(
              name: 'Яблоко сезонное',
              weightGram: 120,
              calories: 60,
            ),
          ],
        ),
        MealComplex(
          id: 'ln1',
          name: 'Обед 5–11 кл.',
          kind: 'lunch',
          priceRub: 256.0,
          calories: 760,
          dishes: [
            MealDish(
              name: 'Салат из свежих огурцов и томатов',
              weightGram: 100,
              calories: 65,
            ),
            MealDish(
              name: 'Борщ московский со сметаной',
              weightGram: 250,
              calories: 185,
            ),
            MealDish(
              name: 'Филе куриное запечённое с картофельным пюре',
              weightGram: 250,
              calories: 390,
            ),
            MealDish(
              name: 'Компот из сухофруктов и хлеб пшеничный',
              weightGram: 240,
              calories: 120,
            ),
          ],
        ),
        MealComplex(
          id: 'sn1',
          name: 'Полдник',
          kind: 'snack',
          priceRub: 89.0,
          calories: 290,
          dishes: [
            MealDish(
              name: 'Булочка слоёная с корицей',
              weightGram: 80,
              calories: 220,
            ),
            MealDish(
              name: 'Сок яблочный прямого отжима',
              weightGram: 200,
              calories: 70,
            ),
          ],
        ),
      ];
    }
    return map;
  }

  static MealBalance balance() {
    return const MealBalance(
      balanceRub: 845.50,
      dailyLimitRub: 500.0,
      cardId: '4081205',
      organizationName: 'ГБОУ Школа № 1502 «Энергия»',
    );
  }

  static MarkDetails markDetails(MarkItem mark) {
    return MarkDetails(
      id: mark.id,
      controlFormName: mark.controlFormName.isNotEmpty
          ? mark.controlFormName
          : 'Самостоятельная работа',
      lessonTopic: 'Повторение и решение профильных задач',
      teacherName: 'Волкова Елена Сергеевна',
      comment: mark.comment,
      createdAt: mark.date,
      previousValue: mark.hasCorrection ? '3' : null,
      isPoint: mark.isPoint,
      pointDate: mark.pointDate,
      classDistribution: const [
        ClassMarkDistribution(markValue: 5, count: 9),
        ClassMarkDistribution(markValue: 4, count: 12),
        ClassMarkDistribution(markValue: 3, count: 4),
        ClassMarkDistribution(markValue: 2, count: 1),
      ],
    );
  }
}
