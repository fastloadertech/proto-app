import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proto/app/proto_app.dart';
import 'package:proto/features/activity/presentation/activity_screen.dart';
import 'package:proto/features/health/presentation/health_dashboard_screen.dart';
import 'package:proto/features/home/presentation/widgets/home_quick_navigation.dart';
import 'package:proto/features/nutrition/presentation/nutrition_screen.dart';
import 'package:proto/features/workouts/presentation/workout_screen.dart';

Future<void> _enterShop(WidgetTester tester) async {
  await tester.pumpWidget(const ProtoApp());
  await tester.pump(const Duration(milliseconds: 1400));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Explore as guest'));
  await tester.tap(find.text('Explore as guest'));
  await tester.pumpAndSettle();
}

void main() {
  for (final size in const [
    Size(360, 800),
    Size(390, 844),
    Size(412, 915),
    Size(430, 932),
  ]) {
    testWidgets('quick navigation fits ${size.width} x ${size.height}', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _enterShop(tester);

      final panel = find.byType(HomeQuickNavigation);
      expect(panel, findsOneWidget);
      final panelRect = tester.getRect(panel);
      expect(panelRect.left, greaterThanOrEqualTo(0));
      expect(panelRect.right, lessThanOrEqualTo(size.width));
      expect(
        panelRect.top,
        greaterThan(tester.getRect(find.text('Deliver to ')).bottom),
      );
      expect(
        panelRect.bottom,
        lessThan(
          tester.getRect(find.text('Search protein, creatine, snacks…')).top,
        ),
      );

      final centers = <double>[];
      for (final name in const [
        'activity',
        'nutrition',
        'workouts',
        'health',
      ]) {
        final item = find.byKey(ValueKey('home-quick-$name'));
        expect(item, findsOneWidget);
        final rect = tester.getRect(item);
        expect(rect.left, greaterThanOrEqualTo(panelRect.left));
        expect(rect.right, lessThanOrEqualTo(panelRect.right));
        expect(rect.width, greaterThanOrEqualTo(48));
        expect(rect.height, greaterThanOrEqualTo(48));
        centers.add(rect.center.dx);
      }
      final gaps = [
        for (var i = 1; i < centers.length; i++) centers[i] - centers[i - 1],
      ];
      expect(gaps.every((gap) => (gap - gaps.first).abs() < 2), isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('quick navigation opens all four existing destinations', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _enterShop(tester);
    for (final destination in <(String, Type)>[
      ('activity', ActivityScreen),
      ('nutrition', NutritionScreen),
      ('workouts', WorkoutScreen),
      ('health', HealthDashboardScreen),
    ]) {
      await tester.tap(find.byKey(ValueKey('home-quick-${destination.$1}')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(destination.$2), findsOneWidget);
      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(HomeQuickNavigation), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
