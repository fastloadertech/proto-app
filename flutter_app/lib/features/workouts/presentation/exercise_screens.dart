import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../../../core/theme/proto_theme.dart';
import '../data/workout_controller.dart';
import '../domain/workout_models.dart';

String workoutLabel(String name) => name
    .replaceAllMapped(
      RegExp(r'([A-Z])'),
      (match) => ' ${match.group(0)!.toLowerCase()}',
    )
    .trim()
    .replaceFirstMapped(
      RegExp(r'^.'),
      (match) => match.group(0)!.toUpperCase(),
    );

class ExerciseLibraryScreen extends StatefulWidget {
  const ExerciseLibraryScreen({
    super.key,
    required this.controller,
    this.picking = false,
  });
  final WorkoutController controller;
  final bool picking;
  @override
  State<ExerciseLibraryScreen> createState() => _ExerciseLibraryScreenState();
}

class _ExerciseLibraryScreenState extends State<ExerciseLibraryScreen> {
  final search = TextEditingController();
  MuscleGroup? filter;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> _edit([Exercise? exercise]) async {
    final result = await Navigator.push<Exercise>(
      context,
      MaterialPageRoute(
        builder: (_) => CustomExerciseScreen(exercise: exercise),
      ),
    );
    if (result == null) return;
    try {
      await widget.controller.putExercise(result);
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.controller.exercises
        .where(
          (exercise) =>
              (filter == null || exercise.primary == filter) &&
              (search.text.trim().isEmpty ||
                  exercise.name.toLowerCase().contains(
                    search.text.trim().toLowerCase(),
                  ) ||
                  workoutLabel(
                    exercise.equipment.name,
                  ).toLowerCase().contains(search.text.trim().toLowerCase())),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.picking ? 'Choose exercise' : 'Exercise library'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              TextField(
                controller: search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  labelText: 'Search exercises or equipment',
                ),
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: filter == null,
                      onSelected: (_) => setState(() => filter = null),
                    ),
                    const SizedBox(width: 8),
                    for (final group in MuscleGroup.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(workoutLabel(group.name)),
                          selected: filter == group,
                          onSelected: (_) => setState(() => filter = group),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _edit,
                icon: const Icon(Icons.add),
                label: const Text('Create custom exercise'),
              ),
              if (all.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('No exercises match this search.'),
                ),
              for (final exercise in all)
                Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.fitness_center,
                      color: ProtoColors.lime,
                    ),
                    title: Text(exercise.name),
                    subtitle: Text(
                      '${workoutLabel(exercise.primary.name)} • ${workoutLabel(exercise.equipment.name)} • ${exercise.custom ? 'Your exercise' : 'Built-in'}',
                    ),
                    onTap: () => widget.picking
                        ? Navigator.pop(context, exercise)
                        : Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  ExerciseDetailsScreen(exercise: exercise),
                            ),
                          ),
                    trailing: exercise.custom && !widget.picking
                        ? PopupMenuButton<String>(
                            onSelected: (action) async {
                              if (action == 'edit') {
                                await _edit(exercise);
                                return;
                              }
                              final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: const Text('Delete custom exercise?'),
                                  content: const Text(
                                    'Saved workout and plan snapshots remain unchanged.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, false),
                                      child: const Text('Cancel'),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.pop(context, true),
                                      child: const Text('Delete'),
                                    ),
                                  ],
                                ),
                              );
                              if (confirmed == true) {
                                try {
                                  await widget.controller.deleteExercise(
                                    exercise.id,
                                  );
                                } catch (error) {
                                  if (context.mounted)
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('$error')),
                                    );
                                }
                                if (mounted) setState(() {});
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'edit', child: Text('Edit')),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Delete'),
                              ),
                            ],
                          )
                        : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class ExerciseDetailsScreen extends StatelessWidget {
  const ExerciseDetailsScreen({super.key, required this.exercise});
  final Exercise exercise;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(exercise.name)),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 700),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              '${workoutLabel(exercise.primary.name)} • ${workoutLabel(exercise.equipment.name)}',
              style: const TextStyle(color: ProtoColors.lime),
            ),
            Text(
              'Type: ${workoutLabel(exercise.type.name)} • Difficulty: ${workoutLabel(exercise.difficulty.name)}',
            ),
            if (exercise.secondary.isNotEmpty)
              Text(
                'Secondary: ${exercise.secondary.map((m) => workoutLabel(m.name)).join(', ')}',
              ),
            const SizedBox(height: 16),
            const Text(
              'How to perform',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            Text(exercise.instructions),
            const SizedBox(height: 14),
            Text(
              'Example target: ${exercise.recommendedSets} sets × ${exercise.recommendedReps == 0 ? 'timed' : '${exercise.recommendedReps} reps'}',
            ),
            if (exercise.variations.isNotEmpty)
              Text('Variations: ${exercise.variations.join(', ')}'),
            const SizedBox(height: 10),
            const Text(
              'Targets are examples, not medical or personalised training advice.',
              style: TextStyle(color: ProtoColors.muted, fontSize: 11),
            ),
          ],
        ),
      ),
    ),
  );
}

