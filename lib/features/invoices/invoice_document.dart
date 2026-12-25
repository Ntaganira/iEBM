import 'dart:typed_data';

import '../../core/utils/formatters.dart';
import '../../core/utils/tax_engine.dart';
import '../../models/models.dart';

String invoiceTaxLabel(String code) => switch (TaxEngine.normalizeTaxType(code)) {
      'A' => 'A - Exempt (0%)',
      'B' => 'B - Standard 18%',
      'C' => 'C - Zero-rated (0%)',
      'D' => 'D - Special',
      _ => code,
    };

String invoiceTaxShortLabel(String code) =>
    switch (TaxEngine.normalizeTaxType(code)) {
      'A' => 'A Exempt',
      'B' => 'B 18%',
      'C' => 'C 0%',
      'D' => 'D Special',
      _ => code,
    };

class InvoiceTaxBucket {
  const InvoiceTaxBucket({
    required this.code,
    required this.label,
    required this.taxableAmount,
    required this.vatAmount,
    required this.lineCount,
  });

  final String code;
  final String label;
  final double taxableAmount;
  final double vatAmount;
  final int lineCount;

  String get shortLabel => invoiceTaxShortLabel(code);
}

class InvoiceLine {
  const InvoiceLine({
    required this.sequence,
    required this.code,
    required this.description,
    required this.taxCode,
    required this.quantity,
    required this.unitPrice,
    required this.discountRate,
    required this.discountAmount,
    required this.taxableAmount,
    required this.vatAmount,
    required this.totalAmount,
    required this.netAmount,
  });

  final int sequence;
  final String code;
  final String description;
  final String taxCode;
  final double quantity;
  final double unitPrice;
  final double discountRate;
  final double discountAmount;
  final double taxableAmount;
  final double vatAmount;
  final double totalAmount;
  final double netAmount;

  String get taxLabel => invoiceTaxLabel(taxCode);
  String get taxShortLabel => invoiceTaxShortLabel(taxCode);
  bool get hasDiscount => discountAmount > 0;

  factory InvoiceLine.fromSaleItem(SaleItem item) => InvoiceLine(
        sequence: item.itemSeq,
        code: item.itemCd,
        description: item.itemNm,
        taxCode: TaxEngine.normalizeTaxType(item.taxTyCd),
        quantity: item.qty,
        unitPrice: item.prc,
        discountRate: item.dcRt,
        discountAmount: item.dcAmt,
        taxableAmount: item.taxblAmt,
        vatAmount: item.taxAmt,
        totalAmount: item.totAmt,
        netAmount: item.netAmt,
      );
}

class InvoiceDocument {
  const InvoiceDocument({
    required this.sale,
    required this.companyName,
    required this.branchName,
    required this.branchId,
    required this.companyTin,
    required this.companyAddress,
    required this.companyPhone,
    required this.companyEmail,
    required this.companyWebsite,
    required this.logoBytes,
    required this.customerName,
    required this.customerTin,
    required this.customerBranchId,
    required this.customerAddress,
    required this.customerPhone,
    required this.customerEmail,
    required this.reference,
    required this.lines,
    required this.taxBuckets,
    required this.subtotalExVat,
    required this.vatTotal,
    required this.grandTotal,
    required this.discountsTotal,
    required this.qrPayload,
  });

  final Sale sale;
  final String companyName;
  final String branchName;
  final String branchId;
  final String companyTin;
  final String companyAddress;
  final String companyPhone;
  final String companyEmail;
  final String companyWebsite;
  final Uint8List? logoBytes;
  final String customerName;
  final String customerTin;
  final String customerBranchId;
  final String customerAddress;
  final String customerPhone;
  final String customerEmail;
  final String reference;
  final List<InvoiceLine> lines;
  final List<InvoiceTaxBucket> taxBuckets;
  final double subtotalExVat;
  final double vatTotal;
  final double grandTotal;
  final double discountsTotal;
  final String qrPayload;

