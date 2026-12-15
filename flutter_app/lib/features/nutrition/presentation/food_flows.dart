import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:uuid/uuid.dart';

import '../../../core/theme/proto_theme.dart';
import '../data/food_provider.dart';
import '../data/nutrition_controller.dart';
import '../domain/nutrition_models.dart';
import 'nutrition_screen.dart' show nutrientText;

class FoodSearchScreen extends StatefulWidget {
  const FoodSearchScreen({super.key, required this.controller});
  final NutritionController controller;
  @override
  State<FoodSearchScreen> createState() => _FoodSearchScreenState();
}

class _FoodSearchScreenState extends State<FoodSearchScreen> {
  final query = TextEditingController();
  List<Food> results = [];
  bool loading = false;
  String? error;
  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  Future<void> _remote() async {
    if (query.text.trim().length < 2) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final found = await widget.controller.searchProvider(query.text);
      if (mounted) setState(() => results = found);
    } catch (_) {
      if (mounted)
        setState(
          () =>
              error = 'Food search is unavailable or rate limited. Try later.',
        );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _select(Food food) async {
    final item = await Navigator.push<MealItem>(
      context,
      MaterialPageRoute(builder: (_) => FoodQuantityScreen(food: food)),
    );
    if (item == null || !mounted) return;
    try {
      await widget.controller.putFood(food);
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Food could not be saved locally.')),
        );
      return;
    }
    if (mounted) Navigator.pop(context, item);
  }

  @override
  Widget build(BuildContext context) {
    final local = widget.controller.searchLocal(query.text);
    final names = commonFoodNames
        .where(
          (name) =>
              query.text.trim().isNotEmpty &&
              name.toLowerCase().contains(query.text.trim().toLowerCase()) &&
              !local.any(
                (food) => food.name.toLowerCase() == name.toLowerCase(),
              ),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Find food')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 750),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              TextField(
                controller: query,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _remote(),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  labelText: 'Food name',
                  hintText: 'Try idli, paneer or banana',
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  FilledButton.icon(
                    onPressed: loading ? null : _remote,
                    icon: const Icon(Icons.public),
                    label: const Text('Search Open Food Facts'),
                  ),
                  const SizedBox(width: 8),
                  if (loading) const CircularProgressIndicator(),
                ],
              ),
              const Text(
                'Online search runs only when tapped. Results are community contributed and may be incomplete.',
                style: TextStyle(color: ProtoColors.muted, fontSize: 11),
              ),
              if (error != null)
                Text(
                  error!,
                  style: const TextStyle(color: Colors.orangeAccent),
                ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () async {
                  final food = await Navigator.push<Food>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CustomFoodScreen(initialName: query.text),
                    ),
                  );
                  if (food != null) _select(food);
                },
                icon: const Icon(Icons.add),
                label: const Text('Create food from your label'),
              ),
              if (query.text.isEmpty) ...[
                const SizedBox(height: 18),
                const Text(
                  'Recent and favourites',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                for (final food in {
                  ...widget.controller.favourites,
                  ...widget.controller.recentFoods,
                })
                  _foodTile(food),
              ],
              if (local.isNotEmpty) ...[
                const SizedBox(height: 18),
                const Text(
                  'Your foods',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                for (final food in local) _foodTile(food),
              ],
              if (names.isNotEmpty) ...[
                const SizedBox(height: 18),
                const Text(
                  'Common food names',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const Text(
                  'Names only. Enter nutrition from a label or choose an online result.',
                  style: TextStyle(color: ProtoColors.muted, fontSize: 11),
                ),
                for (final name in names)
                  ListTile(
                    title: Text(name),
                    subtitle: const Text('No verified nutrient data'),
                    onTap: () async {
                      final food = await Navigator.push<Food>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CustomFoodScreen(initialName: name),
                        ),
                      );
                      if (food != null) _select(food);
                    },
                  ),
              ],
              if (results.isNotEmpty) ...[
                const SizedBox(height: 18),
                const Text(
                  'Open Food Facts results',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                for (final food in results) _foodTile(food),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _foodTile(Food food) => ListTile(
    title: Text(food.name),
    subtitle: Text(
      '${food.brand ?? food.source} • ${nutrientText(food.per100.kcal, 'kcal/100')} • ${food.per100.hasAny ? 'Values available' : 'Nutrition missing'}',
    ),
    trailing: widget.controller.foods.any((saved) => saved.id == food.id)
        ? PopupMenuButton<String>(
            onSelected: (action) async {
              try {
                if (action == 'favourite') {
                  await widget.controller.toggleFavourite(food);
                } else if (action == 'delete') {
                  await widget.controller.deleteFood(food.id);
                } else if (action == 'edit') {
                  final edited = await Navigator.push<Food>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CustomFoodScreen(existing: food),
                    ),
                  );
                  if (edited != null) await widget.controller.putFood(edited);
                }
                if (mounted) setState(() {});
              } catch (_) {
                if (mounted)
                  setState(() => error = 'Could not update this food.');
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'favourite',
                child: Text(food.favourite ? 'Remove favourite' : 'Favourite'),
              ),
              if (food.quality == NutritionQuality.userEntered)
                const PopupMenuItem(
                  value: 'edit',
                  child: Text('Edit custom food'),
                ),
              const PopupMenuItem(
                value: 'delete',
                child: Text('Remove from foods'),
              ),
            ],
          )
        : null,
    onTap: () => _select(food),
  );
}

