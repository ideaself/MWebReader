import 'package:flutter_test/flutter_test.dart';
import 'package:web_reader_app/main.dart';

void main() {
  testWidgets('App launches and shows home page', (WidgetTester tester) async {
    await tester.pumpWidget(const WebReaderApp());
    expect(find.text('网页角'), findsOneWidget);
    expect(find.text('收藏'), findsOneWidget);
    expect(find.text('历史'), findsOneWidget);
  });
}
