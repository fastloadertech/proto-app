import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/theme/proto_theme.dart';
import '../../../core/theme/fitness_widgets.dart';
import '../../activity/data/activity_controller.dart';
import '../../nutrition/data/nutrition_controller.dart';
import '../../nutrition/domain/nutrition_models.dart';
import '../data/workout_controller.dart';
import '../domain/workout_analytics.dart';
import '../domain/workout_models.dart';
import 'exercise_screens.dart';
import 'live_workout_screen.dart';
import 'plan_editor_screen.dart';

class WorkoutScreen extends StatefulWidget {
  const WorkoutScreen({
    super.key,
    required this.controller,
    this.activity,
    this.nutrition,
  });
  final WorkoutController controller;
  final ActivityController? activity;
  final NutritionController? nutrition;
  @override
  State<WorkoutScreen> createState() => _WorkoutScreenState();
}

class _WorkoutScreenState extends State<WorkoutScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.controller.load());
    if (widget.activity != null) unawaited(widget.activity!.load());
    if (widget.nutrition != null) unawaited(widget.nutrition!.load());
  }

  void _error(Object error) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Bad state: ', '')),
        ),
      );
  }

  Future<void> _startEmpty() async {
    try {
      await widget.controller.startEmpty();
      if (mounted)
        Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => LiveWorkoutScreen(controller: widget.controller),
          ),
        );
    } catch (error) {
      _error(error);
    }
  }

  Future<void> _startPlan(WorkoutPlan plan, WorkoutPlanDay day) async {
    try {
      await widget.controller.startPlan(plan, day);
      if (mounted)
        Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => LiveWorkoutScreen(controller: widget.controller),
          ),
        );
    } catch (error) {
      _error(error);
    }
  }

  Future<void> _editPlan([WorkoutPlan? plan]) async {
    final edited = await Navigator.push<WorkoutPlan>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            PlanEditorScreen(controller: widget.controller, plan: plan),
      ),
    );
    if (edited == null) return;
    try {
      await widget.controller.putPlan(edited);
    } catch (error) {
      _error(error);
    }
  }

  Future<void> _deletePlan(WorkoutPlan plan) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete plan?'),
        content: const Text('Past workouts keep their exercise snapshots.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await widget.controller.deletePlan(plan.id);
      } catch (error) {
        _error(error);
      }
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([
      widget.controller,
      if (widget.activity != null) widget.activity!,
      if (widget.nutrition != null) widget.nutrition!,
    ]),
    builder: (context, _) {
      final c = widget.controller;
      final week = c.thisWeek;
      final scheduled = [
        for (final plan in c.plans)
          for (final day in plan.days.where(
            (day) => day.weekday == DateTime.now().weekday,
          ))
            (plan, day),
      ];
      final records = c.records.values.toList()
        ..sort((a, b) => a.exerciseName.compareTo(b.exerciseName));
      return Scaffold(
        appBar: AppBar(title: const Text('Workouts')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 42),
              children: [
                const Text(
                  'TRAIN WITH INTENT',
                  style: TextStyle(
                    color: ProtoColors.lime,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.4,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Strength and training',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 15),
                if (!c.loaded) const LinearProgressIndicator(),
                if (c.message != null)
                  _panel(
                    Text(
                      c.message!,
                      style: const TextStyle(color: Colors.orangeAccent),
                    ),
                  ),
                _panel(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const FitnessSectionTitle('Today’s training'),
                      if (scheduled.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'No workout scheduled today. Start a custom session or choose a plan.',
                            style: TextStyle(color: ProtoColors.muted),
                          ),
                        ),
                      for (final (plan, day) in scheduled)
                        Container(
                          margin: const EdgeInsets.symmetric(vertical: 8),
                          padding: const EdgeInsets.all(15),
                          decoration: BoxDecoration(
                            color: ProtoColors.elevated,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'SCHEDULED TODAY',
                                style: TextStyle(
                                  color: ProtoColors.lime,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.1,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${plan.name} · ${day.label}',
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              Text(
                                '${day.exercises.length} exercises · '
                                '${day.exercises.map((e) => e.exercise.primary.name).toSet().join(' / ')}',
                                style: const TextStyle(
                                  color: ProtoColors.muted,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 12),
                              for (
                                var index = 0;
                                index < day.exercises.length;
                                index++
                              )
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 7),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 14,
                                        backgroundColor: ProtoColors.surface,
                                        child: Text(
                                          '${index + 1}',
                                          style: const TextStyle(
                                            color: ProtoColors.lime,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 9),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              day
                                                  .exercises[index]
                                                  .exercise
                                                  .name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            Text(
                                              '${day.exercises[index].targetSets} sets × '
                                              '${day.exercises[index].targetReps == 0 ? 'timed' : '${day.exercises[index].targetReps} reps'}'
                                              '${day.exercises[index].suggestedWeightKg == null ? '' : ' · ${weightText(day.exercises[index].suggestedWeightKg!)} kg'}'
                                              ' · ${_exerciseStatus(c, plan, day.exercises[index])}',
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
                                ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: FilledButton.icon(
                                  onPressed: c.active == null && c.canWrite
                                      ? () => _startPlan(plan, day)
                                      : null,
                                  icon: const Icon(Icons.play_arrow),
                                  label: const Text('Start workout'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (c.active != null)
                        FilledButton.icon(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => LiveWorkoutScreen(controller: c),
                            ),
                          ),
                          icon: const Icon(Icons.play_arrow),
                          label: Text(
                            c.active!.status == WorkoutStatus.paused
                                ? 'Open paused workout'
                                : 'Return to live workout',
                          ),
                        ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: c.canWrite && c.active == null
                                ? _startEmpty
                                : null,
                            icon: const Icon(Icons.add),
                            label: const Text('Start empty workout'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    ExerciseLibraryScreen(controller: c),
                              ),
                            ),
                            icon: const Icon(Icons.menu_book_outlined),
                            label: const Text('Exercise library'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _panel(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const FitnessSectionTitle('Training overview'),
                      const SizedBox(height: 10),
                      FitnessMetricGrid(
                        children: [
                          FitnessMetricCard(
                            label: 'This week',
                            value: '${week.count}',
                            icon: Icons.event_available_outlined,
                            detail: 'Completed workouts',
                          ),
                          FitnessMetricCard(
                            label: 'Training time',
                            value: workoutDuration(c.totalTrainingDuration),
                            icon: Icons.timer_outlined,
                            detail: 'All time',
                          ),
                          FitnessMetricCard(
                            label: 'Weekly volume',
                            value: '${weightText(week.volumeKg)} kg',
                            icon: Icons.fitness_center,
                          ),
                          FitnessMetricCard(
                            label: 'Consistency',
                            value: '${c.activeWeeksLastFour} / 4',
                            icon: Icons.show_chart,
                            detail: 'Active weeks',
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 112,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (final item in c.lastFourWeeks)
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Text(
                                      '${item.count}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Container(
                                      width: 30,
                                      height:
                                          8 +
                                          65 *
                                              (item.count == 0
                                                  ? 0
                                                  : item.count /
                                                        c.lastFourWeeks
                                                            .map((w) => w.count)
                                                            .reduce(
                                                              (a, b) =>
                                                                  a > b ? a : b,
                                                            )),
                                      decoration: BoxDecoration(
                                        color: item.monday == week.monday
                                            ? ProtoColors.lime
                                            : ProtoColors.muted,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      item.monday.substring(5),
                                      style: const TextStyle(
                                        color: ProtoColors.muted,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      const Text(
                        'Counts and volume use completed gym workouts only. Skipped and incomplete sets add no volume.',
                        style: TextStyle(
                          color: ProtoColors.muted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.activity != null || widget.nutrition != null) ...[
                  const SizedBox(height: 12),
                  _panel(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Today across Proto',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                        ),
                        if (widget.activity != null)
                          Text(
                            'Activity: ${widget.activity!.summaryFor(DateTime.now()).steps?.toString() ?? 'No health'} steps • ${workoutDuration(widget.activity!.summaryFor(DateTime.now()).activeDuration)} GPS active time',
                          ),
                        if (widget.nutrition != null)
                          Text(
                            'Food intake: ${widget.nutrition!.totalsFor(nutritionDay(DateTime.now())).kcal?.toStringAsFixed(0) ?? 'Unknown'} kcal logged',
                          ),
                        const Text(
                          'Gym time, GPS activity and food intake are separate; no calories or duration are added together.',
                          style: TextStyle(
                            color: ProtoColors.muted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                FitnessSectionTitle(
                  'Your plans',
                  action: TextButton.icon(
                    onPressed: c.canWrite ? _editPlan : null,
                    icon: const Icon(Icons.add),
                    label: const Text('Create'),
                  ),
                ),
                if (c.plans.isEmpty)
                  const Text(
                    'No saved plans yet. Customise a template or build your own.',
                    style: TextStyle(color: ProtoColors.muted),
                  ),
                for (final plan in c.plans) _planCard(plan),
                const SizedBox(height: 18),
                const FitnessSectionTitle('Built-in templates'),
                const Text(
                  'Examples only. Copy a template to customise its schedule, targets and exercises.',
                  style: TextStyle(color: ProtoColors.muted, fontSize: 11),
                ),
                for (final template in c.templates)
                  Card(
                    child: ListTile(
                      title: Text(template.name),
                      subtitle: Text(
                        '${template.days.length} training days • Built-in',
                      ),
                      trailing: TextButton(
                        onPressed: c.canWrite
                            ? () => _editPlan(
                                template.duplicate(name: template.name),
                              )
                            : null,
                        child: const Text('Customise'),
                      ),
                    ),
                  ),
                const SizedBox(height: 22),
                const FitnessSectionTitle('Personal records'),
                if (records.isEmpty)
                  const Text(
                    'Complete a weighted or rep-based set to see records.',
                    style: TextStyle(color: ProtoColors.muted),
                  ),
                for (final record in records)
                  Card(
                    child: ListTile(
                      title: Text(record.exerciseName),
                      subtitle: Text(
                        'Best weight: ${record.bestWeightKg == null ? '—' : '${weightText(record.bestWeightKg!)} kg'} • Best reps: ${record.bestReps ?? '—'} • Estimated 1RM: ${record.estimatedOneRepMaxKg == null ? '—' : '${weightText(record.estimatedOneRepMaxKg!)} kg'}',
                      ),
                      trailing: const Icon(Icons.show_chart),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => ExerciseProgressScreen(
                            controller: c,
                            record: record,
                          ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 22),
                const FitnessSectionTitle('Workout history'),
                if (c.history.isEmpty)
                  const Text(
                    'No completed workouts yet.',
                    style: TextStyle(color: ProtoColors.muted),
                  ),
                for (final session in c.history)
                  Card(
                    child: ListTile(
                      title: Text(session.name),
                      subtitle: Text(
                        '${session.localDate} • ${workoutDuration(session.accumulated)} • ${session.completedSets} sets',
                      ),
                      trailing: Text('${weightText(session.volumeKg)} kg'),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => WorkoutDetailScreen(
                            controller: c,
                            sessionId: session.id,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );

  String _exerciseStatus(
    WorkoutController controller,
    WorkoutPlan plan,
    PlannedExercise planned,
  ) {
    final active = controller.active;
    if (active?.planId == plan.id) {
      final item = active!.exercises
          .where((e) => e.planned.id == planned.id)
          .firstOrNull;
      if (item != null) {
        if (item.skipped) return 'Skipped';
        if (item.done) return 'Complete';
        if (item.completedSets > 0) return 'In progress';
        return 'Planned';
      }
    }
    final completed = controller.history.where(
      (session) =>
          session.planId == plan.id &&
          session.localDate == workoutDay(DateTime.now()),
    );
    for (final session in completed) {
      final item = session.exercises
          .where((e) => e.planned.id == planned.id)
          .firstOrNull;
      if (item != null)
        return item.skipped
            ? 'Skipped'
            : item.completedSets > 0
            ? 'Completed'
            : 'Incomplete';
    }
    return 'Planned';
  }

  Widget _planCard(WorkoutPlan plan) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: FitnessSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  plan.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (action) async {
                  try {
                    if (action == 'edit') {
                      await _editPlan(plan);
                    } else if (action == 'duplicate') {
                      await widget.controller.duplicatePlan(plan);
                    } else {
                      await _deletePlan(plan);
                    }
                  } catch (error) {
                    _error(error);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
          for (final day in plan.days)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${weekdayNames[day.weekday - 1]} • ${day.label}'),
              subtitle: Text('${day.exercises.length} exercises'),
              trailing: TextButton(
                onPressed: widget.controller.active == null
                    ? () => _startPlan(plan, day)
                    : null,
                child: const Text('Start'),
              ),
            ),
        ],
      ),
    ),
  );
}

Widget _panel(Widget child) => FitnessSurface(child: child);

class ExerciseProgressScreen extends StatelessWidget {
  const ExerciseProgressScreen({
    super.key,
    required this.controller,
    required this.record,
  });
  final WorkoutController controller;
  final PersonalRecord record;
  @override
  Widget build(BuildContext context) {
    final points = WorkoutAnalytics.volumeForExercise(
      controller.history,
      record.exerciseId,
    );
    final maxVolume = points.fold(
      0.0,
      (max, point) => point.$2 > max ? point.$2 : max,
    );
    return Scaffold(
      appBar: AppBar(title: Text(record.exerciseName)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                'Best weight: ${record.bestWeightKg == null ? '—' : '${weightText(record.bestWeightKg!)} kg'}',
              ),
              Text('Best reps: ${record.bestReps ?? '—'}'),
              Text(
                'Estimated one-repetition maximum: ${record.estimatedOneRepMaxKg == null ? '—' : '${weightText(record.estimatedOneRepMaxKg!)} kg'}',
              ),
              const SizedBox(height: 12),
              const Text(
                'Completed training volume by workout',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              for (final point in points)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 95,
                        child: Text(workoutDay(point.$1.toLocal())),
                      ),
                      Expanded(
                        child: LinearProgressIndicator(
                          value: maxVolume == 0 ? 0 : point.$2 / maxVolume,
                          color: ProtoColors.lime,
                          backgroundColor: ProtoColors.border,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text('${weightText(point.$2)} kg'),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              const Text(
                'Only this exact exercise ID is compared. An estimated 1RM is a formula, not a tested lift.',
                style: TextStyle(color: ProtoColors.muted, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
