import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/proto_theme.dart';
import '../data/activity_controller.dart';
import '../domain/activity_models.dart';
import 'activity_route_map.dart';

String _duration(Duration value) {
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
}
String _distance(double meters) => meters >= 1000
    ? '${(meters / 1000).toStringAsFixed(2)} km' : '${meters.round()} m';
String _kind(ActivityKind kind) => switch (kind) {
  ActivityKind.walking => 'Walking', ActivityKind.running => 'Running',
  ActivityKind.cycling => 'Cycling',
};
String _source(StepSource? source) => switch (source) {
  StepSource.healthConnect => 'Health Connect',
  StepSource.healthKit => 'Apple Health', null => 'No health source',
};

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key, required this.controller});
  final ActivityController controller;
  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.controller.load());
  }

  Future<void> _editGoal() async {
    final input = TextEditingController(
      text: widget.controller.goalFor(localDay(DateTime.now())).toString());
    final result = await showDialog<int>(context: context,
      builder: (context) => AlertDialog(
        title: const Text('Daily step goal'),
        content: TextField(controller: input, keyboardType: TextInputType.number,
          autofocus: true, decoration: const InputDecoration(hintText: '1,000–100,000 steps')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, int.tryParse(input.text.trim())),
            child: const Text('Save')),
        ],
      ));
    input.dispose();
    if (result == null || !mounted) return;
    try {
      await widget.controller.setGoal(result);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a goal from 1,000 to 100,000 steps.')));
    }
  }

  Future<void> _finish() async {
    final confirmed = await showDialog<bool>(context: context,
      builder: (context) => AlertDialog(
        title: const Text('Finish activity?'),
        content: const Text('Your route and duration will be saved on this device.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep recording')),
          FilledButton(onPressed: () => Navigator.pop(context, true),
            child: const Text('Finish')),
        ],
      ));
    if (confirmed != true) return;
    final session = await widget.controller.finish();
    if (session != null && mounted) Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ActivityDetailScreen(session: session)));
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (context, _) {
      final activity = widget.controller;
      final today = activity.summaryFor(DateTime.now());
      return Scaffold(
        appBar: AppBar(title: const Text('Activity')),
        body: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 36), children: [
            const Text('MOVE WITH PURPOSE', style: TextStyle(color: ProtoColors.lime,
              fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
            const SizedBox(height: 8),
            Text('Today at a glance', style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.directions_walk_rounded, color: ProtoColors.lime),
                const SizedBox(width: 10),
                const Expanded(child: Text('Steps', style: TextStyle(fontWeight: FontWeight.w700))),
                TextButton(onPressed: activity.canRecord ? _editGoal : null,
                  child: const Text('Edit goal')),
              ]),
              Text(today.steps?.toString() ?? '—',
                style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w900)),
              Text('of ${today.stepGoal} steps • ${_source(today.stepSource)}',
                style: const TextStyle(color: ProtoColors.muted)),
              const SizedBox(height: 12),
              LinearProgressIndicator(value: ((today.steps ?? 0) / today.stepGoal).clamp(0, 1).toDouble(),
                color: ProtoColors.lime, backgroundColor: ProtoColors.border),
              const SizedBox(height: 14),
              const Text('Read-only health access lets Proto show your device step total.',
                style: TextStyle(color: ProtoColors.muted, fontSize: 11)),
              const SizedBox(height: 6),
              FilledButton.icon(
                onPressed: activity.busy || !activity.canRecord ? null
                    : () => unawaited(activity.refreshSteps()),
                icon: const Icon(Icons.sync),
                label: Text(activity.busy ? 'Reading steps…' : 'Connect / refresh steps')),
              const SizedBox(height: 6),
              const Text('Health steps are the only step total. GPS sessions are never added to it.',
                style: TextStyle(color: ProtoColors.muted, fontSize: 11)),
            ])),
            const SizedBox(height: 12),
            Wrap(spacing: 10, runSpacing: 10, children: [
              _metric('Walking', _distance(today.walkingMeters), Icons.directions_walk),
              _metric('Active time', _duration(today.activeDuration), Icons.timer_outlined),
              _metric('Calories', '~${today.estimatedKcal.round()} kcal',
                Icons.local_fire_department_outlined),
            ]),
            const SizedBox(height: 6),
            const Text('Distance and active time use Proto GPS sessions. Calories are estimates at 70 kg.',
              style: TextStyle(color: ProtoColors.muted, fontSize: 11)),
            if (activity.message != null) ...[
              const SizedBox(height: 12), _card(child: Text(activity.message!)),
            ],
            const SizedBox(height: 25),
            Text('Record an activity', style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Precise location records distance and your route only during a started session.',
              style: TextStyle(color: ProtoColors.muted, fontSize: 11)),
            const SizedBox(height: 10),
            if (activity.active == null)
              Wrap(spacing: 9, runSpacing: 9, children: [
                for (final kind in ActivityKind.values)
                  FilledButton.tonalIcon(
                    key: ValueKey('activity-start-${kind.name}'),
                    onPressed: activity.canRecord && !activity.busy
                        ? () => unawaited(activity.start(kind)) : null,
                    icon: Icon(switch (kind) {
                      ActivityKind.walking => Icons.directions_walk,
                      ActivityKind.running => Icons.directions_run,
                      ActivityKind.cycling => Icons.directions_bike,
                    }), label: Text(_kind(kind))),
              ])
            else _activeCard(activity),
            const SizedBox(height: 24),
            Text('Last 7 days', style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            _card(child: Column(children: [
              for (final day in activity.week)
                Padding(padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    SizedBox(width: 62, child: Text(day.localDate.substring(5),
                      style: const TextStyle(color: ProtoColors.muted))),
                    Expanded(child: LinearProgressIndicator(
                      value: ((day.steps ?? 0) / day.stepGoal).clamp(0, 1).toDouble(),
                      color: ProtoColors.lime, backgroundColor: ProtoColors.border)),
                    const SizedBox(width: 10),
                    SizedBox(width: 62, child: Text(day.steps?.toString() ?? '—',
                      textAlign: TextAlign.right)),
                  ])),
            ])),
            const SizedBox(height: 24),
            Text('Saved activities', style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            if (activity.sessions.where((item) => item.status == ActivityStatus.finished).isEmpty)
              const Text('No completed activities yet.',
                style: TextStyle(color: ProtoColors.muted))
            else for (final session in activity.sessions.where((item) =>
                item.status == ActivityStatus.finished))
              Padding(padding: const EdgeInsets.only(bottom: 8),
                child: _card(child: ListTile(contentPadding: EdgeInsets.zero,
                  title: Text(_kind(session.kind)),
                  subtitle: Text('${session.localDate} • ${_duration(session.accumulated)} • Phone GPS'),
                  trailing: Text(_distance(session.distanceMeters)),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => ActivityDetailScreen(session: session)))))),
            const SizedBox(height: 16),
            const Text(kIsWeb
              ? 'Browser GPS works only while this page stays active. Health steps require Android or iOS.'
              : 'GPS can continue while the app remains alive; the system may stop it. Reopen Proto to resume a paused session.',
              style: const TextStyle(color: ProtoColors.muted, fontSize: 12)),
          ]),
        )),
      );
    },
  );

  Widget _activeCard(ActivityController activity) {
    final session = activity.active!;
    final duration = activity.liveDuration;
    final average = session.kind == ActivityKind.cycling
        ? ActivityMath.speedKmPerHour(session.distanceMeters, duration)
        : ActivityMath.paceMinutesPerKm(session.distanceMeters, duration);
    return _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('${_kind(session.kind)} • ${session.status.name}',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
        const Icon(Icons.gps_fixed, color: ProtoColors.lime),
      ]),
      const SizedBox(height: 12),
      Text(_duration(duration), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
      Text('${_distance(session.distanceMeters)} • '
        '${average == null ? '—' : average.toStringAsFixed(1)} '
        '${session.kind == ActivityKind.cycling ? 'km/h average' : 'min/km average'}',
        style: const TextStyle(color: ProtoColors.muted)),
      Text('Estimated calories: ~${ActivityMath.estimatedKcal(session.kind, duration).round()} kcal (70 kg assumption)',
        style: const TextStyle(color: ProtoColors.muted, fontSize: 11)),
      const SizedBox(height: 12),
      ActivityRouteMap(points: session.points),
      const SizedBox(height: 12),
      Wrap(spacing: 10, children: [
        if (session.status == ActivityStatus.recording)
          OutlinedButton.icon(onPressed: () => unawaited(activity.pause()),
            icon: const Icon(Icons.pause), label: const Text('Pause'))
        else
          FilledButton.icon(onPressed: activity.busy ? null : () => unawaited(activity.resume()),
            icon: const Icon(Icons.play_arrow), label: const Text('Resume')),
        OutlinedButton.icon(onPressed: _finish,
          icon: const Icon(Icons.stop), label: const Text('Finish')),
      ]),
    ]));
  }
}

