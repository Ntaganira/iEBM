import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../data/store_scope.dart';
import '../../shared/widgets/ui.dart';

/// Smart Invoice Client login screen (mockup page 1) with RRA branding.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController _userIdController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _tinController = TextEditingController();
  bool _obscure = true;
  bool _tinInitialised = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_tinInitialised) {
      _tinController.text = StoreScope.of(context).settings.tin;
      _tinInitialised = true;
    }
  }

  @override
  void dispose() {
    _userIdController.dispose();
    _passwordController.dispose();
    _tinController.dispose();
    super.dispose();
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    final error = StoreScope.of(context).login(
      _userIdController.text,
      _passwordController.text,
    );
    if (error != null) {
      setState(() => _error = error);
    } else {
      setState(() => _error = null);
    }
  }

  void _reset() {
    setState(() {
      _userIdController.clear();
      _passwordController.clear();
      _error = null;
    });
  }

  Future<void> _forgotPassword() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(
          'Forgot password?',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: const Text(
            'Device user passwords are managed by the taxpayer administrator '
            'under Environment › User Management. Ask an administrator to reset '
            'your password here or from the RRA VSDC back office.',
            style: TextStyle(fontSize: 13.5, color: AppColors.muted, height: 1.45),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  static const String _footer =
      'Smart Invoice Client · © Rwanda Revenue Authority';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 980;
          if (wide) {
            return Row(
              children: [
                const Expanded(flex: 10, child: _BrandPanel()),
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
                              child: Center(
                                child: _buildFormCard(context, dense: false),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.only(bottom: 24),
                        child: Text(
                          _footer,
                          style: TextStyle(fontSize: 12, color: AppColors.muted),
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
                const SizedBox(height: 250, child: _BrandPanel(compact: true)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                  child: Center(child: _buildFormCard(context, dense: true)),
                ),
                const Padding(
                  padding: EdgeInsets.only(bottom: 24),
                  child: Text(
                    _footer,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildFormCard(BuildContext context, {required bool dense}) {
    return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Container(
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Welcome back',
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Sign in to your Smart Invoice Client account',
                  style: TextStyle(fontSize: 15, color: AppColors.muted),
                ),
                const SizedBox(height: 26),
                LabeledField(
                  label: 'TIN',
                  child: AppInput(
                    controller: _tinController,
                    readOnly: true,
                    prefixIcon: Icons.business_outlined,
                    suffix: const Padding(
                      padding: EdgeInsets.only(left: 8),
                      child: Icon(
                        Icons.lock_outline_rounded,
                        size: 16,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                LabeledField(
                  label: 'User ID',
                  child: AppInput(
                    controller: _userIdController,
                    hint: 'Enter user ID',
                    prefixIcon: Icons.person_outline_rounded,
                    autofocus: true,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                ),
                const SizedBox(height: 16),
                LabeledField(
                  label: 'Password',
                  child: AppInput(
                    controller: _passwordController,
                    hint: 'Enter password',
                    prefixIcon: Icons.lock_outline_rounded,
                    obscureText: _obscure,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    suffix: IconButton(
                      tooltip: _obscure ? 'Show password' : 'Hide password',
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(
                        _obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 19,
                      ),
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  InlineMessage(message: _error!),
                ],
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: _submit,
                        icon: const Icon(Icons.login_rounded, size: 18),
                        label: const Text(
                          'Login',
                          style: TextStyle(fontSize: 14.5),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _reset,
                        icon: const Icon(Icons.undo_rounded, size: 17),
                        label: const Text('Back'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Center(
                  child: TextButton(
                    onPressed: _forgotPassword,
                    child: const Text('Forgot password?'),
                  ),
                ),
                const SizedBox(height: 4),
                const Center(
                  child: Text(
                    'Demo account  ·  admin / 1234',
                    style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                  ),
                ),
              ],
            ),
          ),
        );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final logo = Container(
      width: compact ? 92 : 180,
      height: compact ? 48 : 112,
      padding: EdgeInsets.all(compact ? 4 : 8),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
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
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        semanticLabel: '2030',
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
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(painter: _RingsPainter()),
          Padding(
            padding: EdgeInsets.all(compact ? 24 : 48),
            child: compact
                ? LayoutBuilder(
                    builder: (context, constraints) {
                      final showTagline = constraints.maxWidth >= 560;
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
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
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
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
                          if (showTagline) ...[
                            const SizedBox(width: 16),
                            Text(
                              'Secure · Real-time · VAT ready',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.7),
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ],
                      );
                    },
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
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: Text(
                          'Tax-compliant invoicing for Rwandan businesses. Issue EBM '
                          'receipts, keep your stock aligned and stay ready for VSDC '
                          'submission — every sale, every device.',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: 15,
                            height: 1.65,
                          ),
                        ),
                      ),
                      const Spacer(flex: 6),
                      const Wrap(
                        spacing: 32,
                        runSpacing: 14,
                        children: [
                          _FeatureItem(
                            icon: Icons.verified_user_outlined,
                            label: 'Secure sign-in',
                          ),
                          _FeatureItem(
                            icon: Icons.sync_rounded,
                            label: 'Real-time sync',
                          ),
                          _FeatureItem(
                            icon: Icons.description_outlined,
                            label: 'VAT ready',
                          ),
                        ],
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _FeatureItem extends StatelessWidget {
  const _FeatureItem({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 19, color: Colors.white.withValues(alpha: 0.85)),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.9),
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _RingsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.055);
    final centers = [
      Offset(size.width * 0.92, size.height * 0.18),
      Offset(size.width * 0.08, size.height * 0.92),
    ];
    for (final center in centers) {
      for (var i = 1; i <= 6; i++) {
        canvas.drawCircle(center, i * 40.0, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