class FoodQuantityScreen extends StatefulWidget {
  const FoodQuantityScreen({super.key, required this.food});
  final Food food;
  @override
  State<FoodQuantityScreen> createState() => _FoodQuantityScreenState();
}

class _FoodQuantityScreenState extends State<FoodQuantityScreen> {
  final input = TextEditingController(text: '100');
  Serving? serving;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final food = widget.food;
    final amount = double.tryParse(input.text.trim());
    final base = serving == null
        ? amount
        : amount == null
        ? null
        : amount * serving!.baseQuantity;
    final nutrients = base == null || base <= 0
        ? const Nutrients()
        : food.forQuantity(base);
    return Scaffold(
      appBar: AppBar(title: Text(food.name)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 650),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (food.brand != null)
                Text(
                  food.brand!,
                  style: const TextStyle(color: ProtoColors.muted),
                ),
              Text(
                '${food.source} • ${food.quality == NutritionQuality.providerLabel ? 'Community supplied label, unverified by Proto' : food.quality.name}',
              ),
              const SizedBox(height: 16),
              DropdownButton<Serving?>(
                isExpanded: true,
                value: serving,
                items: [
                  DropdownMenuItem<Serving?>(
                    value: null,
                    child: Text(
                      food.basis == FoodBasis.grams ? 'Grams' : 'Millilitres',
                    ),
                  ),
                  for (final item in food.servings)
                    DropdownMenuItem<Serving?>(
                      value: item,
                      child: Text(
                        '${item.label} (${item.baseQuantity} ${food.basis == FoodBasis.grams ? 'g' : 'ml'})',
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => serving = value),
              ),
              TextField(
                controller: input,
                onChanged: (_) => setState(() {}),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: serving == null
                      ? 'Quantity'
                      : 'Number of servings',
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Total: ${base == null ? '—' : base.toStringAsFixed(1)} ${food.basis == FoodBasis.grams ? 'g' : 'ml'}',
              ),
              for (final line in [
                ('Calories', nutrients.kcal, 'kcal'),
                ('Protein', nutrients.protein, 'g'),
                ('Carbohydrates', nutrients.carbs, 'g'),
                ('Fat', nutrients.fat, 'g'),
                ('Fibre', nutrients.fibre, 'g'),
              ])
                ListTile(
                  title: Text(line.$1),
                  trailing: Text(nutrientText(line.$2, line.$3)),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: base == null || base <= 0 || base > 10000
                    ? null
                    : () => Navigator.pop(
                        context,
                        MealItem(food: food, quantity: base),
                      ),
                child: const Text('Add to diary'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CustomFoodScreen extends StatefulWidget {
  const CustomFoodScreen({
    super.key,
    this.initialName = '',
    this.barcode,
    this.existing,
  });
  final String initialName;
  final String? barcode;
  final Food? existing;
  @override
  State<CustomFoodScreen> createState() => _CustomFoodScreenState();
}

class _CustomFoodScreenState extends State<CustomFoodScreen> {
  late final name = TextEditingController(
    text: widget.existing?.name ?? widget.initialName,
  );
  late final nutrients = [
    widget.existing?.per100.kcal,
    widget.existing?.per100.protein,
    widget.existing?.per100.carbs,
    widget.existing?.per100.fat,
    widget.existing?.per100.fibre,
  ].map((v) => TextEditingController(text: v?.toString() ?? '')).toList();
  late final measureName = TextEditingController(
    text: widget.existing?.servings.firstOrNull?.label ?? '',
  );
  late final measureAmount = TextEditingController(
    text: widget.existing?.servings.firstOrNull?.baseQuantity.toString() ?? '',
  );
  late FoodBasis basis = widget.existing?.basis ?? FoodBasis.grams;
  @override
  void dispose() {
    name.dispose();
    measureName.dispose();
    measureAmount.dispose();
    for (final c in nutrients) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const labels = [
      'Calories (kcal)',
      'Protein (g)',
      'Carbohydrates (g)',
      'Fat (g)',
      'Fibre (g)',
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Create food')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 650),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text(
                'Enter values from your package label or recipe. Blank values stay unknown.',
              ),
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Food name'),
              ),
              DropdownButton<FoodBasis>(
                isExpanded: true,
                value: basis,
                items: const [
                  DropdownMenuItem(
                    value: FoodBasis.grams,
                    child: Text('Per 100 grams'),
                  ),
                  DropdownMenuItem(
                    value: FoodBasis.millilitres,
                    child: Text('Per 100 millilitres'),
                  ),
                ],
                onChanged: (value) => setState(() => basis = value!),
              ),
              for (var i = 0; i < 5; i++)
                TextField(
                  controller: nutrients[i],
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(labelText: labels[i]),
                ),
              const SizedBox(height: 12),
              const Text(
                'Optional household serving',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              TextField(
                controller: measureName,
                decoration: const InputDecoration(
                  labelText: 'Name, e.g. cup or piece',
                ),
              ),
              TextField(
                controller: measureAmount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText:
                      'Amount in ${basis == FoodBasis.grams ? 'grams' : 'millilitres'}',
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  double? at(int i) {
                    final text = nutrients[i].text.trim();
                    if (text.isEmpty) return null;
                    return double.tryParse(text);
                  }

                  final invalidText = List.generate(5, (i) => i).any(
                    (i) => nutrients[i].text.trim().isNotEmpty && at(i) == null,
                  );
                  final values = Nutrients(
                    kcal: at(0),
                    protein: at(1),
                    carbs: at(2),
                    fat: at(3),
                    fibre: at(4),
                  );
                  final servingAmount = double.tryParse(
                    measureAmount.text.trim(),
                  );
                  if (name.text.trim().isEmpty ||
                      invalidText ||
                      !values.valid ||
                      (measureName.text.isNotEmpty &&
                          (servingAmount == null || servingAmount <= 0))) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Check the name, nutrient values and serving amount.',
                        ),
                      ),
                    );
                    return;
                  }
                  Navigator.pop(
                    context,
                    Food(
                      id: widget.existing?.id ?? const Uuid().v4(),
                      name: name.text.trim(),
                      source: 'Your entry',
                      quality: NutritionQuality.userEntered,
                      basis: basis,
                      per100: values,
                      barcode: widget.existing?.barcode ?? widget.barcode,
                      favourite: widget.existing?.favourite ?? false,
                      servings: measureName.text.trim().isEmpty
                          ? []
                          : [Serving(measureName.text.trim(), servingAmount!)],
                    ),
                  );
                },
                child: const Text('Save food'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class BarcodeFoodScreen extends StatefulWidget {
  const BarcodeFoodScreen({super.key, this.provider, this.controller});
  final FoodProvider? provider;
  final NutritionController? controller;
  @override
  State<BarcodeFoodScreen> createState() => _BarcodeFoodScreenState();
}

class _BarcodeFoodScreenState extends State<BarcodeFoodScreen> {
  final input = TextEditingController();
  bool scanning = false, loading = false;
  String? error;
  late final FoodProvider provider = widget.provider ?? OpenFoodFactsProvider();
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> _lookup(String code) async {
    if (loading) return;
    setState(() {
      loading = true;
      scanning = false;
      error = null;
      input.text = code;
    });
    try {
      final food = await provider.barcode(code);
      if (!mounted) return;
      if (food == null) {
        setState(
          () => error = 'Unknown barcode. Create this product from its label.',
        );
        return;
      }
      final item = await Navigator.push<MealItem>(
        context,
        MaterialPageRoute(builder: (_) => FoodQuantityScreen(food: food)),
      );
      if (item != null && mounted) {
        await widget.controller?.putFood(food);
        if (mounted) Navigator.pop(context, item);
      }
    } catch (exception) {
      if (mounted)
        setState(
          () => error = exception is FormatException
              ? 'Enter an 8–14 digit barcode.'
              : 'Lookup is unavailable. Try again later.',
        );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Scan packaged food')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 650),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Scan a product barcode or enter it below. Camera requires permission and a supported browser or device.',
            ),
            const SizedBox(height: 12),
            if (scanning)
              SizedBox(
                height: 250,
                child: MobileScanner(
                  errorBuilder: (context, error) => const Center(
                    child: Text('Camera unavailable. Enter the barcode below.'),
                  ),
                  onDetect: (capture) {
                    final code = capture.barcodes.firstOrNull?.rawValue;
                    if (code != null) _lookup(code);
                  },
                ),
              )
            else
              OutlinedButton.icon(
                onPressed: () => setState(() => scanning = true),
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Open camera'),
              ),
            TextField(
              controller: input,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Barcode digits'),
            ),
            FilledButton(
              onPressed: loading ? null : () => _lookup(input.text.trim()),
              child: Text(loading ? 'Looking up…' : 'Look up product'),
            ),
            if (error != null)
              Text(error!, style: const TextStyle(color: Colors.orangeAccent)),
            TextButton(
              onPressed: () async {
                final food = await Navigator.push<Food>(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        CustomFoodScreen(barcode: input.text.trim()),
                  ),
                );
                if (food == null || !context.mounted) return;
                final item = await Navigator.push<MealItem>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => FoodQuantityScreen(food: food),
                  ),
                );
                if (item != null && context.mounted) {
                  try {
                    await widget.controller?.putFood(food);
                    if (context.mounted) Navigator.pop(context, item);
                  } catch (_) {
                    if (context.mounted) setState(() => error = 'Food could not be saved locally.');
                  }
                }
              },
              child: const Text('Create unknown product manually'),
            ),
            const Text(
              'Product data: Open Food Facts contributors (ODbL). Check the package label; fields may be missing or incorrect.',
              style: TextStyle(color: ProtoColors.muted, fontSize: 11),
            ),
          ],
        ),
      ),
    ),
  );
}

