import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iebm/app.dart';
import 'package:iebm/data/app_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('signed-in shell opens the unified scan and search dialog', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = await tester.runAsync(AppStore.bootstrap);
    expect(store, isNotNull);
    expect(store!.login('admin', '1234'), isNull);

    await tester.pumpWidget(IebmApp(store: store));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Scan / Search'), findsWidgets);
    await tester.tap(find.text('Scan / Search').first);
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Scan & Search Product'), findsOneWidget);
    expect(find.text('Scanner Gun'), findsOneWidget);
    expect(find.text('Camera / Webcam'), findsOneWidget);
    expect(find.text('Upload Image'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
