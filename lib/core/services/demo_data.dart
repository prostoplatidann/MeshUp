import '../models/mesh_models.dart';
import '../models/native_section.dart';
import '../models/olympiad_models.dart';
import '../models/pinned_material.dart';
import '../utils/date_utils.dart';

class DemoData {
  static List<SchoolVisit> schoolVisits(DateTime day) => [
        SchoolVisit(MeshDateUtils.toIsoDate(day), '08:14', '15:12',
            '6 ч 58 мин', 'Учебный корпус'),
        SchoolVisit(
            MeshDateUtils.toIsoDate(day.subtract(const Duration(days: 1))),
            '08:20',
            '14:10',
            '5 ч 50 мин',
            'Учебный корпус')
      ];

  static List<SectionRecord> nativeFeed(
      MeshFeed feed, DateTime date, int groupId) {
    final day = MeshDateUtils.toIsoDate(date),
        yr = date.month >= 9 ? date.year : date.year - 1;
    final prev =
        MeshDateUtils.toIsoDate(date.subtract(const Duration(days: 3)));
    final next = MeshDateUtils.toIsoDate(date.add(const Duration(days: 4)));
    return switch (feed) {
      MeshFeed.ranking => [
          SectionRecord('Место в классе', day: day, value: 3, facts: const {
            'Место': '3',
            'Изменение': '+2',
            'Мой средний балл': '4.72',
            'Средний по классу': '4.35'
          })
        ],
      MeshFeed.subjectRanks => const [
          SectionRecord('Физика',
              value: 2, facts: {'Место': '2', 'Средний балл': '4.8'}),
          SectionRecord('Алгебра',
              value: 4, facts: {'Место': '4', 'Средний балл': '4.6'})
        ],
      MeshFeed.rankHistory => [
          SectionRecord('Позиция в классе',
              day: prev, value: 5, facts: const {'Место': '5'}),
          SectionRecord('Позиция в классе',
              day: day, value: 3, facts: const {'Место': '3'})
        ],
      MeshFeed.finalMarks => [
          for (final s in subjects())
            SectionRecord(s.subjectName, year: '$yr/${yr + 1}', facts: {
              for (final p in s.periods) p.title: p.fixedValue ?? '',
              'Год': s.yearMark ?? ''
            })
        ],
      MeshFeed.markHistory => [
          for (final n in [1, 2])
            for (final name in ['Алгебра', 'История', 'Физика'])
              SectionRecord(name,
                  year: '${yr - n}/${yr - n + 1}',
                  kind: 'ООО',
                  facts: {'Год': name == 'История' ? '4' : '5'})
        ],
      MeshFeed.portfolioEvents => [
          SectionRecord('Тур по информатике', kind: 'Олимпиады', day: prev),
          SectionRecord('Конкурс исследовательских работ',
              kind: 'Наука', day: prev),
          SectionRecord('Выставка иллюстраций', kind: 'Творчество', day: prev)
        ],
      MeshFeed.awards => [
          SectionRecord('Грамота за учебные достижения',
              kind: 'Учёба', day: prev)
        ],
      MeshFeed.activities || MeshFeed.affiliations => [
          SectionRecord('Робототехника', kind: 'Наука', day: prev)
        ],
      MeshFeed.sports => [
          SectionRecord('Школьная эстафета',
              day: prev, facts: const {'Результат': 'II место'})
        ],
      MeshFeed.culture => [
          SectionRecord('Экскурсия в музей', day: prev, group: 'Музеи')
        ],
      MeshFeed.careers || MeshFeed.recommendations => [
          SectionRecord('Инженерные специальности',
              day: next, description: 'Знакомство с работой лаборатории')
        ],
      MeshFeed.dayControls => [
          SectionRecord('Тематическая работа',
              group: 'История', day: day, kind: 'Аттестация')
        ],
      MeshFeed.planResources => const [
          SectionRecord('Электрическая цепь', group: 'Физика', facts: {
            'Учебные пособия': 'Практикум · глава 2',
            'Дидактические единицы': 'Сила тока, напряжение'
          })
        ],
      MeshFeed.tests => [
          SectionRecord('Проверочная работа', day: next, group: 'Физика'),
          SectionRecord('Диагностическая работа',
              day: prev, group: 'Алгебра', facts: const {'Оценка': '5'})
        ],
      MeshFeed.exams || MeshFeed.diagnostics => [
          SectionRecord('Диагностика по математике',
              group: 'Математика',
              day: prev,
              facts: const {'Балл': '18', 'Максимум': '20'})
        ],
      MeshFeed.debts => [],
      MeshFeed.projects || MeshFeed.portfolioProjects => [
          SectionRecord('Энергозатраты школьного корпуса',
              day: day,
              until: next,
              group: 'Физика',
              facts: const {
                'Руководитель': 'Преподаватель физики',
                'Статус защиты': 'Подготовка доклада'
              })
        ],
      MeshFeed.programs => [
          SectionRecord(
              groupId == 2 ? 'Алгоритмы поиска' : 'Практическое занятие',
              day: prev,
              facts: const {'Модуль': 'Исследование', 'ЕГЭ': '7'}),
          SectionRecord('Проектное занятие', day: next)
        ],
      MeshFeed.books => const [
          SectionRecord('Физика. 11 класс', facts: {
            'Авторы': 'Коллектив авторов',
            'Класс': '11',
            'Статус': 'Выдан',
            'Издание': '2025'
          })
        ],
      MeshFeed.calendar => [
          SectionRecord('$yr/${yr + 1}',
              day: '$yr-09-01', until: '${yr + 1}-08-31', kind: 'Год'),
          SectionRecord('Учебный период',
              day: '$yr-09-01', until: '$yr-12-27', kind: 'Учебный период'),
          SectionRecord('Зимние каникулы',
              day: '$yr-12-28', until: '${yr + 1}-01-10', kind: 'Каникулы')
        ],
      MeshFeed.holidays => [
          SectionRecord('День народного единства',
              day: '$yr-11-04', kind: 'Праздник')
        ],
      MeshFeed.news || MeshFeed.events => [
          SectionRecord('Неделя науки в школе',
              group: 'Школьные новости',
              day: day,
              description:
                  'В программе — опыты в лаборатории и открытые занятия.')
        ],
      MeshFeed.channels => const [
          SectionRecord('Школьные новости',
              description: 'Объявления образовательной организации')
        ],
      MeshFeed.lessonMaterials ||
      MeshFeed.materials ||
      MeshFeed.history ||
      MeshFeed.courses ||
      MeshFeed.workbooks ||
      MeshFeed.compilations =>
        [
          SectionRecord(
              feed == MeshFeed.workbooks
                  ? 'Электронная тетрадь по физике'
                  : 'Законы движения',
              group: 'Физика',
              description: 'Подборка упражнений и иллюстраций',
              facts: const {'Рейтинг': '4.8', 'Автор': 'Редакция библиотеки'})
        ],
      MeshFeed.gameProfile => const [
          SectionRecord('Баланс звёзд', value: 125)
        ],
      MeshFeed.gameRank => const [
          SectionRecord('Место в рейтинге', value: 4)
        ],
      MeshFeed.challenges => [
          SectionRecord('Пять задач за неделю',
              reference: '1', until: next, value: 25)
        ],
      MeshFeed.prizes => const [
          SectionRecord('Значок исследователя', reference: '1', value: 80),
          SectionRecord('Созвездие', reference: '2', value: 200)
        ],
      MeshFeed.sentGifts => [],
      MeshFeed.help => meshHelpEntries,
    };
  }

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
      SubjectMarksSummary(
        subjectId: 106,
        subjectName: 'Биология',
        serverAverage: 4.75,
        dynamicTrend: 'UP',
        finalMark: '5',
        marks: [
          const MarkItem(
            id: '50',
            subjectId: 106,
            subjectName: 'Биология',
            numericValue: 5,
            rawValue: '5',
            weight: 1,
            date: '2026-09-19',
            controlFormName: 'Лабораторная работа',
          ),
          const MarkItem(
            id: '51',
            subjectId: 106,
            subjectName: 'Биология',
            numericValue: 4,
            rawValue: '4',
            weight: 1,
            date: '2026-10-14',
            controlFormName: 'Тест',
          ),
          MarkItem(
            id: '52',
            subjectId: 106,
            subjectName: 'Биология',
            numericValue: 5,
            rawValue: '5',
            weight: 2,
            date: MeshDateUtils.toIsoDate(DateTime.now()),
            controlFormName: 'Зачёт',
            comment: 'Отличное знание темы',
          ),
        ],
        periods: [
          SubjectPeriodInfo(
            title: '1 полугодие',
            average: 4.75,
            dynamicTrend: 'UP',
            fixedValue: '5',
            startIso: '2026-09-01',
            endIso: '2026-12-30',
            marks: [
              const MarkItem(
                id: '50',
                subjectId: 106,
                subjectName: 'Биология',
                numericValue: 5,
                rawValue: '5',
                weight: 1,
                date: '2026-09-19',
                controlFormName: 'Лабораторная работа',
              ),
              const MarkItem(
                id: '51',
                subjectId: 106,
                subjectName: 'Биология',
                numericValue: 4,
                rawValue: '4',
                weight: 1,
                date: '2026-10-14',
                controlFormName: 'Тест',
              ),
              MarkItem(
                id: '52',
                subjectId: 106,
                subjectName: 'Биология',
                numericValue: 5,
                rawValue: '5',
                weight: 2,
                date: MeshDateUtils.toIsoDate(DateTime.now()),
                controlFormName: 'Зачёт',
                comment: 'Отличное знание темы',
              ),
            ],
          ),
          semi2(),
        ],
      ),
      SubjectMarksSummary(
        subjectId: 107,
        subjectName: 'Химия',
        serverAverage: 4.50,
        dynamicTrend: 'UP',
        marks: const [
          MarkItem(
            id: '60',
            subjectId: 107,
            subjectName: 'Химия',
            numericValue: 5,
            rawValue: '5',
            weight: 1,
            date: '2026-10-03',
            controlFormName: 'Практическая работа',
          ),
          MarkItem(
            id: '61',
            subjectId: 107,
            subjectName: 'Химия',
            numericValue: 4,
            rawValue: '4',
            weight: 1,
            date: '2026-11-05',
            controlFormName: 'Самостоятельная работа',
          ),
        ],
        periods: [
          semi1(
            const [
              MarkItem(
                id: '60',
                subjectId: 107,
                subjectName: 'Химия',
                numericValue: 5,
                rawValue: '5',
                weight: 1,
                date: '2026-10-03',
                controlFormName: 'Практическая работа',
              ),
              MarkItem(
                id: '61',
                subjectId: 107,
                subjectName: 'Химия',
                numericValue: 4,
                rawValue: '4',
                weight: 1,
                date: '2026-11-05',
                controlFormName: 'Самостоятельная работа',
              ),
            ],
            4.50,
            'UP',
          ),
          semi2(),
        ],
      ),
    ];
  }

  static List<PinnedMaterial> pinnedMaterials() {
    return [
      PinnedMaterial(
        id: 'demo_pin_alg_book',
        subjectKey:
            PinnedMaterial.normalizeSubjectKey('Алгебра и начала анализа'),
        subjectName: 'Алгебра и начала анализа',
        title: 'Учебник Алгебра и начала анализа 11 кл.pdf',
        originalFileName: 'Алгебра_11кл_учебник.pdf',
        mimeType: 'application/pdf',
        sourceDateIso: '2026-09-04',
        teacherName: 'Волкова Елена Сергеевна',
        pinnedAtMs: DateTime(2026, 9, 4, 15, 0).millisecondsSinceEpoch,
      ),
      PinnedMaterial(
        id: 'demo_pin_alg_table',
        subjectKey:
            PinnedMaterial.normalizeSubjectKey('Алгебра и начала анализа'),
        subjectName: 'Алгебра и начала анализа',
        title: 'Таблица производных и первообразных.pdf',
        originalFileName: 'Таблица_производных.pdf',
        mimeType: 'application/pdf',
        sourceDateIso: '2026-10-12',
        teacherName: 'Волкова Елена Сергеевна',
        pinnedAtMs: DateTime(2026, 10, 12, 16, 30).millisecondsSinceEpoch,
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

  static OlympiadsSnapshot olympiadsSnapshot(DateTime anchor) {
    final base = MeshDateUtils.dateOnly(anchor);
    String shiftIso(int days) =>
        MeshDateUtils.toIsoDate(base.add(Duration(days: days)));

    const dict = OlympiadDictionaries(
      subjects: {
        '33623635': 'Математика',
        '33623623': 'Информатика',
        '33623587': 'Технология',
        '33623574': 'Экология',
        '33623620': 'География',
        '33623577': 'Химия',
        '33623611': 'Физика',
        '33623601': 'Русский язык',
      },
      stages: OlympiadDictionaries.defaultStages,
      levels: OlympiadDictionaries.defaultLevels,
      rewards: OlympiadDictionaries.defaultRewards,
      participationStatuses: OlympiadDictionaries.defaultParticipationStatuses,
      parallels: {
        'p8': '8 класс',
        'p9': '9 класс',
        'p10': '10 класс',
        'p11': '11 класс',
      },
      years: [
        OlympiadDictEntry(id: '2026', name: '2026/2027'),
        OlympiadDictEntry(id: '2025', name: '2025/2026'),
      ],
      studentParallelId: 'p9',
    );

    final ongoingStart = '${shiftIso(-1)}T08:00:00+03:00';
    final ongoingFinish = '${shiftIso(2)}T21:00:00+03:00';
    final upMathStart = '${shiftIso(4)}T10:00:00+03:00';
    final upMathFinish = '${shiftIso(4)}T13:55:00+03:00';
    final upPhysStart = '${shiftIso(9)}T09:00:00+03:00';
    final upPhysFinish = '${shiftIso(11)}T21:00:00+03:00';
    final upChemStart = '${shiftIso(15)}T10:00:00+03:00';
    final upChemFinish = '${shiftIso(15)}T14:00:00+03:00';

    final revDate = '${shiftIso(-4)}T10:00:00+03:00';
    final mathDate = '${shiftIso(-26)}T10:00:00+03:00';
    final ecoDate = '${shiftIso(-38)}T09:30:00+03:00';
    final infSchoolDate = '${shiftIso(-44)}T10:00:00+03:00';
    const geoPrevYear = '2025-10-18T10:00:00+03:00';

    final catalog = <OlympiadContestItem>[
      OlympiadContestItem(
        contestId: 'demo_inf_mun_2026',
        contestName:
            'Всероссийская олимпиада школьников по информатике (муниципальный этап)',
        startAt: ongoingStart,
        finishAt: ongoingFinish,
        subjectIds: const ['33623623'],
        stageCode: 'Municipal',
        parallelIds: const ['p9', 'p10', 'p11'],
        statusCode: 'STARTED',
        isMyContest: true,
      ),
      OlympiadContestItem(
        contestId: 'demo_math_mun_2026',
        contestName:
            'Всероссийская олимпиада школьников по математике (муниципальный этап)',
        startAt: upMathStart,
        finishAt: upMathFinish,
        subjectIds: const ['33623635'],
        stageCode: 'Municipal',
        parallelIds: const ['p9'],
        statusCode: 'PUBLISHED',
        isMyContest: true,
      ),
      OlympiadContestItem(
        contestId: 'demo_mosh_phys_2026',
        contestName:
            'Московская олимпиада школьников по физике (отборочный этап)',
        startAt: upPhysStart,
        finishAt: upPhysFinish,
        subjectIds: const ['33623611'],
        stageCode: 'Additional qualifying',
        parallelIds: const ['p8', 'p9', 'p10', 'p11'],
        statusCode: 'REGISTRATION_OPEN',
      ),
      OlympiadContestItem(
        contestId: 'demo_mosh_chem_2026',
        contestName:
            'Московская олимпиада школьников по химии (отборочный этап)',
        startAt: upChemStart,
        finishAt: upChemFinish,
        subjectIds: const ['33623577'],
        stageCode: 'Additional qualifying',
        parallelIds: const ['p9', 'p10', 'p11'],
        statusCode: 'PUBLISHED',
      ),
      OlympiadContestItem(
        contestId: 'demo_tech_sch_2026',
        contestName:
            'Всероссийская олимпиада школьников по труду (технологии)',
        startAt: revDate,
        finishAt: revDate,
        subjectIds: const ['33623587'],
        stageCode: 'School',
        parallelIds: const ['p9'],
        statusCode: 'REVIEW_STARTED',
        isMyContest: true,
      ),
      OlympiadContestItem(
        contestId: 'demo_math_sch_2026',
        contestName: 'Всероссийская олимпиада школьников по математике',
        startAt: mathDate,
        finishAt: mathDate,
        subjectIds: const ['33623635'],
        stageCode: 'School',
        parallelIds: const ['p9'],
        statusCode: 'PUBLISHED_FINAL_RESULTS',
        isMyContest: true,
      ),
      OlympiadContestItem(
        contestId: 'demo_eco_mun_2026',
        contestName: 'Всероссийская олимпиада школьников по экологии',
        startAt: ecoDate,
        finishAt: ecoDate,
        subjectIds: const ['33623574'],
        stageCode: 'Municipal',
        parallelIds: const ['p9'],
        statusCode: 'PUBLISHED_FINAL_RESULTS',
        isMyContest: true,
      ),
      OlympiadContestItem(
        contestId: 'demo_inf_sch_2026',
        contestName: 'Всероссийская олимпиада школьников по информатике',
        startAt: infSchoolDate,
        finishAt: infSchoolDate,
        subjectIds: const ['33623623'],
        stageCode: 'School',
        parallelIds: const ['p9'],
        statusCode: 'PUBLISHED_FINAL_RESULTS',
        isMyContest: true,
      ),
      const OlympiadContestItem(
        contestId: 'demo_geo_sch_2025',
        contestName: 'Всероссийская олимпиада школьников по географии',
        startAt: geoPrevYear,
        finishAt: geoPrevYear,
        subjectIds: ['33623620'],
        stageCode: 'School',
        parallelIds: ['p8'],
        statusCode: 'PUBLISHED_FINAL_RESULTS',
        isMyContest: true,
      ),
    ];

    const infDraftJs =
        '{"blocks":[{"key":"a1","text":"Тур проводится в тестирующей системе МЭШ. На решение 5 задач отводится 210 минут.","type":"unstyled","entityRanges":[]},'
        '{"key":"a2","text":"Разрешённые языки: Python 3.12, C++20, Java 21, PascalABC.NET.","type":"unordered-list-item","entityRanges":[]},'
        '{"key":"a3","text":"Памятка участника и критерии на сайте ВсОШ в Москве.","type":"unordered-list-item","entityRanges":[{"offset":38,"length":13,"key":0}]}],'
        '"entityMap":{"0":{"type":"LINK","mutability":"MUTABLE","data":{"url":"https://всош.цпм.рф"}}}}';

    const mathDraftJs =
        '{"blocks":[{"key":"m1","text":"Школьный этап ВсОШ по математике для 9 класса. 8 задач с развёрнутым и численным ответом.","type":"unstyled","entityRanges":[]},'
        '{"key":"m2","text":"Разбор заданий опубликован на портале всош.цпм.рф.","type":"unstyled","entityRanges":[{"offset":38,"length":11,"key":0}]}],'
        '"entityMap":{"0":{"type":"LINK","mutability":"MUTABLE","data":{"url":"https://всош.цпм.рф"}}}}';

    final details = <String, OlympiadContestDetail>{
      'demo_inf_mun_2026': OlympiadContestDetail(
        contestId: 'demo_inf_mun_2026',
        contestName:
            'Всероссийская олимпиада школьников по информатике (муниципальный этап)',
        statusCode: 'STARTED',
        startAt: ongoingStart,
        finishAt: ongoingFinish,
        parallelIds: const ['p9', 'p10', 'p11'],
        address: 'ГБОУ Школа № 1502 «Энергия», каб. 402 / онлайн МЭШ',
        subjectIds: const ['33623623'],
        stageCode: 'Municipal',
        levelCode: 'I',
        descriptionRaw: infDraftJs,
        testContestUrls: const ['https://всош.цпм.рф'],
        participant: const OlympiadParticipantInfo(
          id: 'p_inf',
          passingState: 'REGISTERED',
          participationStatusCode: 'IN_COMPETITION',
          participationStatusName: 'В конкурсе',
          covered: true,
          orgName: 'ГБОУ Школа № 1502 «Энергия»',
        ),
        loadedAtMs: base.millisecondsSinceEpoch,
      ),
      'demo_tech_sch_2026': OlympiadContestDetail(
        contestId: 'demo_tech_sch_2026',
        contestName:
            'Всероссийская олимпиада школьников по труду (технологии)',
        statusCode: 'REVIEW_STARTED',
        startAt: revDate,
        finishAt: revDate,
        parallelIds: const ['p9'],
        subjectIds: const ['33623587'],
        stageCode: 'School',
        levelCode: 'I',
        descriptionRaw:
            'Работа сдана и передана на проверку предметной комиссии. Предварительные баллы появятся в течение 7 рабочих дней.',
        participant: OlympiadParticipantInfo(
          id: 'p_tech',
          registeredAt: revDate,
          passingState: 'FINISHED_TEST',
          participationStatusCode: 'IN_COMPETITION',
          participationStatusName: 'В конкурсе',
          covered: true,
          orgName: 'ГБОУ Школа № 1502 «Энергия»',
        ),
        loadedAtMs: base.millisecondsSinceEpoch,
      ),
      'demo_math_sch_2026': OlympiadContestDetail(
        contestId: 'demo_math_sch_2026',
        contestName: 'Всероссийская олимпиада школьников по математике',
        statusCode: 'PUBLISHED_FINAL_RESULTS',
        startAt: mathDate,
        finishAt: mathDate,
        parallelIds: const ['p9'],
        subjectIds: const ['33623635'],
        stageCode: 'School',
        levelCode: 'I',
        descriptionRaw: mathDraftJs,
        appealConfig: OlympiadAppealConfig(
          applicationDeadlineDate: '${shiftIso(3)}T18:00:00+03:00',
          conclusionDeadline: '3 рабочих дня',
        ),
        participant: OlympiadParticipantInfo(
          id: 'p_math',
          registeredAt: mathDate,
          passingState: 'FINISHED_TEST',
          participationStatusCode: 'IN_COMPETITION',
          participationStatusName: 'В конкурсе',
          covered: true,
          orgName: 'ГБОУ Школа № 1502 «Энергия»',
        ),
        result: OlympiadResultModel(
          resultId: 'res_math_2026',
          contestId: 'demo_math_sch_2026',
          startedAt: mathDate,
          finishedAt: '${shiftIso(-26)}T12:15:00+03:00',
          success: true,
          rank: 1,
          finalResult: true,
          detailsUrl: 'https://всош.цпм.рф',
          score: const OlympiadScoreBreakdown(
            mark: 22,
            markScale: 24,
            totalCount: 8,
            passedCount: 7,
            partialPassedCount: 1,
            wrongCount: 0,
          ),
          rewardCode: 'WINNER',
          rewardName: 'Победитель',
          participationStatusCode: 'IN_COMPETITION',
          participationStatusName: 'В конкурсе',
          inPortfolio: true,
        ),
        loadedAtMs: base.millisecondsSinceEpoch,
      ),
      'demo_inf_sch_2026': OlympiadContestDetail(
        contestId: 'demo_inf_sch_2026',
        contestName: 'Всероссийская олимпиада школьников по информатике',
        statusCode: 'PUBLISHED_FINAL_RESULTS',
        startAt: infSchoolDate,
        finishAt: infSchoolDate,
        parallelIds: const ['p9'],
        subjectIds: const ['33623623'],
        stageCode: 'School',
        levelCode: 'I',
        participant: OlympiadParticipantInfo(
          id: 'p_infs',
          registeredAt: infSchoolDate,
          passingState: 'FINISHED_TEST',
          participationStatusCode: 'IN_COMPETITION',
          participationStatusName: 'В конкурсе',
        ),
        result: OlympiadResultModel(
          resultId: 'res_inf_2026',
          contestId: 'demo_inf_sch_2026',
          startedAt: infSchoolDate,
          finishedAt: '${shiftIso(-44)}T12:50:00+03:00',
          success: true,
          rank: 3,
          finalResult: true,
          detailsUrl: 'https://всош.цпм.рф',
          score: const OlympiadScoreBreakdown(
            mark: 380,
            markScale: 500,
            totalCount: 5,
            passedCount: 3,
            partialPassedCount: 2,
            wrongCount: 0,
          ),
          rewardCode: 'AWARDEE',
          rewardName: 'Призёр',
          participationStatusCode: 'IN_COMPETITION',
          participationStatusName: 'В конкурсе',
          inPortfolio: true,
        ),
        loadedAtMs: base.millisecondsSinceEpoch,
      ),
      'demo_geo_sch_2025': const OlympiadContestDetail(
        contestId: 'demo_geo_sch_2025',
        contestName: 'Всероссийская олимпиада школьников по географии',
        statusCode: 'PUBLISHED_FINAL_RESULTS',
        startAt: geoPrevYear,
        finishAt: geoPrevYear,
        parallelIds: ['p8'],
        subjectIds: ['33623620'],
        stageCode: 'School',
        levelCode: 'I',
        result: OlympiadResultModel(
          resultId: 'res_geo_2025',
          contestId: 'demo_geo_sch_2025',
          startedAt: geoPrevYear,
          finishedAt: '2025-10-18T10:55:00+03:00',
          finalResult: true,
          score: OlympiadScoreBreakdown(
            mark: 17,
            markScale: 25,
            totalCount: 25,
            passedCount: 14,
            partialPassedCount: 3,
            wrongCount: 8,
          ),
          rewardCode: 'PARTICIPANT',
          rewardName: 'Участник',
          participationStatusCode: 'IN_COMPETITION',
          participationStatusName: 'В конкурсе',
          inPortfolio: true,
        ),
      ),
    };

    final portfolioEvents = <PortfolioOlympiadEvent>[
      PortfolioOlympiadEvent(
        id: 'ev_101',
        name: 'Всероссийская олимпиада школьников по математике',
        sourceId: 18,
        sourceName: 'МЭШ Олимпиады',
        typeCode: 8,
        levelOlympiad: 'I уровень',
        stageEvent: 'Школьный этап',
        organizators: 'Департамент образования и науки города Москвы (ЦПМ)',
        participatedFrom: shiftIso(-26),
        score: 22,
        maxScore: 24,
        contestId: 'demo_math_sch_2026',
        resultId: 'res_math_2026',
        parallelLabel: '9 класс',
        subjects: const ['Математика'],
      ),
      PortfolioOlympiadEvent(
        id: 'ev_102',
        name: 'Всероссийская олимпиада школьников по экологии',
        sourceId: 18,
        sourceName: 'МЭШ Олимпиады',
        typeCode: 8,
        levelOlympiad: 'I уровень',
        stageEvent: 'Муниципальный этап',
        organizators: 'Центр педагогического мастерства',
        participatedFrom: shiftIso(-38),
        score: 58,
        maxScore: 70,
        contestId: 'demo_eco_mun_2026',
        parallelLabel: '9 класс',
        subjects: const ['Экология'],
        subScores: const [
          OlympiadSubScore(
            contestScoreId: 's1',
            olympiadTypeCode: 1,
            nameContest: 'Итоговый результат',
            contestScore: 58,
            maxContestScore: 70,
          ),
          OlympiadSubScore(
            contestScoreId: 's2',
            olympiadTypeCode: 2,
            nameContest: 'Теоретический тур',
            contestScore: 36,
            maxContestScore: 45,
          ),
          OlympiadSubScore(
            contestScoreId: 's3',
            olympiadTypeCode: 3,
            nameContest: 'Проектный (практический) тур',
            contestScore: 22,
            maxContestScore: 25,
          ),
        ],
      ),
      PortfolioOlympiadEvent(
        id: 'ev_103',
        name: 'Всероссийская олимпиада школьников по информатике',
        sourceId: 18,
        sourceName: 'МЭШ Олимпиады',
        typeCode: 8,
        levelOlympiad: 'I уровень',
        stageEvent: 'Школьный этап',
        participatedFrom: shiftIso(-44),
        score: 380,
        maxScore: 500,
        contestId: 'demo_inf_sch_2026',
        resultId: 'res_inf_2026',
        parallelLabel: '9 класс',
        subjects: const ['Информатика'],
      ),
      const PortfolioOlympiadEvent(
        id: 'ev_104',
        name: 'Всероссийская олимпиада школьников по географии',
        sourceId: 18,
        sourceName: 'МЭШ Олимпиады',
        typeCode: 8,
        levelOlympiad: 'I уровень',
        stageEvent: 'Школьный этап',
        participatedFrom: '2025-10-18',
        score: 17,
        maxScore: 25,
        contestId: 'demo_geo_sch_2025',
        resultId: 'res_geo_2025',
        parallelLabel: '8 класс',
        subjects: ['География'],
      ),
    ];

    final portfolioRewards = <PortfolioOlympiadReward>[
      PortfolioOlympiadReward(
        id: 'rw_1',
        name: 'Победитель',
        date: shiftIso(-20),
        statusReward: 'Победитель',
        rewardTypeName: 'Диплом победителя',
        levelReward: 'Школьный этап',
        subjectName: 'Математика',
        sourceId: 18,
        sourceName: 'МЭШ Олимпиады',
        entityType: 'Event',
        entityIds: const ['ev_101'],
      ),
      PortfolioOlympiadReward(
        id: 'rw_2',
        name: 'Призер',
        date: shiftIso(-30),
        statusReward: 'Призёр',
        rewardTypeName: 'Диплом призёра',
        levelReward: 'Муниципальный этап',
        subjectName: 'Экология',
        sourceId: 18,
        sourceName: 'МЭШ Олимпиады',
        entityType: 'Event',
        entityIds: const ['ev_102'],
      ),
      PortfolioOlympiadReward(
        id: 'rw_3',
        name: 'Призер',
        date: shiftIso(-36),
        statusReward: 'Призёр',
        rewardTypeName: 'Диплом призёра',
        levelReward: 'Школьный этап',
        subjectName: 'Информатика',
        sourceId: 18,
        sourceName: 'МЭШ Олимпиады',
        entityType: 'Event',
        entityIds: const ['ev_103'],
      ),
      const PortfolioOlympiadReward(
        id: 'rw_4',
        name: 'Участник',
        date: '2025-10-28',
        statusReward: 'Участник',
        rewardTypeName: 'Сертификат участника',
        levelReward: 'Школьный этап',
        subjectName: 'География',
        sourceId: 18,
        sourceName: 'МЭШ Олимпиады',
        entityType: 'Event',
        entityIds: ['ev_104'],
      ),
    ];

    return OlympiadsSnapshot(
      myContests: catalog.where((c) => c.isMyContest).toList(),
      catalogContests: catalog,
      portfolioEvents: portfolioEvents,
      portfolioRewards: portfolioRewards,
      regulatoryDocs: OlympiadRegulatoryDoc.defaults,
      dictionaries: dict,
      cachedDetails: details,
      catalogTotal: catalog.length,
      syncedAtMs: DateTime.now().millisecondsSinceEpoch,
      contestsAvailable: true,
      portfolioAvailable: true,
    );
  }

  static List<TrackedOlympiad> trackedOlympiads(DateTime anchor) {
    final base = MeshDateUtils.dateOnly(anchor);
    String shiftIso(int days) =>
        MeshDateUtils.toIsoDate(base.add(Duration(days: days)));

    return [
      TrackedOlympiad(
        id: 'demo_trk_phystech',
        title: 'Олимпиада «Физтех» по математике',
        subject: 'Математика',
        stage: 'Отборочный этап',
        dateIso: shiftIso(6),
        startTime: '10:00',
        endTime: '14:00',
        registrationDeadlineIso: shiftIso(3),
        place: 'Онлайн (МФТИ)',
        url: 'https://olymp-online.mipt.ru',
        note: 'Подготовить черновики и проверить логин в личном кабинете',
        reminderEnabled: true,
        reminderMinutesBefore: 1440,
      ),
    ];
  }
}
