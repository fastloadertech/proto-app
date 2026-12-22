// Run with: flutter test tool/activity_share_visual_fixture.dart
// Writes isolated mock previews under build/share-visual; never used by the app.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proto/core/theme/proto_theme.dart';
import 'package:proto/features/activity/domain/activity_models.dart';
import 'package:proto/features/activity/presentation/activity_share.dart';
import 'package:proto/features/activity/presentation/activity_sticker.dart';

ActivitySession populatedActivity() {
  final at = DateTime.utc(2026, 12, 17, 6, 15);
  final session = ActivitySession.begin(ActivityKind.running, at);
  session.title = 'Morning miles';
  for (var i = 0; i < 90; i++) {
    final angle = 2 * math.pi * i / 89;
    session.points.add(
      RoutePoint(
        latitude: 12.9716 + .008 * math.sin(angle) + .002 * i / 89,
        longitude:
            77.5946 + .012 * math.cos(angle) + .001 * math.sin(3 * angle),
        accuracyMeters: 5,
        recordedAt: at.add(Duration(seconds: i * 19)),
      ),
    );
  }
  session.distanceMeters = 5210;
  session.movingDuration = const Duration(minutes: 28, seconds: 45);
  session.elevationGainMeters = 32;
  session.finish(at.add(const Duration(minutes: 31)));
  session.accumulated = const Duration(minutes: 30, seconds: 4);
  return session;
}

void main() {
  setUpAll(() async {
    final loader = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/fonts/Inter.ttf'));
    await loader.load();
    final materialFont = await File(
      '../.tools/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ).readAsBytes();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(Future.value(ByteData.sublistView(materialFont)))).load();
  });
  testWidgets('render all activity share designs and formats', (tester) async {
    await tester.runAsync(() async {
      final session = populatedActivity();
      final output = Directory('build/share-visual')
        ..createSync(recursive: true);
      for (final format in ShareFormat.values) {
        for (final design in ShareDesign.values) {
          final options = ShareOptions(format: format, design: design);
          final bytes = await renderShareImage(session, options);
          await File(
            '${output.path}/${format.name}_${design.name}.png',
          ).writeAsBytes(bytes);
        }
      }
      for (final variant in StickerVariant.values) {
        final bytes = await renderStickerImage(
          session,
          variant,
          const ShareOptions(),
        );
        await File(
          '${output.path}/sticker_${variant.name}.png',
        ).writeAsBytes(bytes);
      }
    });
  });

  testWidgets('capture populated Share Activity mobile screenshots', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ProtoTheme.theme,
          home: ActivityShareScreen(session: populatedActivity()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> capture(String name) async {
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2);
        try {
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(
            'build/share-visual/$name.png',
          ).writeAsBytes(data!.buffer.asUint8List());
        } finally {
          image.dispose();
        }
      });
    }

    await capture('screen_card_390x844');
    await tester.tap(find.text('Activity Sticker'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, 600));
    await tester.pumpAndSettle();
    await capture('screen_sticker_390x844');
    await tester.scrollUntilVisible(
      find.text('All black'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('All black'));
    await tester.pumpAndSettle();
    await capture('screen_sticker_options_390x844');
  });
}
