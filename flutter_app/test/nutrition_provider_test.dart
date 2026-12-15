import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:proto/features/nutrition/data/food_provider.dart';
import 'package:proto/features/nutrition/domain/nutrition_models.dart';
import 'package:proto/features/nutrition/data/ai_recognition.dart';

void main() {
  test(
    'barcode lookup parses community label and preserves missing fibre',
    () async {
      final provider = OpenFoodFactsProvider(
        client: MockClient((request) async {
          expect(request.url.path, '/api/v2/product/12345678.json');
          expect(request.headers['User-Agent'], contains('ProtoNutrition'));
          return http.Response(
            '{"status":1,"product":{"code":"12345678",'
            '"product_name":"Snack","brands":"Brand","nutriments":{'
            '"energy-kcal_100g":250,"proteins_100g":10},"serving_size":"30 g"}}',
            200,
          );
        }),
      );
      final food = await provider.barcode('12345678');
      expect(food?.name, 'Snack');
      expect(food?.per100.kcal, 250);
      expect(food?.per100.fibre, isNull);
      expect(food?.servings.single.baseQuantity, 30);
      final drink = OpenFoodFactsProvider.parseProduct({
        'code': '87654321', 'product_name': 'Drink', 'quantity': '250 ml',
        'nutrition_data_per': '100ml', 'serving_size': '250 ml',
        'nutriments': {'energy-kcal_100g': 40},
      });
      expect(drink?.basis, FoodBasis.millilitres);
      expect(drink?.servings.single.baseQuantity, 250);
      final ambiguous = OpenFoodFactsProvider.parseProduct({
        'code': '87654322', 'product_name': 'Ambiguous drink', 'quantity': '250 ml',
        'serving_size': '250 ml', 'nutriments': {'energy-kcal_100g': 40},
      });
      expect(ambiguous?.basis, FoodBasis.grams);
      expect(ambiguous?.servings, isEmpty);
    },
  );
  test(
    'unknown barcode returns null; invalid code and rate limit are explicit',
    () async {
      final unknown = OpenFoodFactsProvider(
        client: MockClient((_) async => http.Response('{"status":0}', 200)),
      );
      expect(await unknown.barcode('12345678'), isNull);
      expect(() => unknown.barcode('bad'), throwsFormatException);
      final limited = OpenFoodFactsProvider(
        client: MockClient((_) async => http.Response('', 429)),
      );
      expect(() => limited.barcode('12345678'), throwsStateError);
    },
  );
  test('AI development client parses estimates and rejects unconfigured backend', () async {
    final client = DevBackendAiProvider(baseUrl: 'http://localhost:3201',
      client: MockClient((request) async {
        expect(request.url.path, '/api/v1/nutrition/recognize');
        expect(request.headers['X-Proto-AI-Dev-Token'], 'test-access');
        return http.Response('{"data":{"items":[{"name":"Idli","ingredients":[],"grams":null,'
          '"confidence":0.4,"source":"No reliable food composition match","per100":{}}]}}', 200);
      }));
    final image = FoodImage.validate(Uint8List.fromList([0xff, 0xd8, 0xff, 0]));
    final result = await client.recognize(image, accessToken: 'test-access');
    expect(result.single.needsClarification, isTrue);
    expect(result.single.per100.kcal, isNull);
    expect(() => DevBackendAiProvider(baseUrl: '').recognize(image, accessToken: 'x'), throwsStateError);
  });
}
