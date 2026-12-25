import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets/ui.dart';
import 'invoice_delivery.dart';
import 'invoice_document.dart';
import 'invoice_paper_format.dart';

class InvoiceShareDialog extends StatefulWidget {
  const InvoiceShareDialog({
    super.key,
    required this.document,
    required this.format,
  });

  final InvoiceDocument document;
  final InvoicePaperFormat format;

  @override
  State<InvoiceShareDialog> createState() => _InvoiceShareDialogState();
}

class _InvoiceShareDialogState extends State<InvoiceShareDialog> {
  InvoiceShareTarget? _busy;
  String? _message;
  bool _isError = false;

  Rect? _originOf(BuildContext tileContext) {
    final box = tileContext.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    final offset = box.localToGlobal(Offset.zero);
    return Rect.fromLTWH(offset.dx, offset.dy, box.size.width, box.size.height);
  }

  Future<void> _share(InvoiceShareTarget target, Rect? origin) async {
    if (_busy != null) return;
    setState(() {
      _busy = target;
      _message = null;
      _isError = false;
    });
    try {
      final message = await InvoiceDelivery.share(
        doc: widget.document,
        format: widget.format,
        target: target,
        sharePositionOrigin: origin,
      );
      if (!mounted) return;
      setState(() {
        _busy = null;
        _message = message;
        _isError = false;
      });
    } catch (error) {
      debugPrint('Invoice share failed: $error');
      if (!mounted) return;
      setState(() {
        _busy = null;
        _message =
            'The invoice could not be shared. Try again, or download the PDF and attach it manually.';
        _isError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _busy != null;
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DialogHeader(
                icon: Icons.ios_share_rounded,
                title: 'Share ${widget.document.shortTitle.toLowerCase()}',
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
                      const InlineMessage(
                        message:
                            'Offline mode: this PDF is generated on this device and is never uploaded. Sharing uses the apps installed on this device.',
                        isError: false,
                      ),
                      const SizedBox(height: 12),
                      _ShareOptionTile(
                        icon: Icons.forum_rounded,
                        iconColor: const Color(0xFF128C4A),
                        iconBackground: const Color(0xFFE6F6ED),
                        title: 'WhatsApp',
                        subtitle:
                            'Open the share sheet and attach the PDF to a WhatsApp chat when supported.',
                        busy: _busy == InvoiceShareTarget.whatsapp,
                        onTap: busy
                            ? null
                            : (tileContext) => _share(
                                  InvoiceShareTarget.whatsapp,
                                  _originOf(tileContext),
                                ),
                      ),
                      const SizedBox(height: 8),
                      _ShareOptionTile(
                        icon: Icons.email_outlined,
                        iconColor: AppColors.info,
                        iconBackground: AppColors.infoBg,
                        title: 'Email',
                        subtitle: widget.document.hasCustomerEmail
                            ? 'Start a message to ${widget.document.customerEmail} with the PDF attached when supported.'
                            : 'Start an email with the invoice details and PDF attached when supported.',
                        busy: _busy == InvoiceShareTarget.email,
                        onTap: busy
                            ? null
                            : (tileContext) => _share(
                                  InvoiceShareTarget.email,
                                  _originOf(tileContext),
                                ),
                      ),
                      const SizedBox(height: 8),
                      _ShareOptionTile(
                        icon: Icons.apps_rounded,
                        iconColor: AppColors.navy,
                        iconBackground: AppColors.surfaceTint,
                        title: 'More apps',
                        subtitle:
                            'Use any app on this device through the system share sheet.',
                        busy: _busy == InvoiceShareTarget.moreApps,
                        onTap: busy
                            ? null
                            : (tileContext) => _share(
                                  InvoiceShareTarget.moreApps,
                                  _originOf(tileContext),
                                ),
                      ),
                      const SizedBox(height: 8),
                      _ShareOptionTile(
                        icon: Icons.link_off_rounded,
                        iconColor: AppColors.muted,
                        iconBackground: AppColors.surfaceTint,
                        title: 'Copy link',
                        subtitle: InvoiceDelivery.copyLinkUnavailable,
                        enabled: false,
                      ),
                      if (_message != null) ...[
                        const SizedBox(height: 12),
                        InlineMessage(
                          message: _message!,
                          isError: _isError,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Done'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShareOptionTile extends StatelessWidget {
  const _ShareOptionTile({
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    required this.subtitle,
    this.busy = false,
    this.enabled = true,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String subtitle;
  final bool busy;
  final bool enabled;
  final void Function(BuildContext tileContext)? onTap;

  @override
  Widget build(BuildContext context) {
    final active = enabled && onTap != null;
    return Material(
      color: active ? Colors.white : AppColors.surfaceTint,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.border),
      ),
      child: Builder(
        builder: (tileContext) => InkWell(
          onTap: active ? () => onTap!(tileContext) : null,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: iconBackground,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 19, color: iconColor),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: active ? AppColors.text : AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 11.8,
                          height: 1.35,
                          color: active
                              ? AppColors.muted
                              : AppColors.muted.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (busy)
                  const SizedBox(
                    width: 19,
                    height: 19,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else if (active)
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 21,
                    color: AppColors.muted,
                  )
                else
                  const Icon(
                    Icons.lock_outline_rounded,
                    size: 17,
                    color: AppColors.muted,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
