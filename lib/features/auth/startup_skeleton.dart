import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets/skeleton.dart';

class StartupSkeleton extends StatelessWidget {
  const StartupSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const ValueKey('startup-skeleton'),
      backgroundColor: const Color(0xFFF5F7FA),
      body: Semantics(
        label: 'Loading iEBM',
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 980;
            if (wide) {
              return Row(
                children: [
                  const Expanded(flex: 10, child: _StartupBrand()),
                  Expanded(
                    flex: 11,
                    child: Column(
                      children: [
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, inner) => SingleChildScrollView(
                              padding: const EdgeInsets.all(32),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: inner.maxHeight - 64,
                                ),
                                child: const Center(
                                  child: _StartupFormSkeleton(),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.only(bottom: 24),
                          child: Text(
                            'Smart Invoice Client - Rwanda Revenue Authority',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }
            return SingleChildScrollView(
              child: Column(
                children: [
                  const SizedBox(
                    height: 230,
                    child: _StartupBrand(compact: true),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 24, 20, 24),
                    child: Center(child: _StartupFormSkeleton(dense: true)),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(bottom: 24),
                    child: Text(
                      'Smart Invoice Client - Rwanda Revenue Authority',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _StartupBrand extends StatelessWidget {
  const _StartupBrand({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final logo = Container(
      width: compact ? 104 : 200,
      height: compact ? 59 : 112,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(compact ? 12 : 16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Image.asset(
        'assets/branding/logo_2030.png',
        fit: BoxFit.cover,
        filterQuality: FilterQuality.high,
        semanticLabel: 'Curuza Smart Invoice',
      ),
    );

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF051730), AppColors.navy, Color(0xFF1A3D6E)],
          stops: [0, 0.55, 1],
        ),
      ),
      padding: EdgeInsets.all(compact ? 24 : 48),
      child: compact
          ? Row(
              children: [
                logo,
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Smart Invoice',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      Text(
                        'Client',
                        style: TextStyle(
                          color: AppColors.goldBright,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                logo,
                const Spacer(flex: 4),
                const Text(
                  'Smart Invoice',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 54,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.2,
                    height: 1.05,
                  ),
                ),
                const Text(
                  'Client',
                  style: TextStyle(
                    color: AppColors.goldBright,
                    fontSize: 54,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.2,
                    height: 1.08,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Tax-compliant invoicing for Rwandan businesses. '
                  'Issue EBM receipts, keep your stock aligned and stay '
                  'ready for VSDC submission.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.72),
                    fontSize: 15,
                    height: 1.65,
                  ),
                ),
                const Spacer(flex: 6),
                Row(
                  children: [
                    Icon(
                      Icons.sync_rounded,
                      size: 18,
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Preparing your workspace...',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.86),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

class _StartupFormSkeleton extends StatelessWidget {
  const _StartupFormSkeleton({this.dense = false});

  final bool dense;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 500),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: EdgeInsets.all(dense ? 24 : 36),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x120B295B),
                  blurRadius: 40,
                  offset: Offset(0, 16),
                ),
              ],
            ),
            child: Shimmer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SkeletonLine(width: 196, height: 28, radius: 8),
                  const SizedBox(height: 10),
                  const SkeletonLine(width: 272, height: 13),
                  const SizedBox(height: 28),
                  const _FieldSkeleton(),
                  const SizedBox(height: 16),
                  const _FieldSkeleton(),
                  const SizedBox(height: 16),
                  const _FieldSkeleton(),
                  const SizedBox(height: 26),
                  const Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: SkeletonBox(height: 46, radius: 10),
                      ),
                      SizedBox(width: 10),
                      Expanded(child: SkeletonBox(height: 46, radius: 10)),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Center(child: SkeletonLine(width: 128, height: 11)),
                ],
              ),
            ),
          ),
          if (dense) ...[
            const SizedBox(height: 16),
            const Text(
              'Preparing your workspace...',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FieldSkeleton extends StatelessWidget {
  const _FieldSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SkeletonLine(width: 64, height: 10),
        SizedBox(height: 8),
        SkeletonBox(height: 48, radius: 10),
      ],
    );
  }
}

class StartupErrorView extends StatelessWidget {
  const StartupErrorView({
    super.key,
    required this.error,
    required this.onRetry,
  });

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x120B295B),
                    blurRadius: 32,
                    offset: Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: AppColors.dangerBg,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.error_outline_rounded,
                      size: 28,
                      color: AppColors.danger,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Could not start iEBM',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'The local workspace could not be loaded. Your data has not been changed.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: AppColors.muted,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '$error',
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Try Again'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
