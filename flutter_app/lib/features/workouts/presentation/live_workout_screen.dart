import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/theme/proto_theme.dart';
import '../data/workout_controller.dart';
import '../domain/workout_models.dart';
import 'exercise_screens.dart';

String workoutDuration(Duration duration) {
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
}

String weightText(double value) =>
    value.toStringAsFixed(value == value.roundToDouble() ? 0 : 1);

class LiveWorkoutScreen extends StatelessWidget {
  const LiveWorkoutScreen({super.key, required this.controller});
  final WorkoutController controller;
  Future<void> _finish(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Finish and save workout?'),
        content: const Text(
          'Only completed, unskipped sets contribute to training volume. Incomplete sets remain visible in history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep training'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Finish'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final saved = await controller.finish();
      if (context.mounted)
        Navigator.pushReplacement(
          context,
          MaterialPageRoute<void>(
            builder: (_) => WorkoutDetailScreen(
              controller: controller,
              sessionId: saved.id,
            ),
          ),
        );
    } catch (error) {
      if (context.mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Workout could not be saved: $error')),
        );
    }
  }

  Future<void> _add(BuildContext context) async {
    final exercise = await Navigator.push<Exercise>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ExerciseLibraryScreen(controller: controller, picking: true),
      ),
    );
    if (exercise == null) return;
    try {
      await controller.addExercise(exercise);
    } catch (error) {
      if (context.mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  Future<void> _customRest(BuildContext context) async {
    final input = TextEditingController(text: '90');
    final seconds = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Set rest timer'),
        content: TextField(
          controller: input,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Seconds (1–3600)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, int.tryParse(input.text.trim())),
            child: const Text('Start'),
          ),
        ],
      ),
    );
    input.dispose();
    if (seconds == null) return;
    if (seconds < 1 || seconds > 3600) {
      if (context.mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Enter a rest time from 1 to 3600 seconds.'),
          ),
        );
      return;
    }
    try {
      await controller.startRest(seconds);
    } catch (error) {
      if (context.mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final session = controller.active;
      if (session == null)
        return Scaffold(
          appBar: AppBar(title: const Text('Workout')),
          body: const Center(child: Text('No active workout.')),
        );
      final current = session.exercises.where((e) => !e.done).firstOrNull;
      return Scaffold(
        appBar: AppBar(title: Text(session.name)),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
              children: [
                Text(
                  session.status == WorkoutStatus.recording
                      ? 'RECORDING'
                      : 'PAUSED',
                  style: const TextStyle(
                    color: ProtoColors.lime,
                    fontSize: 11,
                    letterSpacing: 1.4,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  workoutDuration(controller.liveDuration),
                  style: const TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  'Current: ${current?.planned.exercise.name ?? 'All exercises done'}',
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Chip(
                      label: Text('${session.completedSets} completed sets'),
                    ),
                    Chip(
                      label: Text(
                        '${session.remainingExercises} exercises remaining',
                      ),
                    ),
                    Chip(
                      label: Text('${weightText(session.volumeKg)} kg volume'),
                    ),
                  ],
                ),
                if (controller.message != null)
                  Text(
                    controller.message!,
                    style: const TextStyle(color: Colors.orangeAccent),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    if (session.status == WorkoutStatus.recording)
                      FilledButton.tonalIcon(
                        onPressed: () => unawaited(controller.pause()),
                        icon: const Icon(Icons.pause),
                        label: const Text('Pause workout'),
                      )
                    else
                      FilledButton.icon(
                        onPressed: () => unawaited(controller.resume()),
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Resume workout'),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => _finish(context),
                      icon: const Icon(Icons.stop),
                      label: const Text('Finish workout'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _restPanel(context, session),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Exercises',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _add(context),
                      icon: const Icon(Icons.add),
                      label: const Text('Add'),
                    ),
                  ],
                ),
                if (session.exercises.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'No exercises yet. Add one to begin logging sets.',
                      style: TextStyle(color: ProtoColors.muted),
                    ),
                  ),
                for (var index = 0; index < session.exercises.length; index++)
                  _exerciseCard(
                    context,
                    session.exercises[index],
                    index,
                    session.exercises.length,
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _restPanel(BuildContext context, WorkoutSession session) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Rest timer',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          if (session.rest == null) ...[
            const Text(
              'Start a timed rest whenever useful.',
              style: TextStyle(color: ProtoColors.muted),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final seconds in [30, 60, 90, 120])
                  OutlinedButton(
                    onPressed: () => unawaited(controller.startRest(seconds)),
                    child: Text('${seconds}s'),
                  ),
                OutlinedButton(
                  onPressed: () => _customRest(context),
                  child: const Text('Custom'),
                ),
              ],
            ),
          ] else ...[
            Text(
              workoutDuration(
                Duration(seconds: controller.restRemainingSeconds),
              ),
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
            ),
            Wrap(
              spacing: 8,
              children: [
                if (session.rest!.running)
                  TextButton.icon(
                    onPressed: () => unawaited(controller.pauseRest()),
                    icon: const Icon(Icons.pause),
                    label: const Text('Pause rest'),
                  )
                else
                  TextButton.icon(
                    onPressed: session.status == WorkoutStatus.recording
                        ? () => unawaited(controller.resumeRest())
                        : null,
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Resume rest'),
                  ),
                TextButton(
                  onPressed: () => unawaited(controller.skipRest()),
                  child: const Text('Skip rest'),
                ),
              ],
            ),
          ],
        ],
      ),
    ),
  );

  Widget _exerciseCard(
    BuildContext context,
    SessionExercise exercise,
    int index,
    int length,
  ) {
    final previous = controller.previousSet(exercise.planned.exercise.id);
    return Card(
      key: ValueKey(exercise.id),
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        key: PageStorageKey(exercise.id),
        initiallyExpanded: index == 0,
        title: Text(exercise.planned.exercise.name),
        subtitle: Text(
          exercise.skipped
              ? 'Skipped'
              : '${exercise.completedSets}/${exercise.sets.length} sets complete',
        ),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        children: [
          if (previous != null)
            Text(
              'Previous session: ${weightText(previous.weightKg)} kg × ${previous.reps} reps${previous.durationSeconds > 0 ? ' • ${previous.durationSeconds}s' : ''}',
              style: const TextStyle(color: ProtoColors.muted, fontSize: 12),
            ),
          if (previous != null)
            const Text(
              'Optional idea: repeat the previous completed set if it suits you. No load increase is automatic.',
              style: TextStyle(color: ProtoColors.muted, fontSize: 11),
            ),
          Wrap(
            spacing: 4,
            children: [
              TextButton.icon(
                onPressed: () => unawaited(
                  controller.skipExercise(exercise.id, !exercise.skipped),
                ),
                icon: Icon(exercise.skipped ? Icons.undo : Icons.skip_next),
                label: Text(exercise.skipped ? 'Unskip' : 'Skip exercise'),
              ),
              IconButton(
                tooltip: 'Move exercise up',
                icon: const Icon(Icons.arrow_upward),
                onPressed: index == 0
                    ? null
                    : () => unawaited(
                        controller.reorderExercise(index, index - 1),
                      ),
              ),
              IconButton(
                tooltip: 'Move exercise down',
                icon: const Icon(Icons.arrow_downward),
                onPressed: index == length - 1
                    ? null
                    : () => unawaited(
                        controller.reorderExercise(index, index + 1),
                      ),
              ),
              IconButton(
                tooltip: 'Remove exercise',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Remove exercise?'),
                      content: const Text(
                        'Its logged sets will be removed from this workout.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Remove'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed == true)
                    await controller.removeExercise(exercise.id);
                },
              ),
            ],
          ),
          for (var setIndex = 0; setIndex < exercise.sets.length; setIndex++)
            SetEntryRow(
              key: ValueKey(exercise.sets[setIndex].id),
              controller: controller,
              exerciseId: exercise.id,
              set: exercise.sets[setIndex],
              number: setIndex + 1,
              timed: exercise.planned.exercise.type != ExerciseType.strength,
            ),
          TextButton.icon(
            onPressed: exercise.skipped
                ? null
                : () => unawaited(controller.addSet(exercise.id)),
            icon: const Icon(Icons.add),
            label: const Text('Add set'),
          ),
        ],
      ),
    );
  }
}

