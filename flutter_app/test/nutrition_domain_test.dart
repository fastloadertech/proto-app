import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:proto/features/nutrition/data/ai_recognition.dart';
import 'package:proto/features/nutrition/domain/nutrition_models.dart';

void main() {
  final rice = Food(
    id: 'rice',
    name: 'Rice',
    source: 'User label',
    quality: NutritionQuality.userEntered,
    basis: FoodBasis.grams,
    per100: const Nutrients(kcal: 130, protein: 2.7, carbs: 28, fat: .3),
    servings: const [Serving('bowl', 180)],
  );

  test(
    'grams and defined household servings scale nutrients without rounding',
    () {
      final bowl = rice.forQuantity(rice.servings.single.baseQuantity);
      expect(bowl.kcal, closeTo(234, 0.001));
      expect(bowl.protein, closeTo(4.86, 0.001));
      expect(bowl.fibre, isNull);
      final milk = Food(
        id: 'milk',
        name: 'Milk',
        source: 'User label',
        quality: NutritionQuality.userEntered,
        basis: FoodBasis.millilitres,
        per100: const Nutrients(kcal: 60),
        servings: const [Serving('cup', 240)],
      );
      expect(milk.forQuantity(milk.servings.single.baseQuantity).kcal, 144);
    },
  );

  test('meal and recipe totals preserve missing components', () {
    final unknown = Food(
      id: 'idli',
      name: 'Idli',
      source: 'Name only',
      quality: NutritionQuality.userEntered,
      basis: FoodBasis.grams,
      per100: const Nutrients(),
    );
    final recipe = Recipe(
      name: 'Rice and idli',
      yieldServings: 2,
      ingredients: [
        MealItem(food: rice, quantity: 180),
        MealItem(food: unknown, quantity: 100),
      ],
    );
    expect(recipe.total.kcal, isNull);
    expect(recipe.perServing.protein, isNull);
    final meal = MealEntry(
      localDate: '2026-12-14',
      meal: MealKind.lunch,
      items: [MealItem(food: rice, quantity: 100)],
    );
    expect(meal.nutrients.kcal, 130);
    expect(meal.nutrients.fibre, isNull);
    expect(() => MealItem(food: rice, quantity: -1), throwsArgumentError);
    expect(() => Recipe(name: 'Broken', ingredients: [MealItem(food: rice, quantity: 10)],
      yieldServings: 0), throwsFormatException);
  });

  test('image validation and uncertain recognition never invent nutrients', () {
    expect(
      () => FoodImage.validate(Uint8List.fromList([1, 2, 3])),
      throwsFormatException,
    );
    expect(
      () => FoodImage.validate(Uint8List(2 * 1024 * 1024 + 1)),
      throwsFormatException,
    );
    expect(
      FoodImage.validate(Uint8List.fromList([0xff, 0xd8, 0xff, 0x00])).mimeType,
      'image/jpeg',
    );
    final suggestion = AiFoodSuggestion.fromJson({
      'name': 'Dosa',
      'ingredients': ['possible rice'],
      'grams': null,
      'confidence': .4,
      'source': 'No composition match',
      'per100': {},
    });
    expect(suggestion.needsClarification, isTrue);
    expect(suggestion.per100.kcal, isNull);
    expect(
      () => AiFoodSuggestion.fromJson({'name': '', 'grams': -1}),
      throwsFormatException,
    );
  });

  test('diary date changes at the selected local midnight boundary', () {
    expect(nutritionDay(DateTime(2026, 12, 14, 23, 59)), '2026-12-14');
    expect(nutritionDay(DateTime(2026, 12, 15, 0, 0)), '2026-12-15');
  });
}
