import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iebm/app.dart';
import 'package:iebm/core/theme/app_theme.dart';
import 'package:iebm/data/app_store.dart';
import 'package:iebm/data/store_scope.dart';
import 'package:iebm/features/items/item_dialog.dart';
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

  testWidgets('register new product modal generates a code and validates input', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = await tester.runAsync(AppStore.bootstrap);
    expect(store, isNotNull);
    expect(store!.login('admin', '1234'), isNull);

    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const ItemDialog(),
                  ),
                  child: const Text('Open Dialog'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Dialog'));
    await tester.pumpAndSettle();

    expect(find.text('Register New Product'), findsOneWidget);
    expect(
      find.text(
        'Complete the item details from the scanned code or label. The item is saved to the local catalog and applied immediately.',
      ),
      findsOneWidget,
    );
    expect(find.text('RW1010111000001'), findsOneWidget);
    expect(find.text('Scan Label / Capture Image'), findsWidgets);

    await tester.tap(find.text('Create Item'));
    await tester.pump();
    expect(find.text('Product name is required.'), findsWidgets);

    final nameField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText == 'e.g. Drinking Water 1L',
    );
    await tester.enterText(nameField, 'Bottled Water 1L');
    await tester.pump();
    expect(find.text('Suggested class:'), findsOneWidget);

    await tester.ensureVisible(find.text('Use'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use'));
    await tester.pump();
    expect(find.text('Catalog classification selected'), findsOneWidget);

    await tester.tap(find.text('Create Item'));
    await tester.pumpAndSettle();

    final created = store.items.firstWhere(
      (item) => item.itemNm == 'Bottled Water 1L',
    );
    expect(created.itemCd, 'RW1010111000001');
    expect(created.itemClsCd, '5020230100');
    expect(created.taxTyCd, 'B');
    expect(created.qtyUnitCd, 'U');
    expect(created.pkgUnitCd, 'PK');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
