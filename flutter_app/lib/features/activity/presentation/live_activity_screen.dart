import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/fitness_widgets.dart';
import '../../../core/theme/proto_theme.dart';
import '../data/activity_controller.dart';
import '../domain/activity_models.dart';
import 'activity_route_map.dart';

class LiveActivityScreen extends StatelessWidget {
  const LiveActivityScreen({
    super.key,
    required this.controller,
    required this.onFinish,
  });
  final ActivityController controller;
  final Future<void> Function() onFinish;

  String _clock(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  Future<void> _discard(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard activity?'),
        content: const Text(
          'The recorded route and activity will be deleted from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep activity'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    final removed = await controller.discard();
    if (removed && context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final session = controller.active;
      if (session == null)
        return const Scaffold(
          body: Center(child: Text('No activity is recording.')),
        );
      final duration = controller.liveDuration;
      final currentSpeed = controller.currentSpeedKmPerHour;
      final average = session.kind == ActivityKind.cycling
          ? ActivityMath.speedKmPerHour(
              session.distanceMeters,
              session.movingDuration,
            )
          : ActivityMath.paceMinutesPerKm(
              session.distanceMeters,
              session.movingDuration,
            );
      final current = session.kind == ActivityKind.cycling
          ? currentSpeed
          : currentSpeed == null || currentSpeed <= 0
          ? null
          : 60 / currentSpeed;
      final unit = session.kind == ActivityKind.cycling ? 'km/h' : 'min/km';
      return Scaffold(
        appBar: AppBar(
          title: Text(
            '${session.kind.name[0].toUpperCase()}${session.kind.name.substring(1)} tracking',
          ),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
              children: [
                FitnessSurface(
                  child: Row(
                    children: [
                      Icon(
                        controller.gpsFixRecent
                            ? Icons.gps_fixed
                            : Icons.gps_not_fixed,
                        color: controller.gpsFixRecent
                            ? ProtoColors.lime
                            : ProtoColors.muted,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          controller.gpsFixRecent
                              ? 'GPS fix • ±${controller.gpsAccuracyMeters?.round() ?? 0} m'
                              : 'Waiting for accurate GPS signal',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        session.status.name.toUpperCase(),
                        style: const TextStyle(
                          color: ProtoColors.lime,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                FitnessSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'DISTANCE',
                        style: TextStyle(
                          color: ProtoColors.lime,
                          fontSize: 11,
                          letterSpacing: 1.4,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        (session.distanceMeters / 1000).toStringAsFixed(2),
                        style: const TextStyle(
                          fontSize: 64,
                          fontWeight: FontWeight.w900,
                          height: 1.05,
                        ),
                      ),
                      const Text(
                        'kilometres',
                        style: TextStyle(color: ProtoColors.muted),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _clock(duration),
                        style: const TextStyle(
                          fontSize: 38,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Text(
                        'active elapsed time',
                        style: TextStyle(color: ProtoColors.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                ActivityRouteMap(points: session.points, height: 280),
                const SizedBox(height: 12),
                FitnessMetricGrid(
                  children: [
                    FitnessMetricCard(
                      label: 'Moving time',
                      value: _clock(session.movingDuration),
                      icon: Icons.directions_run,
                    ),
                    FitnessMetricCard(
                      label: 'Total elapsed',
                      value: _clock(session.elapsedAt(DateTime.now())),
                      icon: Icons.timer_outlined,
                    ),
                    FitnessMetricCard(
                      label:
                          'Current ${session.kind == ActivityKind.cycling ? 'speed' : 'pace'}',
                      value: current == null
                          ? '—'
                          : '${current.toStringAsFixed(1)} $unit',
                      icon: Icons.speed,
                    ),
                    FitnessMetricCard(
                      label:
                          'Average ${session.kind == ActivityKind.cycling ? 'speed' : 'pace'}',
                      value: average == null
                          ? '—'
                          : '${average.toStringAsFixed(1)} $unit',
                      icon: Icons.trending_up,
                    ),
                    FitnessMetricCard(
                      label: 'Est. calories',
                      value: '~${session.estimatedKcal.round()} kcal',
                      icon: Icons.local_fire_department_outlined,
                    ),
                    if (session.elevationGainMeters != null)
                      FitnessMetricCard(
                        label: 'Elevation gain',
                        value: '${session.elevationGainMeters!.round()} m',
                        icon: Icons.terrain_outlined,
                      ),
                  ],
                ),
                if (controller.message != null) ...[
                  const SizedBox(height: 12),
                  FitnessSurface(child: Text(controller.message!)),
                ],
                const SizedBox(height: 18),
                Wrap(
                  spacing: 9,
                  runSpacing: 9,
                  children: [
                    if (session.status == ActivityStatus.recording)
                      OutlinedButton.icon(
                        onPressed: () => unawaited(controller.pause()),
                        icon: const Icon(Icons.pause),
                        label: const Text('Pause'),
                      )
                    else
                      FilledButton.icon(
                        onPressed: controller.busy
                            ? null
                            : () => unawaited(controller.resume()),
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Resume'),
                      ),
                    FilledButton.icon(
                      onPressed: controller.busy ? null : onFinish,
                      icon: const Icon(Icons.stop),
                      label: const Text('Finish'),
                    ),
                    TextButton.icon(
                      onPressed: () => _discard(context),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Discard'),
                    ),
                  ],
                ),
                const Text(
                  'GPS route and calories are independent of daily device steps. Calories assume 70 kg.',
                  style: TextStyle(color: ProtoColors.muted, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
