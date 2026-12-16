import 'package:flutter/material.dart';
import '../../../core/theme/proto_theme.dart';
import '../../../core/theme/fitness_widgets.dart';
import '../data/nutrition_controller.dart';
import '../domain/nutrition_models.dart';
import 'food_flows.dart';
import 'ai_food_screen.dart';

String nutrientText(double? value, [String unit = 'g']) => value == null
    ? 'Unknown'
    : '${value.toStringAsFixed(value < 10 ? 1 : 0)} $unit';

class NutritionScreen extends StatefulWidget {
  const NutritionScreen({super.key, required this.controller});
  final NutritionController controller;
  @override
  State<NutritionScreen> createState() => _NutritionScreenState();
}

class _NutritionScreenState extends State<NutritionScreen> {
  late DateTime date = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    DateTime.now().day,
  );
  @override
  void initState() {
    super.initState();
    widget.controller.load();
  }

  String get day => nutritionDay(date);
  Future<void> _selectDate() async {
    final chosen = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (chosen != null) setState(() => date = chosen);
  }

  void showError(Object error) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Bad state: ', '')),
        ),
      );
  }

  Future<void> _editGoals() async {
    final current = widget.controller.goalsFor(day);
    final fields =
        [
              current.kcal,
              current.protein,
              current.carbs,
              current.fat,
              current.fibre,
              current.waterMl?.toDouble(),
            ]
            .map(
              (v) => TextEditingController(text: v?.toStringAsFixed(0) ?? ''),
            )
            .toList();
    final names = [
      'Calories (kcal)',
      'Protein (g)',
      'Carbohydrates (g)',
      'Fat (g)',
      'Fibre (g)',
      'Water (ml)',
    ];
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Your daily targets'),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < fields.length; i++)
                  TextField(
                    controller: fields[i],
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: names[i]),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (save == true) {
      double? at(int i) {
        final text = fields[i].text.trim();
        if (text.isEmpty) return null;
        return double.parse(text);
      }

      try {
        await widget.controller.putGoals(
          day,
          NutritionGoals(
            kcal: at(0),
            protein: at(1),
            carbs: at(2),
            fat: at(3),
            fibre: at(4),
            waterMl: at(5)?.round(),
          ),
        );
      } catch (error) {
        showError(error);
      }
    }
    for (final field in fields) {
      field.dispose();
    }
  }

  Future<void> _addWater([WaterEntry? existing]) async {
    final input = TextEditingController(
      text: (existing?.millilitres ?? 250).toString(),
    );
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? 'Add water' : 'Edit water'),
        content: TextField(
          controller: input,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Millilitres'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (save == true) {
      final ml = int.tryParse(input.text.trim());
      try {
        if (ml == null)
          throw ArgumentError('Enter a water amount in millilitres.');
        await widget.controller.putWater(
          WaterEntry(
            id: existing?.id,
            localDate: day,
            millilitres: ml,
            createdAt: existing?.createdAt,
          ),
        );
      } catch (error) {
        showError(error);
      }
    }
    input.dispose();
  }

  Future<void> _addFood(MealKind meal) async {
    final item = await Navigator.push<MealItem>(
      context,
      MaterialPageRoute(
        builder: (_) => FoodSearchScreen(controller: widget.controller),
      ),
    );
    if (item == null) return;
    try {
      await widget.controller.putMeal(
        MealEntry(localDate: day, meal: meal, items: [item]),
      );
    } catch (error) {
      showError(error);
    }
  }

  Future<void> _editMeal(MealEntry entry) async {
    final edited = await Navigator.push<MealEntry>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            MealEditorScreen(controller: widget.controller, entry: entry),
      ),
    );
    if (edited == null) return;
    try {
      await widget.controller.putMeal(edited);
    } catch (error) {
      showError(error);
    }
  }

  Future<void> _aiMeal(MealKind meal) async {
    final items = await Navigator.push<List<MealItem>>(
      context,
      MaterialPageRoute(builder: (_) => const AiFoodScreen()),
    );
    if (items == null || items.isEmpty) return;
    try {
      await widget.controller.putMeal(
        MealEntry(localDate: day, meal: meal, items: items),
      );
    } catch (error) {
      showError(error);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (context, _) {
      final c = widget.controller;
      final totals = c.totalsFor(day);
      final goals = c.goalsFor(day);
      final meals = c.mealsFor(day);
      final water = c.waterFor(day);
      final hasMeals = meals.isNotEmpty;
      final observedCalories = hasMeals ? totals.kcal : null;
      final remaining = goals.kcal == null || observedCalories == null
          ? null
          : goals.kcal! - observedCalories;
      return Scaffold(
        appBar: AppBar(title: const Text('Nutrition')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
              children: [
                const Text(
                  'FUEL YOUR DAY',
                  style: TextStyle(
                    color: ProtoColors.lime,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Nutrition diary',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                FitnessSurface(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Previous day',
                        onPressed: () => setState(
                          () => date = date.subtract(const Duration(days: 1)),
                        ),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Expanded(
                        child: TextButton.icon(
                          onPressed: _selectDate,
                          icon: const Icon(
                            Icons.calendar_month_outlined,
                            size: 18,
                          ),
                          label: Text(
                            day,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Next day',
                        onPressed: () => setState(
                          () => date = date.add(const Duration(days: 1)),
                        ),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (!c.loaded) const LinearProgressIndicator(),
                if (c.error != null) _panel(Text(c.error!)),
                FitnessSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FitnessSectionTitle(
                        'Energy',
                        action: TextButton(
                          onPressed: c.canWrite ? _editGoals : null,
                          child: const Text('Edit targets'),
                        ),
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (context, limits) {
                          final ring = FitnessProgressRing(
                            value:
                                observedCalories == null ||
                                    goals.kcal == null ||
                                    goals.kcal! <= 0
                                ? null
                                : observedCalories / goals.kcal!,
                            center: observedCalories == null
                                ? '—'
                                : nutrientText(observedCalories, 'kcal'),
                            label: hasMeals ? 'consumed' : 'No meals logged',
                            icon: Icons.local_fire_department_outlined,
                          );
                          final detail = Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                remaining == null
                                    ? goals.kcal == null
                                          ? 'Set your daily target'
                                          : 'Log your first meal'
                                    : '${nutrientText(remaining, 'kcal')} remaining',
                                style: const TextStyle(
                                  fontSize: 21,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'of ${nutrientText(goals.kcal, 'kcal')} target',
                                style: const TextStyle(
                                  color: ProtoColors.muted,
                                ),
                              ),
                              if (observedCalories != null &&
                                  goals.kcal != null)
                                Text(
                                  '${(observedCalories / goals.kcal! * 100).round()}% of daily target',
                                  style: const TextStyle(
                                    color: ProtoColors.lime,
                                    fontSize: 12,
                                  ),
                                ),
                              const SizedBox(height: 6),
                              const Text(
                                'Exercise is kept separate from food intake.',
                                style: TextStyle(
                                  color: ProtoColors.muted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          );
                          return limits.maxWidth < 460
                              ? Column(
                                  children: [
                                    ring,
                                    const SizedBox(height: 12),
                                    detail,
                                  ],
                                )
                              : Row(
                                  children: [
                                    ring,
                                    const SizedBox(width: 24),
                                    Expanded(child: detail),
                                  ],
                                );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                FitnessSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const FitnessSectionTitle('Macros'),
                      const SizedBox(height: 6),
                      _macro(
                        'Protein',
                        hasMeals ? totals.protein : null,
                        goals.protein,
                      ),
                      _macro(
                        'Carbohydrates',
                        hasMeals ? totals.carbs : null,
                        goals.carbs,
                      ),
                      _macro('Fat', hasMeals ? totals.fat : null, goals.fat),
                      _macro(
                        'Fibre',
                        hasMeals ? totals.fibre : null,
                        goals.fibre,
                      ),
                      const Text(
                        'Unlabelled nutrients stay unknown.',
                        style: TextStyle(
                          color: ProtoColors.muted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                FitnessSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const FitnessSectionTitle('Hydration'),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(
                            Icons.water_drop_outlined,
                            color: ProtoColors.lime,
                            size: 28,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            water.isEmpty ? '—' : '${c.waterTotalFor(day)} ml',
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        water.isEmpty
                            ? 'No water logged · ${goals.waterMl == null ? 'Set a daily goal' : '${goals.waterMl} ml goal'}'
                            : '${c.waterTotalFor(day)} ml of ${goals.waterMl == null ? 'unset goal' : '${goals.waterMl} ml goal'}',
                      ),
                      FitnessProgressBar(
                        label: 'Daily water',
                        value: water.isEmpty || goals.waterMl == null
                            ? null
                            : c.waterTotalFor(day) / goals.waterMl!,
                        detail: goals.waterMl == null
                            ? 'No goal'
                            : '${goals.waterMl} ml',
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton(
                            onPressed: c.canWrite
                                ? () async {
                                    try {
                                      await c.putWater(
                                        WaterEntry(
                                          localDate: day,
                                          millilitres: 250,
                                        ),
                                      );
                                    } catch (error) {
                                      showError(error);
                                    }
                                  }
                                : null,
                            child: const Text('+ 250 ml'),
                          ),
                          TextButton(
                            onPressed: c.canWrite ? _addWater : null,
                            child: const Text('Custom amount'),
                          ),
                          for (final entry in water)
                            PopupMenuButton<String>(
                              tooltip: '${entry.millilitres} ml water entry',
                              onSelected: (action) async {
                                try {
                                  if (action == 'edit') {
                                    await _addWater(entry);
                                  } else {
                                    await c.deleteWater(entry.id);
                                  }
                                } catch (error) {
                                  showError(error);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Text('Edit'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete'),
                                ),
                              ],
                              child: Chip(
                                label: Text('${entry.millilitres} ml'),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                for (final meal in MealKind.values) ...[
                  _mealCard(meal, meals.where((m) => m.meal == meal).toList()),
                  const SizedBox(height: 10),
                ],
                const SizedBox(height: 16),
                Text(
                  'Last 7 days',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                _panel(
                  Column(
                    children: [
                      for (final date in c.weekThrough(day))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(date),
                          subtitle: Text(
                            '${c.mealsFor(date).length} meal entries • ${c.waterTotalFor(date)} ml water',
                          ),
                          trailing: Text(
                            nutrientText(c.totalsFor(date).kcal, 'kcal'),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _recipeSection(),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _mealCard(MealKind meal, List<MealEntry> entries) => FitnessSurface(
    child: ExpansionTile(
      key: ValueKey('${day}-${meal.name}'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.zero,
      initiallyExpanded: entries.isNotEmpty,
      title: Text(
        meal.name[0].toUpperCase() + meal.name.substring(1),
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Text(
        entries.isEmpty
            ? 'Nothing logged yet'
            : '${entries.length} ${entries.length == 1 ? 'entry' : 'entries'} · '
                  '${nutrientText(Nutrients.sum(entries.map((e) => e.nutrients)).kcal, 'kcal')}',
      ),
      trailing: TextButton(
        onPressed: widget.controller.canWrite ? () => _addFood(meal) : null,
        child: const Text('Add food'),
      ),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final entry in entries)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(entry.items.map((i) => i.food.name).join(', ')),
                subtitle: Text(
                  entry.items
                      .map(
                        (i) =>
                            '${i.quantity.toStringAsFixed(0)} ${i.food.basis == FoodBasis.grams ? 'g' : 'ml'} • ${i.food.source} • ${i.food.quality.name}',
                      )
                      .join(', '),
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (action) async {
                    try {
                      if (action == 'edit') {
                        await _editMeal(entry);
                      } else if (action == 'delete') {
                        await widget.controller.deleteMeal(entry.id);
                      } else if (action == 'save') {
                        await widget.controller.putSavedMeal(
                          SavedMeal(
                            name: entry.items
                                .map((i) => i.food.name)
                                .join(' + '),
                            items: entry.items,
                          ),
                        );
                      }
                    } catch (error) {
                      showError(error);
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Edit meal'),
                    ),
                    const PopupMenuItem(
                      value: 'save',
                      child: Text('Save meal'),
                    ),
                    const PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                  child: Text(nutrientText(entry.nutrients.kcal, 'kcal')),
                ),
              ),
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: widget.controller.canWrite
                      ? () => _aiMeal(meal)
                      : null,
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('AI photo'),
                ),
                TextButton.icon(
                  onPressed: widget.controller.canWrite
                      ? () async {
                          final item = await Navigator.push<MealItem>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => BarcodeFoodScreen(
                                controller: widget.controller,
                              ),
                            ),
                          );
                          if (item != null) {
                            try {
                              await widget.controller.putMeal(
                                MealEntry(
                                  localDate: day,
                                  meal: meal,
                                  items: [item],
                                ),
                              );
                            } catch (error) {
                              showError(error);
                            }
                          }
                        }
                      : null,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan barcode'),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  );

  Widget _recipeSection() => _panel(
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Recipes and saved meals',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        TextButton(
          onPressed: widget.controller.canWrite
              ? () async {
                  final recipe = await Navigator.push<Recipe>(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          RecipeEditorScreen(controller: widget.controller),
                    ),
                  );
                  if (recipe != null) {
                    try {
                      await widget.controller.putRecipe(recipe);
                    } catch (error) {
                      showError(error);
                    }
                  }
                }
              : null,
          child: const Text('Create recipe'),
        ),
        for (final recipe in widget.controller.recipes)
          ListTile(
            title: Text(recipe.name),
            subtitle: Text(
              '${recipe.yieldServings} servings • ${nutrientText(recipe.perServing.kcal, 'kcal')} per serving',
            ),
            trailing: PopupMenuButton<String>(
              onSelected: (action) async {
                try {
                  if (action == 'delete') {
                    await widget.controller.deleteRecipe(recipe.id);
                  } else if (action == 'edit') {
                    if (!mounted) return;
                    final edited = await Navigator.push<Recipe>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => RecipeEditorScreen(
                          controller: widget.controller,
                          recipe: recipe,
                        ),
                      ),
                    );
                    if (edited != null)
                      await widget.controller.putRecipe(edited);
                  } else {
                    await widget.controller.putMeal(
                      MealEntry(
                        localDate: day,
                        meal: MealKind.snacks,
                        items: recipe.ingredients
                            .map(
                              (i) => MealItem(
                                food: i.food,
                                quantity: i.quantity / recipe.yieldServings,
                              ),
                            )
                            .toList(),
                      ),
                    );
                  }
                } catch (error) {
                  showError(error);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'add', child: Text('Add to snacks')),
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
              child: const Icon(Icons.more_vert),
            ),
          ),
        for (final saved in widget.controller.savedMeals)
          ListTile(
            title: Text(saved.name),
            subtitle: const Text('Saved meal'),
            trailing: PopupMenuButton<String>(
              onSelected: (action) async {
                try {
                  if (action == 'delete') {
                    await widget.controller.deleteSavedMeal(saved.id);
                  } else {
                    await widget.controller.putMeal(
                      MealEntry(
                        localDate: day,
                        meal: MealKind.snacks,
                        items: saved.items,
                      ),
                    );
                  }
                } catch (error) {
                  showError(error);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'add', child: Text('Add to snacks')),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
              child: const Icon(Icons.more_vert),
            ),
          ),
      ],
    ),
  );
}

Widget _panel(Widget child) => FitnessSurface(child: child);
Widget _macro(String label, double? value, double? target) =>
    FitnessProgressBar(
      label: label,
      value: value == null || target == null || target <= 0
          ? null
          : value / target,
      detail: '${nutrientText(value)} / ${nutrientText(target)}',
    );
