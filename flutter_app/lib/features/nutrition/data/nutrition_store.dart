import 'package:sembast/sembast.dart';

import '../domain/nutrition_models.dart';
import 'nutrition_database_io.dart'
    if (dart.library.js_interop) 'nutrition_database_web.dart'
    as platform;

abstract interface class NutritionStore {
  Future<List<Food>> foods();
  Future<List<MealEntry>> meals();
  Future<List<WaterEntry>> water();
  Future<List<Recipe>> recipes();
  Future<List<SavedMeal>> savedMeals();
  Future<Map<String, NutritionGoals>> goals();
  Future<void> putFood(Food value);
  Future<void> deleteFood(String id);
  Future<void> putMeal(MealEntry value);
  Future<void> deleteMeal(String id);
  Future<void> putWater(WaterEntry value);
  Future<void> deleteWater(String id);
  Future<void> putRecipe(Recipe value);
  Future<void> deleteRecipe(String id);
  Future<void> putSavedMeal(SavedMeal value);
  Future<void> deleteSavedMeal(String id);
  Future<void> putGoals(String date, NutritionGoals value);
  Future<void> close();
}

Future<NutritionStore> openNutritionStore() async =>
    SembastNutritionStore(await platform.openNutritionDatabase());

class SembastNutritionStore implements NutritionStore {
  SembastNutritionStore(this.database);
  final Database database;
  static final _foods = stringMapStoreFactory.store('foods');
  static final _meals = stringMapStoreFactory.store('meals');
  static final _water = stringMapStoreFactory.store('water');
  static final _recipes = stringMapStoreFactory.store('recipes');
  static final _saved = stringMapStoreFactory.store('saved_meals');
  static final _goals = stringMapStoreFactory.store('goals');

  Future<List<T>> _read<T>(
    StoreRef<String, Map<String, Object?>> store,
    T Function(Map<String, Object?>) parse,
  ) async {
    final records = await store.find(database);
    final result = <T>[];
    for (final record in records) {
      try {
        result.add(parse(Map<String, Object?>.from(record.value)));
      } catch (_) {
        /* Preserve valid records if one record is malformed. */
      }
    }
    return result;
  }

  @override
  Future<List<Food>> foods() => _read(_foods, Food.fromJson);
  @override
  Future<List<MealEntry>> meals() => _read(_meals, MealEntry.fromJson);
  @override
  Future<List<WaterEntry>> water() => _read(_water, WaterEntry.fromJson);
  @override
  Future<List<Recipe>> recipes() => _read(_recipes, Recipe.fromJson);
  @override
  Future<List<SavedMeal>> savedMeals() => _read(_saved, SavedMeal.fromJson);
  @override
  Future<Map<String, NutritionGoals>> goals() async {
    final records = await _goals.find(database);
    final result = <String, NutritionGoals>{};
    for (final record in records) {
      try {
        result[record.key] = NutritionGoals.fromJson(Map<String, Object?>.from(record.value));
      } catch (_) { /* A malformed goal record cannot erase valid dates. */ }
    }
    return result;
  }

  @override
  Future<void> putFood(Food value) async =>
      _foods.record(value.id).put(database, value.toJson()).then((_) {});
  @override
  Future<void> deleteFood(String id) async =>
      _foods.record(id).delete(database).then((_) {});
  @override
  Future<void> putMeal(MealEntry value) async =>
      _meals.record(value.id).put(database, value.toJson()).then((_) {});
  @override
  Future<void> deleteMeal(String id) async =>
      _meals.record(id).delete(database).then((_) {});
  @override
  Future<void> putWater(WaterEntry value) async =>
      _water.record(value.id).put(database, value.toJson()).then((_) {});
  @override
  Future<void> deleteWater(String id) async =>
      _water.record(id).delete(database).then((_) {});
  @override
  Future<void> putRecipe(Recipe value) async =>
      _recipes.record(value.id).put(database, value.toJson()).then((_) {});
  @override
  Future<void> deleteRecipe(String id) async =>
      _recipes.record(id).delete(database).then((_) {});
  @override
  Future<void> putSavedMeal(SavedMeal value) async =>
      _saved.record(value.id).put(database, value.toJson()).then((_) {});
  @override
  Future<void> deleteSavedMeal(String id) async =>
      _saved.record(id).delete(database).then((_) {});
  @override
  Future<void> putGoals(String date, NutritionGoals value) async =>
      _goals.record(date).put(database, value.toJson()).then((_) {});
  @override
  Future<void> close() => database.close();
}
