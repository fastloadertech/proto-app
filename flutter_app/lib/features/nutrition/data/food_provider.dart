import 'dart:convert';
import 'package:http/http.dart' as http;

import '../domain/nutrition_models.dart';

/// Open Food Facts data is community contributed and may be incomplete.
abstract interface class FoodProvider {
  Future<Food?> barcode(String code);
  Future<List<Food>> search(String query);
}

class OpenFoodFactsProvider implements FoodProvider {
  OpenFoodFactsProvider({http.Client? client})
    : _client = client ?? http.Client();
  final http.Client _client;
  static const _fields =
      'code,product_name,brands,nutriments,serving_size,quantity,nutrition_data_per';
  static const _headers = {
    'User-Agent': 'ProtoNutrition/0.1 (local development)',
    'Accept': 'application/json',
  };

  @override
  Future<Food?> barcode(String code) async {
    if (!RegExp(r'^\d{8,14}$').hasMatch(code))
      throw const FormatException('Enter an 8–14 digit barcode.');
    final url = Uri.https(
      'world.openfoodfacts.org',
      '/api/v2/product/$code.json',
      {'fields': _fields},
    );
    final response = await _client
        .get(url, headers: _headers)
        .timeout(const Duration(seconds: 12));
    if (response.statusCode == 429)
      throw StateError('Food database rate limit reached. Try later.');
    if (response.statusCode != 200)
      throw StateError('Food database is unavailable.');
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    if (json['status'] != 1 || json['product'] is! Map) return null;
    return parseProduct(Map<String, dynamic>.from(json['product'] as Map));
  }

  @override
  Future<List<Food>> search(String query) async {
    final clean = query.trim();
    if (clean.length < 2 || clean.length > 80) return [];
    // Explicit search only: OFF limits search requests to 10/min/IP.
    final url = Uri.https('world.openfoodfacts.org', '/cgi/search.pl', {
      'search_terms': clean,
      'search_simple': '1',
      'action': 'process',
      'json': '1',
      'page_size': '20',
      'fields': _fields,
    });
    final response = await _client
        .get(url, headers: _headers)
        .timeout(const Duration(seconds: 12));
    if (response.statusCode == 429)
      throw StateError('Food database rate limit reached. Try later.');
    if (response.statusCode != 200)
      throw StateError('Food database is unavailable.');
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    return ((json['products'] as List?) ?? [])
        .whereType<Map>()
        .map((raw) => parseProduct(Map<String, dynamic>.from(raw)))
        .whereType<Food>()
        .toList();
  }

  static Food? parseProduct(Map<String, dynamic> raw) {
    final name = (raw['product_name'] as String? ?? '').trim();
    if (name.isEmpty) return null;
    final code = (raw['code'] as String? ?? '').trim();
    final nutriments = raw['nutriments'] is Map
        ? Map<String, dynamic>.from(raw['nutriments'] as Map)
        : <String, dynamic>{};
    double? number(String key) {
      final value = nutriments[key];
      if (value is! num || !value.isFinite || value < 0) return null;
      return value.toDouble();
    }

    // Package volume does not establish the unit of its nutrition label.
    final basis = raw['nutrition_data_per'] == '100ml'
        ? FoodBasis.millilitres : FoodBasis.grams;
    final energy = number('energy-kcal_100g');
    final servingText = (raw['serving_size'] as String? ?? '').trim();
    final servingMatch = RegExp(
      r'^(\d+(?:\.\d+)?)\s*(g|ml)\b',
      caseSensitive: false,
    ).firstMatch(servingText);
    final servings = <Serving>[];
    if (servingMatch != null &&
        ((basis == FoodBasis.grams &&
                servingMatch.group(2)!.toLowerCase() == 'g') ||
            (basis == FoodBasis.millilitres &&
                servingMatch.group(2)!.toLowerCase() == 'ml'))) {
      final amount = double.tryParse(servingMatch.group(1)!);
      if (amount != null && amount > 0 && amount <= 2000) {
        servings.add(Serving(servingText, amount));
      }
    }
    return Food(
      id: code.isEmpty ? 'off:$name' : 'off:$code',
      name: name,
      brand: raw['brands'] as String?,
      barcode: code.isEmpty ? null : code,
      source: 'Open Food Facts (ODbL)',
      quality: NutritionQuality.providerLabel,
      basis: basis,
      servings: servings,
      per100: Nutrients(
        kcal: energy,
        protein: number('proteins_100g'),
        carbs: number('carbohydrates_100g'),
        fat: number('fat_100g'),
        fibre: number('fiber_100g'),
      ),
    );
  }
}

/// Search prompts only. No nutrient amount is assigned to these names.
const commonFoodNames = [
  'Idli',
  'Dosa',
  'Sambar',
  'Coconut chutney',
  'Rice',
  'Roti',
  'Chapati',
  'Dal',
  'Paneer',
  'Curd',
  'Milk',
  'Egg',
  'Chicken',
  'Fish',
  'Banana',
  'Apple',
  'Mango',
  'Spinach',
  'Potato',
  'Almonds',
  'Peanuts',
  'Chia seeds',
  'Oats',
  'Bread',
  'Pasta',
];
