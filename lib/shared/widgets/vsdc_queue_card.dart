import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../data/store_scope.dart';
import '../../data/vsdc/vsdc_client.dart';
import 'ui.dart';

class VsdcQueueCard extends StatefulWidget {
  const VsdcQueueCard({super.key});

  @override
  State<VsdcQueueCard> createState() => _VsdcQueueCardState();
}

class _VsdcQueueCardState extends State<VsdcQueueCard> {
  bool _busy = false;

  Future<void> _sync() async {
    if (_busy) return;
    final store = StoreScope.of(context);
    if (store.isVsdcSyncing) return;
    setState(() => _busy = true);
    VsdcSyncSummary? summary;
    String? failure;
    try {
      summary = await store.syncPendingVsdc();
    } catch (error) {
      failure = 'VSDC sync failed: $error';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (failure != null) {
      showAppSnack(context, failure);
      return;
    }
    final result = summary!;
    final error = store.vsdcLastError;
    final String message;
    if (result.attempted == 0) {
      message = 'No receipts are waiting for VSDC submission.';
    } else if (result.failed == 0) {
      message = 'Submitted ${result.submitted} receipt(s) to RRA VSDC.';
    } else if (result.submitted > 0) {
      message = error == null
          ? 'Submitted ${result.submitted} receipt(s); ${result.failed} failed.'
          : 'Submitted ${result.submitted} receipt(s); ${result.failed} failed: $error';
    } else {
      message = error == null
          ? 'VSDC sync failed for ${result.failed} receipt(s).'
          : 'VSDC sync failed: $error';
    }
    showAppSnack(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final demo = store.settings.demoMode;
    final pending = store.pendingVsdcCount;
    final failed = store.failedVsdcCount;
    final busy = _busy || store.isVsdcSyncing;
    final configMissing = !demo &&
        (store.settings.serverUrl.trim().isEmpty ||
            store.settings.tin.trim().isEmpty ||
            store.settings.cmcKey.trim().isEmpty);
    final lastError = store.vsdcLastError;
    final accent = pending == 0 && failed == 0
        ? AppColors.success
        : failed > 0
            ? AppColors.danger
            : AppColors.warning;
    final background = pending == 0 && failed == 0
        ? AppColors.successBg
        : failed > 0
            ? AppColors.dangerBg
            : AppColors.warningBg;
    final summary = busy
        ? 'Sending queued receipts to VSDC…'
        : pending == 0 && failed == 0
            ? 'All receipts are submitted to VSDC.'
            : failed > 0
                ? '$pending receipt(s) awaiting VSDC — $failed need attention.'
                : '$pending receipt(s) awaiting VSDC submission.';

    final titleBlock = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(11),
          ),
          child: busy
              ? Padding(
                  padding: const EdgeInsets.all(10),
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: accent,
                  ),
                )
              : Icon(
                  pending == 0 && failed == 0
                      ? Icons.cloud_done_outlined
                      : Icons.cloud_upload_outlined,
                  size: 20,
                  color: accent,
                ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'VSDC submission queue',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                  letterSpacing: -0.1,
                ),
              ),
              const SizedBox(height: 5),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  PillBadge(
                    label: demo ? 'Demo mode' : 'Live VSDC',
                    tone: demo ? PillTone.warning : PillTone.info,
                    dense: true,
                  ),
                  if (pending > 0)
                    PillBadge(
                      label: '$pending awaiting',
                      tone: PillTone.warning,
                      dense: true,
                    ),
                  if (failed > 0)
                    PillBadge(
                      label: '$failed failed',
                      tone: PillTone.danger,
                      dense: true,
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );

    final syncButton = FilledButton.icon(
      onPressed: busy ? null : _sync,
      icon: busy
          ? const SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.sync_rounded, size: 17),
      label: Text(busy ? 'Syncing…' : 'Sync Now'),
    );

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 520) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    titleBlock,
                    const SizedBox(height: 12),
                    Align(alignment: Alignment.centerRight, child: syncButton),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: titleBlock),
                  const SizedBox(width: 12),
                  syncButton,
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Text(
            summary,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
              height: 1.35,
            ),
          ),
          if (demo) ...[
            const SizedBox(height: 5),
            const Text(
              'Demo mode simulates accepted VSDC receipts locally. Turn it off in Settings to send live requests.',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.muted,
                height: 1.35,
              ),
            ),
          ],
          if (configMissing) ...[
            const SizedBox(height: 10),
            const InlineMessage(
              message:
                  'Add the VSDC server URL, TIN and CMC key in Settings before live submission.',
              isError: false,
            ),
          ],
          if (!busy && failed > 0 && lastError != null && lastError.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            InlineMessage(message: 'VSDC: ${lastError.trim()}'),
          ],
        ],
      ),
    );
  }
}
