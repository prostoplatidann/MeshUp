import 'package:flutter/material.dart';
import 'library_models.dart';

typedef SourceDraft = ({String title, Uri site, List<SourcePage> pages});

/// Also lets a pupil attach their own RSS/archive to a catalogue entry,
/// without silently replacing the organizer's official addresses.
Future<SourceDraft?> editSource(BuildContext context,
        {Organizer? source, List<SourcePage> initial = const []}) =>
    showDialog<SourceDraft>(
        context: context, builder: (_) => _SourceEditor(source, initial));

class _SourceEditor extends StatefulWidget {
  final Organizer? source;
  final List<SourcePage> initial;
  const _SourceEditor(this.source, this.initial);
  @override
  State<_SourceEditor> createState() => _SourceEditorState();
}

class _SourceEditorState extends State<_SourceEditor> {
  final form = GlobalKey<FormState>();
  late String title = widget.source?.title ?? '',
      site = widget.source?.sites.first.toString() ?? '';
  late String news = _initial(PageKind.news),
      materials = _initial(PageKind.materials);
  String _initial(PageKind kind) =>
      widget.initial.where((e) => e.kind == kind).firstOrNull?.url.toString() ??
      '';
  bool get fieldsEditable => widget.source?.personal ?? true;
  Widget urlField(String label, String value, ValueChanged<String> save,
          {bool required = false}) =>
      TextFormField(
          initialValue: value,
          keyboardType: TextInputType.url,
          autocorrect: false,
          maxLength: 2048,
          decoration: InputDecoration(labelText: label, counterText: ''),
          validator: (s) => (!required && (s ?? '').trim().isEmpty) ||
                  publicLink(s ?? '', httpsOnly: true) != null
              ? null
              : 'Нужен публичный https:// адрес без ключей',
          onSaved: (s) => save(s!.trim()));
  @override
  Widget build(BuildContext context) => AlertDialog(
          title: Text(fieldsEditable ? 'Своя олимпиада' : 'Мои источники'),
          content: SingleChildScrollView(
              child: Form(
                  key: form,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (fieldsEditable) ...[
                      TextFormField(
                          initialValue: title,
                          maxLength: 120,
                          decoration:
                              const InputDecoration(labelText: 'Название'),
                          validator: (s) => (s ?? '').trim().isEmpty
                              ? 'Введите название'
                              : null,
                          onSaved: (s) => title = s!.trim()),
                      urlField('Сайт организатора', site, (s) => site = s,
                          required: true)
                    ] else
                      Text(title),
                    const Text(
                        'Добавляйте только открытые страницы. Подойдёт RSS, Atom или страница с публикациями и файлами.'),
                    urlField(
                        'Страница новостей или RSS', news, (s) => news = s),
                    urlField('Архив заданий и материалов', materials,
                        (s) => materials = s)
                  ]))),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Отмена')),
            FilledButton(
                onPressed: () {
                  if (!form.currentState!.validate()) return;
                  form.currentState!.save();
                  final u = publicLink(site)!;
                  Navigator.pop(context, (
                    title: title,
                    site: u,
                    pages: [
                      if (news.isNotEmpty)
                        SourcePage(PageKind.news, publicLink(news)!),
                      if (materials.isNotEmpty)
                        SourcePage(PageKind.materials, publicLink(materials)!),
                      if (fieldsEditable && news.isEmpty && materials.isEmpty)
                        SourcePage(PageKind.discover, u)
                    ]
                  ));
                },
                child: const Text('Сохранить'))
          ]);
}
