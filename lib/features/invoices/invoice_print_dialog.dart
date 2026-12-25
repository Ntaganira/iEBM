import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets/ui.dart';
import 'invoice_controls.dart';
import 'invoice_document.dart';
import 'invoice_paper_format.dart';
import 'invoice_pdf.dart';
import 'invoice_preferences.dart';

class InvoicePrintDialog extends StatefulWidget {
  const InvoicePrintDialog({
    super.key,
    required this.document,
    this.initialFormat,
    this.onFormatChanged,
  });

  final InvoiceDocument document;
  final InvoicePaperFormat? initialFormat;
  final ValueChanged<InvoicePaperFormat>? onFormatChanged;

  @override
  State<InvoicePrintDialog> createState() => _InvoicePrintDialogState();
}

class _InvoicePrintDialogState extends State<InvoicePrintDialog> {
  late InvoicePaperFormat _format;
  InvoicePreferences? _preferences;
  PrintingInfo? _info;
  List<Printer> _printers = const [];
  String _printerUrl = '';
  bool _loadingInfo = !kIsWeb;
  bool _infoUnavailable = false;
  bool _printing = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    _format = widget.initialFormat ?? InvoicePaperFormat.a4;
    _load();
  }

  Printer? get _selectedPrinter {
    if (_printerUrl.isEmpty) return null;
    for (final printer in _printers) {
      if (printer.url == _printerUrl) return printer;
    }
    return null;
  }

  bool get _printingUnsupported =>
      !kIsWeb && _info != null && !_info!.canPrint;

  Future<void> _load() async {
    InvoicePreferences? preferences;
    try {
      preferences = await InvoicePreferences.load();
    } catch (_) {
      preferences = null;
    }
    final initialFormat = widget.initialFormat;
    if (kIsWeb) {
      if (!mounted) return;
      setState(() {
        _preferences = preferences;
        if (initialFormat == null && preferences != null) {
          _format = preferences.format;
        }
        _loadingInfo = false;
      });
      return;
    }

    try {
      final info = await Printing.info();
      var printers = <Printer>[];
      if (info.canListPrinters && info.directPrint) {
        try {
          printers = (await Printing.listPrinters())
              .where((printer) => printer.isAvailable)
              .toList()
            ..sort((a, b) {
              if (a.isDefault != b.isDefault) return a.isDefault ? -1 : 1;
              return a.name.toLowerCase().compareTo(b.name.toLowerCase());
            });
        } catch (_) {
          printers = <Printer>[];
        }
      }
      final preferred = preferences?.printerUrl ?? '';
      final hasPreferred = printers.any((printer) => printer.url == preferred);
      if (!mounted) return;
      setState(() {
        _preferences = preferences;
        if (initialFormat == null && preferences != null) {
          _format = preferences.format;
        }
        _info = info;
        _printers = printers;
        _printerUrl = hasPreferred ? preferred : '';
        _loadingInfo = false;
        _infoUnavailable = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _preferences = preferences;
        if (initialFormat == null && preferences != null) {
          _format = preferences.format;
        }
        _loadingInfo = false;
        _infoUnavailable = true;
      });
    }
  }

  Future<void> _selectFormat(InvoicePaperFormat format) async {
    if (_printing || format == _format) return;
    setState(() {
      _format = format;
      _message = null;
    });
    widget.onFormatChanged?.call(format);
    final preferences = _preferences;
    if (preferences == null) return;
    try {
      await preferences.setFormat(format);
    } catch (error) {
      debugPrint('Could not save invoice format preference: $error');
    }
  }

  Future<void> _selectPrinter(String? url) async {
    if (_printing) return;
    final value = url ?? '';
    setState(() {
      _printerUrl = value;
      _message = null;
    });
    final preferences = _preferences;
    if (preferences == null) return;
    final printer = _selectedPrinter;
    try {
      await preferences.setPreferredPrinter(
        url: value,
        name: printer?.name ?? value,
      );
    } catch (error) {
      debugPrint('Could not save preferred printer: $error');
    }
  }

  Future<void> _print() async {
    if (_printing || _loadingInfo || _printingUnsupported) return;
    setState(() {
      _printing = true;
      _message = null;
      _messageIsError = false;
    });
    try {
      final printer = _selectedPrinter;
      final bool printed;
      final String message;
      if (!kIsWeb && printer != null && (_info?.directPrint ?? false)) {
        printed = await Printing.directPrintPdf(
          printer: printer,
          onLayout: (_) => InvoicePdfBuilder.build(widget.document, _format),
          name: widget.document.fileName,
          format: _format.printPageFormat,
          dynamicLayout: false,
          usePrinterSettings: false,
        );
        message = printed
            ? 'Print job sent to ${printer.name} in ${_format.label} format.'
            : 'Printing cancelled.';
      } else {
        printed = await Printing.layoutPdf(
          onLayout: (_) => InvoicePdfBuilder.build(widget.document, _format),
          name: widget.document.fileName,
          format: _format.printPageFormat,
          dynamicLayout: false,
        );
        message = printed
            ? (kIsWeb
                ? 'Print dialog opened in ${_format.label} format. Choose your printer in the browser to finish.'
                : 'Print job sent in ${_format.label} format.')
            : 'Printing cancelled.';
      }
      if (!mounted) return;
      setState(() {
        _printing = false;
        _message = message;
        _messageIsError = false;
      });
    } catch (error) {
      debugPrint('Invoice print failed: $error');
      if (!mounted) return;
      setState(() {
        _printing = false;
        _message =
            'The invoice could not be printed. Check that a printer is available, or download the PDF and print it from another app.';
        _messageIsError = true;
      });
    }
  }

  Widget _sectionLabel(String text) => Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.9,
          color: AppColors.muted,
        ),
      );

  Widget _printerSection() {
    if (_loadingInfo) {
      return const Row(
        children: [
          SizedBox(
            width: 17,
            height: 17,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: 10),
          Text(
            'Checking available printers...',
            style: TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
        ],
      );
    }
    if (kIsWeb) {
      return const InlineMessage(
        message:
            'On the web, printing opens your browser print dialog. Choose the printer, paper size and margins there; iEBM supplies the PDF in the selected format.',
        isError: false,
      );
    }
    if (_infoUnavailable) {
      return const InlineMessage(
        message:
            'Printer capabilities could not be detected. The system print dialog will let you choose a printer.',
        isError: false,
      );
    }
    final info = _info;
    if (info == null) {
      return const InlineMessage(
        message: 'The system print dialog will let you choose a printer.',
        isError: false,
      );
    }
    if (!info.canPrint) {
      return const InlineMessage(
        message:
            'Printing is not supported on this device. Download the PDF and print it from another app.',
      );
    }
    final canPickPreferred = info.directPrint && _printers.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (canPickPreferred) ...[
          LabeledField(
            label: 'Preferred printer',
            child: AppDropdown<String>(
              value: _printerUrl,
              items: dropdownOptions([
                (value: '', label: 'System print dialog (choose each time)'),
                for (final printer in _printers)
                  (
                    value: printer.url,
                    label: printer.isDefault
                        ? '${printer.name} (default)'
                        : printer.name,
                  ),
              ]),
              onChanged: (value) {
                if (!_printing) _selectPrinter(value);
              },
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _selectedPrinter == null
                ? 'The system print dialog lets you pick a printer and review settings before printing.'
                : 'Your preferred printer is saved for next time. Print sends the ${_format.label} PDF directly to it.',
            style: const TextStyle(
              fontSize: 12,
              height: 1.35,
              color: AppColors.muted,
            ),
          ),
        ] else
          const InlineMessage(
            message:
                'Direct printer selection is not available on this device. The system print dialog lets you choose a printer.',
            isError: false,
          ),
        if (_format.isThermal) ...[
          const SizedBox(height: 8),
          Text(
            'Select a thermal receipt printer for ${_format.label} paper, or adjust the paper size in the system print dialog.',
            style: const TextStyle(
              fontSize: 12,
              height: 1.35,
              color: AppColors.muted,
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final canPrint = !_loadingInfo && !_printing && !_printingUnsupported;
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DialogHeader(
                icon: Icons.print_outlined,
                title: 'Print ${widget.document.shortTitle.toLowerCase()}',
                subtitle:
                    '${widget.document.reference} · ${widget.document.fileName}',
                onClose: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _sectionLabel('Paper format'),
                      const SizedBox(height: 8),
                      InvoiceFormatSelector(
                        value: _format,
                        dense: true,
                        onChanged: _printing ? null : _selectFormat,
                      ),
                      const SizedBox(height: 7),
                      Text(
                        '${_format.description} · ${_format.isThermal ? 'continuous receipt layout' : 'full-page tax invoice'}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 18),
                      _sectionLabel('Printer'),
                      const SizedBox(height: 8),
                      _printerSection(),
                      if (_message != null) ...[
                        const SizedBox(height: 14),
                        InlineMessage(
                          message: _message!,
                          isError: _messageIsError,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton(
                    onPressed: _printing
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                  FilledButton.icon(
                    onPressed: canPrint ? _print : null,
                    icon: _printing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.print_rounded, size: 18),
                    label: Text(_printing ? 'Preparing...' : 'Print'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
