/// A piece of a message after parsing its inline formatting.
class ChatInlineSegment {
  const ChatInlineSegment(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.strike = false,
    this.code = false,
    this.url,
  });
  final String text;
  final bool bold;
  final bool italic;
  final bool strike;
  final bool code;
  final String? url;
}

final _inlineWord = RegExp(r'[\p{L}\p{N}_]', unicode: true);
final _inlineUrl = RegExp(r'(?:https?://|www\.)[^\s<>]+', caseSensitive: false);

/// Parses messenger-style inline formatting without changing the source text.
List<ChatInlineSegment> parseChatInlineFormatting(String source) {
  final result = <ChatInlineSegment>[];
  bool word(String s) => _inlineWord.hasMatch(s);

  void parse(
    int start,
    int end, {
    bool bold = false,
    bool italic = false,
    bool strike = false,
    bool code = false,
  }) {
    var plainStart = start;
    void emit(int a, int b, {String? url}) {
      if (a < b) {
        result.add(
          ChatInlineSegment(
            source.substring(a, b),
            bold: bold,
            italic: italic,
            strike: strike,
            code: code,
            url: url,
          ),
        );
      }
    }

    var i = start;
    while (i < end) {
      final match = _inlineUrl.matchAsPrefix(source, i);
      if (!code && match != null && (i == 0 || !word(source[i - 1]))) {
        var last = match.end.clamp(i, end);
        while (last > i && '.,!?;:'.contains(source[last - 1])) {
          last--;
        }
        while (last > i && source[last - 1] == ')') {
          final candidate = source.substring(i, last);
          if (')'.allMatches(candidate).length <=
              '('.allMatches(candidate).length) {
            break;
          }
          last--;
        }
        if (last > i) {
          emit(plainStart, i);
          emit(i, last, url: source.substring(i, last));
          i = last;
          plainStart = i;
          continue;
        }
      }
      final marker = source[i];
      if (!code &&
          '*_~`'.contains(marker) &&
          (i == start || !word(source[i - 1])) &&
          i + 1 < end &&
          !RegExp(r'\s').hasMatch(source[i + 1])) {
        var close = i + 1;
        while (close < end) {
          close = source.indexOf(marker, close);
          if (close < 0 || close >= end) break;
          if (close > i + 1 &&
              !RegExp(r'\s').hasMatch(source[close - 1]) &&
              (close + 1 == end || !word(source[close + 1]))) {
            break;
          }
          close++;
        }
        if (close > i && close < end) {
          emit(plainStart, i);
          parse(
            i + 1,
            close,
            bold: bold || marker == '*',
            italic: italic || marker == '_',
            strike: strike || marker == '~',
            code: marker == '`',
          );
          i = close + 1;
          plainStart = i;
          continue;
        }
      }
      i++;
    }
    emit(plainStart, end);
  }

  parse(0, source.length);
  return result;
}
