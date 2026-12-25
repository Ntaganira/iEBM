import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/utils/formatters.dart';
import 'invoice_document.dart';
import 'invoice_paper_format.dart';

final _navy = PdfColor.fromHex('#0B295B');
final _gold = PdfColor.fromHex('#B6924B');
final _ink = PdfColor.fromHex('#10233F');
final _muted = PdfColor.fromHex('#6B7A90');
final _border = PdfColor.fromHex('#DCE2EC');
final _tint = PdfColor.fromHex('#F4F6FA');
final _success = PdfColor.fromHex('#1E7A53');
final _successBg = PdfColor.fromHex('#E7F6EF');
final _warning = PdfColor.fromHex('#8A5A12');
final _warningBg = PdfColor.fromHex('#FEF3DC');

String _identityLine(InvoiceDocument doc) {
  final parts = <String>[
    if (doc.companyTin.isNotEmpty) 'TIN ${doc.companyTin}',
    if (doc.branchId.isNotEmpty) 'Branch ${doc.branchId}',
  ];
  return parts.join('   |   ');
}

String _branchLabel(InvoiceDocument doc) {
  if (doc.branchName.isNotEmpty) return doc.branchName;
  if (doc.branchId.isNotEmpty) return 'Branch ${doc.branchId}';
  return '';
}

List<String> _contactLines(InvoiceDocument doc) => [
      if (doc.hasCompanyAddress) doc.companyAddress,
      if (doc.hasCompanyPhone || doc.hasCompanyEmail || doc.hasCompanyWebsite)
        [
          if (doc.hasCompanyPhone) doc.companyPhone,
          if (doc.hasCompanyEmail) doc.companyEmail,
          if (doc.hasCompanyWebsite) doc.companyWebsite,
        ].join('   |   '),
    ];

pw.TextStyle _sans({
  double size = 9,
  bool bold = false,
  PdfColor? color,
  double? letterSpacing,
  bool italic = false,
}) =>
    pw.TextStyle(
      fontSize: size,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      color: color ?? _ink,
      letterSpacing: letterSpacing,
      fontStyle: italic ? pw.FontStyle.italic : pw.FontStyle.normal,
    );

pw.Widget _a4StatusPill(InvoiceDocument doc, {double size = 7.2}) {
  final sent = doc.sale.sent;
  return pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
    decoration: pw.BoxDecoration(
      color: sent ? _successBg : _warningBg,
      borderRadius: pw.BorderRadius.circular(2),
    ),
    child: pw.Text(
      sent ? 'VSDC SUBMITTED' : 'PENDING VSDC',
      style: _sans(
        size: size,
        bold: true,
        color: sent ? _success : _warning,
        letterSpacing: 0.5,
      ),
    ),
  );
}

pw.Widget _a4Brand(InvoiceDocument doc, pw.ImageProvider? logo) {
  final initial = doc.companyName.trim().isEmpty
      ? 'i'
      : doc.companyName.trim().substring(0, 1).toUpperCase();
  final contactLines = _contactLines(doc);
  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      if (logo != null)
        pw.Container(
          width: 46,
          height: 46,
          margin: const pw.EdgeInsets.only(right: 11),
          child: pw.Image(logo, fit: pw.BoxFit.contain),
        )
      else
        pw.Container(
          width: 40,
          height: 40,
          margin: const pw.EdgeInsets.only(right: 11),
          alignment: pw.Alignment.center,
          decoration: pw.BoxDecoration(
            color: _navy,
            borderRadius: pw.BorderRadius.circular(5),
          ),
          child: pw.Text(
            initial,
            style: _sans(size: 19, bold: true, color: PdfColors.white),
          ),
        ),
      pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              doc.companyName,
              style: _sans(size: 17, bold: true, color: _navy, letterSpacing: -0.2),
            ),
            if (_branchLabel(doc).isNotEmpty || _identityLine(doc).isNotEmpty) ...[
              pw.SizedBox(height: 2),
              pw.Text(
                [
                  if (_branchLabel(doc).isNotEmpty) _branchLabel(doc),
                  if (_identityLine(doc).isNotEmpty) _identityLine(doc),
                ].join('   |   '),
                style: _sans(size: 8.2, color: _muted),
              ),
            ],
            for (final line in contactLines) ...[
              pw.SizedBox(height: 1.5),
              pw.Text(line, style: _sans(size: 8, color: _muted)),
            ],
          ],
        ),
      ),
      pw.SizedBox(width: 14),
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Text(
            doc.title,
            style: _sans(size: 16, bold: true, color: _navy, letterSpacing: 1.1),
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            doc.reference,
            style: _sans(size: 10.5, bold: true, color: _gold, letterSpacing: 0.3),
          ),
          pw.SizedBox(height: 5),
          _a4StatusPill(doc),
        ],
      ),
    ],
  );
}

