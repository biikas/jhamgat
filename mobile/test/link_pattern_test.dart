import 'package:flutter_test/flutter_test.dart';
import 'package:group_expenses/features/groups/chat_media.dart';

List<String> links(String s) => urlPattern.allMatches(s).map((m) => m.group(0)!).toList();

void main() {
  test('finds links people actually paste', () {
    expect(links('see https://youtu.be/abc?t=3.'), ['https://youtu.be/abc?t=3']);
    expect(links('www.google.com, then'), ['www.google.com']);
    expect(links('order daraz.com.np/products/x-123 now'), ['daraz.com.np/products/x-123']);
    expect(links('jhamgat.com'), ['jhamgat.com']);
    expect(links('(fb.me/abc)'), ['fb.me/abc']);
    expect(links('HTTPS://EXAMPLE.COM/A'), ['HTTPS://EXAMPLE.COM/A']);
  });
  test('ignores things that are not links', () {
    expect(links('mail me at ram@gmail.com'), isEmpty);
    expect(links('it costs 10.50 rs, e.g. tea'), isEmpty);
    expect(links('photo.png and notes.txt'), isEmpty);
    expect(links('ok.thanks'), isEmpty);
  });
}
