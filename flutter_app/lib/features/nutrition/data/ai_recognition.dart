import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

import '../domain/nutrition_models.dart';

class FoodImage {
  const FoodImage(this.bytes, this.mimeType);
  final Uint8List bytes;
  final String mimeType;
  static FoodImage validate(Uint8List bytes) {
    if (bytes.isEmpty || bytes.length > 2 * 1024 * 1024) {
      throw const FormatException('Choose a food image smaller than 2 MB.');
    }
    final jpeg =
        bytes.length > 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff;
    final png =
        bytes.length > 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4e &&
        bytes[3] == 0x47;
    final webp =
        bytes.length > 12 &&
        ascii.decode(bytes.sublist(0, 4), allowInvalid: true) == 'RIFF' &&
        ascii.decode(bytes.sublist(8, 12), allowInvalid: true) == 'WEBP';
    if (!jpeg && !png && !webp)
      throw const FormatException('Choose a JPEG, PNG or WebP image.');
    return FoodImage(
      bytes,
      jpeg
          ? 'image/jpeg'
          : png
          ? 'image/png'
          : 'image/webp',
    );
  }
}

class AiFoodSuggestion {
  const AiFoodSuggestion({
    required this.name,
    required this.ingredients,
    required this.grams,
    required this.confidence,
    required this.source,
    required this.per100,
  });
  final String name, source;
  final List<String> ingredients;
  final double? grams, confidence;
  final Nutrients per100;
  bool get needsClarification =>
      grams == null ||
      confidence == null ||
      confidence! < 0.6 ||
      !per100.hasAny;
  static AiFoodSuggestion fromJson(Map<String, dynamic> json) {
    double? number(Object? raw) =>
        raw is num && raw.isFinite && raw >= 0 ? raw.toDouble() : null;
    final name = (json['name'] as String? ?? '').trim();
    if (name.isEmpty || name.length > 120)
      throw const FormatException('Invalid AI food name.');
    final grams = number(json['grams']);
    if (grams != null && (grams <= 0 || grams > 2000))
      throw const FormatException('Invalid AI portion.');
    final confidence = number(json['confidence']);
    if (confidence != null && confidence > 1)
      throw const FormatException('Invalid AI confidence.');
    final data = json['per100'] is Map
        ? Map<String, dynamic>.from(json['per100'] as Map)
        : <String, dynamic>{};
    final nutrients = Nutrients(
      kcal: number(data['kcal']),
      protein: number(data['protein']),
      carbs: number(data['carbs']),
      fat: number(data['fat']),
      fibre: number(data['fibre']),
    );
    return AiFoodSuggestion(
      name: name,
      grams: grams,
      confidence: confidence,
      source: (json['source'] as String? ?? 'No composition match').trim(),
      ingredients: ((json['ingredients'] as List?) ?? [])
          .whereType<String>()
          .take(12)
          .toList(),
      per100: nutrients,
    );
  }
}

abstract interface class AiRecognitionProvider {
  Future<List<AiFoodSuggestion>> recognize(
    FoodImage image, {
    required String accessToken,
  });
}

class DevBackendAiProvider implements AiRecognitionProvider {
  DevBackendAiProvider({required this.baseUrl, http.Client? client})
    : _client = client ?? http.Client();
  final String baseUrl;
  final http.Client _client;
  @override
  Future<List<AiFoodSuggestion>> recognize(
    FoodImage image, {
    required String accessToken,
  }) async {
    final uri = Uri.tryParse(baseUrl);
    if (uri == null ||
        !uri.hasScheme ||
        !uri.hasAuthority ||
        !(uri.scheme == 'https' ||
            (uri.scheme == 'http' && uri.host == 'localhost'))) {
      throw StateError('AI development backend is not configured.');
    }
    if (accessToken.isEmpty)
      throw StateError('Enter the development access token.');
    final response = await _client
        .post(
          uri.resolve('/api/v1/nutrition/recognize'),
          headers: {
            'Content-Type': 'application/json',
            'X-Proto-AI-Dev-Token': accessToken,
          },
          body: jsonEncode({
            'imageBase64': base64Encode(image.bytes),
            'mimeType': image.mimeType,
          }),
        )
        .timeout(const Duration(seconds: 45));
    if (response.statusCode == 503)
      throw StateError(
        'AI provider or food composition data is not configured.',
      );
    if (response.statusCode == 429)
      throw StateError('AI request limit reached. Try later.');
    if (response.statusCode != 200)
      throw StateError(
        'AI recognition failed. Check development access and retry.',
      );
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final payload = body['data'] is Map
        ? Map<String, dynamic>.from(body['data'] as Map)
        : body;
    final raw = payload['items'];
    if (raw is! List || raw.length > 8)
      throw const FormatException('Invalid AI response.');
    return raw
        .map(
          (item) =>
              AiFoodSuggestion.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }
}