pw.Widget _a4Header(InvoiceDocument doc, pw.ImageProvider? logo) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      _a4Brand(doc, logo),
      pw.SizedBox(height: 9),
      pw.Container(height: 1.4, color: _navy),
      pw.SizedBox(height: 2.2),
      pw.Container(height: 0.8, color: _gold),
    ],
  );
}

pw.Widget _a4Footer(InvoiceDocument doc, pw.Context context) {
  return pw.Container(
    padding: const pw.EdgeInsets.only(top: 5),
    decoration: pw.BoxDecoration(
      border: pw.Border(top: pw.BorderSide(color: _border, width: 0.6)),
    ),
    child: pw.Row(
      children: [
        pw.Expanded(
          child: pw.Text(
            'Generated offline by iEBM   |   ${doc.reference}   |   ${doc.companyName}',
            style: _sans(size: 6.8, color: _muted),
          ),
        ),
        pw.Text(
          'Page ${context.pageNumber} of ${context.pagesCount}',
          style: _sans(size: 6.8, color: _muted),
        ),
      ],
    ),
  );
}

pw.Widget _panel({
  required String label,
  required List<pw.Widget> children,
  PdfColor? fill,
}) {
  return pw.Container(
    padding: const pw.EdgeInsets.fromLTRB(10, 8, 10, 9),
    decoration: pw.BoxDecoration(
      color: fill ?? _tint,
      border: pw.Border.all(color: _border, width: 0.6),
      borderRadius: pw.BorderRadius.circular(3),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          label,
          style: _sans(size: 6.8, bold: true, color: _muted, letterSpacing: 0.9),
        ),
        pw.SizedBox(height: 4),
        ...children,
      ],
    ),
  );
}

pw.Widget _metaRow(String label, String value) {
  return pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 2.2),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: 70,
          child: pw.Text(label, style: _sans(size: 8, color: _muted)),
        ),
        pw.Expanded(
          child: pw.Text(value, style: _sans(size: 8.3, bold: true)),
        ),
      ],
    ),
  );
}

pw.Widget _a4Parties(InvoiceDocument doc) {
  final customerLines = <pw.Widget>[
    pw.Text(
      doc.customerName,
      style: _sans(size: 10.5, bold: true, color: _navy),
    ),
    pw.SizedBox(height: 3),
    _metaRow('Customer TIN', doc.customerTin.isEmpty ? 'N/A' : doc.customerTin),
    if (doc.customerBranchId.isNotEmpty && doc.customerBranchId != '00')
      _metaRow('Branch ID', doc.customerBranchId),
    if (doc.hasCustomerAddress) _metaRow('Address', doc.customerAddress),
    if (doc.hasCustomerPhone) _metaRow('Phone', doc.customerPhone),
    if (doc.hasCustomerEmail) _metaRow('Email', doc.customerEmail),
  ];
  final metaLines = <pw.Widget>[
    _metaRow(
      doc.isCreditNote ? 'Credit Note' : 'Invoice No',
      doc.reference,
    ),
    _metaRow('Issue Date', doc.issueDateLabel),
    if (doc.registeredLabel != null) _metaRow('Registered', doc.registeredLabel!),
    _metaRow('Payment', doc.paymentType),
    _metaRow('Receipt Type', doc.receiptType),
    if (doc.sale.orgInvcNo > 0)
      _metaRow('Original Inv.', '#${doc.sale.orgInvcNo}'),
    _metaRow('Status', doc.sale.statusLabel),
  ];
  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Expanded(child: _panel(label: 'BILL TO', children: customerLines)),
      pw.SizedBox(width: 10),
      pw.Expanded(child: _panel(label: 'INVOICE DETAILS', children: metaLines)),
    ],
  );
}

