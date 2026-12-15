import 'api_client.dart';
import 'api_config.dart';

/// Future Proto-owned service configuration. Commerce adapters still use ApiConfig.
class ProtoServiceConfig {
  const ProtoServiceConfig({
    this.environment = ApiEnvironment.development,
    this.developmentBaseUrl = defaultDevelopmentBaseUrl,
    this.productionBaseUrl = defaultProductionBaseUrl,
  });

  static const defaultDevelopmentBaseUrl = String.fromEnvironment(
    'PROTO_SERVICE_API_BASE_URL',
    defaultValue: 'http://localhost:3201',
  );
  static const defaultProductionBaseUrl = String.fromEnvironment(
    'PROTO_SERVICE_PRODUCTION_API_BASE_URL',
    defaultValue: '',
  );

  final ApiEnvironment environment;
  final String developmentBaseUrl;
  final String productionBaseUrl;

  ApiConfig get apiConfig {
    if (environment == ApiEnvironment.production &&
        Uri.tryParse(productionBaseUrl)?.scheme != 'https') {
      throw StateError('Configure an HTTPS production Proto service URL.');
    }
    return ApiConfig(
      environment: environment,
      developmentBaseUrl: developmentBaseUrl,
      productionBaseUrl: productionBaseUrl,
    );
  }
}

/// A session implementation will supply a Proto token after auth is built.
/// No token is persisted or copied from the existing Loader integration.
abstract interface class ProtoTokenProvider {
  String? get accessToken;
}

class ProtoServiceClient {
  ProtoServiceClient({
    required ApiTransport transport,
    required ProtoTokenProvider tokenProvider,
    ProtoServiceConfig config = const ProtoServiceConfig(),
  }) : _client = ApiClient(transport: transport, config: config.apiConfig),
       _tokenProvider = tokenProvider;

  final ApiClient _client;
  final ProtoTokenProvider _tokenProvider;

  Future<Object?> get(String path) =>
      _client.get(path, accessToken: _tokenProvider.accessToken);

  Future<Object?> post(String path, {Object? body}) =>
      _client.post(path, body: body, accessToken: _tokenProvider.accessToken);

  Future<ProtoHealthStatus> health() async {
    final body = ApiClient.object(await get('/api/v1/health'));
    return ProtoHealthStatus.fromJson(ApiClient.object(body['data']));
  }
}

class ProtoHealthStatus {
  const ProtoHealthStatus({required this.service, required this.status});
  final String service;
  final String status;

  factory ProtoHealthStatus.fromJson(Map<String, dynamic> json) {
    final service = json['service'];
    final status = json['status'];
    if (service != 'proto-api' || status != 'ok') {
      throw const FormatException('Unexpected Proto health response.');
    }
    return const ProtoHealthStatus(service: 'proto-api', status: 'ok');
  }
}
