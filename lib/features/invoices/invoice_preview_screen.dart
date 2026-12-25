import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';
import 'invoice_controls.dart';
import 'invoice_delivery.dart';
import 'invoice_document.dart';
import 'invoice_paper_format.dart';
import 'invoice_preferences.dart';
import 'invoice_preview.dart';
import 'invoice_print_dialog.dart';
import 'invoice_share_dialog.dart';

Future<void> openInvoicePreview(
  BuildContext context,
  Sale sale, {
  InvoicePaperFormat? initialFormat,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.58),
    builder: (_) => InvoicePreviewScreen(
      sale: sale,
      initialFormat: initialFormat,
    ),
  );
}

final _headerOutlinedStyle = OutlinedButton.styleFrom(
  minimumSize: const Size(0, 40),
  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
);

final _headerFilledStyle = FilledButton.styleFrom(
  minimumSize: const Size(0, 40),
  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
);

class InvoicePreviewScreen extends StatefulWidget {
  const InvoicePreviewScreen({
    super.key,
    required this.sale,
    this.initialFormat,
  });

  final Sale sale;
  final InvoicePaperFormat? initialFormat;

  @override
  State<InvoicePreviewScreen> createState() => _InvoicePreviewScreenState();
}

class _InvoicePreviewScreenState extends State<InvoicePreviewScreen> {
  late InvoicePaperFormat _format;
  InvoicePreferences? _preferences;
  bool _downloading = false;

  @override
  void initState() {
    super.initState();
    _format = widget.initialFormat ?? InvoicePaperFormat.a4;
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    InvoicePreferences? preferences;
    try {
      preferences = await InvoicePreferences.load();
    } catch (error) {
      debugPrint('Could not load invoice preferences: $error');
    }
    if (!mounted) return;
    final initialFormat = widget.initialFormat;
    setState(() {
      _preferences = preferences;
      if (initialFormat == null && preferences != null) {
        _format = preferences.format;
      }
    });
  }

  InvoiceDocument _document() {
    final store = StoreScope.of(context);
    return InvoiceDocument.fromSale(
      sale: widget.sale,
      settings: store.settings,
      customer: store.customerForSale(widget.sale),
    );
  }

  Future<void> _applyFormat(InvoicePaperFormat format) async {
    if (format == _format) return;
    setState(() => _format = format);
    final preferences = _preferences;
    if (preferences == null) return;
    try {
      await preferences.setFormat(format);
    } catch (error) {
      debugPrint('Could not save invoice format preference: $error');
    }
  }

  void _applyFormatFromDialog(InvoicePaperFormat format) {
    if (!mounted || format == _format) return;
    setState(() => _format = format);
  }