pw.Widget _cell(
  pw.Widget child, {
  pw.Alignment align = pw.Alignment.centerLeft,
  double horizontal = 4,
  double vertical = 4,
}) =>
    pw.Container(
      alignment: align,
      padding: pw.EdgeInsets.symmetric(horizontal: horizontal, vertical: vertical),
      child: child,
    );

pw.TableRow _a4HeaderRow() {
  pw.Widget h(String text, {pw.Alignment align = pw.Alignment.centerRight}) =>
      _cell(
        pw.Text(
          text,
          style: _sans(
            size: 7.2,
            bold: true,
            color: PdfColors.white,
            letterSpacing: 0.25,
          ),
        ),
        align: align,
        vertical: 5.5,
      );
  return pw.TableRow(
    repeat: true,
    verticalAlignment: pw.TableCellVerticalAlignment.middle,
    decoration: pw.BoxDecoration(color: _navy),
    children: [
      h('#', align: pw.Alignment.center),
      h('DESCRIPTION', align: pw.Alignment.centerLeft),
      h('QTY'),
      h('UNIT PRICE'),
      h('DISC.'),
      h('TAXABLE'),
      h('VAT'),
      h('TOTAL'),
    ],
  );
}

pw.Widget _a4Items(InvoiceDocument doc) {
  final rows = <pw.TableRow>[_a4HeaderRow()];
  for (var index = 0; index < doc.lines.length; index++) {
    final line = doc.lines[index];
    final background = index.isEven ? _tint : PdfColors.white;
    rows.add(pw.TableRow(
      verticalAlignment: pw.TableCellVerticalAlignment.middle,
      decoration: pw.BoxDecoration(color: background),
      children: [
        _cell(
          pw.Text(
            '${line.sequence}',
            style: _sans(size: 7.6, color: _muted),
          ),
          align: pw.Alignment.center,
        ),
        _cell(
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                line.description,
                style: _sans(size: 8.4, bold: true),
              ),
              pw.SizedBox(height: 1.5),
              pw.Text(
                '${line.code}   |   ${line.taxLabel}',
                style: _sans(size: 6.7, color: _muted),
              ),
            ],
          ),
          vertical: 5,
        ),
        _cell(pw.Text(formatQty(line.quantity), style: _sans(size: 8))),
        _cell(pw.Text(doc.formatAmount(line.unitPrice, withCurrency: false), style: _sans(size: 8))),
        _cell(
          pw.Text(
            line.hasDiscount ? doc.formatAmount(line.discountAmount, withCurrency: false) : '-',
            style: _sans(
              size: 8,
              color: line.hasDiscount ? _warning : _muted,
            ),
          ),
        ),
        _cell(
          pw.Text(doc.formatAmount(line.taxableAmount, withCurrency: false), style: _sans(size: 8)),
        ),
        _cell(pw.Text(doc.formatAmount(line.vatAmount, withCurrency: false), style: _sans(size: 8))),
        _cell(
          pw.Text(
            doc.formatAmount(line.totalAmount, withCurrency: false),
            style: _sans(size: 8.3, bold: true),
          ),
        ),
      ],
    ));
  }
  if (doc.lines.isEmpty) {
    rows.add(pw.TableRow(children: [
      _cell(
        pw.Text('No invoice lines recorded.', style: _sans(size: 8.5, color: _muted)),
        align: pw.Alignment.center,
        vertical: 9,
      ),
    ]));
  }
  return pw.Table(
    columnWidths: const {
      0: pw.FixedColumnWidth(18),
      1: pw.FlexColumnWidth(),
      2: pw.FixedColumnWidth(32),
      3: pw.FixedColumnWidth(48),
      4: pw.FixedColumnWidth(42),
      5: pw.FixedColumnWidth(52),
      6: pw.FixedColumnWidth(44),
      7: pw.FixedColumnWidth(54),
    },
    border: pw.TableBorder(
      top: pw.BorderSide(color: _border, width: 0.6),
      bottom: pw.BorderSide(color: _border, width: 0.8),
      horizontalInside: pw.BorderSide(color: _border, width: 0.45),
    ),
    children: rows,
  );
}

