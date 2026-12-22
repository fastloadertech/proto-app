import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:proto/features/activity/presentation/instagram_stories_config.dart';

void main() {
  test('single public build file supplies a numeric Meta App ID', () {
    final values =
        jsonDecode(File('config/meta_app_id.json').readAsStringSync())
            as Map<String, dynamic>;
    final fileId = values['PROTO_INSTAGRAM_APP_ID'] as String;
    expect(InstagramStoriesConfig(appId: fileId).isValid, isTrue);
    const buildConfig = InstagramStoriesConfig();
    if (buildConfig.appId.isNotEmpty) {
      expect(buildConfig.appId, fileId);
    } else {
      expect(buildConfig.isValid, isFalse);
    }
  });

  test('missing and invalid App IDs cannot request direct Stories', () {
    expect(
      const InstagramStoriesConfig().appId,
      const String.fromEnvironment('PROTO_INSTAGRAM_APP_ID'),
    );
    for (final value in ['', 'abc', '123 abc', '12-34', '１２３']) {
      expect(
        InstagramStoriesConfig(appId: value).isValid,
        isFalse,
        reason: value,
      );
    }
  });
}
