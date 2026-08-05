import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:m_web_reader/main.dart';

void main() {
  testWidgets('App launches and shows home page', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const WebReaderApp());
    await tester.pumpAndSettle();
    expect(find.text('MWebReader'), findsOneWidget);
    expect(find.text('收藏'), findsOneWidget);
    expect(find.text('历史'), findsOneWidget);
    expect(find.text('生词'), findsOneWidget);
  });
}
