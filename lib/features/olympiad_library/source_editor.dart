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
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      title: Text(fieldsEditable ? 'Своя олимпиада' : 'Мои источники'),
      content: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (fieldsEditable) ...[
                TextFormField(
                    initialValue: title,
                    maxLength: 120,
                    decoration: const InputDecoration(
                        labelText: 'Название', counterText: ''),
                    validator: (s) =>
                        (s ?? '').trim().isEmpty ? 'Введите название' : null,
                    onSaved: (s) => title = s!.trim()),
                const SizedBox(height: 6),
                urlField('Сайт организатора', site, (s) => site = s,
                    required: true)
              ] else
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: cs.outlineVariant),
                  ),
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                      color: cs.onSurface,
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
                decoration: BoxDecoration(
                  color: cs.onSurfaceVariant.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(Icons.info_outline_rounded,
                          size: 15, color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Добавляйте только открытые страницы. Подойдёт RSS, Atom или страница с публикациями и файлами.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.38,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              urlField('Страница новостей или RSS', news, (s) => news = s),
              const SizedBox(height: 6),
              urlField('Архив заданий и материалов', materials,
                  (s) => materials = s),
            ],
          ),
        ),
      ),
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
      ],
    );
  }
}
