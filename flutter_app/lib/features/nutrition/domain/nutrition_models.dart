import 'package:uuid/uuid.dart';

enum MealKind { breakfast, lunch, dinner, snacks }

enum NutritionQuality { providerLabel, userEntered, estimated }

enum FoodBasis { grams, millilitres }

String nutritionDay(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
double? _num(Object? value) => value is num ? value.toDouble() : null;

class Nutrients {
  const Nutrients({this.kcal, this.protein, this.carbs, this.fat, this.fibre});
  final double? kcal, protein, carbs, fat, fibre;
  Nutrients scale(double factor) => Nutrients(
    kcal: kcal == null ? null : kcal! * factor,
    protein: protein == null ? null : protein! * factor,
    carbs: carbs == null ? null : carbs! * factor,
    fat: fat == null ? null : fat! * factor,
    fibre: fibre == null ? null : fibre! * factor,
  );
  Nutrients operator +(Nutrients other) => Nutrients(
    kcal: kcal == null || other.kcal == null ? null : kcal! + other.kcal!,
    protein: protein == null || other.protein == null
        ? null
        : protein! + other.protein!,
    carbs: carbs == null || other.carbs == null ? null : carbs! + other.carbs!,
    fat: fat == null || other.fat == null ? null : fat! + other.fat!,
    fibre: fibre == null || other.fibre == null ? null : fibre! + other.fibre!,
  );
  static Nutrients sum(Iterable<Nutrients> values) {
    final list = values.toList();
    if (list.isEmpty)
      return const Nutrients(kcal: 0, protein: 0, carbs: 0, fat: 0, fibre: 0);
    return list.reduce((a, b) => a + b);
  }

  bool get hasAny => [kcal, protein, carbs, fat, fibre].any((v) => v != null);
  bool get valid => [
    kcal,
    protein,
    carbs,
    fat,
    fibre,
  ].every((v) => v == null || (v.isFinite && v >= 0));
  Map<String, Object?> toJson() => {
    'kcal': kcal,
    'protein': protein,
    'carbs': carbs,
    'fat': fat,
    'fibre': fibre,
  };
  factory Nutrients.fromJson(Map<String, Object?> json) {
    final value = Nutrients(kcal: _num(json['kcal']), protein: _num(json['protein']),
      carbs: _num(json['carbs']), fat: _num(json['fat']), fibre: _num(json['fibre']));
    if (!value.valid) throw const FormatException('Invalid saved nutrients.');
    return value;
  }
}

class Serving {
  const Serving(this.label, this.baseQuantity);
  final String label;
  final double baseQuantity;
  Map<String, Object?> toJson() => {
    'label': label,
    'baseQuantity': baseQuantity,
  };
  factory Serving.fromJson(Map<String, Object?> json) => Serving(
    json['label'] as String,
    (json['baseQuantity'] as num).toDouble(),
  );
}

class Food {
  Food({
    required this.id,
    required this.name,
    required this.source,
    required this.quality,
    required this.basis,
    required this.per100,
    this.brand,
    this.barcode,
    this.servings = const [],
    this.favourite = false,
  });
  final String id, name, source;
  final NutritionQuality quality;
  final FoodBasis basis;
  final Nutrients per100;
  final String? brand, barcode;
  final List<Serving> servings;
  bool favourite;
  Nutrients forQuantity(double quantity) {
    if (!quantity.isFinite || quantity <= 0)
      throw ArgumentError.value(quantity);
    return per100.scale(quantity / 100);
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'source': source,
    'quality': quality.name,
    'basis': basis.name,
    'per100': per100.toJson(),
    'brand': brand,
    'barcode': barcode,
    'servings': servings.map((s) => s.toJson()).toList(),
    'favourite': favourite,
  };
  factory Food.fromJson(Map<String, Object?> json) => Food(
    id: json['id'] as String,
    name: json['name'] as String,
    source: json['source'] as String,
    quality: NutritionQuality.values.byName(json['quality'] as String),
    basis: FoodBasis.values.byName(json['basis'] as String),
    per100: Nutrients.fromJson(
      Map<String, Object?>.from(json['per100'] as Map),
    ),
    brand: json['brand'] as String?,
    barcode: json['barcode'] as String?,
    servings: ((json['servings'] as List?) ?? [])
        .map((v) => Serving.fromJson(Map<String, Object?>.from(v as Map)))
        .toList(),
    favourite: json['favourite'] as bool? ?? false,
  );
}

class MealItem {
  MealItem({String? id, required this.food, required this.quantity})
    : id = id ?? const Uuid().v4() {
    if (!quantity.isFinite || quantity <= 0 || quantity > 10000) {
      throw ArgumentError.value(quantity, 'quantity');
    }
  }
  final String id;
  final Food food;
  final double quantity; // grams or millilitres matching food.basis
  Nutrients get nutrients => food.forQuantity(quantity);
  Map<String, Object?> toJson() => {
    'id': id,
    'food': food.toJson(),
    'quantity': quantity,
  };
  factory MealItem.fromJson(Map<String, Object?> json) => MealItem(
    id: json['id'] as String,
    food: Food.fromJson(Map<String, Object?>.from(json['food'] as Map)),
    quantity: (json['quantity'] as num).toDouble(),
  );
}

class MealEntry {
  MealEntry({
    String? id,
    required this.localDate,
    required this.meal,
    required this.items,
    DateTime? createdAt,
  }) : id = id ?? const Uuid().v4(),
       createdAt = createdAt ?? DateTime.now().toUtc() {
    if (items.isEmpty) throw const FormatException('A meal needs food items.');
  }
  final String id, localDate;
  final MealKind meal;
  final List<MealItem> items;
  final DateTime createdAt;
  Nutrients get nutrients => Nutrients.sum(items.map((i) => i.nutrients));
  Map<String, Object?> toJson() => {
    'id': id,
    'localDate': localDate,
    'meal': meal.name,
    'items': items.map((i) => i.toJson()).toList(),
    'createdAt': createdAt.toUtc().toIso8601String(),
  };
  factory MealEntry.fromJson(Map<String, Object?> json) => MealEntry(
    id: json['id'] as String,
    localDate: json['localDate'] as String,
    meal: MealKind.values.byName(json['meal'] as String),
    items: (json['items'] as List)
        .map((v) => MealItem.fromJson(Map<String, Object?>.from(v as Map)))
        .toList(),
    createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
  );
}

class WaterEntry {
  WaterEntry({
    String? id,
    required this.localDate,
    required this.millilitres,
    DateTime? createdAt,
  }) : id = id ?? const Uuid().v4(),
       createdAt = createdAt ?? DateTime.now().toUtc() {
    if (millilitres <= 0 || millilitres > 5000) {
      throw ArgumentError.value(millilitres, 'millilitres');
    }
  }
  final String id, localDate;
  final int millilitres;
  final DateTime createdAt;
  Map<String, Object?> toJson() => {
    'id': id,
    'localDate': localDate,
    'millilitres': millilitres,
    'createdAt': createdAt.toIso8601String(),
  };
  factory WaterEntry.fromJson(Map<String, Object?> json) => WaterEntry(
    id: json['id'] as String,
    localDate: json['localDate'] as String,
    millilitres: json['millilitres'] as int,
    createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
  );
}

class NutritionGoals {
  const NutritionGoals({
    this.kcal,
    this.protein,
    this.carbs,
    this.fat,
    this.fibre,
    this.waterMl,
  });
  final double? kcal, protein, carbs, fat, fibre;
  final int? waterMl;
  Map<String, Object?> toJson() => {
    'kcal': kcal,
    'protein': protein,
    'carbs': carbs,
    'fat': fat,
    'fibre': fibre,
    'waterMl': waterMl,
  };
  factory NutritionGoals.fromJson(Map<String, Object?> json) {
    final value = NutritionGoals(kcal: _num(json['kcal']), protein: _num(json['protein']),
      carbs: _num(json['carbs']), fat: _num(json['fat']), fibre: _num(json['fibre']),
      waterMl: json['waterMl'] as int?);
    if (!value.valid) throw const FormatException('Invalid saved goals.');
    return value;
  }
  bool get valid =>
      [
        kcal,
        protein,
        carbs,
        fat,
        fibre,
      ].every((v) => v == null || (v.isFinite && v > 0)) &&
      (waterMl == null || waterMl! > 0);
}

class Recipe {
  Recipe({
    String? id,
    required this.name,
    required this.ingredients,
    required this.yieldServings,
  }) : id = id ?? const Uuid().v4() {
    if (name.trim().isEmpty || ingredients.isEmpty ||
        !yieldServings.isFinite || yieldServings <= 0) {
      throw const FormatException('Invalid recipe.');
    }
  }
  final String id, name;
  final List<MealItem> ingredients;
  final double yieldServings;
  Nutrients get total => Nutrients.sum(ingredients.map((i) => i.nutrients));
  Nutrients get perServing => total.scale(1 / yieldServings);
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'ingredients': ingredients.map((i) => i.toJson()).toList(),
    'yieldServings': yieldServings,
  };
  factory Recipe.fromJson(Map<String, Object?> json) => Recipe(
    id: json['id'] as String,
    name: json['name'] as String,
    ingredients: (json['ingredients'] as List)
        .map((v) => MealItem.fromJson(Map<String, Object?>.from(v as Map)))
        .toList(),
    yieldServings: (json['yieldServings'] as num).toDouble(),
  );
}

class SavedMeal {
  SavedMeal({String? id, required this.name, required this.items})
    : id = id ?? const Uuid().v4();
  final String id, name;
  final List<MealItem> items;
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'items': items.map((i) => i.toJson()).toList(),
  };
  factory SavedMeal.fromJson(Map<String, Object?> json) => SavedMeal(
    id: json['id'] as String,
    name: json['name'] as String,
    items: (json['items'] as List)
        .map((v) => MealItem.fromJson(Map<String, Object?>.from(v as Map)))
        .toList(),
  );
}
