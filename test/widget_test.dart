import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iebm/app.dart';
import 'package:iebm/core/theme/app_theme.dart';
import 'package:iebm/data/app_store.dart';
import 'package:iebm/data/store_scope.dart';
import 'package:iebm/features/customers/customer_picker.dart';
import 'package:iebm/features/dashboard/dashboard_page.dart';
import 'package:iebm/features/items/item_dialog.dart';
import 'package:iebm/features/items/items_page.dart';
import 'package:iebm/features/locations/locations_page.dart';
import 'package:iebm/features/pos/pos_page.dart';
import 'package:iebm/features/scan/scan_search_dialog.dart';
import 'package:iebm/models/models.dart';
import 'package:iebm/shared/widgets/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Uint8List> _pngBytes({int width = 24, int height = 16}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF1E9E6A),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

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

  testWidgets('app messages appear at the top-right corner', (tester) async {
    tester.view.physicalSize = const Size(1000, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showAppSnack(context, 'Settings saved.'),
                child: const Text('Notify'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Notify'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Settings saved.'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    final toast = tester.getRect(find.byKey(const ValueKey('app-snack-toast')));
    expect(toast.top, 16);
    expect(toast.right, 984);
    expect(toast.bottom, lessThan(120));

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

  testWidgets('scanned draft keeps its code and imports the label photo', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = await tester.runAsync(AppStore.bootstrap);
    expect(store, isNotNull);
    expect(store!.login('admin', '1234'), isNull);
    final bytes = await tester.runAsync(_pngBytes);
    expect(bytes, isNotNull);

    final draft = Item(
      itemCd: 'SCAN-CODE-001',
      itemNm: 'Scanned Water 1L',
      itemClsCd: '5020230100',
      bcd: '9998887776665',
      dftPrc: 0,
    );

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
                    builder: (_) => ItemDialog(
                      draft: draft,
                      initialImageBytes: bytes,
                      initialImageName: 'label-scan.png',
                    ),
                  ),
                  child: const Text('Open Draft'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Draft'));
    await tester.pump();
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      if (find.text('Primary').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();

    expect(find.text('SCAN-CODE-001'), findsOneWidget);
    expect(find.text('RW1010111000001'), findsNothing);
    expect(find.text('Primary'), findsOneWidget);
    expect(
      find.text(
        'No product photos yet. Add photos from your device or take one with the camera.',
      ),
      findsNothing,
    );

    await tester.ensureVisible(find.text('Create Item'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Item'));
    await tester.pumpAndSettle();

    final created = store.items.where(
      (item) => item.itemCd == 'SCAN-CODE-001',
    );
    expect(created, hasLength(1));
    expect(created.single.itemNm, 'Scanned Water 1L');
    final images = store.imagesFor('SCAN-CODE-001');
    expect(images, hasLength(1));
    expect(images.single.fileName, 'label-scan.png');
    expect(images.single.isPrimary, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('edit item dialog renders gallery and allocations compactly', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final store = await tester.runAsync(AppStore.bootstrap);
    expect(store, isNotNull);
    expect(store!.login('admin', '1234'), isNull);
    final bytes = await tester.runAsync(_pngBytes);
    expect(bytes, isNotNull);
    final existing = store.items.firstWhere(
      (item) => item.itemNm == 'Fresh Milk 1L',
    );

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
                    builder: (_) => ItemDialog(
                      item: existing,
                      initialImageBytes: bytes,
                      initialImageName: 'compact.png',
                    ),
                  ),
                  child: const Text('Open Item'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Item'));
    await tester.pump();
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      if (find.text('Primary').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();

    expect(find.text('Edit Item'), findsOneWidget);
    expect(find.text('Fresh Milk 1L'), findsWidgets);
    expect(find.text('Primary'), findsWidgets);
    expect(find.textContaining('Cold Room'), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('scan search shows location matches and colored pills', (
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
                    builder: (_) => const ScanSearchDialog(
                      target: ScanTarget.inventory,
                    ),
                  ),
                  child: const Text('Open Scan'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Scan'));
    await tester.pumpAndSettle();

    final searchField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText == 'Scan, type or paste here...',
    );
    await tester.enterText(searchField, 'Cold Room A');
    await tester.tap(find.text('Search Product'));
    await tester.pumpAndSettle();

    expect(find.text('Results for "Cold Room A"'), findsOneWidget);
    expect(find.text('Matched: Location'), findsWidgets);
    expect(find.textContaining('Cold Room A'), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('locations page creates a location on a compact screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final store = await tester.runAsync(AppStore.bootstrap);
    expect(store, isNotNull);
    expect(store!.login('admin', '1234'), isNull);

    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: LocationsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Storage Locations'), findsOneWidget);
    expect(find.text('Main Store'), findsOneWidget);
    expect(find.text('Cold Room A'), findsOneWidget);

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('New Storage Location'), findsOneWidget);

    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.hintText ==
                'e.g. Block A, Cold Room, Rack 3',
      ),
      'Gikondo Store',
    );
    await tester.tap(find.text('Create Location'));
    await tester.pumpAndSettle();

    expect(
      store.storageLocations.where((location) => location.name == 'Gikondo Store'),
      hasLength(1),
    );
    expect(find.text('Gikondo Store'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('items page renders location column on a compact screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final store = await tester.runAsync(AppStore.bootstrap);
    expect(store, isNotNull);
    expect(store!.login('admin', '1234'), isNull);

    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: ItemsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cooking Oil 1L'), findsWidgets);
    expect(find.textContaining('Cold Room A'), findsWidgets);
    expect(find.text('Code'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('pos redesign shows scan actions, warehouse pills and cart checkout', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final store = await tester.runAsync(AppStore.bootstrap);
    expect(store, isNotNull);
    expect(store!.login('admin', '1234'), isNull);
    var scans = 0;

    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: PosPage(onScan: () => scans++)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Invoice Type'), findsNothing);
    expect(find.text('Date'), findsNothing);
    expect(find.text('Currency'), findsNothing);
    expect(find.text('Search Products'), findsNothing);
    expect(find.text('Scan / Search'), findsOneWidget);
    expect(find.byIcon(Icons.qr_code_scanner_rounded), findsOneWidget);
    final searchField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText ==
              'Search by barcode, code, name or keywords...',
    );
    expect(searchField, findsOneWidget);
    final scanButton = find.byKey(const ValueKey('pos-scan-search-button'));
    expect(scanButton, findsOneWidget);
    final searchRect = tester.getRect(searchField);
    final scanRect = tester.getRect(scanButton);
    expect(scanRect.left, greaterThanOrEqualTo(searchRect.right));
    expect((scanRect.center.dy - searchRect.center.dy).abs(), lessThan(4));
    expect(find.byIcon(Icons.chevron_left_rounded), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
    expect(find.text('Kalisimbi'), findsWidgets);
    expect(find.text('Muhabura'), findsWidgets);
    expect(find.text('Cold Room A'), findsWidgets);
    expect(find.byIcon(Icons.location_on_outlined), findsWidgets);
    expect(find.text('Items Cart (0 items)'), findsOneWidget);
    expect(find.textContaining('Current Cart'), findsNothing);
    expect(find.byType(CustomerPickerField), findsOneWidget);
    expect(find.text('Clear Cart'), findsOneWidget);
    expect(find.text('Customer'), findsOneWidget);
    expect(find.text(' *'), findsOneWidget);
    expect(find.text('Select customer'), findsOneWidget);
    expect(find.textContaining('Walk-in Customer'), findsNothing);

    await tester.tap(find.byTooltip('Scan barcode or label'));
    await tester.pump();
    expect(scans, 1);

    await tester.tap(find.text('Cooking Oil 1L'));
    await tester.pump();
    expect(find.text('Items Cart (1 item)'), findsOneWidget);
    final grandTotal = tester.widget<Text>(find.text('Grand Total'));
    expect(grandTotal.style?.color, Colors.white);
    expect(grandTotal.style?.fontWeight, FontWeight.w800);
    final banners = tester.widgetList<Container>(
      find.ancestor(
        of: find.text('Grand Total'),
        matching: find.byType(Container),
      ),
    );
    expect(
      banners.any(
        (container) =>
            container.decoration is BoxDecoration &&
            (container.decoration! as BoxDecoration).color == AppColors.navy,
      ),
      isTrue,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('pos redesign renders location and color filters compactly', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final store = await tester.runAsync(AppStore.bootstrap);
    expect(store, isNotNull);
    expect(store!.login('admin', '1234'), isNull);

    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: PosPage(onScan: () {})),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('All locations'), findsOneWidget);
    expect(find.text('All colors'), findsOneWidget);
    expect(find.text('Cooking Oil 1L'), findsOneWidget);
    expect(find.textContaining('Cold Room A'), findsWidgets);
    expect(find.text('Scan / Search'), findsOneWidget);
    expect(find.byKey(const ValueKey('pos-scan-search-button')), findsOneWidget);
    expect(find.text('Items Cart (0 items)'), findsOneWidget);
    expect(find.byType(CustomerPickerField), findsOneWidget);
    expect(find.text('Clear Cart'), findsOneWidget);
    expect(find.text('Customer'), findsOneWidget);
    expect(find.text('Select customer'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('dashboard renders overview metrics and hero actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final store = await tester.runAsync(AppStore.bootstrap);
    expect(store, isNotNull);
    expect(store!.login('admin', '1234'), isNull);
    var openSales = 0;
    var openPos = 0;

    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: DashboardPage(
              onOpenSales: () => openSales++,
              onOpenPos: () => openPos++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('LIVE OVERVIEW'), findsOneWidget);
    expect(find.text('Total Sales'), findsOneWidget);
    expect(find.text('VAT Collected'), findsOneWidget);
    expect(find.text('Pending VSDC'), findsOneWidget);
    expect(find.text('Stock Value'), findsOneWidget);
    expect(find.text('Sales overview'), findsOneWidget);
    expect(find.text('Payment mix'), findsOneWidget);
    expect(find.text('Submission status'), findsOneWidget);
    expect(find.text('Recent transactions'), findsOneWidget);
    expect(find.text('Top products'), findsOneWidget);
    expect(find.text('Stock watch'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('#1'), findsOneWidget);
    expect(find.text('#2'), findsOneWidget);
    expect(find.text('Kigali Retail Ltd'), findsOneWidget);
    expect(find.text('Walk-in Customer'), findsOneWidget);

    await tester.tap(find.text('Open Sales'));
    await tester.pump();
    expect(openSales, 1);
    expect(openPos, 0);

    await tester.tap(find.text('Open POS'));
    await tester.pump();
    expect(openPos, 1);

    await tester.tap(find.text('Today'));
    await tester.pump();
    expect(find.text('Recent transactions'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('dashboard reflows and scrolls on a compact screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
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
            body: DashboardPage(onOpenSales: () {}, onOpenPos: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('LIVE OVERVIEW'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('7 days'), findsOneWidget);
    expect(find.text('30 days'), findsOneWidget);
    expect(find.text('All time'), findsOneWidget);
    expect(find.text('Total Sales'), findsOneWidget);
    expect(find.text('Open POS'), findsOneWidget);
    expect(find.text('Open Sales'), findsOneWidget);

    await tester.tap(find.text('7 days'));
    await tester.pump();
    await tester.ensureVisible(find.text('Stock watch'));
    await tester.pumpAndSettle();
    expect(find.text('Stock watch'), findsOneWidget);
    expect(find.text('Recent transactions'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('shell moves the user profile to the top bar and scan actions beside search', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final store = await tester.runAsync(AppStore.bootstrap);
    expect(store, isNotNull);
    expect(store!.login('admin', '1234'), isNull);

    await tester.pumpWidget(IebmApp(store: store));
    await tester.pump(const Duration(milliseconds: 300));

    final profile = find.byKey(const ValueKey('topbar-user-profile'));
    expect(profile, findsOneWidget);
    final profileRect = tester.getRect(profile);
    expect(profileRect.top, lessThan(76));
    expect(profileRect.right, greaterThan(1400));

    final posSearch = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText ==
              'Search by barcode, code, name or keywords...',
    );
    final posScan = find.byKey(const ValueKey('pos-scan-search-button'));
    expect(posScan, findsOneWidget);
    expect(
      tester.getRect(posScan).left,
      greaterThanOrEqualTo(tester.getRect(posSearch).right),
    );
    expect(find.text('Scan / Search'), findsOneWidget);

    await tester.tap(find.text('Item Management'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(profile, findsOneWidget);
    final itemsScan = find.byKey(const ValueKey('items-scan-search-button'));
    expect(itemsScan, findsOneWidget);
    final itemsSearch = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText ==
              'Search by barcode, code, name, part number or location',
    );
    expect(
      tester.getRect(itemsScan).left,
      greaterThanOrEqualTo(tester.getRect(itemsSearch).right),
    );
    expect(find.text('Scan / Search'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('shell navigates between dashboard and POS', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final store = await tester.runAsync(AppStore.bootstrap);
    expect(store, isNotNull);
    expect(store!.login('admin', '1234'), isNull);

    await tester.pumpWidget(IebmApp(store: store));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Point of Sale (POS)'), findsOneWidget);
    expect(find.text('Dashboard'), findsOneWidget);

    await tester.tap(find.text('Dashboard'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('LIVE OVERVIEW'), findsOneWidget);
    expect(find.text('Open POS'), findsOneWidget);

    await tester.tap(find.text('Open POS'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Point of Sale (POS)'), findsOneWidget);
    expect(find.text('Items Cart (0 items)'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
