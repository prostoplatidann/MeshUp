import 'package:flutter/material.dart';

import '../../ui/widgets/cdz_browser_sheet.dart' show launchExternalUrl;

Future<void> showOlympiadBenefits(BuildContext context,
    {Map<String, String> profileLevels = const {}}) async {
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (context) => FractionallySizedBox(
      heightFactor: 0.9,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text('Льготы и уровни',
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          const Text('Приём 2027 · справка проверена 20 декабря 2026'),
          if (profileLevels.isNotEmpty)
            ExpansionTile(
              initiallyExpanded: profileLevels.length <= 4,
              title: const Text('Уровни по профилям в сезоне 2026/27'),
              children: [
                for (final entry in profileLevels.entries)
                  ListTile(dense: true, title: Text(entry.key),
                      trailing: Text(entry.value)),
              ],
            ),
          const ExpansionTile(
            initiallyExpanded: true,
            title: Text('Что значит I, II или III уровень'),
            children: [
              _GuideText('Минобрнауки присваивает уровень каждому профилю на учебный год. '
                  'Для I уровня действуют самые строгие требования к масштабу олимпиады и составу заданий, '
                  'для II — промежуточные, для III — базовые требования перечня. '
                  'У одной олимпиады могут быть профили разных уровней. '
                  'Уровень III уже позволяет искать льготу в таблице конкретного вуза.'),
            ],
          ),
          const ExpansionTile(
            title: Text('Если цель — поступление'),
            children: [
              _GuideText('БВИ — приём без вступительных испытаний на подходящую программу. '
                  'Право на 100 баллов относится к одному соответствующему испытанию. '
                  'В правилах вуза на год поступления проверь программу, профиль олимпиады, '
                  'уровень, статус диплома, класс и подтверждающий экзамен. '
                  'Когда требуется подтверждение по ЕГЭ, порог для перечневой олимпиады составляет '
                  'не менее 75 баллов, а вуз вправе установить более высокий.'),
              _GuideText('Для победителей и призёров заключительного этапа ВсОШ действуют отдельные '
                  'правила БВИ по соответствующему профилю.'),
              _GuideText('Закон № 396-ФЗ меняет правила для дипломов перечневых олимпиад начиная с сезона '
                  '2026/27. Минобрнауки объявило о сохранении прежних условий на приёмную кампанию 2027. '
                  'При поступлении в 2028 году или позже проверь актуальный порядок и таблицу льгот вуза.'),
            ],
          ),
          const ExpansionTile(
            title: Text('Если интересны призы или практика'),
            children: [
              _GuideText('У денежной премии или гранта свои условия. Проверь положение организатора '
                  'или региона: за какой этап и результат платят, кому положена выплата и как её оформить. '
                  'Уровни I–III описывают профиль в перечне, а условия выплат публикуются отдельно.'),
              _GuideText('Для участия из интереса ищи знакомую тему или попробуй новый предмет. '
                  'На сайте организатора можно посмотреть задания прошлых лет, классы, формат и стоимость участия.'),
            ],
          ),
          _GuideLink('Перечень на 2026/27 · приказ № 521',
              'https://publication.pravo.gov.ru/document/0001202609300016'),
          _GuideLink('Критерии уровней · приказ № 16',
              'https://publication.pravo.gov.ru/document/0001202602240023'),
          _GuideLink('Изменения порядка приёма · РСОШ',
              'https://rsr-olymp.ru/news/127'),
          _GuideLink('Изменения закона · № 396-ФЗ',
              'https://www.consultant.ru/document/cons_doc_LAW_550506/'),
          _GuideLink('Разъяснение о кампании 2027',
              'https://olimpiada.ru/news/34936'),
        ],
      ),
    ),
  );
}

class _GuideText extends StatelessWidget {
  final String text;
  const _GuideText(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Align(alignment: Alignment.centerLeft, child: Text(text)),
      );
}

class _GuideLink extends StatelessWidget {
  final String label;
  final String url;
  const _GuideLink(this.label, this.url);

  @override
  Widget build(BuildContext context) => ListTile(
        title: Text(label),
        trailing: const Icon(Icons.open_in_new),
        onTap: () => launchExternalUrl(context, url),
      );
}
