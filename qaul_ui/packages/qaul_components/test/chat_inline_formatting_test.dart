import 'package:flutter_test/flutter_test.dart';
import 'package:qaul_components/design_components/chat/chat_inline_formatting.dart';

void main() {
  test('parses the four messenger formats and nested styles', () {
    final segments = parseChatInlineFormatting(
      '*bold* _italic_ ~strike~ `code` *_both_*',
    );
    expect(segments.map((s) => s.text).join(), 'bold italic strike code both');
    expect(segments.first.bold, isTrue);
    expect(segments.firstWhere((s) => s.text == 'italic').italic, isTrue);
    expect(segments.firstWhere((s) => s.text == 'strike').strike, isTrue);
    expect(segments.firstWhere((s) => s.text == 'code').code, isTrue);
    final both = segments.firstWhere((s) => s.text == 'both');
    expect(both.bold && both.italic, isTrue);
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
    expect(segments.first.code, isTrue);
    expect(segments.first.url, isNull);
    expect(segments.where((s) => s.url != null).map((s) => s.url), [
      'https://example.org/path',
      'www.example.org',
    ]);
  });

  test('keeps markers inside URLs and excludes surrounding punctuation', () {
    final segments = parseChatInlineFormatting(
      '(https://example.org/a_b?x=2*3), https://example.org/a_(b).',
    );
    expect(segments.where((s) => s.url != null).map((s) => s.url), [
      'https://example.org/a_b?x=2*3',
      'https://example.org/a_(b)',
    ]);
    expect(segments.any((s) => s.bold || s.italic), isFalse);
  });
}
