import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iebm/app.dart';
import 'package:iebm/core/theme/app_theme.dart';
import 'package:iebm/core/utils/tax_engine.dart';
import 'package:iebm/data/app_store.dart';
import 'package:iebm/data/store_scope.dart';
import 'package:iebm/features/environment/environment_pages.dart';
import 'package:iebm/features/invoices/invoice_document.dart';
import 'package:iebm/features/invoices/invoice_paper_format.dart';
import 'package:iebm/features/invoices/invoice_pdf.dart';
import 'package:iebm/features/invoices/invoice_preferences.dart';
import 'package:iebm/features/invoices/invoice_preview.dart';
import 'package:iebm/features/invoices/invoice_preview_screen.dart';
import 'package:iebm/features/pos/pos_page.dart';
import 'package:iebm/features/sales/sale_dialogs.dart';
import 'package:iebm/models/models.dart';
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

Future<AppStore> _bootStore() async {
  final store = await AppStore.bootstrap();
  expect(store, isNotNull);
  expect(store.login('admin', '1234'), isNull);
  return store;
}

Sale _createSale(AppStore store) {
  final customer = store.customers.first;
  Item? picked;
  for (final item in store.items) {
    if (item.taxTyCd == 'B' && item.stock >= 2) {
      picked = item;
      break;
    }
  }
  picked ??= store.items.firstWhere((item) => item.stock >= 1);
  return store.createSale(
    customer: customer,
    drafts: [SaleDraft(item: picked, qty: 1)],
    pmtTyCd: '01',
    remark: 'Test invoice remark',
  );
}