class SetEntryRow extends StatefulWidget {
  const SetEntryRow({
    super.key,
    required this.controller,
    required this.exerciseId,
    required this.set,
    required this.number,
    required this.timed,
  });
  final WorkoutController controller;
  final String exerciseId;
  final WorkoutSet set;
  final int number;
  final bool timed;
  @override
  State<SetEntryRow> createState() => _SetEntryRowState();
}

class _SetEntryRowState extends State<SetEntryRow> {
  late final reps = TextEditingController(text: '${widget.set.reps}');
  late final weight = TextEditingController(
    text: weightText(widget.set.weightKg),
  );
  late final seconds = TextEditingController(
    text: '${widget.set.durationSeconds}',
  );
  late final rest = TextEditingController(text: '${widget.set.restSeconds}');
  late final note = TextEditingController(text: widget.set.note);
  @override
  void dispose() {
    for (final c in [reps, weight, seconds, rest, note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save(bool completed) async {
    final parsedReps = int.tryParse(reps.text.isEmpty ? '0' : reps.text);
    final parsedWeight = double.tryParse(
      weight.text.isEmpty ? '0' : weight.text,
    );
    final parsedSeconds = int.tryParse(
      seconds.text.isEmpty ? '0' : seconds.text,
    );
    final parsedRest = int.tryParse(rest.text.isEmpty ? '0' : rest.text);
    if (parsedReps == null ||
        parsedWeight == null ||
        parsedSeconds == null ||
        parsedRest == null)
      return;
    try {
      await widget.controller.updateSet(
        widget.exerciseId,
        widget.set.id,
        reps: parsedReps,
        weightKg: parsedWeight,
        durationSeconds: parsedSeconds,
        restSeconds: parsedRest,
        note: note.text,
        completed: completed,
      );
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Set ${widget.number}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            Checkbox(
              value: widget.set.completed,
              onChanged: (value) => _save(value ?? false),
            ),
            const Text('Complete'),
            IconButton(
              tooltip: 'Remove set',
              icon: const Icon(Icons.close, size: 18),
              onPressed: () => unawaited(
                widget.controller.removeSet(widget.exerciseId, widget.set.id),
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _field(
              weight,
              'Weight kg',
              88,
              _save,
              widget.set.completed,
              decimal: true,
            ),
            _field(reps, 'Reps', 72, _save, widget.set.completed),
            if (widget.timed)
              _field(seconds, 'Seconds', 85, _save, widget.set.completed),
            _field(rest, 'Rest sec', 85, _save, widget.set.completed),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: note,
          onChanged: (_) => unawaited(_save(widget.set.completed)),
          decoration: const InputDecoration(labelText: 'Set note (optional)'),
          minLines: 1,
          maxLines: 2,
        ),
        const Divider(),
      ],
    ),
  );
  Widget _field(
    TextEditingController controller,
    String label,
    double width,
    Future<void> Function(bool) save,
    bool completed, {
    bool decimal = false,
  }) => SizedBox(
    width: width,
    child: TextField(
      controller: controller,
      onChanged: (_) => unawaited(save(completed)),
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      decoration: InputDecoration(labelText: label),
      textAlign: TextAlign.center,
    ),
  );
}

class WorkoutDetailScreen extends StatelessWidget {
  const WorkoutDetailScreen({
    super.key,
    required this.controller,
    required this.sessionId,
  });
  final WorkoutController controller;
  final String sessionId;
  Future<void> _editNotes(BuildContext context, WorkoutSession session) async {
    final input = TextEditingController(text: session.notes);
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Workout notes'),
        content: TextField(
          controller: input,
          maxLines: 5,
          decoration: const InputDecoration(labelText: 'Notes'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (save == true) await controller.editNotes(session.id, input.text);
    input.dispose();
  }

  Future<void> _delete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete saved workout?'),
        content: const Text(
          'This removes the workout and its records from this device.',
        ),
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
      await controller.deleteFinished(sessionId);
      if (context.mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final session = controller.sessions
          .where((s) => s.id == sessionId)
          .firstOrNull;
      if (session == null)
        return Scaffold(
          appBar: AppBar(title: const Text('Workout details')),
          body: const Center(child: Text('Workout was deleted.')),
        );
      return Scaffold(
        appBar: AppBar(title: Text(session.name)),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  session.localDate,
                  style: const TextStyle(color: ProtoColors.muted),
                ),
                Text(
                  '${workoutDuration(session.accumulated)} • ${session.completedSets} completed sets • ${weightText(session.volumeKg)} kg volume',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        session.notes.isEmpty ? 'No notes yet' : session.notes,
                      ),
                    ),
                    TextButton(
                      onPressed: () => _editNotes(context, session),
                      child: const Text('Edit notes'),
                    ),
                  ],
                ),
                for (final exercise in session.exercises)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            exercise.planned.exercise.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          if (exercise.skipped) const Text('Skipped'),
                          for (var i = 0; i < exercise.sets.length; i++)
                            Text(
                              'Set ${i + 1}: ${weightText(exercise.sets[i].weightKg)} kg × ${exercise.sets[i].reps} reps${exercise.sets[i].durationSeconds > 0 ? ' • ${exercise.sets[i].durationSeconds}s' : ''} • ${exercise.sets[i].completed ? 'Complete' : 'Incomplete'}${exercise.sets[i].note.isEmpty ? '' : ' • ${exercise.sets[i].note}'}',
                            ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => _delete(context),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete workout'),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