class ActivityDetailScreen extends StatelessWidget {
  const ActivityDetailScreen({super.key, required this.session});
  final ActivitySession session;
  @override
  Widget build(BuildContext context) {
    final average = session.kind == ActivityKind.cycling
        ? ActivityMath.speedKmPerHour(session.distanceMeters, session.accumulated)
        : ActivityMath.paceMinutesPerKm(session.distanceMeters, session.accumulated);
    return Scaffold(
      appBar: AppBar(title: Text('${_kind(session.kind)} details')),
      body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 860),
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Text(session.localDate, style: const TextStyle(color: ProtoColors.muted)),
          const SizedBox(height: 8),
          Text(_distance(session.distanceMeters),
            style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w800)),
          Text('Duration ${_duration(session.accumulated)} • Phone GPS',
            style: const TextStyle(color: ProtoColors.muted)),
          const SizedBox(height: 18),
          ActivityRouteMap(points: session.points, height: 320),
          const SizedBox(height: 18),
          Text('Average ${session.kind == ActivityKind.cycling ? 'speed' : 'pace'}: '
            '${average == null ? '—' : average.toStringAsFixed(1)} '
            '${session.kind == ActivityKind.cycling ? 'km/h' : 'min/km'}'),
          Text('Estimated calories: ~${session.estimatedKcal.round()} kcal (70 kg assumption)'),
          Text('Recorded route points: ${session.points.length}'),
          const SizedBox(height: 8),
          const Text('GPS points are saved on this device only. The route plot uses no external map service.',
            style: TextStyle(color: ProtoColors.muted)),
        ]),
      )),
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
Widget _metric(String label, String value, IconData icon) => ConstrainedBox(
  constraints: const BoxConstraints(minWidth: 135),
  child: _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Icon(icon, size: 19, color: ProtoColors.lime),
    const SizedBox(height: 8),
    Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
    Text(label, style: const TextStyle(color: ProtoColors.muted, fontSize: 11)),
  ])),
);
