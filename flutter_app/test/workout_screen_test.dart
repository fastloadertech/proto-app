import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proto/features/workouts/data/workout_controller.dart';
import 'package:proto/features/workouts/data/workout_store.dart';
import 'package:proto/features/workouts/presentation/live_workout_screen.dart';
import 'package:proto/features/workouts/presentation/workout_screen.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  testWidgets('new user starts and saves an empty workout with confirmation',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final db = await newDatabaseFactoryMemory().openDatabase('workout-widget');
    final controller = WorkoutController(
      openStore: () async => SembastWorkoutStore(db));
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(home: WorkoutScreen(controller: controller)));
    await tester.pumpAndSettle();
    expect(find.textContaining('No workout scheduled today'), findsOneWidget);
    expect(find.text('Start empty workout'), findsOneWidget);
    await tester.tap(find.text('Start empty workout'));
    await tester.pumpAndSettle();
    expect(find.byType(LiveWorkoutScreen), findsOneWidget);
    expect(find.textContaining('No exercises yet'), findsOneWidget);
    await tester.tap(find.text('Finish workout'));
    await tester.pumpAndSettle();
    expect(find.text('Finish and save workout?'), findsOneWidget);
    await tester.tap(find.text('Keep training'));
    await tester.pumpAndSettle();
    expect(controller.active, isNotNull);
    await tester.tap(find.text('Finish workout'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(controller.active, isNull);
    expect(controller.history, hasLength(1));
    expect(controller.history.single.volumeKg, 0);
    expect(tester.takeException(), isNull);
  });
}
