import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A softly pulsing placeholder block shown while content loads.
class Skeleton extends StatefulWidget {
  final double? width;
  final double height;

  const Skeleton({super.key, this.width, this.height = 14});

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = AppColors.of(context).border;
    return FadeTransition(
      opacity: Tween(begin: 0.45, end: 1.0).animate(_controller),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(color: color, borderRadius: Radii.small),
      ),
    );
  }
}

/// Card-shaped skeleton matching list items.
class SkeletonCard extends StatelessWidget {
  final double height;

  const SkeletonCard({super.key, this.height = 96});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: SizedBox(
        height: height,
        child: const Padding(
          padding: EdgeInsets.all(Space.lg),
          child: Row(
            children: [
              Skeleton(width: 40, height: 40),
              SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Skeleton(width: 160),
                    SizedBox(height: Space.sm),
                    Skeleton(width: 240, height: 12),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