class RecipeEditorScreen extends StatefulWidget {
  const RecipeEditorScreen({super.key, required this.controller, this.recipe});
  final NutritionController controller;
  final Recipe? recipe;
  @override
  State<RecipeEditorScreen> createState() => _RecipeEditorScreenState();
}

class MealEditorScreen extends StatefulWidget {
  const MealEditorScreen({
    super.key,
    required this.controller,
    required this.entry,
  });
  final NutritionController controller;
  final MealEntry entry;
  @override
  State<MealEditorScreen> createState() => _MealEditorScreenState();
}

class _MealEditorScreenState extends State<MealEditorScreen> {
  late final List<MealItem> items = [...widget.entry.items];
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Edit meal')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 650),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Tap an item to change its quantity. Remove any mistaken suggestions.',
            ),
            for (var index = 0; index < items.length; index++)
              ListTile(
                title: Text(items[index].food.name),
                subtitle: Text(
                  '${items[index].quantity.toStringAsFixed(1)} ${items[index].food.basis == FoodBasis.grams ? 'g' : 'ml'} • ${items[index].food.source}',
                ),
                onTap: () async {
                  final changed = await Navigator.push<MealItem>(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          FoodQuantityScreen(food: items[index].food),
                    ),
                  );
                  if (changed != null) setState(() => items[index] = changed);
                },
                trailing: IconButton(
                  tooltip: 'Remove item',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() => items.removeAt(index)),
                ),
              ),
            TextButton.icon(
              onPressed: () async {
                final item = await Navigator.push<MealItem>(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        FoodSearchScreen(controller: widget.controller),
                  ),
                );
                if (item != null) setState(() => items.add(item));
              },
              icon: const Icon(Icons.add),
              label: const Text('Add food'),
            ),
            FilledButton(
              onPressed: items.isEmpty
                  ? null
                  : () => Navigator.pop(
                      context,
                      MealEntry(
                        id: widget.entry.id,
                        localDate: widget.entry.localDate,
                        meal: widget.entry.meal,
                        items: items,
                        createdAt: widget.entry.createdAt,
                      ),
                    ),
              child: const Text('Save meal'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _RecipeEditorScreenState extends State<RecipeEditorScreen> {
  late final name = TextEditingController(text: widget.recipe?.name ?? '');
  late final servings = TextEditingController(
    text: widget.recipe?.yieldServings.toString() ?? '1',
  );
  late final List<MealItem> ingredients = [...?widget.recipe?.ingredients];
  @override
  void dispose() {
    name.dispose();
    servings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Recipe')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 650),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Recipe name'),
            ),
            TextField(
              controller: servings,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Servings made'),
            ),
            for (final item in ingredients)
              ListTile(
                title: Text(item.food.name),
                subtitle: Text(
                  '${item.quantity} ${item.food.basis == FoodBasis.grams ? 'g' : 'ml'}',
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() => ingredients.remove(item)),
                ),
              ),
            TextButton.icon(
              onPressed: () async {
                final item = await Navigator.push<MealItem>(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        FoodSearchScreen(controller: widget.controller),
                  ),
                );
                if (item != null) setState(() => ingredients.add(item));
              },
              icon: const Icon(Icons.add),
              label: const Text('Add ingredient'),
            ),
            Text(
              'Whole recipe: ${nutrientText(Nutrients.sum(ingredients.map((i) => i.nutrients)).kcal, 'kcal')}',
            ),
            FilledButton(
              onPressed: () {
                final count = double.tryParse(servings.text.trim());
                if (name.text.trim().isEmpty ||
                    ingredients.isEmpty ||
                    count == null ||
                    !count.isFinite ||
                    count <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Add a name, ingredients and positive serving count.',
                      ),
                    ),
                  );
                  return;
                }
                Navigator.pop(
                  context,
                  Recipe(
                    id: widget.recipe?.id,
                    name: name.text.trim(),
                    ingredients: ingredients,
                    yieldServings: count,
                  ),
                );
              },
              child: const Text('Save recipe'),
            ),
          ],
        ),
      ),
    ),
  );
}
