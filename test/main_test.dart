import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_app/main.dart';

void main() {
  testWidgets('app opens on the site preset step', (tester) async {
    await tester.pumpWidget(const SolarQuoteApp());

    expect(find.text('SolarQuote Guided'), findsOneWidget);
    expect(find.text('Client, Site & System Preset'), findsOneWidget);
    expect(find.text('Continue to Appliances'), findsOneWidget);
  });
}
