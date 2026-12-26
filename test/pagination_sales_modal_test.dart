import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iebm/core/theme/app_theme.dart';
import 'package:iebm/data/app_store.dart';
import 'package:iebm/data/store_scope.dart';
import 'package:iebm/features/sales/sale_dialogs.dart';
import 'package:iebm/features/sales/sales_page.dart';
import 'package:iebm/models/models.dart';
import 'package:iebm/shared/widgets/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppStore> _bootStore() async {
  final store = await AppStore.bootstrap();
  expect(store.login('admin', '1234'), isNull);
  return store;
}

Sale _createSale(AppStore store) {
  final customer = store.customers.first;
  Item? picked;
  for (final item in store.items) {
    if (item.stock >= 1) {
      picked = item;
      break;
    }
  }
  picked ??= store.items.first;
  return store.createSale(
    customer: customer,
    drafts: [SaleDraft(item: picked, qty: 1)],
    pmtTyCd: '01',
    remark: 'Modal test invoice',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('AppTable paginates rows and resets on paginationResetKey', (
    tester,
  ) async {
    final rows = [
      for (var i = 0; i < 12; i++)
        AppTableRow(cells: [appCell('Row $i')]),
    ];
    var resetKey = 'initial';
    late StateSetter updateHost;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              updateHost = setState;
              return AppTable(
                pageSize: 5,
                headingHeight: 36,
                rowHeight: 32,
                paginationResetKey: resetKey,
                columns: const [AppTableColumn('Name')],
                rows: rows,
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Showing 1-5 of 12'), findsOneWidget);
    expect(find.text('Page 1 of 3'), findsOneWidget);
    expect(find.text('Row 0'), findsOneWidget);
    expect(find.text('Row 4'), findsOneWidget);
    expect(find.text('Row 5'), findsNothing);

    final next = find.byKey(const ValueKey('app-table-next'));
    await tester.tap(next);
    await tester.pumpAndSettle();

    expect(find.text('Showing 6-10 of 12'), findsOneWidget);
    expect(find.text('Page 2 of 3'), findsOneWidget);
    expect(find.text('Row 0'), findsNothing);
    expect(find.text('Row 5'), findsOneWidget);
    expect(find.text('Row 9'), findsOneWidget);

    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.text('Showing 11-12 of 12'), findsOneWidget);
    expect(find.text('Page 3 of 3'), findsOneWidget);
    expect(find.text('Row 11'), findsOneWidget);

    updateHost(() => resetKey = 'filtered');
    await tester.pumpAndSettle();

    expect(find.text('Showing 1-5 of 12'), findsOneWidget);
    expect(find.text('Page 1 of 3'), findsOneWidget);
    expect(find.text('Row 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping a sales invoice opens the invoice modal', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = (await tester.runAsync(_bootStore))!;
    final sale = _createSale(store);

    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: SalesPage(onBack: () {})),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Detail list'), findsNothing);
    expect(find.text('No invoice selected'), findsNothing);

    final invoiceText = find
        .descendant(
          of: find.byType(AppTable),
          matching: find.text('${sale.invcNo}'),
        )
        .first;
    await tester.ensureVisible(invoiceText);
    await tester.pumpAndSettle();
    await tester.tap(invoiceText);
    await tester.pumpAndSettle();

    expect(find.byType(SaleDetailDialog), findsOneWidget);
    expect(find.text('Invoice #${sale.invcNo}'), findsOneWidget);
    expect(find.text('Invoice ID'), findsOneWidget);
    expect(find.text('Preview Invoice'), findsOneWidget);
    expect(find.text('Value Credit Note'), findsOneWidget);
    expect(find.text('Partial Credit Note'), findsOneWidget);
    expect(find.text('Debit Note'), findsOneWidget);
    expect(find.text('Modify'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    expect(find.text('Submit'), findsOneWidget);
    expect(find.text('New'), findsOneWidget);

    await tester.tap(find.text('Value Credit Note'));
    await tester.pumpAndSettle();
    expect(find.byType(SaleDetailDialog), findsNothing);
    expect(find.text('Issue value credit note?'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Issue value credit note?'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
