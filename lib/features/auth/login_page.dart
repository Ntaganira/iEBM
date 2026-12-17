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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 980;
          if (wide) {
            return Row(
              children: [
                const Expanded(flex: 10, child: _BrandPanel()),
                Expanded(
                  flex: 11,
                  child: SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: constraints.maxHeight),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: _buildFormColumn(context),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }
          return SingleChildScrollView(
            child: Column(
              children: [
                const SizedBox(height: 290, child: _BrandPanel(compact: true)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 28, 20, 32),
                  child: Center(child: _buildFormColumn(context)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildFormColumn(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: AppCard(
            padding: const EdgeInsets.all(30),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Welcome back',
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Sign in to your Smart Invoice Client account',
                  style: TextStyle(fontSize: 13.5, color: AppColors.muted),
                ),
                const SizedBox(height: 24),
                LabeledField(
                  label: 'TIN',
                  child: AppInput(
                    controller: _tinController,
                    readOnly: true,
                    prefixIcon: Icons.business_outlined,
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
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _submit,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 3),
                      child: Text('Login', style: TextStyle(fontSize: 14.5)),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: _reset,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 3),
                      child: Text('Back'),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: TextButton(
                    onPressed: _forgotPassword,
                    child: const Text('Forgot password?'),
                  ),
                ),
                const SizedBox(height: 6),
                const Center(
                  child: Text(
                    'Demo account  ·  admin / 1234',
                    style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'Smart Invoice Client · © Rwanda Revenue Authority',
          style: TextStyle(fontSize: 12, color: AppColors.muted),
        ),
      ],
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final logo = Container(
      width: compact ? 44 : 56,
      height: compact ? 44 : 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(compact ? 12 : 14),
      ),
      child: Text(
        'RRA',
        style: TextStyle(
          color: AppColors.navy,
          fontWeight: FontWeight.w900,
          fontSize: compact ? 12 : 15,
          letterSpacing: 0.6,
        ),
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
            padding: EdgeInsets.all(compact ? 24 : 44),
            child: compact
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      logo,
                      const SizedBox(width: 14),
                      const Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Smart Invoice',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Client',
                            style: TextStyle(
                              color: AppColors.goldBright,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        'Secure · Real-time · VAT ready',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 11.5),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      logo,
                      const SizedBox(height: 40),
                      const Text(
                        'Smart Invoice',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 40,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.8,
                          height: 1.1,
                        ),
                      ),
                      const Text(
                        'Client',
                        style: TextStyle(
                          color: AppColors.goldBright,
                          fontSize: 40,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.8,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 18),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 430),
                        child: Text(
                          'Tax-compliant invoicing for Rwandan businesses. Issue EBM '
                          'receipts, keep your stock aligned and stay ready for VSDC '
                          'submission — every sale, every device.',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: 14.5,
                            height: 1.6,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Wrap(
                        spacing: 26,
                        runSpacing: 14,
                        children: const [
                          _FeatureChip(icon: Icons.shield_outlined, label: 'Secure sign-in'),
                          _FeatureChip(icon: Icons.sync_rounded, label: 'Real-time sync'),
                          _FeatureChip(icon: Icons.verified_outlined, label: 'VAT ready'),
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

class _FeatureChip extends StatelessWidget {
  const _FeatureChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 16, color: Colors.white),
        ),
        const SizedBox(width: 10),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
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
