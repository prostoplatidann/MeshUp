class TextSegment {
  final String text;
  final String? url;

  const TextSegment({required this.text, this.url});

  bool get isLink => url != null;
}

class TextLinksParser {
  static final RegExp _urlRe = RegExp(
    r'((?:https?:\/\/|www\.)[^\s<>"\u0027«»]+)',
    caseSensitive: false,
  );
  static final RegExp _trailingPunctRe = RegExp(r'[.,;:!?\)\]]+$');

  /// Splits text into plain spans and clickable URL spans, trimming trailing punctuation
  /// while keeping balanced closing parentheses (e.g. Wikipedia URLs).
  static List<TextSegment> parse(String input) {
    if (input.isEmpty) return const [];
    final out = <TextSegment>[];
    var cursor = 0;

    for (final match in _urlRe.allMatches(input)) {
      if (match.start > cursor) {
        out.add(TextSegment(text: input.substring(cursor, match.start)));
      }
      var raw = match.group(0)!;
      var trimmedTrail = '';

      while (raw.isNotEmpty) {
        final trail = _trailingPunctRe.firstMatch(raw);
        if (trail == null) break;
        final lastChar = raw[raw.length - 1];
        if (lastChar == ')') {
          final openCount = '('.allMatches(raw).length;
          final closeCount = ')'.allMatches(raw).length;
          if (closeCount <= openCount) break;
        }
        if (lastChar == ']') {
          final openCount = '['.allMatches(raw).length;
          final closeCount = ']'.allMatches(raw).length;
          if (closeCount <= openCount) break;
        }
        trimmedTrail = lastChar + trimmedTrail;
        raw = raw.substring(0, raw.length - 1);
      }

      if (raw.isNotEmpty) {
        final href = raw.toLowerCase().startsWith('http') ? raw : 'https://$raw';
        out.add(TextSegment(text: raw, url: href));
      }
      if (trimmedTrail.isNotEmpty) {
        out.add(TextSegment(text: trimmedTrail));
      }
      cursor = match.end;
    }

    if (cursor < input.length) {
      out.add(TextSegment(text: input.substring(cursor)));
    }
    return out;
  }
}
