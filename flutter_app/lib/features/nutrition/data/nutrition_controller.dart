import 'dart:async';
import 'package:flutter/foundation.dart';

import '../domain/nutrition_models.dart';
import 'food_provider.dart';
import 'nutrition_store.dart';

class NutritionController extends ChangeNotifier {
  NutritionController({
    required Future<NutritionStore> Function() openStore,
    required FoodProvider provider,
  }) : _openStore = openStore,
       _provider = provider;
  final Future<NutritionStore> Function() _openStore;
  final FoodProvider _provider;
  NutritionStore? _store;
  Future<void>? _loading;
  bool _disposed = false;
  bool loaded = false;
  String? error;
  final List<Food> _foods = [];
  final List<MealEntry> _meals = [];
  final List<WaterEntry> _water = [];
  final List<Recipe> _recipes = [];
  final List<SavedMeal> _savedMeals = [];
  final Map<String, NutritionGoals> _goals = {};

  Future<void> load() => _loading ??= _load();
  Future<void> _load() async {
    try {
      _store = await _openStore();
      _foods.addAll(await _store!.foods());
      _meals.addAll(await _store!.meals());
      _water.addAll(await _store!.water());
      _recipes.addAll(await _store!.recipes());
      _savedMeals.addAll(await _store!.savedMeals());
      _goals.addAll(await _store!.goals());
    } catch (_) {
      error =
          'Nutrition storage is unavailable. Logging is disabled to protect your data.';
      _store = null;
    }
    loaded = true;
    _notify();
  }

  bool get canWrite => loaded && _store != null;
  List<Food> get foods => List.unmodifiable(_foods);
  List<Recipe> get recipes => List.unmodifiable(_recipes);
  List<SavedMeal> get savedMeals => List.unmodifiable(_savedMeals);
  List<MealEntry> mealsFor(String day) =>
      _meals.where((m) => m.localDate == day).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  List<WaterEntry> waterFor(String day) =>
      _water.where((w) => w.localDate == day).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  List<Food> searchLocal(String query) {
    final clean = query.trim().toLowerCase();
    if (clean.isEmpty) return [];
    return _foods
        .where(
          (f) =>
              f.name.toLowerCase().contains(clean) ||
              (f.brand?.toLowerCase().contains(clean) ?? false),
        )
        .toList();
  }

  List<Food> get favourites => _foods.where((f) => f.favourite).toList();
  List<Food> get recentFoods {
    final seen = <String>{};
    final byTime = [..._meals]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return byTime
        .expand((m) => m.items)
        .map((i) => i.food)
        .where((f) => seen.add(f.id))
        .take(12)
        .toList();
  }

  Future<List<Food>> searchProvider(String query) => _provider.search(query);
  Future<Food?> lookupBarcode(String code) => _provider.barcode(code);

  NutritionGoals goalsFor(String day) {
    final keys = _goals.keys.where((key) => key.compareTo(day) <= 0).toList()
      ..sort();
    return keys.isEmpty ? const NutritionGoals() : _goals[keys.last]!;
  }

  Nutrients totalsFor(String day) =>
      Nutrients.sum(mealsFor(day).map((m) => m.nutrients));
  int waterTotalFor(String day) =>
      waterFor(day).fold(0, (sum, w) => sum + w.millilitres);
  List<String> weekThrough(String day) {
    final at = DateTime.parse(day);
    return List.generate(
      7,
      (i) => nutritionDay(at.subtract(Duration(days: 6 - i))),
    );
  }

  Future<void> _ready() async {
    await load();
    if (!canWrite) throw StateError(error ?? 'Storage unavailable.');
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> putFood(Food food) async {
    await _ready();
    if (food.name.trim().isEmpty ||
        !food.per100.valid ||
        food.servings.any(
          (s) => !s.baseQuantity.isFinite || s.baseQuantity <= 0,
        )) {
      throw ArgumentError('Invalid food or nutrient amount.');
    }
    await _store!.putFood(food);
    _foods.removeWhere((f) => f.id == food.id);
    _foods.add(food);
    _notify();
  }

  Future<void> toggleFavourite(Food food) async {
    food.favourite = !food.favourite;
    try {
      await putFood(food);
    } catch (_) {
      food.favourite = !food.favourite;
      rethrow;
    }
  }

  Future<void> deleteFood(String id) async {
    await _ready();
    await _store!.deleteFood(id);
    _foods.removeWhere((food) => food.id == id);
    _notify();
  }

  Future<void> putMeal(MealEntry meal) async {
    await _ready();
    if (meal.items.isEmpty ||
        meal.items.any(
          (i) => !i.quantity.isFinite || i.quantity <= 0 || i.quantity > 10000,
        )) {
      throw ArgumentError('A meal needs valid food quantities.');
    }
    await _store!.putMeal(meal);
    _meals.removeWhere((m) => m.id == meal.id);
    _meals.add(meal);
    _notify();
  }

  Future<void> deleteMeal(String id) async {
    await _ready();
    await _store!.deleteMeal(id);
    _meals.removeWhere((m) => m.id == id);
    _notify();
  }

  Future<void> putWater(WaterEntry entry) async {
    await _ready();
    if (entry.millilitres <= 0 || entry.millilitres > 5000)
      throw ArgumentError('Invalid water amount.');
    await _store!.putWater(entry);
    _water.removeWhere((w) => w.id == entry.id);
    _water.add(entry);
    _notify();
  }

  Future<void> deleteWater(String id) async {
    await _ready();
    await _store!.deleteWater(id);
    _water.removeWhere((w) => w.id == id);
    _notify();
  }

  Future<void> putGoals(String day, NutritionGoals goals) async {
    await _ready();
    if (!goals.valid) throw ArgumentError('Goals must be positive.');
    await _store!.putGoals(day, goals);
    _goals[day] = goals;
    _notify();
  }

  Future<void> putRecipe(Recipe recipe) async {
    await _ready();
    if (recipe.name.trim().isEmpty ||
        recipe.ingredients.isEmpty ||
        !recipe.yieldServings.isFinite ||
        recipe.yieldServings <= 0)
      throw ArgumentError('Invalid recipe.');
    await _store!.putRecipe(recipe);
    _recipes.removeWhere((r) => r.id == recipe.id);
    _recipes.add(recipe);
    _notify();
  }

  Future<void> deleteRecipe(String id) async {
    await _ready();
    await _store!.deleteRecipe(id);
    _recipes.removeWhere((r) => r.id == id);
    _notify();
  }

  Future<void> putSavedMeal(SavedMeal meal) async {
    await _ready();
    await _store!.putSavedMeal(meal);
    _savedMeals.removeWhere((m) => m.id == meal.id);
    _savedMeals.add(meal);
    _notify();
  }

  Future<void> deleteSavedMeal(String id) async {
    await _ready();
    await _store!.deleteSavedMeal(id);
    _savedMeals.removeWhere((m) => m.id == id);
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    if (_store != null) unawaited(_store!.close());
    super.dispose();
  }
}
