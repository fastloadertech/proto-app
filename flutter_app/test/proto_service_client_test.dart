import 'package:flutter_test/flutter_test.dart';
import 'package:proto/core/api/api_client.dart';
import 'package:proto/core/api/api_config.dart';
import 'package:proto/core/api/proto_service_client.dart';

class _NoToken implements ProtoTokenProvider {
  @override
  String? get accessToken => null;
}

class _Transport implements ApiTransport {
  ApiRequest? last;
  @override
  Future<ApiResponse> send(ApiRequest request) async {
    last = request;
    return const ApiResponse(200, {
      'data': {'service': 'proto-api', 'status': 'ok'},
    });
  }
}

void main() {
  test('Proto service uses its own origin and leaves commerce config intact', () async {
    final transport = _Transport();
    final service = ProtoServiceClient(
      transport: transport,
      tokenProvider: _NoToken(),
      config: const ProtoServiceConfig(developmentBaseUrl: 'http://localhost:3201'),
    );
    expect((await service.health()).status, 'ok');
    expect(transport.last!.uri.toString(), 'http://localhost:3201/api/v1/health');
    expect(transport.last!.headers.containsKey('Authorization'), isFalse);
    expect(const ApiConfig().resolvedBaseUrl, 'http://localhost:3101');
  });

  test('Proto production origin must be explicitly configured', () {
    expect(
      () => const ProtoServiceConfig(environment: ApiEnvironment.production)
          .apiConfig.resolve('/api/v1/health'),
      throwsStateError,
    );
    expect(
      () => const ProtoServiceConfig(
        environment: ApiEnvironment.production,
        productionBaseUrl: 'http://api.example.test',
      ).apiConfig,
      throwsStateError,
    );
  });
}