InvoiceDocument _documentFor(AppStore store, Sale sale) =>
    InvoiceDocument.fromSale(
      sale: sale,
      settings: store.settings,
      customer: store.customerForSale(sale),
      generatedAt: DateTime(2026, 6, 15),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('invoice document maps sale totals, metadata and QR payload', () async {
    final store = await _bootStore();
    final logo = await _pngBytes();
    store.updateSettings(
      store.settings.copyWith(
        taxprNm: 'ACME Trading Ltd',
        bhfNm: 'Head Office',
        contactAdrs: 'KG 11 Ave, Kigali',
        contactTel: '+250 788 000 000',
        contactEmail: 'billing@acme.rw',
        website: 'www.acme.rw',
        logoBase64: base64Encode(logo),
      ),
    );
    final sale = _createSale(store);
    final customer = store.customerForSale(sale)!;
    final doc = _documentFor(store, sale);
    final year = sale.salesDate!.year;
    final reference = 'INV-$year-${sale.invcNo.toString().padLeft(6, '0')}';

    expect(doc.reference, reference);
    expect(doc.fileName, 'Invoice_$reference.pdf');
    expect(doc.title, 'TAX INVOICE');
    expect(doc.companyName, 'ACME Trading Ltd');
    expect(doc.branchName, 'Head Office');
    expect(doc.companyAddress, 'KG 11 Ave, Kigali');
    expect(doc.companyPhone, '+250 788 000 000');
    expect(doc.companyEmail, 'billing@acme.rw');
    expect(doc.companyWebsite, 'www.acme.rw');
    expect(doc.logoBytes, isNotNull);
    expect(doc.customerName, sale.custNm);
    expect(doc.customerAddress, customer.adrs);
    expect(doc.customerPhone, customer.telNo);
    expect(doc.customerEmail, customer.email);
    expect(doc.lines, hasLength(sale.items.length));
    expect(doc.lines.first.quantity, sale.items.first.qty);
    expect(doc.lines.first.totalAmount, sale.items.first.totAmt);
    expect(
      doc.subtotalExVat,
      TaxEngine.round2(sale.totTaxblAmt - sale.totTaxAmt),
    );
    expect(doc.vatTotal, TaxEngine.round2(sale.totTaxAmt));
    expect(doc.grandTotal, TaxEngine.round2(sale.totAmt));
    expect(doc.taxBuckets.any((bucket) => bucket.code == 'B'), isTrue);
    expect(
      doc.taxBuckets.firstWhere((bucket) => bucket.code == 'B').lineCount,
      greaterThanOrEqualTo(1),
    );
    expect(doc.qrPayload, contains('EBM|1|INV|$reference'));
    expect(doc.qrPayload, contains('status=PENDING'));
    expect(doc.vsdcStatusLabel, 'Pending VSDC submission');

    final credit = store.issueCreditNote(sale.invcNo)!;
    final creditDoc = _documentFor(store, credit);
    expect(creditDoc.isCreditNote, isTrue);
    expect(creditDoc.title, 'CREDIT NOTE');
    expect(creditDoc.fileName, startsWith('CreditNote_CRN-'));
    expect(creditDoc.qrPayload, contains('CRN'));
    expect(creditDoc.qrPayload, contains('orig=${sale.invcNo}'));
  });

  test('invoice preferences persist paper format and preferred printer', () async {
    final initial = await InvoicePreferences.load();
    expect(initial.format, InvoicePaperFormat.a4);
    expect(initial.printerUrl, isEmpty);
    expect(initial.printerName, isEmpty);

    await initial.setFormat(InvoicePaperFormat.thermal80);
    await initial.setPreferredPrinter(url: 'printer://hp', name: 'HP Receipt');

    final reloaded = await InvoicePreferences.load();
    expect(reloaded.format, InvoicePaperFormat.thermal80);
    expect(reloaded.printerUrl, 'printer://hp');
    expect(reloaded.printerName, 'HP Receipt');

    await reloaded.setFormat(InvoicePaperFormat.thermal58);
    await reloaded.setPreferredPrinter(url: '', name: '');
    final cleared = await InvoicePreferences.load();
    expect(cleared.format, InvoicePaperFormat.thermal58);
    expect(cleared.printerUrl, isEmpty);
    expect(cleared.printerName, isEmpty);
  });

  test('PDF builder produces valid documents in all paper formats', () async {
    final store = await _bootStore();
    final sale = _createSale(store);
    final doc = _documentFor(store, sale);

    for (final format in InvoicePaperFormat.values) {
      final bytes = await InvoicePdfBuilder.build(doc, format);
      expect(bytes.length, greaterThan(1000), reason: format.name);
      expect(
        bytes.sublist(0, 5),
        [0x25, 0x50, 0x44, 0x46, 0x2D],
        reason: format.name,
      );
    }
  });

  test('PDF builder handles long multi-page invoices with branding', () async {
    final store = await _bootStore();
    store.updateSettings(
      store.settings.copyWith(logoBase64: base64Encode(await _pngBytes())),
    );
    final base = _createSale(store);
    final sale = Sale.fromJson(base.toJson());
    final template = base.items.first;
    sale.items = List.generate(
      45,
      (index) => SaleItem(
        itemSeq: index + 1,
        itemCd: template.itemCd,
        itemNm: '${template.itemNm} wholesale pack ${index + 1} with long specification text',
        itemClsCd: template.itemClsCd,
        bcd: template.bcd,
        pkgUnitCd: template.pkgUnitCd,
        pkg: template.pkg,
        qtyUnitCd: template.qtyUnitCd,
        qty: template.qty,
        prc: template.prc,
        splyAmt: template.splyAmt,
        dcRt: template.dcRt,
        dcAmt: template.dcAmt,
        taxTyCd: template.taxTyCd,
        ttCatCd: template.ttCatCd,
        taxblAmt: template.taxblAmt,
        taxAmt: template.taxAmt,
        totAmt: template.totAmt,
      ),
    );
    sale.totItemCnt = sale.items.length;
    sale.totTaxblAmt = TaxEngine.round2(template.taxblAmt * sale.items.length);
    sale.totTaxAmt = TaxEngine.round2(template.taxAmt * sale.items.length);
    sale.totAmt = TaxEngine.round2(template.totAmt * sale.items.length);
    sale.remark =
        'Bulk order delivered to the main warehouse with extended customer delivery notes.';
    final doc = _documentFor(store, sale);

    for (final format in InvoicePaperFormat.values) {
      final bytes = await InvoicePdfBuilder.build(doc, format);
      expect(bytes.length, greaterThan(1000), reason: format.name);
      expect(
        bytes.sublist(0, 5),
        [0x25, 0x50, 0x44, 0x46, 0x2D],
        reason: format.name,
      );
    }
  });

  testWidgets('invoice preview switches paper formats, zooms and fits', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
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
          home: InvoicePreviewScreen(sale: sale),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Invoice Preview'), findsOneWidget);
    expect(find.byType(InvoicePaperPreview), findsOneWidget);
    expect(find.text('Download PDF'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Print'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final a4Box = tester.renderObject<RenderBox>(
      find.ancestor(
        of: find.byType(InvoicePaperPreview),
        matching: find.byType(FittedBox),
      ).first,
    );
    expect(a4Box.size.width, lessThanOrEqualTo(390));
    expect(a4Box.size.height, greaterThan(300));

    await tester.tap(find.byKey(const ValueKey('invoice-format-thermal80')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<InvoicePaperPreview>(find.byType(InvoicePaperPreview)).format,
      InvoicePaperFormat.thermal80,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('invoice-format-thermal58')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<InvoicePaperPreview>(find.byType(InvoicePaperPreview)).format,
      InvoicePaperFormat.thermal58,
    );
    final prefs = await tester.runAsync(InvoicePreferences.load);
    expect(prefs!.format, InvoicePaperFormat.thermal58);

    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pump();
    expect(find.text('120%'), findsOneWidget);
    await tester.tap(find.byTooltip('Fit to width'));
    await tester.pump();
    expect(find.text('100%'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('sale detail exposes invoice actions and opens preview', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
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
          home: Scaffold(body: SaleDetailDialog(sale: sale)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Preview Invoice'), findsOneWidget);
    expect(find.text('Print'), findsOneWidget);
    expect(find.text('Download PDF'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Back'), findsOneWidget);

    await tester.tap(find.text('Preview Invoice'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNWidgets(2));
    expect(find.text('Invoice Preview'), findsOneWidget);
    expect(find.byType(InvoicePaperPreview), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(
      find.descendant(
        of: find.byType(InvoicePreviewScreen),
        matching: find.byTooltip('Close'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Invoice Preview'), findsNothing);
    expect(find.text('Preview Invoice'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('clear cart asks for confirmation before removing items', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = (await tester.runAsync(_bootStore))!;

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

    await tester.tap(find.text('Cooking Oil 1L').first);
    await tester.pump();
    expect(find.text('Items Cart (1 item)'), findsOneWidget);

    await tester.ensureVisible(find.text('Clear Cart'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear Cart'));
    await tester.pumpAndSettle();
    expect(find.text('Clear cart?'), findsOneWidget);
    expect(find.textContaining('This cannot be undone.'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Cancel'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Clear cart?'), findsNothing);
    expect(find.text('Items Cart (1 item)'), findsOneWidget);

    await tester.ensureVisible(find.text('Clear Cart'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear Cart'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Clear Cart'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Items Cart (0 items)'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('sign out asks for confirmation before logging out', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = (await tester.runAsync(_bootStore))!;

    await tester.pumpWidget(IebmApp(store: store));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign out?'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Cancel'),
      ),
    );
    await tester.pumpAndSettle();
    expect(store.currentUser, isNotNull);
    expect(find.text('Sign out?'), findsNothing);

    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Sign Out'),
      ),
    );
    await tester.pumpAndSettle();
    expect(store.currentUser, isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('new sale prompts before discarding unsaved changes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = (await tester.runAsync(_bootStore))!;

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
                    builder: (_) => const NewSaleDialog(),
                  ),
                  child: const Text('Open New Sale'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open New Sale'));
    await tester.pumpAndSettle();
    expect(find.text('New Sale'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('New Sale'), findsNothing);

    await tester.tap(find.text('Open New Sale'));
    await tester.pumpAndSettle();
    final remarkField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText ==
              'Optional note printed on the receipt',
    );
    await tester.enterText(remarkField, 'Deliver after 5pm');
    await tester.pump();

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Discard new sale?'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Cancel'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Discard new sale?'), findsNothing);
    expect(find.text('New Sale'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Discard'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('New Sale'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('settings validates contact email and saves invoice branding', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = (await tester.runAsync(_bootStore))!;

    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: SettingsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('INVOICE BRANDING & CONTACT'), findsOneWidget);
    expect(find.text('Choose logo'), findsOneWidget);

    final emailField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText == 'billing@company.rw',
    );
    await tester.ensureVisible(emailField);
    await tester.enterText(emailField, 'not-an-email');
    await tester.ensureVisible(find.text('Save Settings'));
    await tester.tap(find.text('Save Settings'));
    await tester.pump();
    expect(
      find.text('Enter a valid contact email address or leave it empty.'),
      findsOneWidget,
    );

    await tester.ensureVisible(emailField);
    await tester.enterText(emailField, 'billing@acme.rw');
    final websiteField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.hintText == 'www.company.rw',
    );
    await tester.ensureVisible(websiteField);
    await tester.enterText(websiteField, 'www.acme.rw');
    final addressField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText == 'e.g. KG 11 Ave, Kigali',
    );
    await tester.ensureVisible(addressField);
    await tester.enterText(addressField, 'KG 11 Ave, Kigali');
    await tester.ensureVisible(find.text('Save Settings'));
    await tester.tap(find.text('Save Settings'));
    await tester.pumpAndSettle();

    expect(store.settings.contactEmail, 'billing@acme.rw');
    expect(store.settings.website, 'www.acme.rw');
    expect(store.settings.contactAdrs, 'KG 11 Ave, Kigali');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

