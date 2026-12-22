import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proto/features/activity/domain/activity_models.dart';
import 'package:proto/features/activity/presentation/activity_share.dart';
import 'package:proto/features/activity/presentation/activity_sticker.dart';

ActivitySession _activity({bool route = true}) {
  final start = DateTime.utc(2026, 12, 17, 6);
  final session = ActivitySession.begin(ActivityKind.running, start);
  if (route) {
    for (var i = 0; i < 45; i++) {
      session.points.add(
        RoutePoint(
          latitude: 12.97 + i * .00004,
          longitude: 77.59 + .001 * (i / 44) * (1 - i / 44),
          accuracyMeters: 4,
          recordedAt: start.add(Duration(seconds: i * 8)),
        ),
      );
    }
  }
  session.distanceMeters = 980;
  session.movingDuration = const Duration(minutes: 7, seconds: 40);
  session.finish(start.add(const Duration(minutes: 8)));
  return session;
}

Future<ui.Image> _decode(List<int> bytes) async {
  final codec = await ui.instantiateImageCodec(Uint8List.fromList(bytes));
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

void main() {
  setUpAll(() async {
    final loader = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/fonts/Inter.ttf'));
    await loader.load();
  });

  testWidgets(
    'three sticker variants have real transparency and expected ink',
    (tester) async {
      await tester.runAsync(() async {
        final activity = _activity();
        for (final variant in StickerVariant.values) {
          final png = await renderStickerImage(
            activity,
            variant,
            const ShareOptions(),
          );
          final image = await _decode(png);
          expect(image.width, lessThanOrEqualTo(1080));
          expect(image.height, lessThanOrEqualTo(1320));
          expect(image.width, greaterThan(500));
          final raw = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!.buffer.asUint8List();
          expect(raw[3], 0); // top-left transparent margin
          expect(raw[(image.width * image.height - 1) * 4 + 3], 0);
          var foundRouteInk = false;
          for (var i = 0; i < raw.length; i += 4) {
            if (raw[i + 3] < 200) continue;
            final r = raw[i], g = raw[i + 1], b = raw[i + 2];
            if (variant == StickerVariant.neon &&
                r > 180 &&
                g > 220 &&
                b > 70 &&
                b < 170)
              foundRouteInk = true;
            if (variant == StickerVariant.white &&
                r > 245 &&
                g > 245 &&
                b > 245)
              foundRouteInk = true;
            if (variant == StickerVariant.black && r < 10 && g < 10 && b < 10)
              foundRouteInk = true;
          }
          expect(foundRouteInk, isTrue, reason: variant.name);
          image.dispose();
        }
      });
    },
  );

  testWidgets('privacy hiding and statistics-only export preserve alpha', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final activity = _activity();
      final normal = await renderStickerImage(
        activity,
        StickerVariant.neon,
        const ShareOptions(),
      );
      final hidden = await renderStickerImage(
        activity,
        StickerVariant.neon,
        const ShareOptions(showRoute: false),
      );
      final trimmed = await renderStickerImage(
        activity,
        StickerVariant.neon,
        const ShareOptions(hideEnds: true),
      );
      final empty = await renderStickerImage(
        _activity(route: false),
        StickerVariant.neon,
        const ShareOptions(),
      );
      expect(normal, isNot(orderedEquals(hidden)));
      expect(normal, isNot(orderedEquals(trimmed)));
      expect(empty, isNotEmpty);
      final emptyImage = await _decode(empty);
      expect(
        emptyImage.height,
        lessThan(ActivityStickerPainter.canvasSize.height),
      );
      emptyImage.dispose();
    });
  });

  testWidgets('existing card and new sticker modes share one screen', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(home: ActivityShareScreen(session: _activity())),
    );
    expect(find.byType(ActivitySharePainter), findsNothing);
    expect(find.text('Activity Card'), findsOneWidget);
    expect(find.text('Activity Sticker'), findsOneWidget);
    await tester.tap(find.text('Activity Sticker'));
    await tester.pumpAndSettle();
    expect(find.text('White + neon route'), findsOneWidget);
    expect(find.text('All white'), findsOneWidget);
    expect(find.text('All black'), findsOneWidget);
    await tester.tap(find.text('Activity Card'));
    await tester.pumpAndSettle();
    expect(find.text('Story 9:16'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