pw.Widget _taxBreakdown(InvoiceDocument doc) {
  final rows = <pw.TableRow>[
    pw.TableRow(
      decoration: pw.BoxDecoration(color: _tint),
      children: [
        _cell(
          pw.Text('Tax type', style: _sans(size: 7, bold: true, color: _muted)),
        ),
        _cell(
          pw.Text('Taxable', style: _sans(size: 7, bold: true, color: _muted)),
          align: pw.Alignment.centerRight,
        ),
        _cell(
          pw.Text('Rate', style: _sans(size: 7, bold: true, color: _muted)),
          align: pw.Alignment.centerRight,
        ),
        _cell(
          pw.Text('VAT', style: _sans(size: 7, bold: true, color: _muted)),
          align: pw.Alignment.centerRight,
        ),
      ],
    ),
  ];
  if (doc.taxBuckets.isEmpty) {
    rows.add(pw.TableRow(children: [
      _cell(
        pw.Text('No VAT charged on this invoice.', style: _sans(size: 8, color: _muted)),
        align: pw.Alignment.centerLeft,
      ),
    ]));
  } else {
    for (final bucket in doc.taxBuckets) {
      rows.add(pw.TableRow(children: [
        _cell(
          pw.Text(bucket.label, style: _sans(size: 7.8)),
          vertical: 3.5,
        ),
        _cell(
          pw.Text(doc.formatAmount(bucket.taxableAmount, withCurrency: false), style: _sans(size: 7.8)),
          align: pw.Alignment.centerRight,
          vertical: 3.5,
        ),
        _cell(
          pw.Text(bucket.rateLabel, style: _sans(size: 7.8)),
          align: pw.Alignment.centerRight,
          vertical: 3.5,
        ),
        _cell(
          pw.Text(doc.formatAmount(bucket.vatAmount, withCurrency: false), style: _sans(size: 7.8)),
          align: pw.Alignment.centerRight,
          vertical: 3.5,
        ),
      ]));
    }
  }
  return pw.Table(
    columnWidths: const {
      0: pw.FlexColumnWidth(),
      1: pw.FixedColumnWidth(58),
      2: pw.FixedColumnWidth(30),
      3: pw.FixedColumnWidth(48),
    },
    border: pw.TableBorder(
      horizontalInside: pw.BorderSide(color: _border, width: 0.45),
      bottom: pw.BorderSide(color: _border, width: 0.6),
    ),
    children: rows,
  );
}

pw.Widget _a4TaxPanel(InvoiceDocument doc) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      pw.Text(
        'TAX BREAKDOWN',
        style: _sans(size: 6.8, bold: true, color: _muted, letterSpacing: 0.9),
      ),
      pw.SizedBox(height: 4),
      _taxBreakdown(doc),
      pw.SizedBox(height: 4),
      pw.Text(
        'Taxable amounts are VAT-inclusive after discount.',
        style: _sans(size: 6.8, color: _muted),
      ),
      if (doc.hasDiscounts) ...[
        pw.SizedBox(height: 2),
        pw.Text(
          'Item discounts applied: ${doc.formatAmount(doc.discountsTotal)} (included above).',
          style: _sans(size: 6.8, color: _muted),
        ),
      ],
    ],
  );
}

pw.Widget _a4TotalRow(
  String label,
  String value, {
  bool bold = false,
  bool muted = false,
}) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 2.1),
    child: pw.Row(
      children: [
        pw.Expanded(
          child: pw.Text(
            label,
            style: _sans(
              size: 8.2,
              bold: bold,
              color: muted ? _muted : _ink,
            ),
          ),
        ),
        pw.Text(
          value,
          style: _sans(
            size: 8.5,
            bold: bold,
            color: muted ? _muted : _ink,
          ),
        ),
      ],
    ),
  );
}

