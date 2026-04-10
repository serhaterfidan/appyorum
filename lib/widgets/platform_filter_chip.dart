import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';

class PlatformFilterChip extends StatefulWidget {
  final String label;
  final Widget? icon;
  final bool isSelected;
  final VoidCallback onTap;

  const PlatformFilterChip({
    super.key,
    required this.label,
    this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<PlatformFilterChip> createState() => _PlatformFilterChipState();
}

class _PlatformFilterChipState extends State<PlatformFilterChip> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              gradient: widget.isSelected
                  ? LinearGradient(
                      colors: [
                        AppTheme.accentTeal.withOpacity(0.15),
                        AppTheme.accentCyan.withOpacity(0.08),
                      ],
                    )
                  : null,
              color: widget.isSelected ? null : AppTheme.cardDark.withOpacity(_isHovered ? 0.8 : 0.5),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: widget.isSelected
                    ? AppTheme.accentTeal.withOpacity(0.5)
                    : _isHovered
                        ? Colors.white.withOpacity(0.12)
                        : Colors.white.withOpacity(0.06),
                width: widget.isSelected ? 1.5 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null) ...[
                  widget.icon!,
                  const SizedBox(width: 6),
                ],
                Text(
                  widget.label,
                  style: TextStyle(
                    color: widget.isSelected
                        ? AppTheme.accentTeal
                        : AppTheme.textSecondary,
                    fontSize: 13,
                    fontWeight:
                        widget.isSelected ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
