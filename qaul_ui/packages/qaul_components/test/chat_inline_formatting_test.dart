import 'package:flutter_test/flutter_test.dart';
import 'package:qaul_components/design_components/chat/chat_inline_formatting.dart';

void main() {
  test('parses the four messenger formats and nested styles', () {
    final segments = parseChatInlineFormatting(
      '*bold* _italic_ ~strike~ `code` *_both_*',
    );
    expect(segments.map((s) => s.text).join(), 'bold italic strike code both');
    expect(segments.first.styles, {ChatInlineStyle.bold});
    expect(segments.firstWhere((s) => s.text == 'italic').styles, {
      ChatInlineStyle.italic,
    });
    expect(segments.firstWhere((s) => s.text == 'strike').styles, {
      ChatInlineStyle.strike,
    });
    expect(segments.firstWhere((s) => s.text == 'code').styles, {
      ChatInlineStyle.code,
    });
    final both = segments.firstWhere((s) => s.text == 'both');
    expect(both.styles, {ChatInlineStyle.bold, ChatInlineStyle.italic});
  });

  test('preserves unmatched and intraword markers', () {
    const text = 'snake_case_name 2*3*4 ~ unmatched *oops';
    expect(parseChatInlineFormatting(text).map((s) => s.text).join(), text);
  });

  test('keeps code literal and detects bare URLs', () {
    final segments = parseChatInlineFormatting(
      '`*literal* https://example.org` https://example.org/path www.example.org.',
    );
    expect(segments.first.text, '*literal* https://example.org');
    expect(segments.first.styles, {ChatInlineStyle.code});
    expect(segments.first.link, isNull);
    expect(segments.where((s) => s.link != null).map((s) => s.link), [
      Uri.parse('https://example.org/path'),
      Uri.parse('https://www.example.org'),
    ]);
  });

  test('keeps markers inside URLs and excludes surrounding punctuation', () {
    final segments = parseChatInlineFormatting(
      '(https://example.org/a_b?x=2*3), https://example.org/a_(b).',
    );
    expect(segments.where((s) => s.link != null).map((s) => s.link), [
      Uri.parse('https://example.org/a_b?x=2*3'),
      Uri.parse('https://example.org/a_(b)'),
    ]);
    expect(segments.any((s) => s.styles.isNotEmpty), isFalse);
  });
}
