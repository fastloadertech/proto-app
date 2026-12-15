import 'package:flutter/material.dart';
import '../../../core/theme/proto_theme.dart';
import '../data/workout_controller.dart';
import '../domain/workout_models.dart';
import 'exercise_screens.dart';

const weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

class PlanEditorScreen extends StatefulWidget {
  const PlanEditorScreen({super.key, required this.controller, this.plan});
  final WorkoutController controller;
  final WorkoutPlan? plan;
  @override
  State<PlanEditorScreen> createState() => _PlanEditorScreenState();
}

class _PlanEditorScreenState extends State<PlanEditorScreen> {
  late final WorkoutPlan draft = widget.plan == null
      ? WorkoutPlan(name: '', days: [])
      : WorkoutPlan.fromJson(widget.plan!.toJson());
  late final name = TextEditingController(text: draft.name);
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _addDay() async {
    var weekday = 1;
    final label = TextEditingController(text: 'Training day');
    final chosen = await showDialog<(int, String)?>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Schedule a day'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButton<int>(
                value: weekday,
                isExpanded: true,
                items: [
                  for (var i = 1; i <= 7; i++)
                    DropdownMenuItem(
                      value: i,
                      child: Text(weekdayNames[i - 1]),
                    ),
                ],
                onChanged: (value) => update(() => weekday = value!),
              ),
              TextField(
                controller: label,
                decoration: const InputDecoration(labelText: 'Day label'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, (weekday, label.text.trim())),
              child: const Text('Add day'),
            ),
          ],
        ),
      ),
    );
    label.dispose();
    if (chosen != null && chosen.$2.isNotEmpty)
      setState(
        () => draft.days.add(
          WorkoutPlanDay(weekday: chosen.$1, label: chosen.$2, exercises: []),
        ),
      );
  }

  Future<PlannedExercise?> _configure(
    Exercise exercise, [
    PlannedExercise? previous,
  ]) async {
    final sets = TextEditingController(
      text: '${previous?.targetSets ?? exercise.recommendedSets}',
    );
    final reps = TextEditingController(
      text: '${previous?.targetReps ?? exercise.recommendedReps}',
    );
    final weight = TextEditingController(
      text: previous?.suggestedWeightKg?.toString() ?? '',
    );
    final rest = TextEditingController(text: '${previous?.restSeconds ?? 90}');
    final value = await showDialog<PlannedExercise>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(exercise.name),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: sets,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Target sets'),
                ),
                TextField(
                  controller: reps,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Target reps (0 for timed)',
                  ),
                ),
                TextField(
                  controller: weight,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Suggested kg (optional)',
                  ),
                ),
                TextField(
                  controller: rest,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Rest seconds'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              try {
                Navigator.pop(
                  context,
                  PlannedExercise(
                    id: previous?.id,
                    exercise: exercise,
                    targetSets: int.parse(sets.text),
                    targetReps: int.parse(reps.text),
                    suggestedWeightKg: weight.text.trim().isEmpty
                        ? null
                        : double.parse(weight.text),
                    restSeconds: int.parse(rest.text),
                  ),
                );
              } catch (_) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Enter valid set targets, weight and rest.'),
                  ),
                );
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    for (final c in [sets, reps, weight, rest]) {
      c.dispose();
    }
    return value;
  }

  Future<void> _addExercise(WorkoutPlanDay day) async {
    final exercise = await Navigator.push<Exercise>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ExerciseLibraryScreen(controller: widget.controller, picking: true),
      ),
    );
    if (exercise == null || !mounted) return;
    final configured = await _configure(exercise);
    if (configured != null) setState(() => day.exercises.add(configured));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Workout plan')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Plan name'),
            ),
            const SizedBox(height: 10),
            Text(
              'Weekly schedule',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const Text(
              'Choose training days. Plans are flexible; missed days do not create workouts.',
              style: TextStyle(color: ProtoColors.muted, fontSize: 11),
            ),
            for (final day in draft.days)
              Card(
                margin: const EdgeInsets.symmetric(vertical: 8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${weekdayNames[day.weekday - 1]} • ${day.label}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remove day',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () =>
                                setState(() => draft.days.remove(day)),
                          ),
                        ],
                      ),
                      if (day.exercises.isEmpty)
                        const Text('Add at least one exercise.'),
                      for (var index = 0; index < day.exercises.length; index++)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(day.exercises[index].exercise.name),
                          subtitle: Text(
                            '${day.exercises[index].targetSets} sets × ${day.exercises[index].targetReps} reps • ${day.exercises[index].restSeconds}s rest${day.exercises[index].suggestedWeightKg == null ? '' : ' • ${day.exercises[index].suggestedWeightKg} kg suggested'}',
                          ),
                          onTap: () async {
                            final revised = await _configure(
                              day.exercises[index].exercise,
                              day.exercises[index],
                            );
                            if (revised != null)
                              setState(() => day.exercises[index] = revised);
                          },
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Move up',
                                icon: const Icon(Icons.arrow_upward),
                                onPressed: index == 0
                                    ? null
                                    : () => setState(
                                        () => day.exercises.insert(
                                          index - 1,
                                          day.exercises.removeAt(index),
                                        ),
                                      ),
                              ),
                              IconButton(
                                tooltip: 'Move down',
                                icon: const Icon(Icons.arrow_downward),
                                onPressed: index == day.exercises.length - 1
                                    ? null
                                    : () => setState(
                                        () => day.exercises.insert(
                                          index + 1,
                                          day.exercises.removeAt(index),
                                        ),
                                      ),
                              ),
                              IconButton(
                                tooltip: 'Remove exercise',
                                icon: const Icon(Icons.close),
                                onPressed: () => setState(
                                  () => day.exercises.removeAt(index),
                                ),
                              ),
                            ],
                          ),
                        ),
                      TextButton.icon(
                        onPressed: () => _addExercise(day),
                        icon: const Icon(Icons.add),
                        label: const Text('Add exercise'),
                      ),
                    ],
                  ),
                ),
              ),
            OutlinedButton.icon(
              onPressed: _addDay,
              icon: const Icon(Icons.calendar_today),
              label: const Text('Add training day'),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                if (name.text.trim().isEmpty ||
                    draft.days.isEmpty ||
                    draft.days.any((day) => day.exercises.isEmpty)) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Name the plan and add exercises to every day.',
                      ),
                    ),
                  );
                  return;
                }
                Navigator.pop(
                  context,
                  WorkoutPlan(
                    id: draft.id,
                    name: name.text.trim(),
                    days: draft.days,
                  ),
                );
              },
              child: const Text('Save plan'),
            ),
          ],
        ),
      ),
    ),
  );
}
