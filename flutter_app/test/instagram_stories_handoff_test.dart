import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proto/features/activity/domain/activity_models.dart';
import 'package:proto/features/activity/presentation/activity_share.dart';
import 'package:proto/features/activity/presentation/instagram_stories_config.dart';

ActivitySession _completedActivity() {
  final started = DateTime.utc(2026, 12, 17, 6);
  final session = ActivitySession.begin(ActivityKind.running, started);
  session.distanceMeters = 1000;
  session.movingDuration = const Duration(minutes: 5);
  session.finish(started.add(const Duration(minutes: 6)));
  return session;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.proto.proto/activity_share');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final fileConfig = InstagramStoriesConfig(
    appId:
        (jsonDecode(File('config/meta_app_id.json').readAsStringSync())
                as Map<String, dynamic>)['PROTO_INSTAGRAM_APP_ID']
            as String,
  );

  Future<void> openStickerAndShare(
    WidgetTester tester,
    InstagramStoriesConfig config, {
    TargetPlatform platform = TargetPlatform.android,
  }) async {
    debugDefaultTargetPlatformOverride = platform;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: ActivityShareScreen(
          session: _completedActivity(),
          instagramConfig: config,
        ),
      ),
    );
    await tester.tap(find.text('Activity Sticker'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Add to Instagram Story'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('Add to Instagram Story'));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pumpAndSettle();
    debugDefaultTargetPlatformOverride = null;
  }

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  testWidgets('configured handoff passes PNG and App ID to Android bridge', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return 'handoff_opened';
    });
    await openStickerAndShare(tester, fileConfig);
    expect(calls, hasLength(1));
    expect(calls.single.method, 'instagramStory');
    final args = calls.single.arguments as Map<Object?, Object?>;
    expect(args['appId'], fileConfig.appId);
    final png = args['bytes'] as Uint8List;
    expect(png.take(8).toList(), [137, 80, 78, 71, 13, 10, 26, 10]);
  });

  testWidgets('invalid config opens native sharing without Stories call', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return 'opened';
    });
    await openStickerAndShare(
      tester,
      const InstagramStoriesConfig(appId: 'bad'),
    );
    expect(calls.map((call) => call.method), ['share']);
    expect(
      (calls.single.arguments as Map<Object?, Object?>)['bytes'],
      isNotNull,
    );
  });

  testWidgets('unavailable Instagram falls back to native sharing', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'instagramStory') {
        throw PlatformException(code: 'INSTAGRAM_UNAVAILABLE');
      }
      return 'opened';
    });
    await openStickerAndShare(tester, fileConfig);
    expect(calls.map((call) => call.method), ['instagramStory', 'share']);
    final direct = calls.first.arguments as Map<Object?, Object?>;
    final fallback = calls.last.arguments as Map<Object?, Object?>;
    expect(fallback['bytes'], orderedEquals(direct['bytes'] as Uint8List));
  });

  testWidgets('iOS handoff receives the same PNG and Meta App ID', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return 'handoff_opened';
    });
    await openStickerAndShare(tester, fileConfig, platform: TargetPlatform.iOS);
    expect(calls.map((call) => call.method), ['instagramStory']);
    final args = calls.single.arguments as Map<Object?, Object?>;
    expect(args['appId'], fileConfig.appId);
    expect(args['bytes'], isA<Uint8List>());
  });
}
