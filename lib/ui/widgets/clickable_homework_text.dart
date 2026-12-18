import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../../core/utils/text_links.dart';
import 'cdz_browser_sheet.dart';

class ClickableHomeworkText extends StatefulWidget {
  final String text;
  final bool enableLinks;
  final TextStyle? style;
  final int? maxLines;

  const ClickableHomeworkText({
    super.key,
    required this.text,
    this.enableLinks = true,
    this.style,
    this.maxLines,
  });

  @override
  State<ClickableHomeworkText> createState() => _ClickableHomeworkTextState();
}

class _ClickableHomeworkTextState extends State<ClickableHomeworkText> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();

    final baseStyle = widget.style ?? DefaultTextStyle.of(context).style;
    if (!widget.enableLinks) {
      return Text(
        widget.text,
        style: baseStyle,
        maxLines: widget.maxLines,
        overflow: widget.maxLines != null ? TextOverflow.ellipsis : null,
      );
    }

    final segments = TextLinksParser.parse(widget.text);
    if (segments.isEmpty) {
      return Text(widget.text, style: baseStyle);
    }

    final cs = Theme.of(context).colorScheme;
    final linkStyle = baseStyle.copyWith(
      color: cs.primary,
      decoration: TextDecoration.underline,
      decorationColor: cs.primary,
      fontWeight: FontWeight.w500,
    );

    final spans = <InlineSpan>[];
    for (final seg in segments) {
      if (seg.isLink && seg.url != null) {
        final rec = TapGestureRecognizer()
          ..onTap = () => launchExternalUrl(context, seg.url!);
        _recognizers.add(rec);
        final host = Uri.tryParse(seg.url!)?.host ?? '';
        spans.add(TextSpan(
          text: host.isEmpty ? seg.text : host,
          semanticsLabel: seg.url,
          style: linkStyle,
          recognizer: rec,
        ));
      } else {
        spans.add(TextSpan(text: seg.text, style: baseStyle));
      }
    }

    return Text.rich(
      TextSpan(children: spans),
      maxLines: widget.maxLines,
      overflow: widget.maxLines != null ? TextOverflow.ellipsis : TextOverflow.clip,
    );
  }
}
