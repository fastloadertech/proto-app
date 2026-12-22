import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/proto_theme.dart';
import '../../../core/theme/fitness_widgets.dart';
import '../data/activity_controller.dart';
import '../domain/activity_models.dart';
import 'activity_route_map.dart';
import 'activity_share.dart';
import 'live_activity_screen.dart';

String _duration(Duration value) {
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
}

String _distance(double meters) => meters >= 1000
    ? '${(meters / 1000).toStringAsFixed(2)} km'
    : '${meters.round()} m';
String _kind(ActivityKind kind) => switch (kind) {
  ActivityKind.walking => 'Walking',
  ActivityKind.running => 'Running',
  ActivityKind.cycling => 'Cycling',
};
String _source(StepSource? source) => switch (source) {
  StepSource.deviceSensor => 'Device sensor · offline',
  StepSource.healthConnect => 'Health Connect',
  StepSource.healthKit => 'Apple Health',
  null => 'No health source',
};

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key, required this.controller});
  final ActivityController controller;
  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  int selectedDayIndex = 6;
  @override
  void initState() {
    super.initState();
    unawaited(_loadAndRefresh());
  }

  Future<void> _loadAndRefresh() async {
    await widget.controller.load();
    if (widget.controller.canRecord) {
      // Read already-granted access on open; only the button prompts.
      await widget.controller.refreshSteps(requestAccess: false);
    }
  }

  Future<void> _editGoal() async {
    final input = TextEditingController(
      text: widget.controller.goalFor(localDay(DateTime.now())).toString(),
    );
    final result = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Daily step goal'),
        content: TextField(
          controller: input,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(hintText: '1,000–100,000 steps'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, int.tryParse(input.text.trim())),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    input.dispose();
    if (result == null || !mounted) return;
    try {
      await widget.controller.setGoal(result);
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Enter a goal from 1,000 to 100,000 steps.'),
          ),
        );
    }
  }

  Future<void> _start(ActivityKind kind) async {
    if (!await widget.controller.start(kind) || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LiveActivityScreen(
          controller: widget.controller,
          onFinish: () => _finish(fromLive: true),
        ),
      ),
    );
  }

  Future<void> _finish({bool fromLive = false}) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Finish activity?'),
        content: const Text(
          'Your route and duration will be saved on this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep recording'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Finish'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final session = await widget.controller.finish();
    if (session != null && mounted) {
      if (fromLive) Navigator.of(context).pop();
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ActivityDetailScreen(
            session: session,
            controller: widget.controller,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (context, _) {
      final activity = widget.controller;
      final today = activity.summaryFor(DateTime.now());
      final week = activity.week;
      const weekdayNames = [
        'Monday',
        'Tuesday',
        'Wednesday',
        'Thursday',
        'Friday',
        'Saturday',
        'Sunday',
      ];
      final dayNames = [
        for (final day in week)
          weekdayNames[DateTime.parse(day.localDate).weekday - 1],
      ];
      return Scaffold(
        appBar: AppBar(title: const Text('Activity')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
              children: [
                const Text(
                  'MOVE WITH PURPOSE',
                  style: TextStyle(
                    color: ProtoColors.lime,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Today at a glance',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 16),
                if (!activity.loaded) const LinearProgressIndicator(),
                FitnessSurface(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final ring = FitnessProgressRing(
                        value: today.steps == null
                            ? null
                            : today.steps! / today.stepGoal,
                        center: today.steps?.toString() ?? '—',
                        label: 'steps today',
                        icon: Icons.directions_walk_rounded,
                      );
                      final details = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'DAILY MOVEMENT',
                            style: TextStyle(
                              color: ProtoColors.lime,
                              fontWeight: FontWeight.w800,
                              fontSize: 11,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            today.steps == null
                                ? (activity.healthAvailability ==
                                          SourceAvailability.ready
                                      ? 'No steps recorded today'
                                      : 'Start device step tracking')
                                : '${(today.steps! / today.stepGoal * 100).round()}% of your goal',
                            style: const TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${today.stepGoal} step goal · ${_source(today.stepSource)}',
                            style: const TextStyle(
                              color: ProtoColors.muted,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 9),
                          Wrap(
                            spacing: 4,
                            runSpacing: 2,
                            children: [
                              TextButton(
                                onPressed: activity.canRecord
                                    ? _editGoal
                                    : null,
                                child: const Text('Edit goal'),
                              ),
                              TextButton.icon(
                                onPressed: activity.busy || !activity.canRecord
                                    ? null
                                    : () => unawaited(activity.refreshSteps()),
                                icon: const Icon(Icons.sync, size: 17),
                                label: Text(
                                  activity.busy
                                      ? 'Reading steps…'
                                      : 'Start / refresh device steps',
                                ),
                              ),
                            ],
                          ),
                        ],
                      );
                      return constraints.maxWidth < 490
                          ? Column(
                              children: [
                                ring,
                                const SizedBox(height: 12),
                                details,
                              ],
                            )
                          : Row(
                              children: [
                                ring,
                                const SizedBox(width: 24),
                                Expanded(child: details),
                              ],
                            );
                    },
                  ),
                ),
                const SizedBox(height: 12),
                FitnessMetricGrid(
                  children: [
                    FitnessMetricCard(
                      label: 'Distance',
                      value: _distance(
                        activity.sessions
                            .where((s) => s.localDate == today.localDate)
                            .fold<double>(
                              0,
                              (sum, s) => sum + s.distanceMeters,
                            ),
                      ),
                      icon: Icons.route_outlined,
                      detail: 'GPS activities',
                    ),
                    FitnessMetricCard(
                      label: 'Active time',
                      value: _duration(today.activeDuration),
                      icon: Icons.timer_outlined,
                    ),
                    FitnessMetricCard(
                      label: 'Est. calories',
                      value: '~${today.estimatedKcal.round()} kcal',
                      icon: Icons.local_fire_department_outlined,
                    ),
                    FitnessMetricCard(
                      label: 'Sessions',
                      value:
                          '${activity.sessions.where((s) => s.localDate == today.localDate).length}',
                      icon: Icons.directions_run,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Distance and active time use Proto GPS sessions. Calories are estimates at 70 kg.',
                  style: TextStyle(color: ProtoColors.muted, fontSize: 11),
                ),
                if (activity.message != null) ...[
                  const SizedBox(height: 12),
                  FitnessSurface(child: Text(activity.message!)),
                ],
                const SizedBox(height: 25),
                const FitnessSectionTitle('Record an activity'),
                const SizedBox(height: 4),
                const Text(
                  'Precise location records distance and your route only during a started session.',
                  style: TextStyle(color: ProtoColors.muted, fontSize: 11),
                ),
                const SizedBox(height: 10),
                if (activity.active == null)
                  Wrap(
                    spacing: 9,
                    runSpacing: 9,
                    children: [
                      for (final kind in ActivityKind.values)
                        FilledButton.tonalIcon(
                          key: ValueKey('activity-start-${kind.name}'),
                          onPressed: activity.canRecord && !activity.busy
                              ? () => unawaited(_start(kind))
                              : null,
                          icon: Icon(switch (kind) {
                            ActivityKind.walking => Icons.directions_walk,
                            ActivityKind.running => Icons.directions_run,
                            ActivityKind.cycling => Icons.directions_bike,
                          }),
                          label: Text(_kind(kind)),
                        ),
                    ],
                  )
                else
                  _activeCard(activity),
                const SizedBox(height: 24),
                const FitnessSectionTitle('Last 7 days'),
                const SizedBox(height: 10),
                FitnessSurface(
                  child: Column(
                    children: [
                      SizedBox(
                        height: 142,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (var index = 0; index < week.length; index++)
                              Expanded(
                                child: InkWell(
                                  onTap: () =>
                                      setState(() => selectedDayIndex = index),
                                  child: Semantics(
                                    button: true,
                                    label:
                                        '${dayNames[index]}: ${week[index].steps?.toString() ?? 'no reading'} steps',
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        Text(
                                          week[index].steps?.toString() ?? '—',
                                          style: const TextStyle(
                                            fontSize: 10,
                                            color: ProtoColors.muted,
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        AnimatedContainer(
                                          duration:
                                              MediaQuery.of(
                                                context,
                                              ).disableAnimations
                                              ? Duration.zero
                                              : const Duration(
                                                  milliseconds: 250,
                                                ),
                                          height: week[index].steps == null
                                              ? 6
                                              : (8 +
                                                    70 *
                                                        (week[index].steps! /
                                                                week[index]
                                                                    .stepGoal)
                                                            .clamp(0, 1)),
                                          width: 20,
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(
                                              7,
                                            ),
                                            color: week[index].steps == null
                                                ? ProtoColors.border
                                                : selectedDayIndex == index
                                                ? ProtoColors.lime
                                                : ProtoColors.muted,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          dayNames[index][0],
                                          style: TextStyle(
                                            fontWeight:
                                                selectedDayIndex == index
                                                ? FontWeight.w800
                                                : FontWeight.w500,
                                            color: selectedDayIndex == index
                                                ? ProtoColors.lime
                                                : ProtoColors.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Selected: ${week[selectedDayIndex].localDate} · '
                        '${week[selectedDayIndex].steps?.toString() ?? 'No step reading'}',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                const FitnessSectionTitle('Saved activities'),
                const SizedBox(height: 8),
                if (activity.sessions
                    .where((item) => item.status == ActivityStatus.finished)
                    .isEmpty)
                  const Text(
                    'No completed activities yet.',
                    style: TextStyle(color: ProtoColors.muted),
                  )
                else
                  for (final session in activity.sessions.where(
                    (item) => item.status == ActivityStatus.finished,
                  ))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _card(
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(_kind(session.kind)),
                          subtitle: Text(
                            '${session.localDate} • ${_duration(session.accumulated)} • Phone GPS',
                          ),
                          trailing: Text(_distance(session.distanceMeters)),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ActivityDetailScreen(
                                session: session,
                                controller: activity,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                const SizedBox(height: 16),
                const Text(
                  kIsWeb
                      ? 'Browser GPS works only while this page stays active. Health steps require Android or iOS.'
                      : 'GPS can continue while the app remains alive; the system may stop it. Reopen Proto to resume a paused session.',
                  style: const TextStyle(
                    color: ProtoColors.muted,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _activeCard(ActivityController activity) {
    final session = activity.active!;
    final duration = activity.liveDuration;
    final average = session.kind == ActivityKind.cycling
        ? ActivityMath.speedKmPerHour(session.distanceMeters, duration)
        : ActivityMath.paceMinutesPerKm(session.distanceMeters, duration);
    return FitnessSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_kind(session.kind)} • ${session.status.name}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const Icon(Icons.gps_fixed, color: ProtoColors.lime),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            _duration(duration),
            style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800),
          ),
          Text(
            '${_distance(session.distanceMeters)} • '
            '${average == null ? '—' : average.toStringAsFixed(1)} '
            '${session.kind == ActivityKind.cycling ? 'km/h average' : 'min/km average'}',
            style: const TextStyle(color: ProtoColors.muted),
          ),
          Text(
            'Estimated calories: ~${ActivityMath.estimatedKcal(session.kind, duration).round()} kcal (70 kg assumption)',
            style: const TextStyle(color: ProtoColors.muted, fontSize: 11),
          ),
          const SizedBox(height: 12),
          ActivityRouteMap(points: session.points),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            children: [
              FilledButton.tonalIcon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => LiveActivityScreen(
                      controller: activity,
                      onFinish: () => _finish(fromLive: true),
                    ),
                  ),
                ),
                icon: const Icon(Icons.open_in_full),
                label: const Text('Open tracking'),
              ),
              if (session.status == ActivityStatus.recording)
                OutlinedButton.icon(
                  onPressed: () => unawaited(activity.pause()),
                  icon: const Icon(Icons.pause),
                  label: const Text('Pause'),
                )
              else
                FilledButton.icon(
                  onPressed: activity.busy
                      ? null
                      : () => unawaited(activity.resume()),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Resume'),
                ),
              OutlinedButton.icon(
                onPressed: _finish,
                icon: const Icon(Icons.stop),
                label: const Text('Finish'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ActivityDetailScreen extends StatelessWidget {
  const ActivityDetailScreen({
    super.key,
    required this.session,
    this.controller,
  });
  final ActivitySession session;
  final ActivityController? controller;

  Future<void> _delete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete activity?'),
        content: const Text(
          'This permanently removes the activity and its GPS route from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep activity'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || controller == null) return;
    final deleted = await controller!.deleteCompleted(session.id);
    if (context.mounted && deleted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final average = session.kind == ActivityKind.cycling
        ? ActivityMath.speedKmPerHour(
            session.distanceMeters,
            session.movingDuration,
          )
        : ActivityMath.paceMinutesPerKm(
            session.distanceMeters,
            session.movingDuration,
          );
    return Scaffold(
      appBar: AppBar(
        title: Text('${_kind(session.kind)} summary'),
        actions: [
          if (controller != null)
            IconButton(
              tooltip: 'Delete activity',
              onPressed: () => _delete(context),
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                'PROTO  /  ${_kind(session.kind).toUpperCase()}',
                style: const TextStyle(
                  color: ProtoColors.lime,
                  letterSpacing: 1.4,
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 10),
              if (session.title != null)
                Text(
                  session.title!,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              Text(
                session.startedAt.toLocal().toString().split('.').first,
                style: const TextStyle(color: ProtoColors.muted),
              ),
              const SizedBox(height: 16),
              const Text(
                'DISTANCE',
                style: TextStyle(
                  color: ProtoColors.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
              Text(
                _distance(session.distanceMeters),
                style: const TextStyle(
                  fontSize: 52,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 14),
              ActivityRouteMap(points: session.points, height: 360),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ActivityShareScreen(session: session),
                  ),
                ),
                icon: const Icon(Icons.ios_share_rounded),
                label: const Text('Share Activity'),
              ),
              const SizedBox(height: 16),
              FitnessMetricGrid(
                children: [
                  FitnessMetricCard(
                    label: 'Moving time',
                    value: _duration(session.movingDuration),
                    icon: Icons.directions_run,
                  ),
                  FitnessMetricCard(
                    label: 'Total elapsed',
                    value: _duration(
                      session.elapsedAt(session.endedAt ?? DateTime.now()),
                    ),
                    icon: Icons.timer_outlined,
                  ),
                  FitnessMetricCard(
                    label: session.kind == ActivityKind.cycling
                        ? 'Average speed'
                        : 'Average pace',
                    value: average == null
                        ? '—'
                        : '${average.toStringAsFixed(1)} ${session.kind == ActivityKind.cycling ? 'km/h' : 'min/km'}',
                    icon: Icons.speed,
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
              const SizedBox(height: 10),
              Text('Pause intervals: ${session.pauseIntervals.length}'),
              Text('Recorded route points: ${session.points.length}'),
              const SizedBox(height: 8),
              const Text(
                'GPS points are saved on this device only. Calories assume 70 kg. Daily device steps are tracked separately.',
                style: TextStyle(color: ProtoColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _card({required Widget child}) => Material(
  color: ProtoColors.surface,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(18),
    side: const BorderSide(color: ProtoColors.border),
  ),
  child: Padding(padding: const EdgeInsets.all(16), child: child),
);