pw.Widget _a4Totals(InvoiceDocument doc) {
  return pw.Container(
    padding: const pw.EdgeInsets.fromLTRB(11, 9, 11, 10),
    decoration: pw.BoxDecoration(
      color: _tint,
      border: pw.Border.all(color: _border, width: 0.6),
      borderRadius: pw.BorderRadius.circular(3),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        _a4TotalRow('Subtotal (excl. VAT)', doc.formatAmount(doc.subtotalExVat)),
        if (doc.hasDiscounts)
          _a4TotalRow(
            'Discounts (included)',
            doc.formatAmount(doc.discountsTotal),
            muted: true,
          ),
        _a4TotalRow('VAT', doc.formatAmount(doc.vatTotal)),
        pw.SizedBox(height: 5),
        pw.Container(height: 0.7, color: _border),
        pw.SizedBox(height: 6),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          decoration: pw.BoxDecoration(
            color: _navy,
            borderRadius: pw.BorderRadius.circular(3),
          ),
          child: pw.Row(
            children: [
              pw.Expanded(
                child: pw.Text(
                  'TOTAL',
                  style: _sans(
                    size: 8.8,
                    bold: true,
                    color: PdfColors.white,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              pw.Text(
                doc.formatAmount(doc.grandTotal),
                style: _sans(size: 11.5, bold: true, color: PdfColors.white),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          'VAT-inclusive total',
          textAlign: pw.TextAlign.right,
          style: _sans(size: 6.7, color: _muted),
        ),
      ],
    ),
  );
}

pw.Widget _a4Summary(InvoiceDocument doc) {
  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Expanded(child: _a4TaxPanel(doc)),
      pw.SizedBox(width: 14),
      pw.SizedBox(width: 208, child: _a4Totals(doc)),
    ],
  );
}

pw.Widget _a4Verification(InvoiceDocument doc) {
  final sent = doc.sale.sent;
  return pw.Container(
    padding: const pw.EdgeInsets.fromLTRB(10, 9, 11, 9),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: _border, width: 0.7),
      borderRadius: pw.BorderRadius.circular(3),
    ),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.BarcodeWidget(
          data: doc.qrPayload,
          barcode: pw.Barcode.qrCode(),
          width: 64,
          height: 64,
          drawText: false,
        ),
        pw.SizedBox(width: 12),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'EBM / RRA VERIFICATION',
                style: _sans(
                  size: 6.9,
                  bold: true,
                  color: _muted,
                  letterSpacing: 0.9,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                doc.vsdcStatusLabel,
                style: _sans(
                  size: 9.8,
                  bold: true,
                  color: sent ? _success : _warning,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                '${doc.vsdcStatusDetail}   |   Ref ${doc.reference}',
                style: _sans(size: 7.8, color: _ink),
              ),
              pw.SizedBox(height: 3),
              pw.Text(
                "The QR code encodes this invoice's EBM data for quick offline verification.",
                style: _sans(size: 7.2, color: _muted),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

pw.Page _a4Page(InvoiceDocument doc, pw.ImageProvider? logo) {
  return pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(36, 32, 34, 30),
    maxPages: 120,
    header: (context) => _a4Header(doc, logo),
    footer: (context) => _a4Footer(doc, context),
    build: (context) => [
      _a4Parties(doc),
      pw.SizedBox(height: 12),
      _a4Items(doc),
      pw.SizedBox(height: 12),
      _a4Summary(doc),
      if (doc.sale.remark.trim().isNotEmpty) ...[
        pw.SizedBox(height: 9),
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: pw.BoxDecoration(
            border: pw.Border(
              left: pw.BorderSide(color: _gold, width: 2),
            ),
            color: _tint,
          ),
          child: pw.Text(
            'Remark: ${doc.sale.remark.trim()}',
            style: _sans(size: 8),
          ),
        ),
      ],
      pw.SizedBox(height: 10),
      _a4Verification(doc),
    ],
  );
}

pw.ThemeData _thermalTheme() => pw.ThemeData.withFont(
      base: pw.Font.courier(),
      bold: pw.Font.courierBold(),
      italic: pw.Font.courierOblique(),
      boldItalic: pw.Font.courierBoldOblique(),
    );

pw.Widget _thermalDivider() => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Divider(
        height: 0.8,
        thickness: 0.7,
        color: _ink,
        borderStyle: pw.BorderStyle.dashed,
      ),
    );

pw.TextStyle _thermalStyle({
  required double size,
  bool bold = false,
  PdfColor? color,
}) =>
    pw.TextStyle(
      fontSize: size,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      color: color ?? _ink,
      lineSpacing: 1.2,
    );

pw.Widget _thermalRow(String label, String value, double size, {bool bold = false}) {
  return pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 1.5),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          label,
          style: _thermalStyle(size: size, bold: bold, color: _muted),
        ),
        pw.SizedBox(width: 4),
        pw.Expanded(
          child: pw.Text(
            value,
            textAlign: pw.TextAlign.right,
            style: _thermalStyle(size: size, bold: bold),
          ),
        ),
      ],
    ),
  );
}

