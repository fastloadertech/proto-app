import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proto/features/nutrition/data/food_provider.dart';
import 'package:proto/features/nutrition/data/nutrition_controller.dart';
import 'package:proto/features/nutrition/data/nutrition_store.dart';
import 'package:proto/features/nutrition/domain/nutrition_models.dart';
import 'package:proto/features/nutrition/presentation/nutrition_screen.dart';

class _OfflineFood implements FoodProvider {
  @override
  Future<Food?> barcode(String code) async => null;
  @override
  Future<List<Food>> search(String query) async => [];
}

class _DiaryStore implements NutritionStore {
  _DiaryStore(this.day);
  final String day;
  @override
  Future<List<Food>> foods() async => [];
  @override
  Future<List<MealEntry>> meals() async => [
    MealEntry(
      localDate: day,
      meal: MealKind.breakfast,
      items: [
        MealItem(
          food: Food(
            id: 'food',
            name: 'Labelled food',
            source: 'Your entry',
            quality: NutritionQuality.userEntered,
            basis: FoodBasis.grams,
            per100: const Nutrients(kcal: 300, protein: 20),
          ),
          quantity: 50,
        ),
      ],
    ),
  ];
  @override
  Future<List<WaterEntry>> water() async => [
    WaterEntry(localDate: day, millilitres: 250),
  ];
  @override
  Future<List<Recipe>> recipes() async => [];
  @override
  Future<List<SavedMeal>> savedMeals() async => [];
  @override
  Future<Map<String, NutritionGoals>> goals() async => {
    day: const NutritionGoals(kcal: 2000, protein: 100, waterMl: 2000),
  };
  @override
  Future<void> close() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('populated nutrition overview fits a narrow phone', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final controller = NutritionController(
      openStore: () async => _DiaryStore(nutritionDay(DateTime.now())),
      provider: _OfflineFood(),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: NutritionScreen(controller: controller)),
    );
    await tester.pumpAndSettle();
    expect(find.text('150 kcal'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'diary shows recorded amounts and user goals, then navigates dates',
    (tester) async {
      final date = nutritionDay(DateTime.now());
      final controller = NutritionController(
        openStore: () async => _DiaryStore(date),
        provider: _OfflineFood(),
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(home: NutritionScreen(controller: controller)),
      );
      await tester.pumpAndSettle();
      expect(find.text('150 kcal'), findsOneWidget);
      expect(find.textContaining('1850 kcal remaining'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('250 ml of 2000 ml goal'),
        250,
      );
      expect(find.textContaining('250 ml of 2000 ml goal'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Labelled food'), 250);
      expect(find.text('Labelled food'), findsOneWidget);
      await tester.scrollUntilVisible(find.byTooltip('Previous day'), -250);
      await tester.tap(find.byTooltip('Previous day'));
      await tester.pumpAndSettle();
      expect(find.text('Set your daily target'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
