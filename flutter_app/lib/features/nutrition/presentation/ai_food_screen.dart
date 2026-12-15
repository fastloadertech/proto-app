import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../../core/theme/proto_theme.dart';
import '../data/ai_recognition.dart';
import '../domain/nutrition_models.dart';

class AiFoodScreen extends StatefulWidget {
  const AiFoodScreen({super.key, this.provider});
  final AiRecognitionProvider? provider;
  @override
  State<AiFoodScreen> createState() => _AiFoodScreenState();
}

class _AiFoodScreenState extends State<AiFoodScreen> {
  static const backendUrl = String.fromEnvironment('PROTO_AI_DEV_URL');
  final token = TextEditingController();
  FoodImage? image;
  List<_SuggestionEditor> editors = [];
  bool consent = false, busy = false;
  String? error;
  @override
  void dispose() {
    token.dispose();
    for (final e in editors) {
      e.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 80,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final validated = FoodImage.validate(bytes);
      if (mounted)
        setState(() {
          image = validated;
          error = null;
          for (final e in editors) {
            e.dispose();
          }
          editors = [];
        });
    } catch (e) {
      if (mounted)
        setState(
          () => error = e is FormatException
              ? e.message
              : 'Could not open this image.',
        );
    }
  }

  Future<void> _recognize() async {
    if (image == null || !consent || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final provider =
          widget.provider ?? DevBackendAiProvider(baseUrl: backendUrl);
      final suggestions = await provider.recognize(
        image!,
        accessToken: token.text.trim(),
      );
      if (mounted)
        setState(() {
          for (final e in editors) {
            e.dispose();
          }
          editors = suggestions.map(_SuggestionEditor.new).toList();
          if (editors.isEmpty)
            error = 'No foods identified. Use manual food search instead.';
        });
    } catch (e) {
      if (mounted)
        setState(() => error = e.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _confirm() {
    if (editors.isEmpty || editors.any((e) => !e.reviewed)) {
      setState(
        () => error = 'Review and confirm every suggested item before saving.',
      );
      return;
    }
    try {
      final items = editors.map((e) => e.toItem()).toList();
      Navigator.pop(context, items);
    } catch (_) {
      setState(
        () => error = 'Check all names, quantities and nutrient values.',
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('AI food photo')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 700),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Photo recognition is a suggestion, not a nutrition measurement.',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            const Text(
              'Check each food, ingredient and portion. Hidden oil, sauces and exact weights cannot be known from a photo. No image is saved to your diary.',
            ),
            if (backendUrl.isEmpty && widget.provider == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'AI recognition is unavailable: a development backend and provider keys are not configured.',
                  style: TextStyle(color: Colors.orangeAccent),
                ),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _pick(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt),
                  label: const Text('Take photo'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _pick(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Choose image'),
                ),
              ],
            ),
            if (image != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Image.memory(
                  Uint8List.fromList(image!.bytes),
                  height: 180,
                  fit: BoxFit.contain,
                ),
              ),
            CheckboxListTile(
              value: consent,
              onChanged: (value) => setState(() => consent = value ?? false),
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'I agree to send this photo to the configured AI provider for this request.',
              ),
            ),
            if (backendUrl.isNotEmpty || widget.provider != null)
              TextField(
                controller: token,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Development access token',
                  helperText: 'Entered at runtime; not saved in the diary',
                ),
              ),
            FilledButton(
              onPressed:
                  image == null ||
                      !consent ||
                      busy ||
                      (backendUrl.isEmpty && widget.provider == null)
                  ? null
                  : _recognize,
              child: Text(busy ? 'Analyzing…' : 'Analyze photo'),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  error!,
                  style: const TextStyle(color: Colors.orangeAccent),
                ),
              ),
            for (var i = 0; i < editors.length; i++) _editorCard(editors[i], i),
            if (editors.isNotEmpty)
              FilledButton(
                onPressed: _confirm,
                child: const Text('Confirm and add meal'),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _editorCard(_SuggestionEditor e, int index) => Card(
    margin: const EdgeInsets.symmetric(vertical: 8),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Item ${index + 1} • ${e.suggestion.needsClarification ? 'Clarification needed' : 'Estimated'}',
            style: const TextStyle(
              color: ProtoColors.lime,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            'Confidence: ${e.suggestion.confidence == null ? 'unknown' : '${(e.suggestion.confidence! * 100).round()}%'} • ${e.suggestion.source}',
          ),
          TextField(
            controller: e.name,
            decoration: const InputDecoration(labelText: 'Food name'),
          ),
          TextField(
            controller: e.ingredients,
            decoration: const InputDecoration(
              labelText: 'Possible ingredients (edit; comma separated)',
            ),
          ),
          TextField(
            controller: e.grams,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Estimated portion (grams)',
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Nutrients per 100 g; blank means unknown',
            style: TextStyle(color: ProtoColors.muted, fontSize: 11),
          ),
          for (var i = 0; i < e.nutrients.length; i++)
            TextField(
              controller: e.nutrients[i],
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: [
                  'kcal',
                  'Protein g',
                  'Carbs g',
                  'Fat g',
                  'Fibre g',
                ][i],
              ),
            ),
          CheckboxListTile(
            value: e.reviewed,
            onChanged: (value) => setState(() => e.reviewed = value ?? false),
            contentPadding: EdgeInsets.zero,
            title: const Text('I reviewed this item and its portion'),
          ),
          TextButton.icon(
            onPressed: () => setState(() {
              editors.removeAt(index);
              e.dispose();
            }),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Remove item'),
          ),
        ],
      ),
    ),
  );
}

class _SuggestionEditor {
  _SuggestionEditor(this.suggestion)
    : name = TextEditingController(text: suggestion.name),
      ingredients = TextEditingController(
        text: suggestion.ingredients.join(', '),
      ),
      grams = TextEditingController(
        text: suggestion.grams?.toStringAsFixed(0) ?? '',
      ),
      nutrients =
          [
                suggestion.per100.kcal,
                suggestion.per100.protein,
                suggestion.per100.carbs,
                suggestion.per100.fat,
                suggestion.per100.fibre,
              ]
              .map(
                (v) => TextEditingController(text: v?.toStringAsFixed(1) ?? ''),
              )
              .toList();
  final AiFoodSuggestion suggestion;
  final TextEditingController name, ingredients, grams;
  final List<TextEditingController> nutrients;
  bool reviewed = false;
  MealItem toItem() {
    final amount = double.parse(grams.text.trim());
    if (!amount.isFinite ||
        amount <= 0 ||
        amount > 2000 ||
        name.text.trim().isEmpty) {
      throw const FormatException('Invalid item.');
    }
    double? at(int i) => nutrients[i].text.trim().isEmpty
        ? null
        : double.parse(nutrients[i].text.trim());
    final values = Nutrients(
      kcal: at(0),
      protein: at(1),
      carbs: at(2),
      fat: at(3),
      fibre: at(4),
    );
    if (!values.valid) throw const FormatException('Invalid nutrients.');
    return MealItem(
      food: Food(
        id: const Uuid().v4(),
        name: name.text.trim(),
        source:
            'AI suggestion + ${suggestion.source}; ingredients reviewed: ${ingredients.text.trim()}',
        quality: NutritionQuality.estimated,
        basis: FoodBasis.grams,
        per100: values,
      ),
      quantity: amount,
    );
  }

  void dispose() {
    name.dispose();
    ingredients.dispose();
    grams.dispose();
    for (final c in nutrients) {
      c.dispose();
    }
  }
}
