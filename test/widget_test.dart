
import 'package:flutter_test/flutter_test.dart';
import 'package:btc_sinyal_v3/main.dart';

void main() {
  testWidgets('BTC Sinyal V3 açılıyor', (WidgetTester tester) async {
    await tester.pumpWidget(const BtcSignalApp());

    expect(find.text('BTC SİNYAL V3'), findsOneWidget);
  });
}
