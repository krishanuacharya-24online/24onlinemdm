// Opt-in end-to-end Flutter coordinator test against the actual local Java/PostgreSQL backend.
// The machine credential lives only in this test process, never in the application code.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:online_verify/src/api.dart';
import 'package:online_verify/src/coordinator.dart';
import 'package:online_verify/src/launch.dart';

import 'contract_test.dart' show MemoryStore, EvidenceFixture;

void main() {
  test('real Flutter client through Java portal enrollment and signed remediation', () async {
    const base = 'http://127.0.0.1:18083';
    final http = HttpClient();
    final cookies = <String, Cookie>{};
    String? csrf;
    Future<Map<String, dynamic>> call(
      String path, {
      String method = 'GET',
      Map<String, dynamic>? data,
      Map<String, String>? headers,
    }) async {
      final request = await http.openUrl(method, Uri.parse(base + path));
      request.headers.contentType = ContentType.json;
      request.cookies.addAll(cookies.values);
      if (csrf != null) request.headers.set('X-XSRF-TOKEN', csrf);
      headers?.forEach(request.headers.set);
      if (data != null) request.write(jsonEncode(data));
      final response = await request.close();
      for (final cookie in response.cookies) {
        cookies[cookie.name] = Cookie(cookie.name, cookie.value);
      }
      final body = await utf8.decoder.bind(response).join();
      expect(response.statusCode, 200, reason: 'Test fixture request failed');
      return jsonDecode(body) as Map<String, dynamic>;
    }

    NativeVerifyApi? api;
    VerifyCoordinator? coordinator;
    try {
      await call(
        '/auth/login',
        method: 'POST',
        data: {
          'username': Platform.environment['DEVICETRUST_BOOTSTRAP_USERNAME'],
          'password': Platform.environment['DEVICETRUST_BOOTSTRAP_PASSWORD'],
        },
      );
      csrf = (await call('/auth/csrf'))['token'] as String;
      final tenant = 'flutter-${DateTime.now().millisecondsSinceEpoch}';
      final admin = '/v1/admin/devicetrust/installations/$tenant';
      await call(
        '/v1/admin/devicetrust/installations',
        method: 'POST',
        data: {'tenantId': tenant, 'name': 'Flutter live fixture'},
      );
      final credential = await call(
        '$admin/credentials',
        method: 'POST',
        data: {'ttlDays': 1, 'graceSeconds': 0},
      );
      final machine = {
        'X-Tenant-Id': tenant,
        'X-Tenant-Secret': credential['tenant_secret'] as String,
      };
      await call(
        '/v1/integrations/24online/device-trust/policy',
        method: 'PUT',
        headers: machine,
        data: {
          'expectedVersion': 0,
          'passScore': 80,
          'maxAgeSeconds': 600,
          'checks': [
            {
              'code': 'FIREWALL',
              'penalty': 100,
              'mandatory': true,
              'enabled': true,
              'platforms': ['WINDOWS'],
              'remediation': 'Enable your firewall.',
            },
          ],
        },
      );
      final session = await call(
        '/v1/integrations/24online/onboarding-sessions',
        method: 'POST',
        headers: machine,
        data: {
          'subscriberId': 'flutter-student',
          'portalSessionRef': 'flutter-trusted-session',
          'userGroup': 'STUDENT',
          'identityCategory': 'INTERNAL',
        },
      );
      final config = VerifyConfig(
        api: Uri.parse('$base/v1'),
        linkHost: Uri.parse(session['launch_url'] as String).host,
        localTest: true,
      );
      api = NativeVerifyApi(config);
      final collector = EvidenceFixture();
      coordinator = VerifyCoordinator(
        config: config,
        api: api,
        store: MemoryStore(),
        collector: collector,
        platform: 'WINDOWS',
      );
      coordinator.receive(Uri.parse(session['launch_url'] as String));
      await coordinator.claim();
      expect(coordinator.error, isNull);
      expect(coordinator.stage, VerifyStage.awaitingApproval);
      await call(
        '/v1/integrations/24online/onboarding-sessions/${session['session_id']}/approve',
        method: 'POST',
        headers: machine,
        data: {
          'portalSessionRef': 'flutter-trusted-session',
          'keyFingerprint': coordinator.identity!.fingerprint,
        },
      );
      await coordinator.activate();
      expect(coordinator.error, isNull);
      expect(coordinator.deviceId, isNotNull);
      await coordinator.scan();
      expect(coordinator.error, isNull);
      expect(coordinator.current!.score, 0);
      collector.outcome = 'PASS';
      await coordinator.scan();
      expect(coordinator.error, isNull);
      expect(coordinator.current!.score, 100);
      expect(
        coordinator.current!.currentStatus(DateTime.now().toUtc()),
        'COMPLIANT',
      );
      expect(coordinator.current!.subscriber, 'flutter-student');
      await call(
        '/v1/integrations/24online/device-trust/devices/${coordinator.deviceId}/de-enroll',
        method: 'POST',
        headers: machine,
        data: {},
      );
      await coordinator.refresh();
      expect(
        coordinator.current!.currentStatus(DateTime.now().toUtc()),
        'UNKNOWN',
      );
    } finally {
      coordinator?.dispose();
      api?.close();
      http.close(force: true);
    }
  }, skip: !const bool.fromEnvironment('LIVE_BACKEND'));
}