  void _showSnack(
    String message, {
    bool isError = false,
    SnackBarAction? action,
  }) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: isError ? AppColors.danger : AppColors.navy,
          content: Text(message),
          action: action,
        ),
      );
  }

  Future<void> _openOutcome(InvoiceSaveOutcome outcome) async {
    final opened = await InvoiceDelivery.openSaved(outcome);
    if (!mounted || opened) return;
    _showSnack(
      'Could not open ${outcome.fileName}. Open it from your downloads or files app.',
      isError: true,
    );
  }

  Future<void> _download() async {
    if (_downloading) return;
    final doc = _document();
    setState(() => _downloading = true);
    try {
      final outcome = await InvoiceDelivery.download(doc, _format);
      if (!mounted) return;
      setState(() => _downloading = false);
      _showSnack(
        outcome.hasLocalPath
            ? 'Saved ${outcome.fileName}.'
            : 'Downloaded ${outcome.fileName}.',
        action: outcome.hasLocalPath
            ? SnackBarAction(
                label: 'Open',
                textColor: Colors.white,
                onPressed: () => _openOutcome(outcome),
              )
            : null,
      );
    } catch (error) {
      debugPrint('Invoice download failed: $error');
      if (!mounted) return;
      setState(() => _downloading = false);
      _showSnack(
        'The invoice PDF could not be downloaded. Please try again.',
        isError: true,
      );
    }
  }

  Future<void> _share() async {
    final doc = _document();
    await showDialog<void>(
      context: context,
      builder: (_) => InvoiceShareDialog(document: doc, format: _format),
    );
  }

  Future<void> _print() async {
    final doc = _document();
    await showDialog<void>(
      context: context,
      builder: (_) => InvoicePrintDialog(
        document: doc,
        initialFormat: _format,
        onFormatChanged: _applyFormatFromDialog,
      ),
    );
  }

  Widget _downloadButton() {
    return OutlinedButton.icon(
      style: _headerOutlinedStyle,
      onPressed: _downloading ? null : _download,
      icon: _downloading
          ? const SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.download_rounded, size: 17),
      label: Text(_downloading ? 'Preparing...' : 'Download PDF'),
    );
  }

  Widget _shareButton() {
    return OutlinedButton.icon(
      style: _headerOutlinedStyle,
      onPressed: _share,
      icon: const Icon(Icons.ios_share_rounded, size: 16),
      label: const Text('Share'),
    );
  }

  Widget _printButton() {
    return FilledButton.icon(
      style: _headerFilledStyle,
      onPressed: _print,
      icon: const Icon(Icons.print_rounded, size: 17),
      label: const Text('Print'),
    );
  }

  Widget _buildHeader(InvoiceDocument doc, bool compact) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      padding: EdgeInsets.fromLTRB(
        compact ? 14 : 20,
        compact ? 12 : 16,
        compact ? 10 : 14,
        compact ? 10 : 14,
      ),
      child: DialogHeader(
        icon: Icons.receipt_long_rounded,
        title: '${doc.shortTitle} Preview',
        subtitle:
            '${doc.reference} · ${formatMoney(doc.grandTotal)} · ${doc.vsdcStatusLabel}',
        onClose: () => Navigator.of(context).maybePop(),
      ),
    );
  }

  List<Widget> _actionButtons() => [
        _downloadButton(),
        const SizedBox(width: 8),
        _shareButton(),
        const SizedBox(width: 8),
        _printButton(),
      ];

  Widget _buildFormatBar(bool compact) {
    final description =
        '${_format.description} · ${_format.isThermal ? 'Thermal receipt' : 'Full-page invoice'}';
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      padding: EdgeInsets.fromLTRB(
        compact ? 12 : 20,
        8,
        compact ? 12 : 20,
        compact ? 6 : 8,
      ),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: InvoiceFormatSelector(
                    value: _format,
                    dense: true,
                    onChanged: _applyFormat,
                  ),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: _actionButtons()),
                ),
              ],
            )
          : Row(
              children: [
                InvoiceFormatSelector(
                  value: _format,
                  dense: true,
                  onChanged: _applyFormat,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.muted,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                ..._actionButtons(),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final doc = _document();
    final media = MediaQuery.of(context);
    final compact = media.size.width < 760;
    final inset = compact ? 8.0 : 20.0;
    final availableWidth =
        media.size.width - media.padding.horizontal - inset * 2;
    final availableHeight =
        media.size.height - media.padding.vertical - inset * 2;
    return Dialog(
      insetPadding: EdgeInsets.all(inset),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: math.min(1360, availableWidth),
        height: availableHeight,
        child: Column(
          children: [
            _buildHeader(doc, compact),
            _buildFormatBar(compact),
            Expanded(
              child: _InvoicePreviewCanvas(
                key: ValueKey(widget.sale.invcNo),
                document: doc,
                format: _format,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InvoicePreviewCanvas extends StatefulWidget {
  const _InvoicePreviewCanvas({
    super.key,
    required this.document,
    required this.format,
  });

  final InvoiceDocument document;
  final InvoicePaperFormat format;

  @override
  State<_InvoicePreviewCanvas> createState() => _InvoicePreviewCanvasState();
}

class _InvoicePreviewCanvasState extends State<_InvoicePreviewCanvas> {
  static const _minZoom = 0.5;
  static const _maxZoom = 4.0;
  static const _wheelStep = 1.12;
  static const _buttonStep = 1.2;
  static const _horizontalPadding = 28.0;
  static const _verticalPadding = 20.0;
  static const _canvasBackground = Color(0xFFE4E9F2);

  final ScrollController _verticalController = ScrollController();
  final ScrollController _horizontalController = ScrollController();
  double _zoom = 1.0;

  @override
  void didUpdateWidget(covariant _InvoicePreviewCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.format != widget.format) {
      _zoom = 1.0;
      WidgetsBinding.instance.addPostFrameCallback((_) => _resetScroll());
    }
  }

  @override
  void dispose() {
    _verticalController.dispose();
    _horizontalController.dispose();
    super.dispose();
  }

  void _resetScroll() {
    if (!mounted) return;
    if (_verticalController.hasClients) {
      _verticalController.jumpTo(0);
    }
    if (_horizontalController.hasClients) {
      _horizontalController.jumpTo(0);
    }
  }

  void _setZoom(double value) {
    final next = value.clamp(_minZoom, _maxZoom).toDouble();
    if ((next - _zoom).abs() < 0.001) return;
    setState(() => _zoom = next);
  }

  void _zoomBy(double factor) => _setZoom(_zoom * factor);

  void _fitToWidth() {
    setState(() => _zoom = 1.0);
    WidgetsBinding.instance.addPostFrameCallback((_) => _resetScroll());
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final pressed = HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (!pressed || event.scrollDelta.dy == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (resolved) {
      final scroll = resolved as PointerScrollEvent;
      if (scroll.scrollDelta.dy == 0) return;
      _zoomBy(scroll.scrollDelta.dy < 0 ? _wheelStep : 1 / _wheelStep);
    });
  }

  Widget _zoomBar() {
    return Material(
      elevation: 3,
      color: Colors.white,
      shadowColor: Colors.black.withValues(alpha: 0.18),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Zoom out',
              onPressed: _zoom > _minZoom + 0.001
                  ? () => _zoomBy(1 / _buttonStep)
                  : null,
              icon: const Icon(Icons.remove_rounded, size: 18),
              constraints: const BoxConstraints.tightFor(width: 34, height: 34),
              padding: EdgeInsets.zero,
            ),
            SizedBox(
              width: 44,
              child: Text(
                '${(_zoom * 100).round()}%',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navy,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Zoom in',
              onPressed: _zoom < _maxZoom - 0.001
                  ? () => _zoomBy(_buttonStep)
                  : null,
              icon: const Icon(Icons.add_rounded, size: 18),
              constraints: const BoxConstraints.tightFor(width: 34, height: 34),
              padding: EdgeInsets.zero,
            ),
            Container(
              width: 1,
              height: 18,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              color: AppColors.border,
            ),
            IconButton(
              tooltip: 'Fit to width',
              onPressed: _fitToWidth,
              icon: const Icon(Icons.fit_screen_outlined, size: 17),
              constraints: const BoxConstraints.tightFor(width: 34, height: 34),
              padding: EdgeInsets.zero,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scrollBehavior = ScrollConfiguration.of(context).copyWith(
      dragDevices: {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
      },
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportWidth = constraints.maxWidth;
        final baseWidth = widget.format.previewWidth.toDouble();
        final available = math.max(1.0, viewportWidth - _horizontalPadding * 2);
        final fitScale = math.min(1.0, available / baseWidth);
        final scaledWidth = baseWidth * fitScale * _zoom;
        final contentWidth = math.max(
          viewportWidth,
          scaledWidth + _horizontalPadding * 2,
        );
        return Stack(
          children: [
            Positioned.fill(
              child: ColoredBox(
                color: _canvasBackground,
                child: ScrollConfiguration(
                  behavior: scrollBehavior,
                  child: Scrollbar(
                    controller: _verticalController,
                    child: SingleChildScrollView(
                      controller: _verticalController,
                      primary: false,
                      child: SingleChildScrollView(
                        controller: _horizontalController,
                        scrollDirection: Axis.horizontal,
                        primary: false,
                        child: SizedBox(
                          width: contentWidth,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: _horizontalPadding,
                              vertical: _verticalPadding,
                            ),
                            child: Center(
                              child: SizedBox(
                                width: scaledWidth,
                                child: Listener(
                                  onPointerSignal: _handlePointerSignal,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.18,
                                          ),
                                          blurRadius: 24,
                                          offset: const Offset(0, 9),
                                        ),
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.08,
                                          ),
                                          blurRadius: 4,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.fitWidth,
                                      alignment: Alignment.topLeft,
                                      child: SizedBox(
                                        width: baseWidth,
                                        child: InvoicePaperPreview(
                                          document: widget.document,
                                          format: widget.format,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(right: 12, bottom: 12, child: _zoomBar()),
          ],
        );
      },
    );
  }
}