class CustomExerciseScreen extends StatefulWidget {
  const CustomExerciseScreen({super.key, this.exercise});
  final Exercise? exercise;
  @override
  State<CustomExerciseScreen> createState() => _CustomExerciseScreenState();
}

class _CustomExerciseScreenState extends State<CustomExerciseScreen> {
  late final name = TextEditingController(text: widget.exercise?.name ?? '');
  late final instructions = TextEditingController(
    text: widget.exercise?.instructions ?? '',
  );
  late final variations = TextEditingController(
    text: widget.exercise?.variations.join(', ') ?? '',
  );
  late final sets = TextEditingController(
    text: '${widget.exercise?.recommendedSets ?? 3}',
  );
  late final reps = TextEditingController(
    text: '${widget.exercise?.recommendedReps ?? 10}',
  );
  late MuscleGroup primary = widget.exercise?.primary ?? MuscleGroup.fullBody;
  late Equipment equipment = widget.exercise?.equipment ?? Equipment.bodyweight;
  late ExerciseType type = widget.exercise?.type ?? ExerciseType.strength;
  late Difficulty difficulty =
      widget.exercise?.difficulty ?? Difficulty.beginner;
  final Set<MuscleGroup> secondary = {};
  @override
  void initState() {
    super.initState();
    secondary.addAll(widget.exercise?.secondary ?? []);
  }

  @override
  void dispose() {
    for (final c in [name, instructions, variations, sets, reps]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.exercise == null ? 'Custom exercise' : 'Edit exercise',
      ),
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 650),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Exercise name'),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<MuscleGroup>(
              initialValue: primary,
              decoration: const InputDecoration(labelText: 'Primary muscle'),
              items: [
                for (final value in MuscleGroup.values)
                  DropdownMenuItem(
                    value: value,
                    child: Text(workoutLabel(value.name)),
                  ),
              ],
              onChanged: (value) => setState(() => primary = value!),
            ),
            const SizedBox(height: 10),
            const Text('Secondary muscles'),
            Wrap(
              spacing: 6,
              children: [
                for (final group in MuscleGroup.values)
                  FilterChip(
                    label: Text(workoutLabel(group.name)),
                    selected: secondary.contains(group),
                    onSelected: (selected) => setState(
                      () => selected
                          ? secondary.add(group)
                          : secondary.remove(group),
                    ),
                  ),
              ],
            ),
            DropdownButtonFormField<Equipment>(
              initialValue: equipment,
              decoration: const InputDecoration(labelText: 'Equipment'),
              items: [
                for (final value in Equipment.values)
                  DropdownMenuItem(
                    value: value,
                    child: Text(workoutLabel(value.name)),
                  ),
              ],
              onChanged: (value) => setState(() => equipment = value!),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<ExerciseType>(
              initialValue: type,
              decoration: const InputDecoration(labelText: 'Exercise type'),
              items: [
                for (final value in ExerciseType.values)
                  DropdownMenuItem(
                    value: value,
                    child: Text(workoutLabel(value.name)),
                  ),
              ],
              onChanged: (value) => setState(() => type = value!),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<Difficulty>(
              initialValue: difficulty,
              decoration: const InputDecoration(labelText: 'Difficulty'),
              items: [
                for (final value in Difficulty.values)
                  DropdownMenuItem(
                    value: value,
                    child: Text(workoutLabel(value.name)),
                  ),
              ],
              onChanged: (value) => setState(() => difficulty = value!),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: instructions,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Instructions'),
            ),
            TextField(
              controller: variations,
              decoration: const InputDecoration(
                labelText: 'Variations (comma separated)',
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: sets,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Example sets',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: reps,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Example reps',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                final targetSets = int.tryParse(sets.text);
                final targetReps = int.tryParse(reps.text);
                if (name.text.trim().isEmpty ||
                    instructions.text.trim().isEmpty ||
                    targetSets == null ||
                    targetSets < 1 ||
                    targetSets > 20 ||
                    targetReps == null ||
                    targetReps < 0 ||
                    targetReps > 1000) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Enter a name, instructions and valid set targets.',
                      ),
                    ),
                  );
                  return;
                }
                Navigator.pop(
                  context,
                  Exercise(
                    id: widget.exercise?.id ?? const Uuid().v4(),
                    name: name.text.trim(),
                    instructions: instructions.text.trim(),
                    primary: primary,
                    secondary: secondary.where((m) => m != primary).toList(),
                    equipment: equipment,
                    type: type,
                    difficulty: difficulty,
                    variations: variations.text
                        .split(',')
                        .map((v) => v.trim())
                        .where((v) => v.isNotEmpty)
                        .toList(),
                    recommendedSets: targetSets,
                    recommendedReps: targetReps,
                    custom: true,
                  ),
                );
              },
              child: const Text('Save exercise'),
            ),
          ],
        ),
      ),
    ),
  );
}
