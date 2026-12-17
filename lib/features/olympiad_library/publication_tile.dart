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
    return ListTile(
        dense: true,
        leading: Icon(e.kind == PublicationKind.news
            ? Icons.article_outlined
            : Icons.description_outlined),
        title: Text(e.title),
        subtitle: Text(
            [
              widget.origin,
              e.date,
              e.url.host,
              if (e.kind == PublicationKind.material)
                e.url.pathSegments.lastOrNull ?? ''
            ].where((s) => s.isNotEmpty).join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis),
        onTap: () => launchExternalUrl(context, '${e.url}'),
        trailing: PublicSourceClient.canDownload(e)
            ? IconButton(
                tooltip: 'Скачать в «Загрузки»',
                onPressed: downloading ? null : save,
                icon: downloading
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.download_outlined))
            : null);
  }
}
