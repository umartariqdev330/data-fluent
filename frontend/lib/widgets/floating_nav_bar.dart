import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class NavItem {
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  const NavItem(this.icon, this.selectedIcon, this.label);
}

/// Floating rounded bottom bar with a raised, glowing centre action (used for Chat).
class FloatingNavBar extends StatelessWidget {
  final List<NavItem> left;
  final List<NavItem> right;
  final int? selected; // index into [...left, ...right]; null when the centre action is active
  final bool centerSelected;
  final String centerLabel;
  final ValueChanged<int> onSelected;
  final VoidCallback onCenter;

  const FloatingNavBar({
    super.key,
    required this.left,
    required this.right,
    required this.selected,
    required this.centerSelected,
    required this.centerLabel,
    required this.onSelected,
    required this.onCenter,
  });

  static const _barHeight = 66.0;
  static const _bump = 16.0; // how far the curve rises around the centre button
  static const _buttonSize = 62.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final app = AppColors.of(context);

    Widget item(NavItem nav, int index) => Expanded(
      child: _NavButton(item: nav, selected: selected == index, onTap: () => onSelected(index)),
    );

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.md),
        child: SizedBox(
          height: _barHeight + _bump + 6,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: _barHeight,
                child: CustomPaint(
                  painter: _BarPainter(color: theme.colorScheme.surface, border: app.border, bump: _bump),
                  child: Row(
                    children: [
                      for (var i = 0; i < left.length; i++) item(left[i], i),
                      const SizedBox(width: _buttonSize + Space.lg),
                      for (var i = 0; i < right.length; i++) item(right[i], left.length + i),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 0,
                child: _CenterButton(size: _buttonSize, selected: centerSelected, label: centerLabel, onTap: onCenter),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  final NavItem item;
  final bool selected;
  final VoidCallback onTap;

  const _NavButton({required this.item, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected ? theme.colorScheme.primary : AppColors.of(context).muted;
    return Semantics(
      selected: selected,
      button: true,
      child: InkResponse(
        onTap: onTap,
        radius: 32,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
              decoration: BoxDecoration(
                color: selected ? theme.colorScheme.primary.withValues(alpha: 0.14) : Colors.transparent,
                borderRadius: Radii.pill,
              ),
              child: Icon(selected ? item.selectedIcon : item.icon, color: color, size: 23),
            ),
            const SizedBox(height: 3),
            Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: color, fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }
}

class _CenterButton extends StatelessWidget {
  final double size;
  final bool selected;
  final String label;
  final VoidCallback onTap;

  const _CenterButton({required this.size, required this.selected, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    // The tooltip provides the accessible label.
    return Semantics(
      button: true,
      selected: selected,
      child: Tooltip(
        message: label,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: Brand.gradient,
              border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: 3),
              boxShadow: [
                BoxShadow(
                  color: Brand.orange.withValues(alpha: selected ? 0.6 : 0.42),
                  blurRadius: selected ? 26 : 18,
                  spreadRadius: selected ? 3 : 1,
                ),
              ],
            ),
            child: const Icon(Icons.auto_awesome, color: Colors.white, size: 28),
          ),
        ),
      ),
    );
  }
}

/// Rounded bar whose top edge rises smoothly around the centre button.
class _BarPainter extends CustomPainter {
  final Color color;
  final Color border;
  final double bump;

  _BarPainter({required this.color, required this.border, required this.bump});

  @override
  void paint(Canvas canvas, Size size) {
    const r = 28.0;
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final path = Path()
      ..moveTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..lineTo(cx - 64, 0)
      ..cubicTo(cx - 40, 0, cx - 38, -bump, cx, -bump)
      ..cubicTo(cx + 38, -bump, cx + 40, 0, cx + 64, 0)
      ..lineTo(w - r, 0)
      ..quadraticBezierTo(w, 0, w, r)
      ..lineTo(w, h - r)
      ..quadraticBezierTo(w, h, w - r, h)
      ..lineTo(r, h)
      ..quadraticBezierTo(0, h, 0, h - r)
      ..close();

    canvas.drawShadow(path, const Color(0xFF7C2D12).withValues(alpha: 0.3), 8, false);
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_BarPainter old) => old.color != color || old.border != border || old.bump != bump;
}
