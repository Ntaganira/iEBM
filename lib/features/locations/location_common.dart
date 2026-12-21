import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

Color parseLocationColor(String? hex, {Color fallback = AppColors.navy}) {
  final raw = (hex ?? '').trim().replaceFirst('#', '');
  if (raw.length != 6) return fallback;
  final value = int.tryParse(raw, radix: 16);
  if (value == null) return fallback;
  return Color(0xFF000000 | value);
}

class LocationColorDot extends StatelessWidget {
  const LocationColorDot({
    super.key,
    required this.color,
    this.size = 10,
    this.borderColor,
  });

  final Color color;
  final double size;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(
          color: borderColor ?? Colors.white.withValues(alpha: 0.7),
          width: 1.5,
        ),
      ),
    );
  }
}

class LocationTag extends StatelessWidget {
  const LocationTag({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.maxWidth = 190,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(maxWidth: maxWidth),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null)
            Icon(icon, size: 12, color: color)
          else
            LocationColorDot(color: color, size: 8, borderColor: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
