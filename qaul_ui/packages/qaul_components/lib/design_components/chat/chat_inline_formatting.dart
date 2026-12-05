/// A messenger-style inline format and the marker that wraps it.
enum ChatInlineStyle {
  bold('*'),
  italic('_'),
  strike('~'),
  code('`');

  const ChatInlineStyle(this.marker);

  final String marker;

  static ChatInlineStyle? fromMarker(String char) {
    for (final style in values) {
      if (style.marker == char) return style;
    }
    return null;
  }
}

/// A piece of a message after parsing its inline formatting.
class ChatInlineSegment {
  const ChatInlineSegment(this.text, {this.styles = const {}, this.link});

  final String text;
  final Set<ChatInlineStyle> styles;

  /// Where the segment links to: always an http or https URL with a host.
  final Uri? link;

  bool get isPlain => styles.isEmpty && link == null;
}

final _wordChar = RegExp(r'[\p{L}\p{N}_]', unicode: true);
final _space = RegExp(r'\s');
final _url = RegExp(
  r'''(?:https?://|www\.)(?:[^\s<>",]|,(?!https?://|www\.))+''',
  caseSensitive: false,
);
const _urlTrailingPunctuation = '.,!?;:\'*~]}';

/// Parsed messages, because bubbles lay out (and parse) on every frame of an
/// animation.
final _cache = <String, List<ChatInlineSegment>>{};
const _cacheSize = 256;

/// Parses messenger-style inline formatting without changing the source text.
///
/// Markers only format when they wrap text at word boundaries, on a single
/// line. Doubled markers (`**`, `__`, `~~`) are shown as typed.
List<ChatInlineSegment> parseChatInlineFormatting(String source) {
  final cached = _cache.remove(source);
  if (cached != null) return _cache[source] = cached;
  final result = List<ChatInlineSegment>.unmodifiable(
    _ChatInlineParser(source).parse(),
  );
  _cache[source] = result;
  if (_cache.length > _cacheSize) _cache.remove(_cache.keys.first);
  return result;
}

class _ChatInlineParser {
  _ChatInlineParser(this.source);

  final String source;
  final _segments = <ChatInlineSegment>[];

  /// Per marker, a search already known to find no closing marker. Later
  /// openers covered by it skip the search, so text full of unmatched markers
  /// parses in linear time.
  final _noCloser = <String, ({int from, int limit, int end})>{};

  List<ChatInlineSegment> parse() {
    _parse(0, source.length, const {});
    return _segments;
  }

  bool _isWord(int i) =>
      i >= 0 && i < source.length && _wordChar.hasMatch(source[i]);
  bool _isSpace(int i) => _space.hasMatch(source[i]);
  bool _is(int i, String char) =>
      i >= 0 && i < source.length && source[i] == char;

  void _emit(int start, int end, Set<ChatInlineStyle> styles, {Uri? link}) {
    if (start >= end) return;
    _segments.add(
      ChatInlineSegment(
        source.substring(start, end),
        styles: styles,
        link: link,
      ),
    );
  }

  void _parse(int start, int end, Set<ChatInlineStyle> styles) {
    if (styles.contains(ChatInlineStyle.code)) {
      _emit(start, end, styles);
      return;
    }
    var plainStart = start;
    var i = start;
    while (i < end) {
      final link = _linkAt(i, end);
      if (link != null) {
        _emit(plainStart, i, styles);
        _emit(i, link.end, styles, link: link.uri);
        i = plainStart = link.end;
        continue;
      }
      final style = ChatInlineStyle.fromMarker(source[i]);
      final close = style == null ? null : _closingMarker(i, start, end);
      if (style != null && close != null) {
        _emit(plainStart, i, styles);
        _parse(i + 1, close, {...styles, style});
        i = plainStart = close + 1;
        continue;
      }
      i++;
    }
    _emit(plainStart, end, styles);
  }

  /// The bare URL starting at [i], if there is one.
  ({int end, Uri uri})? _linkAt(int i, int end) {
    if (_isWord(i - 1)) return null;
    final match = _url.matchAsPrefix(source, i);
    if (match == null) return null;
    final last = _trimUrlEnd(i, match.end.clamp(i, end));
    final text = source.substring(i, last);
    final uri = Uri.tryParse(
      text.toLowerCase().startsWith('www.') ? 'https://$text' : text,
    );
    if (uri == null || !_isValidHost(uri.host)) return null;
    return (end: last, uri: uri);
  }

  static bool _isValidHost(String host) {
    final labels = host.split('.');
    return labels.length >= 2 && labels.every((label) => label.isNotEmpty);
  }

  /// Drops trailing punctuation and closing brackets the URL didn't open.
  int _trimUrlEnd(int start, int end) {
    var open = 0;
    var close = 0;
    for (var i = start; i < end; i++) {
      if (source[i] == '(') open++;
      if (source[i] == ')') close++;
    }
    var last = end;
    while (last > start) {
      final char = source[last - 1];
      if (_urlTrailingPunctuation.contains(char)) {
        last--;
      } else if (char == ')' && close > open) {
        close--;
        last--;
      } else {
        break;
      }
    }
    return last;
  }

  /// Index of the marker closing the one at [i], before [end] and on the
  /// same line, or null when the marker at [i] doesn't open a format.
  int? _closingMarker(int i, int start, int end) {
    final marker = source[i];
    final opens =
        (i == start || !_isWord(i - 1)) &&
        !_is(i - 1, marker) &&
        i + 1 < end &&
        !_isSpace(i + 1) &&
        !_is(i + 1, marker);
    if (!opens) return null;

    final lineEnd = source.indexOf('\n', i);
    final limit = lineEnd < 0 || lineEnd > end ? end : lineEnd;
    final from = i + 2;
    final known = _noCloser[marker];
    if (known != null &&
        known.end == end &&
        from >= known.from &&
        limit <= known.limit) {
      return null;
    }

    for (
      var close = source.indexOf(marker, from);
      close >= 0 && close < limit;
      close = source.indexOf(marker, close + 1)
    ) {
      final closes =
          !_isSpace(close - 1) &&
          !_is(close - 1, marker) &&
          (close + 1 == end ||
              (!_isWord(close + 1) && !_is(close + 1, marker)));
      if (closes) return close;
    }
    _noCloser[marker] = (from: from, limit: limit, end: end);
    return null;
  }
}