  bool get isCreditNote => sale.isCreditNote;
  String get title => isCreditNote ? 'CREDIT NOTE' : 'TAX INVOICE';
  String get shortTitle => isCreditNote ? 'Credit Note' : 'Invoice';
  String get fileName =>
      '${isCreditNote ? 'CreditNote' : 'Invoice'}_$reference.pdf';
  String get receiptType => receiptTypeLabel(sale.rcptTyCd);
  String get paymentType => paymentTypeLabel(sale.pmtTyCd);
  String get issueDateLabel =>
      sale.salesDt.isNotEmpty ? formatStamp(sale.salesDt) : formatStamp(sale.regDt);
  String? get registeredLabel =>
      sale.regDt.isNotEmpty ? formatStamp(sale.regDt, time: true) : null;
  String? get submittedLabel => sale.sent
      ? (sale.sentDt.isNotEmpty
          ? formatStamp(sale.sentDt, time: true)
          : 'Submitted to VSDC')
      : null;
  String get vsdcStatusLabel =>
      sale.sent ? 'Submitted to VSDC' : 'Pending VSDC submission';
  String get vsdcStatusDetail {
    if (sale.sent) {
      final parts = <String>[];
      if (sale.rcptNo > 0) parts.add('Receipt #${sale.rcptNo}');
      parts.add(
        sale.sentDt.isNotEmpty
            ? 'Submitted ${formatStamp(sale.sentDt, time: true)}'
            : 'Submitted to RRA VSDC',
      );
      return parts.join(' · ');
    }
    if (sale.vsdcResultCd.isNotEmpty && sale.vsdcResultCd != '000') {
      return sale.vsdcResultMsg.trim().isNotEmpty
          ? 'VSDC rejected: ${sale.vsdcResultMsg.trim()}'
          : 'VSDC rejected (${sale.vsdcResultCd})';
    }
    return 'Not yet submitted to RRA VSDC';
  }
  bool get hasDiscounts => discountsTotal > 0;
  bool get hasCustomerAddress => customerAddress.isNotEmpty;
  bool get hasCustomerPhone => customerPhone.isNotEmpty;
  bool get hasCustomerEmail => customerEmail.isNotEmpty;
  bool get hasCompanyAddress => companyAddress.isNotEmpty;
  bool get hasCompanyPhone => companyPhone.isNotEmpty;
  bool get hasCompanyEmail => companyEmail.isNotEmpty;
  bool get hasCompanyWebsite => companyWebsite.isNotEmpty;

  static bool _looksLikeImage(Uint8List bytes) {
    if (bytes.length < 4) return false;
    final png = bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47;
    final jpeg = bytes[0] == 0xFF && bytes[1] == 0xD8;
    return png || jpeg;
  }

  static String _qrToken(String value) =>
      value.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

