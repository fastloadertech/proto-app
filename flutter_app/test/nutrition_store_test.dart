import 'package:flutter_test/flutter_test.dart';
import 'package:proto/features/nutrition/data/food_provider.dart';
import 'package:proto/features/nutrition/data/nutrition_controller.dart';
import 'package:proto/features/nutrition/data/nutrition_store.dart';
import 'package:proto/features/nutrition/domain/nutrition_models.dart';
import 'package:sembast/sembast_memory.dart';

class _NoProvider implements FoodProvider {
  @override
  Future<Food?> barcode(String code) async => null;
  @override
  Future<List<Food>> search(String query) async => [];
}

void main() {
  test(
    'local diary, water, goals and recipes survive reload; edits and deletes persist',
    () async {
      final db = await newDatabaseFactoryMemory().openDatabase(
        'nutrition-test',
      );
      final store = SembastNutritionStore(db);
      final controller = NutritionController(
        openStore: () async => store,
        provider: _NoProvider(),
      );
      await controller.load();
      final food = Food(
        id: 'a',
        name: 'Paneer',
        source: 'Your entry',
        quality: NutritionQuality.userEntered,
        basis: FoodBasis.grams,
        per100: const Nutrients(kcal: 300, protein: 18),
      );
      await controller.putFood(food);
      final meal = MealEntry(
        localDate: '2026-12-14',
        meal: MealKind.dinner,
        items: [MealItem(food: food, quantity: 50)],
      );
      await controller.putMeal(meal);
      expect(controller.totalsFor('2026-12-14').kcal, 150);
      expect(controller.totalsFor('2026-12-14').carbs, isNull);
      await controller.putMeal(
        MealEntry(
          id: meal.id,
          localDate: meal.localDate,
          meal: meal.meal,
          items: [MealItem(food: food, quantity: 100)],
          createdAt: meal.createdAt,
        ),
      );
      expect(controller.totalsFor('2026-12-14').kcal, 300);
      final water = WaterEntry(localDate: '2026-12-14', millilitres: 250);
      await controller.putWater(water);
      await controller.putWater(
        WaterEntry(
          id: water.id,
          localDate: water.localDate,
          millilitres: 500,
          createdAt: water.createdAt,
        ),
      );
      expect(controller.waterTotalFor('2026-12-14'), 500);
      await controller.putGoals(
        '2026-12-14',
        const NutritionGoals(kcal: 2000, waterMl: 2000),
      );
      expect(controller.goalsFor('2026-12-15').kcal, 2000);
      final recipe = Recipe(
        name: 'Paneer plate',
        ingredients: [MealItem(food: food, quantity: 200)],
        yieldServings: 2,
      );
      await controller.putRecipe(recipe);
      expect(recipe.perServing.kcal, 300);
      final restored = SembastNutritionStore(db);
      expect((await restored.meals()).single.nutrients.kcal, 300);
      expect((await restored.water()).single.millilitres, 500);
      expect((await restored.goals())['2026-12-14']?.kcal, 2000);
      expect((await restored.recipes()).single.perServing.kcal, 300);
    await stringMapStoreFactory.store('recipes').record('bad').put(db, {
      'id': 'bad', 'name': 'Broken', 'yieldServings': 0, 'ingredients': [],
    });
    await stringMapStoreFactory.store('goals').record('2026-12-13').put(db, {
      'kcal': -100,
    });
    expect((await restored.recipes()).length, 1);
    expect((await restored.goals()).keys, contains('2026-12-14'));
    expect((await restored.goals()).keys, isNot(contains('2026-12-13')));
      await controller.deleteMeal(meal.id);
      await controller.deleteWater(water.id);
      await controller.deleteRecipe(recipe.id);
      expect(await restored.meals(), isEmpty);
      expect(await restored.water(), isEmpty);
      expect(await restored.recipes(), isEmpty);
      controller.dispose();
    },
  );
}
