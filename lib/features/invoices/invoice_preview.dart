import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/tax_engine.dart';
import 'invoice_document.dart';
import 'invoice_paper_format.dart';

class InvoicePaperPreview extends StatelessWidget {
  const InvoicePaperPreview({
    super.key,
    required this.document,
    required this.format,
  });

  final InvoiceDocument document;
  final InvoicePaperFormat format;

  @override
  Widget build(BuildContext context) {
    return format.isThermal
        ? _ThermalInvoicePreview(document: document, format: format)
        : _A4InvoicePreview(document: document);
  }
}

class _DashedRule extends StatelessWidget {
  const _DashedRule({this.color = AppColors.text, this.height = 1});

  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _DashPainter(color)),
    );
  }
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = size.height
      ..strokeCap = StrokeCap.butt;
    const dash = 4.0;
    const gap = 3.0;
    final y = size.height / 2;
    var x = 0.0;
    while (x < size.width) {
      final end = (x + dash).clamp(0.0, size.width).toDouble();
      canvas.drawLine(Offset(x, y), Offset(end, y), paint);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _LogoImage extends StatelessWidget {
  const _LogoImage({required this.bytes, required this.size});

  final Uint8List bytes;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.memory(
      bytes,
      width: size,
      height: size,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.document, this.fontSize = 10.5});

  final InvoiceDocument document;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final sent = document.sale.sent;
    final color = sent ? AppColors.success : AppColors.warning;
    final background = sent ? AppColors.successBg : AppColors.warningBg;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              sent ? 'SUBMITTED TO VSDC' : 'PENDING VSDC',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

TextStyle _aStyle({
  double size = 11,
  FontWeight weight = FontWeight.w400,
  Color? color,
  double? height,
  double? letterSpacing,
  FontStyle? fontStyle,
}) =>
    TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color ?? AppColors.text,
      height: height,
      letterSpacing: letterSpacing,
      fontStyle: fontStyle,
    );

class _A4InvoicePreview extends StatelessWidget {
  const _A4InvoicePreview({required this.document});

