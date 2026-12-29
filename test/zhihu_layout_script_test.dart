import 'package:flutter_test/flutter_test.dart';
import 'package:m_web_reader/services/zhihu_layout_script.dart';

void main() {
  group('isZhihuWebUrl', () {
    test('matches zhihu.com and subdomains', () {
      expect(isZhihuWebUrl('https://www.zhihu.com/question/123'), isTrue);
      expect(isZhihuWebUrl('https://zhuanlan.zhihu.com/p/456'), isTrue);
      expect(isZhihuWebUrl('https://zhihu.com/hot'), isTrue);
    });

    test('ignores non-zhihu or lookalike hosts', () {
      expect(isZhihuWebUrl('https://www.example.com/'), isFalse);
      expect(isZhihuWebUrl('https://fakezhihu.com/question/123'), isFalse);
      expect(isZhihuWebUrl('https://zhihu.com.evil.example/'), isFalse);
      expect(isZhihuWebUrl('not a url'), isFalse);
    });
  });

  test('zhihu layout script is guarded and self-installing', () {
    expect(kZhihuLayoutFixScript, contains('zhihu\\.com'));
    expect(kZhihuLayoutFixScript, contains('__readerZhihuFixInstalled__'));
    expect(kZhihuLayoutFixScript, contains('--sidenav-width: 0px !important'));
    expect(kZhihuLayoutFixScript, contains('overflow-x: clip !important'));
    expect(kZhihuLayoutFixScript, contains('cw / zNow()'));
  });
}
