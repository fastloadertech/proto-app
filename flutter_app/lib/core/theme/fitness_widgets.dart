import 'package:flutter/material.dart';

import 'proto_theme.dart';

/// Shared presentation pieces for the four fitness overview screens.
class FitnessSurface extends StatelessWidget {
  const FitnessSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Material(
    color: ProtoColors.surface,
    borderRadius: BorderRadius.circular(24),
    child: Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: ProtoColors.border.withValues(alpha: .55)),
      ),
      child: child,
    ),
  );
}

class FitnessSectionTitle extends StatelessWidget {
  const FitnessSectionTitle(this.title, {super.key, this.action});
  final String title;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -.4,
          ),
        ),
      ),
      if (action != null) action!,
    ],
  );
}

class FitnessProgressRing extends StatelessWidget {
  const FitnessProgressRing({
    super.key,
    required this.value,
    required this.center,
    required this.label,
    this.size = 166,
    this.icon,
  });
  final double? value;
  final String center;
  final String label;
  final double size;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: value?.clamp(0, 1) ?? 0),
              duration: reduced
                  ? Duration.zero
                  : const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              builder: (context, progress, _) {
                final indicator = CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 10,
                  strokeCap: StrokeCap.round,
                  color: value == null ? ProtoColors.muted : ProtoColors.lime,
                  backgroundColor: ProtoColors.elevated,
                  semanticsLabel: '$label progress',
                );
                return value == null
                    ? Semantics(
                        label: '$label progress unavailable',
                        child: ExcludeSemantics(child: indicator),
                      )
                    : indicator;
              },
            ),
          ),
          Padding(
            padding: EdgeInsets.all(size < 120 ? 8 : 15),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) Icon(icon, color: ProtoColors.lime, size: 18),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    center,
                    style: TextStyle(
                      fontSize: size < 130 ? 19 : 29,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -.8,
                    ),
                  ),
                ),
                Text(
                  label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: ProtoColors.muted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class FitnessMetricCard extends StatelessWidget {
  const FitnessMetricCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.detail,
  });
  final String label, value;
  final String? detail;
  final IconData icon;
  @override
  Widget build(BuildContext context) => FitnessSurface(
    padding: const EdgeInsets.all(15),
    child: SizedBox(
      height: 91,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: ProtoColors.lime, size: 19),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: ProtoColors.muted,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w900,
                letterSpacing: -.6,
              ),
            ),
          ),
          if (detail != null)
            Text(
              detail!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: ProtoColors.muted, fontSize: 10),
            ),
        ],
      ),
    ),
  );
}

class FitnessMetricGrid extends StatelessWidget {
  const FitnessMetricGrid({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 10.0;
      final columns = constraints.maxWidth >= 700 ? 4 : 2;
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}

class FitnessProgressBar extends StatelessWidget {
  const FitnessProgressBar({
    super.key,
    required this.label,
    required this.value,
    required this.detail,
  });
  final String label, detail;
  final double? value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            Flexible(
              child: Text(
                detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: const TextStyle(color: ProtoColors.muted, fontSize: 12),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value?.clamp(0, 1) ?? 0),
            duration: (MediaQuery.maybeOf(context)?.disableAnimations ?? false)
                ? Duration.zero
                : const Duration(milliseconds: 500),
            builder: (context, progress, _) {
              final indicator = LinearProgressIndicator(
                minHeight: 7,
                value: progress,
                color: value == null ? ProtoColors.muted : ProtoColors.lime,
                backgroundColor: ProtoColors.elevated,
                semanticsLabel: '$label progress',
              );
              return value == null
                  ? Semantics(
                      label: '$label progress unavailable',
                      child: ExcludeSemantics(child: indicator),
                    )
                  : indicator;
            },
          ),
        ),
      ],
    ),
  );
}
