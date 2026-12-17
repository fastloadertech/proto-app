import 'package:flutter/material.dart';

import '../../../../core/theme/proto_theme.dart';

/// The existing fitness destinations presented as one Shop shortcut panel.
class HomeQuickNavigation extends StatelessWidget {
  const HomeQuickNavigation({
    super.key,
    required this.onActivity,
    required this.onNutrition,
    required this.onWorkouts,
    required this.onHealth,
  });

  final VoidCallback? onActivity;
  final VoidCallback? onNutrition;
  final VoidCallback? onWorkouts;
  final VoidCallback? onHealth;

  @override
  Widget build(BuildContext context) => Material(
    color: ProtoColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: ProtoColors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: SizedBox(
      height: 96,
      child: Row(
        children: [
          Expanded(
            child: _QuickItem(
              key: const ValueKey('home-quick-activity'),
              icon: Icons.directions_run_rounded,
              label: 'Activity',
              subtitle: 'Steps & GPS',
              onTap: onActivity,
            ),
          ),
          const _QuickDivider(),
          Expanded(
            child: _QuickItem(
              key: const ValueKey('home-quick-nutrition'),
              icon: Icons.restaurant_rounded,
              label: 'Nutrition',
              subtitle: 'Food & water',
              onTap: onNutrition,
            ),
          ),
          const _QuickDivider(),
          Expanded(
            child: _QuickItem(
              key: const ValueKey('home-quick-workouts'),
              icon: Icons.fitness_center_rounded,
              label: 'Workouts',
              subtitle: 'Gym & strength',
              onTap: onWorkouts,
            ),
          ),
          const _QuickDivider(),
          Expanded(
            child: _QuickItem(
              key: const ValueKey('home-quick-health'),
              icon: Icons.favorite_border_rounded,
              label: 'Health',
              subtitle: 'Your dashboard',
              onTap: onHealth,
            ),
          ),
        ],
      ),
    ),
  );
}

class _QuickDivider extends StatelessWidget {
  const _QuickDivider();

  @override
  Widget build(BuildContext context) =>
      Container(width: 1, height: 56, color: ProtoColors.border);
}

class _QuickItem extends StatelessWidget {
  const _QuickItem({
    super.key,
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    label: '$label, $subtitle',
    child: ExcludeSemantics(
      child: InkWell(
        onTap: onTap,
        splashColor: ProtoColors.lime.withValues(alpha: .16),
        highlightColor: ProtoColors.lime.withValues(alpha: .08),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 9),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(icon, size: 25, color: ProtoColors.lime),
              const SizedBox(height: 5),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(
                    color: ProtoColors.text,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  subtitle,
                  maxLines: 1,
                  style: const TextStyle(
                    color: ProtoColors.muted,
                    fontSize: 9.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