pw.Widget _thermalHeader(InvoiceDocument doc, bool narrow) {
  final titleSize = narrow ? 12.0 : 14.0;
  final nameSize = narrow ? 10.5 : 12.0;
  final baseSize = narrow ? 7.3 : 8.2;
  final smallSize = narrow ? 6.5 : 7.2;
  final logoSize = narrow ? 30.0 : 36.0;
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      if (doc.logoBytes != null)
        pw.Center(
          child: pw.Container(
            width: logoSize,
            height: logoSize,
            margin: const pw.EdgeInsets.only(bottom: 4),
            child: pw.Image(
              pw.MemoryImage(doc.logoBytes!),
              fit: pw.BoxFit.contain,
            ),
          ),
        ),
      pw.Text(
        doc.companyName.toUpperCase(),
        textAlign: pw.TextAlign.center,
        style: _thermalStyle(size: nameSize, bold: true),
      ),
      if (_branchLabel(doc).isNotEmpty) ...[
        pw.SizedBox(height: 2),
        pw.Text(
          _branchLabel(doc),
          textAlign: pw.TextAlign.center,
          style: _thermalStyle(size: baseSize),
        ),
      ],
      if (doc.companyTin.isNotEmpty) ...[
        pw.SizedBox(height: 2),
        pw.Text(
          'TIN: ${doc.companyTin}   BHF: ${doc.branchId}',
          textAlign: pw.TextAlign.center,
          style: _thermalStyle(size: smallSize),
        ),
      ],
      for (final line in _contactLines(doc)) ...[
        pw.SizedBox(height: 1.5),
        pw.Text(
          line,
          textAlign: pw.TextAlign.center,
          style: _thermalStyle(size: smallSize),
        ),
      ],
      _thermalDivider(),
      pw.Text(
        doc.title,
        textAlign: pw.TextAlign.center,
        style: _thermalStyle(size: titleSize, bold: true),
      ),
      pw.SizedBox(height: 3),
      pw.Text(
        doc.reference,
        textAlign: pw.TextAlign.center,
        style: _thermalStyle(size: baseSize, bold: true),
      ),
      pw.SizedBox(height: 2),
      pw.Text(
        'Date: ${doc.issueDateLabel}',
        textAlign: pw.TextAlign.center,
        style: _thermalStyle(size: smallSize),
      ),
      if (doc.registeredLabel != null)
        pw.Text(
          'Registered: ${doc.registeredLabel}',
          textAlign: pw.TextAlign.center,
          style: _thermalStyle(size: smallSize),
        ),
      _thermalDivider(),
    ],
  );
}

pw.Widget _thermalCustomer(InvoiceDocument doc, bool narrow) {
  final smallSize = narrow ? 6.5 : 7.2;
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      pw.Text(
        'BILL TO',
        style: _thermalStyle(size: smallSize, bold: true, color: _muted),
      ),
      pw.SizedBox(height: 2),
      pw.Text(
        doc.customerName,
        style: _thermalStyle(size: narrow ? 8.2 : 9.2, bold: true),
      ),
      pw.SizedBox(height: 2),
      _thermalRow('Customer TIN', doc.customerTin.isEmpty ? 'N/A' : doc.customerTin, smallSize),
      if (doc.hasCustomerAddress)
        _thermalRow('Address', doc.customerAddress, smallSize),
      if (doc.hasCustomerPhone)
        _thermalRow('Phone', doc.customerPhone, smallSize),
      if (doc.hasCustomerEmail)
        _thermalRow('Email', doc.customerEmail, smallSize),
      pw.SizedBox(height: 5),
      _thermalRow('Payment', doc.paymentType, smallSize),
      _thermalRow('Receipt', doc.receiptType, smallSize),
      if (doc.sale.orgInvcNo > 0)
        _thermalRow('Original Inv.', '#${doc.sale.orgInvcNo}', smallSize),
      _thermalRow('Status', doc.sale.statusLabel, smallSize),
      if (doc.sale.remark.trim().isNotEmpty)
        _thermalRow('Remark', doc.sale.remark.trim(), smallSize),
      _thermalDivider(),
    ],
  );
}

