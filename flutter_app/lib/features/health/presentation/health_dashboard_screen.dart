import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/proto_theme.dart';
import '../../../core/theme/fitness_widgets.dart';
import '../../activity/data/activity_controller.dart';
import '../../nutrition/data/nutrition_controller.dart';
import '../../nutrition/domain/nutrition_models.dart';
import '../../workouts/data/workout_controller.dart';
import '../../workouts/presentation/live_workout_screen.dart';
import '../domain/health_dashboard_data.dart';

class HealthDashboardScreen extends StatefulWidget {
  const HealthDashboardScreen({
    super.key,
    required this.activity,
    required this.nutrition,
    required this.workouts,
  });
  final ActivityController activity;
  final NutritionController nutrition;
  final WorkoutController workouts;
  @override
  State<HealthDashboardScreen> createState() => _HealthDashboardScreenState();
}

class _HealthDashboardScreenState extends State<HealthDashboardScreen> {
  late final HealthDashboardData data = HealthDashboardData(
    activity: widget.activity,
    nutrition: widget.nutrition,
    workouts: widget.workouts,
  );
  late final Listenable listenable = Listenable.merge([
    widget.activity,
    widget.nutrition,
    widget.workouts,
  ]);
  DateTime selected = DateTime.now();
  int range = 7;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    await Future.wait([
      widget.activity.load(),
      widget.nutrition.load(),
      widget.workouts.load(),
    ]);
    if (widget.activity.canRecord) {
      await widget.activity.refreshSteps(requestAccess: false);
    }
    if (mounted) setState(() => loading = false);
  }

  void _move(int days) => setState(
    () =>
        selected = DateTime(selected.year, selected.month, selected.day + days),
  );
  Future<void> _pickDate() async {
    final chosen = await showDatePicker(
      context: context,
      initialDate: selected,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (chosen != null) setState(() => selected = chosen);
  }

  void _open(String route) => Navigator.of(context).pushNamed(route);
  void _error(Object error) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Bad state: ', '')),
        ),
      );
  }

  Future<void> _editGoals() async {
    final today = DateTime.now();
    final key = nutritionDay(today);
    final existing = widget.nutrition.goalsFor(key);
    final fields = [
      TextEditingController(text: '${widget.activity.goalFor(key)}'),
      TextEditingController(text: existing.kcal?.toStringAsFixed(0) ?? ''),
      TextEditingController(text: existing.protein?.toStringAsFixed(0) ?? ''),
      TextEditingController(text: existing.waterMl?.toString() ?? ''),
      TextEditingController(
        text: widget.workouts.weeklyTarget?.toString() ?? '',
      ),
    ];
    final labels = [
      'Steps per day',
      'Calories per day (kcal)',
      'Protein per day (g)',
      'Water per day (ml)',
      'Workouts per week',
    ];
    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Your goals from today'),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < fields.length; i++)
                  TextField(
                    controller: fields[i],
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: labels[i]),
                  ),
                const SizedBox(height: 8),
                const Text(
                  'Blank nutrition or workout fields mean no goal. Steps use the existing Activity goal.',
                  style: TextStyle(fontSize: 12, color: ProtoColors.muted),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (save == true) {
      try {
        double? optionalDouble(int i) => fields[i].text.trim().isEmpty
            ? null
            : double.parse(fields[i].text.trim());
        int? optionalInt(int i) => fields[i].text.trim().isEmpty
            ? null
            : int.parse(fields[i].text.trim());
        final steps = int.parse(fields[0].text.trim());
        final calories = optionalDouble(1);
        final protein = optionalDouble(2);
        final water = optionalInt(3);
        final weekly = optionalInt(4);
        if (steps < 1000 ||
            steps > 100000 ||
            (calories != null && calories <= 0) ||
            (protein != null && protein <= 0) ||
            (water != null && water <= 0) ||
            (weekly != null && (weekly < 1 || weekly > 14))) {
          throw const FormatException(
            'Enter valid positive goals; weekly workouts must be 1–14.',
          );
        }
        await widget.activity.setGoal(steps);
        await widget.nutrition.putGoals(
          key,
          NutritionGoals(
            kcal: calories,
            protein: protein,
            carbs: existing.carbs,
            fat: existing.fat,
            fibre: existing.fibre,
            waterMl: water,
          ),
        );
        await widget.workouts.setWeeklyTarget(weekly);
      } catch (error) {
        _error(error);
      }
    }
    for (final field in fields) {
      field.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: listenable,
    builder: (context, _) {
      final value = data.day(selected);
      final trends = data.trendThrough(selected, range);
      final insights = data.insights(value);
      final today = nutritionDay(DateTime.now()) == nutritionDay(selected);
      return Scaffold(
        appBar: AppBar(title: const Text('Health overview')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 42),
              children: [
                const Text(
                  'YOUR HEALTH IN ONE PLACE',
                  style: TextStyle(
                    color: ProtoColors.lime,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.4,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Health dashboard',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'Previous day',
                      onPressed: () => _move(-1),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    TextButton.icon(
                      onPressed: _pickDate,
                      icon: const Icon(Icons.calendar_month),
                      label: Text(today ? 'Today' : nutritionDay(selected)),
                    ),
                    IconButton(
                      tooltip: 'Next day',
                      onPressed: today ? null : () => _move(1),
                      icon: const Icon(Icons.chevron_right),
                    ),
                    if (!today)
                      TextButton(
                        onPressed: () =>
                            setState(() => selected = DateTime.now()),
                        child: const Text('Jump to today'),
                      ),
                  ],
                ),
                if (loading ||
                    !widget.activity.loaded ||
                    !widget.nutrition.loaded ||
                    !widget.workouts.loaded)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: LinearProgressIndicator(
                      semanticsLabel: 'Loading health records',
                    ),
                  ),
                for (final error in [
                  widget.activity.message,
                  widget.nutrition.error,
                  widget.workouts.message,
                ])
                  if (error != null &&
                      (error.contains('unavailable') ||
                          error.contains('failed')))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        error,
                        style: const TextStyle(color: Colors.orangeAccent),
                      ),
                    ),
                _card(
                  'Daily overview',
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FitnessMetricGrid(
                        children: [
                          _metric(
                            'Distance',
                            value.gpsSessions.isEmpty
                                ? 'No activity'
                                : '${(value.gpsSessions.fold<double>(0, (sum, s) => sum + s.distanceMeters) / 1000).toStringAsFixed(2)} km',
                            value.gpsSessions.isEmpty
                                ? 'No recorded routes'
                                : '${value.gpsSessions.length} recorded sessions',
                          ),
                          _metric(
                            'Active time',
                            workoutDuration(value.activity.activeDuration),
                            'GPS activities',
                          ),
                          _metric(
                            'Workouts',
                            '${value.completedWorkoutCount}',
                            'Completed today',
                          ),
                          _metric(
                            'Gym time',
                            workoutDuration(value.workoutDuration),
                            'Completed training',
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Tooltip(
                        message:
                            'Health-source steps, GPS sessions, food intake and gym workouts are measured separately.',
                        child: Icon(
                          Icons.info_outline,
                          size: 17,
                          color: ProtoColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                _card(
                  'Daily progress',
                  Column(
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 14,
                        alignment: WrapAlignment.center,
                        children: [
                          _ringTile(
                            'Steps',
                            value.stepProgress,
                            value.activity.steps?.toString() ?? '—',
                            value.activity.steps == null
                                ? 'Unavailable'
                                : '${value.activity.stepGoal} goal',
                            Icons.directions_walk,
                          ),
                          _ringTile(
                            'Calories',
                            value.calorieProgress,
                            value.nutrients?.kcal?.toStringAsFixed(0) ?? '—',
                            value.nutrients?.kcal == null
                                ? 'Not logged'
                                : '${value.goals.kcal?.toStringAsFixed(0) ?? 'No'} target',
                            Icons.local_fire_department_outlined,
                          ),
                          _ringTile(
                            'Protein',
                            value.proteinProgress,
                            value.nutrients?.protein == null
                                ? '—'
                                : '${value.nutrients!.protein!.toStringAsFixed(0)}g',
                            value.nutrients?.protein == null
                                ? 'Unknown'
                                : '${value.goals.protein?.toStringAsFixed(0) ?? 'No'} target',
                            Icons.egg_outlined,
                          ),
                          _ringTile(
                            'Hydration',
                            value.hydrationProgress,
                            value.waterMl == null ? '—' : '${value.waterMl}ml',
                            value.waterMl == null
                                ? 'Not logged'
                                : '${value.goals.waterMl ?? 'No'} goal',
                            Icons.water_drop_outlined,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _progress(
                        'Weekly workouts',
                        value.workoutProgress,
                        value.weeklyWorkoutTarget == null
                            ? 'No goal set'
                            : '${value.weeklyWorkoutCount} / ${value.weeklyWorkoutTarget} completed',
                      ),
                      _progress(
                        'Scheduled workout',
                        value.scheduledWorkoutCompleted == null
                            ? null
                            : value.scheduledWorkoutCompleted!
                            ? 1
                            : 0,
                        value.scheduledWorkouts.isEmpty
                            ? 'None scheduled'
                            : value.scheduledWorkoutCompleted!
                            ? 'Completed today'
                            : 'Not completed',
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed:
                              widget.activity.canRecord &&
                                  widget.nutrition.canWrite &&
                                  widget.workouts.canWrite
                              ? _editGoals
                              : null,
                          icon: const Icon(Icons.edit),
                          label: const Text('Edit goals'),
                        ),
                      ),
                    ],
                  ),
                ),
                _card(
                  'Activity',
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        value.gpsSessions.isEmpty
                            ? 'No GPS activities recorded for this day.'
                            : '${value.gpsSessions.length} recorded GPS activities · ${workoutDuration(value.activity.activeDuration)} total time',
                      ),
                      for (final session in value.gpsSessions.take(3))
                        Text(
                          '${session.kind.name}: ${(session.distanceMeters / 1000).toStringAsFixed(2)} km · ${workoutDuration(session.accumulated)}',
                        ),
                      TextButton(
                        onPressed: () => _open('/activity'),
                        child: const Text('Open Activity and history'),
                      ),
                    ],
                  ),
                ),
                _card(
                  'Quick actions',
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _open('/activity'),
                        icon: const Icon(Icons.directions_run),
                        label: const Text('Record activity'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _open('/nutrition'),
                        icon: const Icon(Icons.restaurant_outlined),
                        label: const Text('Log food'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _open('/nutrition'),
                        icon: const Icon(Icons.water_drop_outlined),
                        label: const Text('Log water'),
                      ),
                      FilledButton.icon(
                        onPressed: () => _open('/workouts'),
                        icon: const Icon(Icons.fitness_center),
                        label: const Text('Start workout'),
                      ),
                    ],
                  ),
                ),
                _card(
                  'Nutrition',
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _progress(
                        'Calories',
                        value.calorieProgress,
                        '${_amount(value.nutrients?.kcal, 'kcal')} / ${_amount(value.goals.kcal, 'kcal')}',
                      ),
                      _progress(
                        'Protein',
                        value.proteinProgress,
                        '${_amount(value.nutrients?.protein, 'g')} / ${_amount(value.goals.protein, 'g')}',
                      ),
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        children: [
                          Text('Carbs ${_amount(value.nutrients?.carbs, 'g')}'),
                          Text('Fat ${_amount(value.nutrients?.fat, 'g')}'),
                          Text(
                            'Water ${value.waterMl == null ? 'Not logged' : '${value.waterMl} ml'}',
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        value.meals.isEmpty
                            ? 'No meals logged for this day.'
                            : '${value.meals.length} meals logged',
                      ),
                      for (final kind in MealKind.values)
                        if (value.meals.any((meal) => meal.meal == kind))
                          Text(
                            '${kind.name}: ${value.meals.where((meal) => meal.meal == kind).length} entries',
                          ),
                      TextButton(
                        onPressed: () => _open('/nutrition'),
                        child: const Text('Open Nutrition diary'),
                      ),
                    ],
                  ),
                ),
                _card(
                  'Workouts',
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        value.activeWorkout != null
                            ? 'Workout in progress: ${value.activeWorkout!.name}'
                            : value.scheduledWorkouts.isNotEmpty
                            ? 'Scheduled: ${value.scheduledWorkouts.map((d) => d.label).join(', ')}'
                            : 'No workout scheduled for this day.',
                      ),
                      Text(
                        '${value.completedWorkoutCount} completed today · ${value.weeklyWorkoutCount} this week',
                      ),
                      Text(
                        '${value.trainingVolumeKg.toStringAsFixed(0)} kg completed training volume today',
                      ),
                      _progress(
                        'Weekly workouts',
                        value.workoutProgress,
                        value.weeklyWorkoutTarget == null
                            ? 'No target set'
                            : '${value.weeklyWorkoutCount} / ${value.weeklyWorkoutTarget} completed',
                      ),
                      if (widget.workouts.history.isNotEmpty)
                        Text('Recent: ${widget.workouts.history.first.name}'),
                      if (widget.workouts.records.isEmpty)
                        const Text('No personal records yet.'),
                      for (final record in widget.workouts.records.values.take(
                        3,
                      ))
                        Text(
                          'Record · ${record.exerciseName}: '
                          '${record.bestWeightKg == null ? 'weight unknown' : '${record.bestWeightKg!.toStringAsFixed(1)} kg'} · '
                          '${record.bestReps == null ? 'reps unknown' : '${record.bestReps} reps'}',
                        ),
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton(
                            onPressed: () => _open('/workouts'),
                            child: const Text('Open Workouts and history'),
                          ),
                          if (value.activeWorkout != null)
                            TextButton(
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => LiveWorkoutScreen(
                                    controller: widget.workouts,
                                  ),
                                ),
                              ),
                              child: const Text('Return to active workout'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                _card(
                  'Insights',
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: insights.isEmpty
                        ? [
                            const Text(
                              'No observations yet for the available records.',
                            ),
                          ]
                        : [
                            for (final insight in insights)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Text('Observation · ${insight.text}'),
                              ),
                          ],
                  ),
                ),
                _card(
                  'Trends',
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Recorded values only. A dash means no reading or entry; no dates are filled in.',
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final days in [7, 14, 30])
                            ChoiceChip(
                              label: Text('$days days'),
                              selected: range == days,
                              onSelected: (_) => setState(() => range = days),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      for (final item in trends)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${nutritionDay(item.date)} · Steps ${item.activity.steps ?? '—'} · Calories ${item.nutrients?.kcal?.toStringAsFixed(0) ?? '—'} · Water ${item.waterMl ?? '—'} ml',
                              ),
                              const SizedBox(height: 3),
                              LinearProgressIndicator(
                                value: item.stepProgress ?? 0,
                                color: item.stepProgress == null
                                    ? ProtoColors.border
                                    : ProtoColors.lime,
                                backgroundColor: ProtoColors.border,
                                semanticsLabel:
                                    'Step goal progress on ${nutritionDay(item.date)}',
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 8),
                      const Text(
                        'Workout frequency by week',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      for (var i = 3; i >= 0; i--)
                        Text(
                          'Week of ${_weekKey(selected, i)}: ${data.day(DateTime(selected.year, selected.month, selected.day - i * 7)).weeklyWorkoutCount} completed',
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  String _weekKey(DateTime end, int weeksAgo) {
    final date = DateTime(end.year, end.month, end.day - weeksAgo * 7);
    return nutritionDay(
      DateTime(date.year, date.month, date.day - (date.weekday - 1)),
    );
  }

  String _amount(num? value, String unit) =>
      value == null ? 'Unknown' : '${value.toStringAsFixed(0)} $unit';
  Widget _metric(String label, String value, String detail) =>
      FitnessMetricCard(
        label: label,
        value: value,
        detail: detail,
        icon: switch (label) {
          'Steps' => Icons.directions_walk,
          'Distance' => Icons.route_outlined,
          'Active time' => Icons.timer_outlined,
          'Calories consumed' => Icons.local_fire_department_outlined,
          'Protein' => Icons.egg_outlined,
          'Water' => Icons.water_drop_outlined,
          'Workouts' => Icons.fitness_center,
          'Gym time' => Icons.sports_gymnastics_outlined,
          _ => Icons.monitor_heart_outlined,
        },
      );
  Widget _ringTile(
    String title,
    double? progress,
    String amount,
    String detail,
    IconData icon,
  ) {
    final viewport = MediaQuery.sizeOf(context).width;
    final tileWidth = viewport < 340
        ? 112.0
        : viewport < 380
        ? 130.0
        : 150.0;
    final ringSize = viewport < 340
        ? 104.0
        : viewport < 380
        ? 116.0
        : 132.0;
    return SizedBox(
      width: tileWidth,
      child: Column(
        children: [
          FitnessProgressRing(
            value: progress,
            center: amount,
            label: title,
            icon: icon,
            size: ringSize,
          ),
          const SizedBox(height: 6),
          Text(
            detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: ProtoColors.muted, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _progress(String label, double? fraction, String detail) =>
      FitnessProgressBar(label: label, value: fraction, detail: detail);
  Widget _card(String title, Widget body) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: FitnessSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FitnessSectionTitle(title),
          const SizedBox(height: 10),
          body,
        ],
      ),
    ),
  );
}
