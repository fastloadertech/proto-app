import '../../activity/data/activity_controller.dart';
import '../../activity/domain/activity_models.dart';
import '../../nutrition/data/nutrition_controller.dart';
import '../../nutrition/domain/nutrition_models.dart';
import '../../workouts/data/workout_controller.dart';
import '../../workouts/domain/workout_models.dart';

class HealthDay {
  const HealthDay({
    required this.date,
    required this.activity,
    required this.meals,
    required this.nutrients,
    required this.waterMl,
    required this.gpsSessions,
    required this.completedWorkouts,
    required this.scheduledWorkouts,
    required this.goals,
    required this.weeklyWorkoutCount,
    required this.weeklyWorkoutTarget,
    required this.stepGoalIsUserDefined,
    required this.activeWorkout,
    required this.scheduledWorkoutCompleted,
  });
  final DateTime date;
  final ActivityDaySummary activity;
  final List<MealEntry> meals;
  final Nutrients? nutrients;
  final int? waterMl;
  final List<ActivitySession> gpsSessions;
  final List<WorkoutSession> completedWorkouts;
  final List<WorkoutPlanDay> scheduledWorkouts;
  final NutritionGoals goals;
  final int weeklyWorkoutCount;
  final int? weeklyWorkoutTarget;
  final bool stepGoalIsUserDefined;
  final WorkoutSession? activeWorkout;
  final bool? scheduledWorkoutCompleted;

  int get completedWorkoutCount => completedWorkouts.length;
  Duration get workoutDuration => completedWorkouts.fold(
    Duration.zero,
    (sum, session) => sum + session.accumulated,
  );
  double get trainingVolumeKg =>
      completedWorkouts.fold(0, (sum, session) => sum + session.volumeKg);
  double distanceFor(ActivityKind kind) => gpsSessions
      .where((session) => session.kind == kind)
      .fold(0, (sum, session) => sum + session.distanceMeters);
  double? get stepProgress => progress(activity.steps, activity.stepGoal);
  double? get calorieProgress => progress(nutrients?.kcal, goals.kcal);
  double? get proteinProgress => progress(nutrients?.protein, goals.protein);
  double? get hydrationProgress => progress(waterMl, goals.waterMl);
  double? get workoutProgress => weeklyWorkoutTarget == null
      ? null
      : progress(weeklyWorkoutCount, weeklyWorkoutTarget);

  static double? progress(num? value, num? goal) =>
      value == null || goal == null || goal <= 0
      ? null
      : (value / goal).clamp(0, 1).toDouble();
}

class HealthInsight {
  const HealthInsight(this.text, {this.recommendation = false});
  final String text;
  final bool recommendation;
}

/// Reads existing controllers only. No extra persistence or source merging.
class HealthDashboardData {
  const HealthDashboardData({
    required this.activity,
    required this.nutrition,
    required this.workouts,
  });
  final ActivityController activity;
  final NutritionController nutrition;
  final WorkoutController workouts;

  HealthDay day(DateTime date) {
    final local = DateTime(date.year, date.month, date.day);
    final key = nutritionDay(local);
    final meals = nutrition.mealsFor(key);
    final water = nutrition.waterFor(key);
    final monday = DateTime(
      local.year,
      local.month,
      local.day - (local.weekday - 1),
    );
    final nextMonday = DateTime(monday.year, monday.month, monday.day + 7);
    final weekStart = nutritionDay(monday);
    final weekEnd = nutritionDay(nextMonday);
    final today = DateTime.now();
    final currentMonday = DateTime(
      today.year,
      today.month,
      today.day - (today.weekday - 1),
    );
    final completed = workouts.history
        .where((session) => session.localDate == key)
        .toList();
    final scheduledPlans = workouts.plans
        .where((plan) => plan.days.any((day) => day.weekday == local.weekday))
        .toList();
    return HealthDay(
      date: local,
      activity: activity.summaryFor(local),
      meals: meals,
      nutrients: meals.isEmpty ? null : nutrition.totalsFor(key),
      waterMl: water.isEmpty ? null : nutrition.waterTotalFor(key),
      gpsSessions: activity.sessions
          .where((session) => session.localDate == key)
          .toList(),
      completedWorkouts: completed,
      scheduledWorkouts: [
        for (final plan in scheduledPlans)
          for (final planDay in plan.days.where(
            (d) => d.weekday == local.weekday,
          ))
            planDay,
      ],
      scheduledWorkoutCompleted: scheduledPlans.isEmpty
          ? null
          : completed.any(
              (session) =>
                  scheduledPlans.any((plan) => plan.id == session.planId),
            ),
      goals: nutrition.goalsFor(key),
      weeklyWorkoutCount: workouts.history
          .where(
            (session) =>
                session.localDate.compareTo(weekStart) >= 0 &&
                session.localDate.compareTo(weekEnd) < 0,
          )
          .length,
      weeklyWorkoutTarget: nutritionDay(currentMonday) == weekStart
          ? workouts.weeklyTarget
          : null,
      stepGoalIsUserDefined: activity.hasUserGoalFor(key),
      activeWorkout: workouts.active?.localDate == key ? workouts.active : null,
    );
  }

  List<HealthDay> trendThrough(DateTime end, int days) {
    if (days != 7 && days != 14 && days != 30) {
      throw ArgumentError.value(days, 'days');
    }
    return List.generate(
      days,
      (index) =>
          day(DateTime(end.year, end.month, end.day - (days - 1 - index))),
    );
  }

  List<HealthInsight> insights(HealthDay value) {
    final result = <HealthInsight>[];
    final steps = value.activity.steps;
    if (steps != null && steps >= value.activity.stepGoal) {
      result.add(
        const HealthInsight('Your recorded steps reached the daily step goal.'),
      );
    }
    final protein = value.nutrients?.protein;
    final proteinGoal = value.goals.protein;
    if (protein != null && proteinGoal != null && protein < proteinGoal) {
      result.add(
        const HealthInsight(
          'Logged protein is below your configured daily goal.',
        ),
      );
    }
    if (value.waterMl != null &&
        value.goals.waterMl != null &&
        value.waterMl! < value.goals.waterMl!) {
      result.add(
        const HealthInsight(
          'Logged water is below your configured daily goal.',
        ),
      );
    }
    if (value.weeklyWorkoutCount > 0) {
      result.add(
        HealthInsight(
          'You completed ${value.weeklyWorkoutCount} '
          '${value.weeklyWorkoutCount == 1 ? 'workout' : 'workouts'} during the selected week.',
        ),
      );
    }
    return result;
  }
}
