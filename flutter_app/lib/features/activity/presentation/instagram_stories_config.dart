/// The public Meta App ID is injected with --dart-define-from-file at build time.
/// No App Secret or access token is used by the Stories handoff.
class InstagramStoriesConfig {
  const InstagramStoriesConfig({
    this.appId = const String.fromEnvironment('PROTO_INSTAGRAM_APP_ID'),
  });

  final String appId;

  bool get isValid => RegExp(r'^[0-9]+$').hasMatch(appId);
}
