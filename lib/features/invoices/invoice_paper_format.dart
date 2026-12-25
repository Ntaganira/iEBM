import 'package:pdf/pdf.dart';

enum InvoicePaperFormat {
  a4(
    label: 'A4',
    description: 'A4 portrait',
    previewWidth: 794,
    rollWidthMm: 210,
  ),
  thermal80(
    label: '80 mm',
    description: '80 mm thermal roll',
    previewWidth: 360,
    rollWidthMm: 80,
  ),
  thermal58(
    label: '58 mm',
    description: '58 mm thermal roll',
    previewWidth: 268,
    rollWidthMm: 58,
  );

  const InvoicePaperFormat({
    required this.label,
    required this.description,
    required this.previewWidth,
    required this.rollWidthMm,
  });

  final String label;
  final String description;
  final double previewWidth;
  final double rollWidthMm;

  bool get isThermal => this != InvoicePaperFormat.a4;

  PdfPageFormat get pdfPageFormat => switch (this) {
        InvoicePaperFormat.a4 => PdfPageFormat.a4,
        InvoicePaperFormat.thermal80 => PdfPageFormat(
            rollWidthMm * PdfPageFormat.mm,
            double.infinity,
            marginAll: 4 * PdfPageFormat.mm,
          ),
        InvoicePaperFormat.thermal58 => PdfPageFormat(
            rollWidthMm * PdfPageFormat.mm,
            double.infinity,
            marginAll: 3.5 * PdfPageFormat.mm,
          ),
      };

  PdfPageFormat get printPageFormat => switch (this) {
        InvoicePaperFormat.a4 => PdfPageFormat.a4,
        InvoicePaperFormat.thermal80 => PdfPageFormat(
            rollWidthMm * PdfPageFormat.mm,
            297 * PdfPageFormat.mm,
          ),
        InvoicePaperFormat.thermal58 => PdfPageFormat(
            rollWidthMm * PdfPageFormat.mm,
            297 * PdfPageFormat.mm,
          ),
      };
}
