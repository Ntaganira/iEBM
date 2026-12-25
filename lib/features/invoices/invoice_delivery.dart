import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/utils/formatters.dart';
import 'invoice_document.dart';
import 'invoice_paper_format.dart';
import 'invoice_pdf.dart';
import 'invoice_save.dart';

export 'invoice_save_outcome.dart';

enum InvoiceShareTarget { whatsapp, email, moreApps }

class InvoiceDeliveryException implements Exception {
  const InvoiceDeliveryException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract final class InvoiceDelivery {
  static const String copyLinkUnavailable =
      'Copy link is not available in offline mode. Invoice PDFs are generated on this device and never uploaded.';

  static Future<InvoiceSaveOutcome> download(
    InvoiceDocument doc,
    InvoicePaperFormat format,
  ) async {
    final bytes = await InvoicePdfBuilder.build(doc, format);
    return saveInvoicePdf(bytes, doc.fileName);
  }

  static Future<bool> openSaved(InvoiceSaveOutcome outcome) =>
      openSavedInvoice(outcome.path);

  static Future<String> share({
    required InvoiceDocument doc,
    required InvoicePaperFormat format,
    required InvoiceShareTarget target,
    Rect? sharePositionOrigin,
  }) async {
    final bytes = await InvoicePdfBuilder.build(doc, format);
    final isWalkIn = doc.customerName.toLowerCase().contains('walk-in');
    final greeting = isWalkIn ? 'Hello' : 'Hello ${doc.customerName}';
    final subject = '${doc.shortTitle} ${doc.reference} from ${doc.companyName}';
    final body =
        '$greeting,\n\nPlease find attached ${doc.shortTitle.toLowerCase()} ${doc.reference} dated ${doc.issueDateLabel} for ${formatMoney(doc.grandTotal)}.\n\nRegards,\n${doc.companyName}';
    final whatsappMessage =
        '$greeting, please find attached ${doc.shortTitle.toLowerCase()} ${doc.reference} dated ${doc.issueDateLabel} for ${formatMoney(doc.grandTotal)} from ${doc.companyName}.';
    switch (target) {
      case InvoiceShareTarget.whatsapp:
        return _shareWhatsApp(
          doc: doc,
          bytes: bytes,
          message: whatsappMessage,
          origin: sharePositionOrigin,
        );
      case InvoiceShareTarget.email:
        return _shareEmail(
          doc: doc,
          bytes: bytes,
          subject: subject,
          body: body,
          origin: sharePositionOrigin,
        );
      case InvoiceShareTarget.moreApps:
        return _shareMore(
          doc: doc,
          bytes: bytes,
          subject: subject,
          message: body,
          origin: sharePositionOrigin,
        );
    }
  }

  static XFile _file(InvoiceDocument doc, Uint8List bytes) => XFile.fromData(
        bytes,
        mimeType: 'application/pdf',
        name: doc.fileName,
      );

  static Future<ShareResult> _shareWithPlus({
    required InvoiceDocument doc,
    required Uint8List bytes,
    required String text,
    String? subject,
    Rect? origin,
  }) {
    return SharePlus.instance.share(
      ShareParams(
        files: [_file(doc, bytes)],
        fileNameOverrides: [doc.fileName],
        text: text,
        subject: subject,
        title: doc.shortTitle,
        sharePositionOrigin: origin,
        downloadFallbackEnabled: false,
        mailToFallbackEnabled: false,
      ),
    );
  }

  static Future<String> _shareWhatsApp({
    required InvoiceDocument doc,
    required Uint8List bytes,
    required String message,
    Rect? origin,
  }) async {
    try {
      final result = await _shareWithPlus(
        doc: doc,
        bytes: bytes,
        text: message,
        origin: origin,
      );
      if (result.status == ShareResultStatus.dismissed) {
        return 'Sharing cancelled.';
      }
      return 'Share sheet closed. If you chose WhatsApp, the PDF was attached.';
    } catch (_) {
      final saved = await saveInvoicePdf(bytes, doc.fileName);
      final fallbackMessage =
          '$message\n\nAttachment: ${doc.fileName} was downloaded by iEBM. Please attach it before sending.';
      final uri = Uri.https('wa.me', '/', {'text': fallbackMessage});
      final opened = await _launch(uri);
      if (opened) {
        return 'PDF downloaded as ${saved.fileName}. Attach it in WhatsApp before sending.';
      }
      return 'PDF downloaded as ${saved.fileName}. Open WhatsApp and attach it before sending.';
    }
  }

  static Future<String> _shareEmail({
    required InvoiceDocument doc,
    required Uint8List bytes,
    required String subject,
    required String body,
    Rect? origin,
  }) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final opened = await Printing.sharePdf(
          bytes: bytes,
          filename: doc.fileName,
          bounds: origin,
          subject: subject,
          body: body,
          emails: doc.hasCustomerEmail ? [doc.customerEmail] : null,
        );
        if (opened) {
          return 'Email share sheet opened with the PDF attached. Choose your email app to send.';
        }
        return 'Sharing cancelled.';
      } catch (_) {
        debugPrint('Native email share unavailable; using fallback.');
      }
    }
    try {
      final result = await _shareWithPlus(
        doc: doc,
        bytes: bytes,
        text: body,
        subject: subject,
        origin: origin,
      );
      if (result.status == ShareResultStatus.dismissed) {
        return 'Sharing cancelled.';
      }
      return 'Share sheet closed. If you chose an email app, the PDF and message were attached.';
    } catch (_) {
      final saved = await saveInvoicePdf(bytes, doc.fileName);
      final fallbackBody =
          '$body\n\nAttachment: ${doc.fileName} was downloaded by iEBM. Please attach it before sending.';
      final query =
          'subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(fallbackBody)}';
      final uri = Uri(
        scheme: 'mailto',
        path: doc.hasCustomerEmail ? doc.customerEmail : '',
        query: query,
      );
      final opened = await _launch(uri);
      if (opened) {
        return 'PDF downloaded as ${saved.fileName}. Complete the email draft and attach the PDF before sending.';
      }
      final recipient = doc.hasCustomerEmail
          ? ' to ${doc.customerEmail}'
          : '';
      return 'PDF downloaded as ${saved.fileName}. Open your email app and attach it$recipient.';
    }
  }

  static Future<String> _shareMore({
    required InvoiceDocument doc,
    required Uint8List bytes,
    required String subject,
    required String message,
    Rect? origin,
  }) async {
    try {
      final result = await _shareWithPlus(
        doc: doc,
        bytes: bytes,
        text: message,
        subject: subject,
        origin: origin,
      );
      if (result.status == ShareResultStatus.dismissed) {
        return 'Sharing cancelled.';
      }
      return 'Share sheet closed. ${doc.fileName} was included when supported.';
    } catch (_) {
      final saved = await saveInvoicePdf(bytes, doc.fileName);
      return 'Direct sharing is unavailable on this device. PDF downloaded as ${saved.fileName}.';
    }
  }

  static Future<bool> _launch(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.platformDefault);
    } catch (_) {
      return false;
    }
  }
}