  final InvoiceDocument document;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      constraints: const BoxConstraints(minHeight: 1123),
      padding: const EdgeInsets.fromLTRB(44, 40, 44, 34),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _header(),
              const SizedBox(height: 14),
              Container(height: 1.6, color: AppColors.navy),
              const SizedBox(height: 2.5),
              Container(height: 0.9, color: AppColors.gold),
              const SizedBox(height: 18),
              _parties(),
              const SizedBox(height: 18),
              _itemsTable(),
              const SizedBox(height: 18),
              _summary(),
              if (document.sale.remark.trim().isNotEmpty) ...[
                const SizedBox(height: 13),
                _remarkBox(),
              ],
              const SizedBox(height: 16),
              _verification(),
              const SizedBox(height: 54),
            ],
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _footerMeta(),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    final initial = document.companyName.trim().isEmpty
        ? 'i'
        : document.companyName.trim().substring(0, 1).toUpperCase();
    final branchAndId = [
      if (document.branchName.isNotEmpty) document.branchName,
      if (document.companyTin.isNotEmpty) 'TIN ${document.companyTin}',
      if (document.branchId.isNotEmpty) 'Branch ${document.branchId}',
    ].join('   |   ');
    final contactLines = <String>[
      if (document.hasCompanyAddress) document.companyAddress,
      if (document.hasCompanyPhone ||
          document.hasCompanyEmail ||
          document.hasCompanyWebsite)
        [
          if (document.hasCompanyPhone) document.companyPhone,
          if (document.hasCompanyEmail) document.companyEmail,
          if (document.hasCompanyWebsite) document.companyWebsite,
        ].join('   |   '),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (document.logoBytes != null)
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: _LogoImage(bytes: document.logoBytes!, size: 62),
          )
        else
          Container(
            width: 52,
            height: 52,
            margin: const EdgeInsets.only(right: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.navy,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              initial,
              style: _aStyle(
                size: 25,
                weight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                document.companyName,
                style: _aStyle(
                  size: 23,
                  weight: FontWeight.w800,
                  color: AppColors.navy,
                  height: 1.12,
                  letterSpacing: -0.3,
                ),
              ),
              if (branchAndId.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  branchAndId,
                  style: _aStyle(size: 10.5, color: AppColors.muted),
                ),
              ],
              for (final line in contactLines) ...[
                const SizedBox(height: 2),
                Text(
                  line,
                  style: _aStyle(size: 10.2, color: AppColors.muted),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 18),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              document.title,
              style: _aStyle(
                size: 21,
                weight: FontWeight.w800,
                color: AppColors.navy,
                letterSpacing: 1.3,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              document.reference,
              style: _aStyle(
                size: 13.5,
                weight: FontWeight.w800,
                color: AppColors.gold,
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(height: 8),
            _StatusChip(document: document),
          ],
        ),
      ],
    );
  }

  Widget _parties() {
    final customer = <Widget>[
      Text(
        document.customerName,
        style: _aStyle(
          size: 14,
          weight: FontWeight.w800,
          color: AppColors.navy,
          height: 1.25,
        ),
      ),
      const SizedBox(height: 6),
      _a4MetaRow(
        'Customer TIN',
        document.customerTin.isEmpty ? 'N/A' : document.customerTin,
      ),
      if (document.customerBranchId.isNotEmpty &&
          document.customerBranchId != '00')
        _a4MetaRow('Branch ID', document.customerBranchId),
      if (document.hasCustomerAddress)
        _a4MetaRow('Address', document.customerAddress),
      if (document.hasCustomerPhone) _a4MetaRow('Phone', document.customerPhone),
      if (document.hasCustomerEmail) _a4MetaRow('Email', document.customerEmail),
    ];
    final meta = <Widget>[
      _a4MetaRow(
        document.isCreditNote ? 'Credit Note' : 'Invoice No',
        document.reference,
      ),
      _a4MetaRow('Issue Date', document.issueDateLabel),
      if (document.registeredLabel != null)
        _a4MetaRow('Registered', document.registeredLabel!),
      _a4MetaRow('Payment', document.paymentType),
      _a4MetaRow('Receipt Type', document.receiptType),
      if (document.sale.orgInvcNo > 0)
        _a4MetaRow('Original Inv.', '#${document.sale.orgInvcNo}'),
      _a4MetaRow('Status', document.sale.statusLabel),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _panel(label: 'BILL TO', children: customer)),
        const SizedBox(width: 14),
        Expanded(child: _panel(label: 'INVOICE DETAILS', children: meta)),
      ],
    );
  }

  Widget _panel({required String label, required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceTint,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: _aStyle(
              size: 9.2,
              weight: FontWeight.w800,
              color: AppColors.muted,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }

  Widget _a4MetaRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3.2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: _aStyle(size: 10.2, color: AppColors.muted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: _aStyle(size: 10.6, weight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tableCell(
    Widget child, {
    Alignment alignment = Alignment.centerRight,
    double horizontal = 5,
    double vertical = 6,
  }) {
    return Container(
      alignment: alignment,
      padding: EdgeInsets.symmetric(horizontal: horizontal, vertical: vertical),
      child: child,
    );
  }

  Widget _itemsTable() {
    final rows = <TableRow>[
      TableRow(
        decoration: const BoxDecoration(color: AppColors.navy),
        children: [
          _tableCell(
            Text(
              '#',
              style: _aStyle(
                size: 9,
                weight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: 0.3,
              ),
            ),
            alignment: Alignment.center,
            vertical: 8,
          ),
          _tableCell(
            Text(
              'DESCRIPTION',
              style: _aStyle(
                size: 9,
                weight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: 0.3,
              ),
            ),
            alignment: Alignment.centerLeft,
            vertical: 8,
          ),
          for (final label in const [
            'QTY',
            'UNIT PRICE',
            'DISC.',
            'TAXABLE',
            'VAT',
            'TOTAL',
          ])
            _tableCell(
              Text(
                label,
                style: _aStyle(
                  size: 9,
                  weight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: 0.3,
                ),
              ),
              vertical: 8,
            ),
        ],
      ),
    ];
    for (var index = 0; index < document.lines.length; index++) {
      final line = document.lines[index];
      rows.add(TableRow(
        decoration: BoxDecoration(
          color: index.isEven ? AppColors.surfaceTint : Colors.white,
        ),
        children: [
          _tableCell(
            Text(
              '${line.sequence}',
              style: _aStyle(size: 10, color: AppColors.muted),
            ),
            alignment: Alignment.center,
          ),
          _tableCell(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line.description,
                  style: _aStyle(size: 11, weight: FontWeight.w700, height: 1.25),
                ),
                const SizedBox(height: 2),
                Text(
                  '${line.code}   |   ${line.taxLabel}',
                  style: _aStyle(size: 8.8, color: AppColors.muted),
                ),
              ],
            ),
            alignment: Alignment.centerLeft,
            vertical: 7,
          ),
          _tableCell(
            Text(formatQty(line.quantity), style: _aStyle(size: 10.5)),
          ),
          _tableCell(
            Text(
              document.formatAmount(line.unitPrice, withCurrency: false),
              style: _aStyle(size: 10.5),
            ),
          ),
          _tableCell(
            Text(
              line.hasDiscount
                  ? document.formatAmount(line.discountAmount, withCurrency: false)
                  : '-',
              style: _aStyle(
                size: 10.5,
                color: line.hasDiscount ? AppColors.warning : AppColors.muted,
              ),
            ),
          ),
          _tableCell(
            Text(
              document.formatAmount(line.taxableAmount, withCurrency: false),
              style: _aStyle(size: 10.5),
            ),
          ),
          _tableCell(
            Text(
              document.formatAmount(line.vatAmount, withCurrency: false),
              style: _aStyle(size: 10.5),
            ),
          ),
          _tableCell(
            Text(
              document.formatAmount(line.totalAmount, withCurrency: false),
              style: _aStyle(size: 10.8, weight: FontWeight.w800),
            ),
          ),
        ],
      ));
    }
    if (document.lines.isEmpty) {
      rows.add(TableRow(children: [
        Padding(
          padding: const EdgeInsets.all(18),
          child: Text(
            'No invoice lines recorded.',
            textAlign: TextAlign.center,
            style: _aStyle(color: AppColors.muted),
          ),
        ),
      ]));
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Table(
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        columnWidths: const {
          0: FixedColumnWidth(24),
          1: FlexColumnWidth(),
          2: FixedColumnWidth(38),
          3: FixedColumnWidth(62),
          4: FixedColumnWidth(52),
          5: FixedColumnWidth(66),
          6: FixedColumnWidth(58),
          7: FixedColumnWidth(72),
        },
        border: const TableBorder(
          top: BorderSide(color: AppColors.border, width: 0.8),
          bottom: BorderSide(color: AppColors.border, width: 0.8),
          horizontalInside: BorderSide(color: AppColors.border, width: 0.6),
        ),
        children: rows,
      ),
    );
  }

  Widget _summary() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _taxBreakdown()),
        const SizedBox(width: 18),
        SizedBox(width: 244, child: _totals()),
      ],
    );
  }

  Widget _taxBreakdown() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'TAX BREAKDOWN',
          style: _aStyle(
            size: 9.2,
            weight: FontWeight.w800,
            color: AppColors.muted,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 7),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Column(
            children: [
              Container(
                color: AppColors.surfaceTint,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Tax type',
                        style: _aStyle(
                          size: 9.4,
                          weight: FontWeight.w800,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 78,
                      child: Text(
                        'Taxable',
                        textAlign: TextAlign.right,
                        style: _aStyle(
                          size: 9.4,
                          weight: FontWeight.w800,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 40,
                      child: Text(
                        'Rate',
                        textAlign: TextAlign.right,
                        style: _aStyle(
                          size: 9.4,
                          weight: FontWeight.w800,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 64,
                      child: Text(
                        'VAT',
                        textAlign: TextAlign.right,
                        style: _aStyle(
                          size: 9.4,
                          weight: FontWeight.w800,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (document.taxBuckets.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'No VAT charged on this invoice.',
                      style: _aStyle(size: 10.2, color: AppColors.muted),
                    ),
                  ),
                )
              else
                for (final bucket in document.taxBuckets)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6.5,
                    ),
                    decoration: const BoxDecoration(
                      border: Border(
                        top: BorderSide(color: AppColors.border, width: 0.6),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            bucket.label,
                            style: _aStyle(size: 10.3),
                          ),
                        ),
                        SizedBox(
                          width: 78,
                          child: Text(
                            document.formatAmount(
                              bucket.taxableAmount,
                              withCurrency: false,
                            ),
                            textAlign: TextAlign.right,
                            style: _aStyle(size: 10.3),
                          ),
                        ),
                        SizedBox(
                          width: 40,
                          child: Text(
                            invoiceRateLabel(bucket.code),
                            textAlign: TextAlign.right,
                            style: _aStyle(size: 10.3),
                          ),
                        ),
                        SizedBox(
                          width: 64,
                          child: Text(
                            document.formatAmount(bucket.vatAmount, withCurrency: false),
                            textAlign: TextAlign.right,
                            style: _aStyle(size: 10.3),
                          ),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 7),
        Text(
          'Taxable amounts are VAT-inclusive after discount.',
          style: _aStyle(size: 8.8, color: AppColors.muted),
        ),
        if (document.hasDiscounts) ...[
          const SizedBox(height: 2),
          Text(
            'Item discounts applied: ${document.formatAmount(document.discountsTotal)} (included above).',
            style: _aStyle(size: 8.8, color: AppColors.muted),
          ),
        ],
      ],
    );
  }

  Widget _totalRow(
    String label,
    String value, {
    bool bold = false,
    bool muted = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: _aStyle(
                size: 10.6,
                weight: bold ? FontWeight.w800 : FontWeight.w500,
                color: muted ? AppColors.muted : AppColors.text,
              ),
            ),
          ),
          Text(
            value,
            style: _aStyle(
              size: 11,
              weight: bold ? FontWeight.w800 : FontWeight.w700,
              color: muted ? AppColors.muted : AppColors.text,
            ),
          ),
        ],
      ),
    );
  }

  Widget _totals() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceTint,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _totalRow(
            'Subtotal (excl. VAT)',
            document.formatAmount(document.subtotalExVat),
          ),
          if (document.hasDiscounts)
            _totalRow(
              'Discounts (included)',
              document.formatAmount(document.discountsTotal),
              muted: true,
            ),
          _totalRow(
            'VAT',
            document.formatAmount(document.vatTotal),
          ),
          const SizedBox(height: 5),
          Container(height: 0.8, color: AppColors.border),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.navy,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'TOTAL',
                    style: _aStyle(
                      size: 11,
                      weight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      document.formatAmount(document.grandTotal),
                      style: _aStyle(
                        size: 15,
                        weight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'VAT-inclusive total',
            textAlign: TextAlign.right,
            style: _aStyle(size: 8.8, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _remarkBox() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      decoration: const BoxDecoration(
        color: AppColors.surfaceTint,
        border: Border(left: BorderSide(color: AppColors.gold, width: 2.5)),
      ),
      child: Text(
        'Remark: ${document.sale.remark.trim()}',
        style: _aStyle(size: 10.5, height: 1.35),
      ),
    );
  }

  Widget _verification() {
    final sent = document.sale.sent;
    final accent = sent ? AppColors.success : AppColors.warning;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: AppColors.border),
            ),
            child: QrImageView(
              data: document.qrPayload,
              size: 84,
              padding: const EdgeInsets.all(2),
              backgroundColor: Colors.white,
              eyeStyle: const QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: AppColors.navyDeep,
              ),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: AppColors.navyDeep,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'EBM / RRA VERIFICATION',
                  style: _aStyle(
                    size: 9.2,
                    weight: FontWeight.w800,
                    color: AppColors.muted,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  document.vsdcStatusLabel,
                  style: _aStyle(size: 13, weight: FontWeight.w800, color: accent),
                ),
                const SizedBox(height: 3),
                Text(
                  '${document.vsdcStatusDetail}   |   Ref ${document.reference}',
                  style: _aStyle(size: 10.5, height: 1.35),
                ),
                const SizedBox(height: 4),
                Text(
                  "The QR code encodes this invoice's EBM data for quick offline verification.",
                  style: _aStyle(size: 9.5, color: AppColors.muted, height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _footerMeta() {
    return Container(
      padding: const EdgeInsets.only(top: 8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Text(
        'Generated offline by iEBM   |   ${document.reference}   |   ${document.companyName}',
        textAlign: TextAlign.center,
        style: _aStyle(size: 8.8, color: AppColors.muted),
      ),
    );
  }
}

String invoiceRateLabel(String taxCode, {num? rate}) {
  final resolved = rate ??
      switch (TaxEngine.normalizeTaxType(taxCode)) {
        'B' => 18,
        'A' || 'C' => 0,
        _ => null,
      };
  if (resolved == null) return '-';
  final rounded = resolved.roundToDouble();
  final text = (resolved - rounded).abs() < 0.0001
      ? rounded.toInt().toString()
      : resolved.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return '$text%';
}

const String _monoFamily = 'monospace';
const List<String> _monoFallback = ['Courier New', 'Courier'];

TextStyle _tStyle({
  double size = 10.5,
  FontWeight weight = FontWeight.w400,
  Color? color,
  double? height,
  double? letterSpacing,
  FontStyle? fontStyle,
}) =>
    TextStyle(
      fontFamily: _monoFamily,
      fontFamilyFallback: _monoFallback,
      fontSize: size,
      fontWeight: weight,
      color: color ?? AppColors.text,
      height: height ?? 1.3,
      letterSpacing: letterSpacing,
      fontStyle: fontStyle,
    );

class _ThermalInvoicePreview extends StatelessWidget {
  const _ThermalInvoicePreview({required this.document, required this.format});

  final InvoiceDocument document;
  final InvoicePaperFormat format;

  bool get _narrow => format == InvoicePaperFormat.thermal58;

  double get _base => _narrow ? 10 : 11;
  double get _small => _narrow ? 9.2 : 10;
  double get _strong => _narrow ? 11 : 12.2;
  double get _title => _narrow ? 12.8 : 14.5;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: EdgeInsets.fromLTRB(
        _narrow ? 14 : 18,
        _narrow ? 16 : 18,
        _narrow ? 14 : 18,
        _narrow ? 18 : 20,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(),
          _dashed(),
          _customer(),
          _dashed(),
          _lines(),
          _dashed(),
          _totals(),
          _dashed(),
          _verification(),
          _dashed(),
          Text(
            'Thank you for your business.',
            textAlign: TextAlign.center,
            style: _tStyle(size: _small, weight: FontWeight.w700),
          ),
          const SizedBox(height: 3),
          Text(
            'Generated offline by iEBM',
            textAlign: TextAlign.center,
            style: _tStyle(size: _small - 0.6, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _dashed() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: _DashedRule(color: AppColors.text.withValues(alpha: 0.7)),
      );

  Widget _centered(
    String text, {
    double? size,
    FontWeight weight = FontWeight.w400,
    Color? color,
    double? letterSpacing,
  }) =>
      Text(
        text,
        textAlign: TextAlign.center,
        style: _tStyle(
          size: size ?? _base,
          weight: weight,
          color: color,
          letterSpacing: letterSpacing,
        ),
      );

  Widget _header() {
    final branchAndIdentity = [
      if (document.branchName.isNotEmpty) document.branchName,
      if (document.companyTin.isNotEmpty) 'TIN ${document.companyTin}',
      if (document.branchId.isNotEmpty) 'BHF ${document.branchId}',
    ].join('  |  ');
    final contactLines = <String>[
      if (document.hasCompanyAddress) document.companyAddress,
      if (document.hasCompanyPhone ||
          document.hasCompanyEmail ||
          document.hasCompanyWebsite)
        [
          if (document.hasCompanyPhone) document.companyPhone,
          if (document.hasCompanyEmail) document.companyEmail,
          if (document.hasCompanyWebsite) document.companyWebsite,
        ].join('  |  '),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (document.logoBytes != null) ...[
          Center(
            child: _LogoImage(
              bytes: document.logoBytes!,
              size: _narrow ? 44 : 54,
            ),
          ),
          const SizedBox(height: 5),
        ],
        _centered(
          document.companyName.toUpperCase(),
          size: _title - 1,
          weight: FontWeight.w800,
          letterSpacing: 0.3,
        ),
        if (branchAndIdentity.isNotEmpty) ...[
          const SizedBox(height: 3),
          _centered(branchAndIdentity, size: _base - 0.4),
        ],
        for (final line in contactLines) ...[
          const SizedBox(height: 2),
          _centered(line, size: _small),
        ],
      ],
    );
  }

  Widget _keyValue(
    String label,
    String value, {
    bool bold = false,
    Color? valueColor,
    double? size,
  }) {
    final textSize = size ?? _small;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2.2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label: ',
            style: _tStyle(
              size: textSize,
              color: bold ? AppColors.text : AppColors.muted,
              weight: bold ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: _tStyle(
                size: textSize,
                weight: bold ? FontWeight.w700 : FontWeight.w400,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _customer() {
    final small = _small - 0.4;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _centered(
          document.title,
          size: _title,
          weight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
        const SizedBox(height: 3),
        _centered(
          document.reference,
          size: _strong,
          weight: FontWeight.w700,
        ),
        const SizedBox(height: 3),
        _centered('Date: ${document.issueDateLabel}', size: small),
        if (document.registeredLabel != null)
          _centered('Registered: ${document.registeredLabel}', size: small),
        const SizedBox(height: 5),
        Center(child: _StatusChip(document: document, fontSize: 8.6)),
        const SizedBox(height: 8),
        Text(
          'BILL TO',
          style: _tStyle(
            size: _small,
            weight: FontWeight.w800,
            color: AppColors.muted,
            letterSpacing: 0.7,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          document.customerName,
          style: _tStyle(size: _strong, weight: FontWeight.w800),
        ),
        const SizedBox(height: 3),
        _keyValue(
          'Customer TIN',
          document.customerTin.isEmpty ? 'N/A' : document.customerTin,
          size: small,
        ),
        if (document.hasCustomerAddress)
          _keyValue('Address', document.customerAddress, size: small),
        if (document.hasCustomerPhone)
          _keyValue('Phone', document.customerPhone, size: small),
        if (document.hasCustomerEmail)
          _keyValue('Email', document.customerEmail, size: small),
        const SizedBox(height: 6),
        _keyValue('Payment', document.paymentType, size: small),
        _keyValue('Receipt', document.receiptType, size: small),
        if (document.sale.orgInvcNo > 0)
          _keyValue('Original Inv.', '#${document.sale.orgInvcNo}', size: small),
        _keyValue('Status', document.sale.statusLabel, size: small),
        if (document.sale.remark.trim().isNotEmpty)
          _keyValue('Remark', document.sale.remark.trim(), size: small),
      ],
    );
  }

  Widget _lines() {
    if (document.lines.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: _centered(
          'No invoice lines recorded.',
          size: _base,
          color: AppColors.muted,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < document.lines.length; index++) ...[
          _line(document.lines[index]),
          if (index < document.lines.length - 1)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: _DashedRule(
                color: AppColors.border,
                height: 0.8,
              ),
            ),
        ],
      ],
    );
  }

  Widget _line(InvoiceLine line) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${line.sequence}. ${line.description}',
          style: _tStyle(size: _strong, weight: FontWeight.w800),
        ),
        const SizedBox(height: 3),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                '${formatQty(line.quantity)} x ${document.formatAmount(line.unitPrice, withCurrency: false)}',
                style: _tStyle(size: _base),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              document.formatAmount(line.totalAmount, withCurrency: false),
              style: _tStyle(size: _base, weight: FontWeight.w700),
            ),
          ],
        ),
        if (line.hasDiscount)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: _keyValue(
              'Discount',
              '-${document.formatAmount(line.discountAmount, withCurrency: false)}',
              size: _small,
            ),
          ),
        const SizedBox(height: 2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                'Taxable ${document.formatAmount(line.taxableAmount, withCurrency: false)}',
                style: _tStyle(size: _small),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'VAT ${document.formatAmount(line.vatAmount, withCurrency: false)}',
                textAlign: TextAlign.right,
                style: _tStyle(size: _small),
              ),
            ),
          ],
        ),
        const SizedBox(height: 1),
        Text(
          line.taxLabel,
          style: _tStyle(size: _small - 0.5, color: AppColors.muted),
        ),
      ],
    );
  }

  Widget _moneyRow(
    String label,
    String value, {
    bool bold = false,
    double? size,
  }) {
    final textSize = size ?? _base;
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: _tStyle(
                size: textSize,
                weight: bold ? FontWeight.w700 : FontWeight.w400,
                color: bold ? AppColors.text : AppColors.muted,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                value,
                style: _tStyle(
                  size: textSize,
                  weight: bold ? FontWeight.w800 : FontWeight.w700,
                  color: bold ? AppColors.text : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _totals() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _moneyRow(
          'Subtotal (excl. VAT)',
          document.formatAmount(document.subtotalExVat),
        ),
        if (document.hasDiscounts)
          _moneyRow(
            'Discounts (included)',
            document.formatAmount(document.discountsTotal),
            size: _small,
          ),
        _moneyRow(
          'VAT',
          document.formatAmount(document.vatTotal),
        ),
        const SizedBox(height: 3),
        Container(height: 1.2, color: AppColors.text),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              'TOTAL',
              style: _tStyle(size: _title + 2, weight: FontWeight.w800),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  document.formatAmount(document.grandTotal),
                  style: _tStyle(size: _title + 2, weight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          'VAT-inclusive total',
          textAlign: TextAlign.right,
          style: _tStyle(size: _small - 0.3, color: AppColors.muted),
        ),
        if (document.taxBuckets.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'VAT BREAKDOWN',
            style: _tStyle(
              size: _small,
              weight: FontWeight.w800,
              color: AppColors.muted,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 4),
          for (final bucket in document.taxBuckets) ...[
            Text(
              bucket.label,
              style: _tStyle(size: _small, weight: FontWeight.w700),
            ),
            const SizedBox(height: 1),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    'Taxable ${document.formatAmount(bucket.taxableAmount, withCurrency: false)}',
                    style: _tStyle(size: _small),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'VAT ${document.formatAmount(bucket.vatAmount, withCurrency: false)}',
                    textAlign: TextAlign.right,
                    style: _tStyle(size: _small),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
          ],
        ],
      ],
    );
  }

  Widget _verification() {
    final sent = document.sale.sent;
    final accent = sent ? AppColors.success : AppColors.warning;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: QrImageView(
            data: document.qrPayload,
            size: _narrow ? 108 : 124,
            padding: const EdgeInsets.all(4),
            backgroundColor: Colors.white,
            eyeStyle: const QrEyeStyle(
              eyeShape: QrEyeShape.square,
              color: AppColors.navyDeep,
            ),
            dataModuleStyle: const QrDataModuleStyle(
              dataModuleShape: QrDataModuleShape.square,
              color: AppColors.navyDeep,
            ),
          ),
        ),
        const SizedBox(height: 5),
        _centered(
          'EBM / RRA VERIFICATION',
          size: _small,
          weight: FontWeight.w800,
          color: AppColors.muted,
          letterSpacing: 0.6,
        ),
        const SizedBox(height: 3),
        _centered(
          document.vsdcStatusLabel,
          size: _strong,
          weight: FontWeight.w800,
          color: accent,
        ),
        const SizedBox(height: 2),
        _centered(document.vsdcStatusDetail, size: _small),
        const SizedBox(height: 2),
        _centered(
          'Scan to verify this invoice offline.',
          size: _small - 0.3,
          color: AppColors.muted,
        ),
      ],
    );
  }
}
