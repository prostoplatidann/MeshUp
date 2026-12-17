import 'package:flutter/material.dart';
import '../../core/services/native_bridge.dart';
import '../../core/utils/app_snack_bar.dart';
import '../../ui/widgets/cdz_browser_sheet.dart' show launchExternalUrl;
import 'public_source_client.dart';
import 'library_models.dart';

class PublicationTile extends StatefulWidget {
  final Publication entry;
  final String origin;
  final PublicSourceClient client;
  const PublicationTile(this.entry, this.client, {this.origin = '', super.key});
  @override
  State<PublicationTile> createState() => _PublicationTileState();
}

class _PublicationTileState extends State<PublicationTile> {
  bool downloading = false;
  Future<void> save() async {
    if (downloading) return;
    setState(() => downloading = true);
    String message;
    try {
      final file = await widget.client.download(widget.entry);
      if (!mounted) return;
      final result = await NativeBridge.saveToDownloads(
          bytes: file.bytes,
          fileName: file.name,
          mimeType: file.mime,
          subDir: 'Олимпиады',
          openAfter: false);
      message = result?.saved == true
          ? 'Сохранено: ${result!.displayPath}'
          : 'Не удалось сохранить. Нажмите на название, чтобы открыть оригинал.';
    } catch (e) {
      message = e is FormatException
          ? e.message
          : 'Не удалось скачать. Оригинал доступен по нажатию на название.';
    }
    if (mounted) {
      setState(() => downloading = false);
      showAppSnackBar(context, SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    final cs = Theme.of(context).colorScheme;
    final isNews = e.kind == PublicationKind.news;
    final accent = isNews ? cs.primary : cs.tertiary;
    final meta = [
      widget.origin,
      e.date,
      e.url.host,
      if (e.kind == PublicationKind.material)
        e.url.pathSegments.lastOrNull ?? ''
    ].where((s) => s.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: cs.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
          side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.85)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => launchExternalUrl(context, '${e.url}'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
            child: Row(children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  isNews ? Icons.article_outlined : Icons.description_outlined,
                  size: 18,
                  color: accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      e.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.3,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                        color: cs.onSurface,
                      ),
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        meta,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.3,
                          height: 1.3,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (PublicSourceClient.canDownload(e)) ...[
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Скачать в «Загрузки»',
                  onPressed: downloading ? null : save,
                  style: IconButton.styleFrom(
                    backgroundColor: cs.primary.withValues(alpha: 0.10),
                    foregroundColor: cs.primary,
                    disabledBackgroundColor: cs.primary.withValues(alpha: 0.05),
                    disabledForegroundColor: cs.onSurfaceVariant,
                    minimumSize: const Size(40, 40),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11)),
                  ),
                  icon: downloading
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.download_rounded, size: 19),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