pw.Widget _thermalLines(InvoiceDocument doc, bool narrow) {
  final baseSize = narrow ? 7.4 : 8.3;
  final smallSize = narrow ? 6.5 : 7.2;
  final strongSize = narrow ? 8.0 : 8.9;
  if (doc.lines.isEmpty) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 5),
      child: pw.Text(
        'No invoice lines recorded.',
        textAlign: pw.TextAlign.center,
        style: _thermalStyle(size: baseSize, color: _muted),
      ),
    );
  }
  final children = <pw.Widget>[];
  for (var index = 0; index < doc.lines.length; index++) {
    final line = doc.lines[index];
    children.add(pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 6),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Text(
            '${line.sequence}. ${line.description}',
            style: _thermalStyle(size: strongSize, bold: true),
          ),
          pw.SizedBox(height: 2),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Text(
                  '${formatQty(line.quantity)} x ${doc.formatAmount(line.unitPrice, withCurrency: false)}',
                  style: _thermalStyle(size: baseSize),
                ),
              ),
              pw.SizedBox(width: 4),
              pw.Text(
                doc.formatAmount(line.totalAmount, withCurrency: false),
                style: _thermalStyle(size: baseSize, bold: true),
              ),
            ],
          ),
          if (line.hasDiscount) ...[
            pw.SizedBox(height: 1),
            _thermalRow('Discount', '-${doc.formatAmount(line.discountAmount, withCurrency: false)}', smallSize),
          ],
          pw.SizedBox(height: 1),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Text(
                  'Taxable ${doc.formatAmount(line.taxableAmount, withCurrency: false)}',
                  style: _thermalStyle(size: smallSize),
                ),
              ),
              pw.SizedBox(width: 4),
              pw.Expanded(
                child: pw.Text(
                  'VAT ${doc.formatAmount(line.vatAmount, withCurrency: false)}',
                  textAlign: pw.TextAlign.right,
                  style: _thermalStyle(size: smallSize),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 1),
          pw.Text(
            line.taxLabel,
            style: _thermalStyle(size: smallSize - 0.3, color: _muted),
          ),
          if (index < doc.lines.length - 1)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 4),
              child: pw.Divider(
                height: 0.5,
                thickness: 0.5,
                color: _border,
                borderStyle: pw.BorderStyle.dotted,
              ),
            ),
        ],
      ),
    ));
  }
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: children,
  );
}

pw.Widget _thermalTotals(InvoiceDocument doc, bool narrow) {
  final baseSize = narrow ? 7.5 : 8.4;
  final smallSize = narrow ? 6.5 : 7.2;
  final totalSize = narrow ? 11.5 : 13.5;
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      _thermalRow(
        'Subtotal (excl. VAT)',
        doc.formatAmount(doc.subtotalExVat),
        baseSize,
      ),
      if (doc.hasDiscounts)
        _thermalRow(
          'Discounts (included)',
          doc.formatAmount(doc.discountsTotal),
          smallSize,
        ),
      _thermalRow('VAT', doc.formatAmount(doc.vatTotal), baseSize),
      pw.SizedBox(height: 3),
      pw.Container(height: 1, color: _ink),
      pw.SizedBox(height: 4),
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text('TOTAL', style: _thermalStyle(size: totalSize, bold: true)),
          pw.SizedBox(width: 4),
          pw.Expanded(
            child: pw.Text(
              doc.formatAmount(doc.grandTotal),
              textAlign: pw.TextAlign.right,
              style: _thermalStyle(size: totalSize, bold: true),
            ),
          ),
        ],
      ),
      pw.SizedBox(height: 2),
      pw.Text(
        'VAT-inclusive total',
        textAlign: pw.TextAlign.right,
        style: _thermalStyle(size: smallSize, color: _muted),
      ),
      if (doc.taxBuckets.isNotEmpty) ...[
        pw.SizedBox(height: 6),
        pw.Text(
          'VAT BREAKDOWN',
          style: _thermalStyle(size: smallSize, bold: true, color: _muted),
        ),
        pw.SizedBox(height: 2),
        for (final bucket in doc.taxBuckets) ...[
          pw.Text(
            bucket.label,
            style: _thermalStyle(size: smallSize, bold: true),
          ),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Text(
                  'Taxable ${doc.formatAmount(bucket.taxableAmount, withCurrency: false)}',
                  style: _thermalStyle(size: smallSize),
                ),
              ),
              pw.SizedBox(width: 4),
              pw.Expanded(
                child: pw.Text(
                  'VAT ${doc.formatAmount(bucket.vatAmount, withCurrency: false)}',
                  textAlign: pw.TextAlign.right,
                  style: _thermalStyle(size: smallSize),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 2),
        ],
      ],
    ],
  );
}