  static InvoiceDocument fromSale({
    required Sale sale,
    required DeviceSettings settings,
    Customer? customer,
    DateTime? generatedAt,
  }) {
    final generated = generatedAt ?? DateTime.now();
    final year =
        sale.salesDate?.year ?? parseStamp(sale.regDt)?.year ?? generated.year;
    final prefix = sale.isCreditNote ? 'CRN' : 'INV';
    final reference = '$prefix-$year-${sale.invcNo.toString().padLeft(6, '0')}';
    final lines = [
      for (final item in sale.items) InvoiceLine.fromSaleItem(item),
    ];
    final bucketValues = <({String code, double taxable, double vat})>[
      (code: 'A', taxable: sale.taxblAmtA, vat: sale.taxAmtA),
      (code: 'B', taxable: sale.taxblAmtB, vat: sale.taxAmtB),
      (code: 'C', taxable: sale.taxblAmtC, vat: sale.taxAmtC),
      (code: 'D', taxable: sale.taxblAmtD, vat: sale.taxAmtD),
    ];
    final buckets = <InvoiceTaxBucket>[
      for (final bucket in bucketValues)
        if (lines.any((line) => line.taxCode == bucket.code) ||
            bucket.taxable != 0 ||
            bucket.vat != 0)
          InvoiceTaxBucket(
            code: bucket.code,
            label: invoiceTaxLabel(bucket.code),
            taxableAmount: bucket.taxable,
            vatAmount: bucket.vat,
            lineCount: lines.where((line) => line.taxCode == bucket.code).length,
          ),
    ];
    final subtotal = TaxEngine.round2(sale.totTaxblAmt - sale.totTaxAmt);
    final vat = TaxEngine.round2(sale.totTaxAmt);
    final total = TaxEngine.round2(sale.totAmt);
    final discounts = TaxEngine.round2(
      lines.fold<double>(0, (sum, line) => sum + line.discountAmount),
    );
    final companyTin = settings.tin.trim();
    final branchId = settings.bhfId.trim();
    final companyName = settings.taxprNm.trim().isEmpty
        ? 'Taxpayer'
        : settings.taxprNm.trim();
    final customerTin = sale.custTin.trim();
    final payload = <String>[
      'EBM',
      '1',
      sale.isCreditNote ? 'CRN' : 'INV',
      reference,
      'invc=${sale.invcNo}',
      'tin=${_qrToken(companyTin)}',
      'bhf=${_qrToken(branchId)}',
      'date=${_qrToken(sale.salesDt)}',
      'total=${total.toStringAsFixed(2)}',
      'vat=${vat.toStringAsFixed(2)}',
      'cur=RWF',
      'status=${sale.sent ? 'SUBMITTED' : 'PENDING'}',
      if (sale.rcptNo > 0) 'rcpt=${sale.rcptNo}',
      if (sale.totRcptNo > 0) 'totRcpt=${sale.totRcptNo}',
      if (sale.intrlData.trim().isNotEmpty)
        'intrl=${_qrToken(sale.intrlData.trim())}',
      if (sale.rcptSign.trim().isNotEmpty)
        'sign=${_qrToken(sale.rcptSign.trim())}',
      if (sale.vsdcRcptPbctDate.trim().isNotEmpty)
        'pbct=${_qrToken(sale.vsdcRcptPbctDate.trim())}',
      if (sale.sdcId.trim().isNotEmpty) 'sdc=${_qrToken(sale.sdcId.trim())}',
      if (sale.mrcNo.trim().isNotEmpty) 'mrc=${_qrToken(sale.mrcNo.trim())}',
      if (sale.orgInvcNo > 0) 'orig=${sale.orgInvcNo}',
      if (sale.sent && sale.sentDt.isNotEmpty)
        'sent=${_qrToken(sale.sentDt)}',
      'custTin=${_qrToken(customerTin)}',
    ].join('|');
    final logo = settings.logoBytes;
    return InvoiceDocument(
      sale: sale,
      companyName: companyName,
      branchName: settings.bhfNm.trim(),
      branchId: branchId,
      companyTin: companyTin,
      companyAddress: settings.contactAdrs.trim(),
      companyPhone: settings.contactTel.trim(),
      companyEmail: settings.contactEmail.trim(),
      companyWebsite: settings.website.trim(),
      logoBytes: logo != null && _looksLikeImage(logo) ? logo : null,
      customerName: sale.custNm.trim().isEmpty
          ? 'Walk-in customer'
          : sale.custNm.trim(),
      customerTin: customerTin,
      customerBranchId: customer?.custBhfId.trim() ?? sale.custBhfId.trim(),
      customerAddress: customer?.adrs.trim() ?? '',
      customerPhone: customer?.telNo.trim() ?? '',
      customerEmail: customer?.email.trim() ?? '',
      reference: reference,
      lines: List.unmodifiable(lines),
      taxBuckets: List.unmodifiable(buckets),
      subtotalExVat: subtotal,
      vatTotal: vat,
      grandTotal: total,
      discountsTotal: discounts,
      qrPayload: payload,
    );
  }
}