pw.Widget _thermalVerification(InvoiceDocument doc, bool narrow) {
  final sent = doc.sale.sent;
  final smallSize = narrow ? 6.4 : 7.1;
  final qrSize = narrow ? 92.0 : 112.0;
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      pw.Center(
        child: pw.BarcodeWidget(
          data: doc.qrPayload,
          barcode: pw.Barcode.qrCode(),
          width: qrSize,
          height: qrSize,
          drawText: false,
        ),
      ),
      pw.SizedBox(height: 4),
      pw.Text(
        'EBM / RRA VERIFICATION',
        textAlign: pw.TextAlign.center,
        style: _thermalStyle(size: smallSize, bold: true, color: _muted),
      ),
      pw.SizedBox(height: 2),
      pw.Text(
        doc.vsdcStatusLabel,
        textAlign: pw.TextAlign.center,
        style: _thermalStyle(
          size: narrow ? 7.6 : 8.4,
          bold: true,
          color: sent ? _success : _warning,
        ),
      ),
      pw.SizedBox(height: 1.5),
      pw.Text(
        doc.vsdcStatusDetail,
        textAlign: pw.TextAlign.center,
        style: _thermalStyle(size: smallSize),
      ),
      pw.SizedBox(height: 2),
      pw.Text(
        'Scan to verify this invoice offline.',
        textAlign: pw.TextAlign.center,
        style: _thermalStyle(size: smallSize, color: _muted),
      ),
    ],
  );
}

pw.Page _thermalPage(InvoiceDocument doc, InvoicePaperFormat format) {
  final narrow = format == InvoicePaperFormat.thermal58;
  final margin = narrow ? 3.5 * PdfPageFormat.mm : 4 * PdfPageFormat.mm;
  return pw.Page(
    pageFormat: format.pdfPageFormat,
    margin: pw.EdgeInsets.all(margin),
    theme: _thermalTheme(),
    build: (context) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        _thermalHeader(doc, narrow),
        _thermalCustomer(doc, narrow),
        _thermalLines(doc, narrow),
        _thermalDivider(),
        _thermalTotals(doc, narrow),
        _thermalDivider(),
        _thermalVerification(doc, narrow),
        _thermalDivider(),
        pw.Text(
          'Thank you for your business.',
          textAlign: pw.TextAlign.center,
          style: _thermalStyle(size: narrow ? 6.5 : 7.2, bold: true),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          'Generated offline by iEBM',
          textAlign: pw.TextAlign.center,
          style: _thermalStyle(size: narrow ? 6.0 : 6.6, color: _muted),
        ),
      ],
    ),
  );
}

abstract final class InvoicePdfBuilder {
  static Future<Uint8List> build(
    InvoiceDocument doc,
    InvoicePaperFormat format,
  ) async {
    final logo = doc.logoBytes == null
        ? null
        : pw.MemoryImage(doc.logoBytes!);
    final pdf = pw.Document(
      title: '${doc.shortTitle} ${doc.reference}',
      author: doc.companyName,
      creator: 'iEBM Smart Invoice Client',
      subject: '${doc.shortTitle} ${doc.reference} for ${doc.customerName}',
      keywords: 'EBM, RRA, invoice, VAT, ${doc.reference}',
      theme: format.isThermal ? _thermalTheme() : null,
    );
    pdf.addPage(
      format.isThermal ? _thermalPage(doc, format) : _a4Page(doc, logo),
    );
    return pdf.save();
  }
}
