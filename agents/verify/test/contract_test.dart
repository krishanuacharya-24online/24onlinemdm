import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:online_verify/src/api.dart';
import 'package:online_verify/src/launch.dart';
import 'package:online_verify/src/coordinator.dart';
import 'package:online_verify/src/secure_identity.dart';
import 'package:online_verify/src/posture.dart';
import 'package:online_verify/src/models/compliance.dart';

class MemoryStore implements IdentityStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async {
    this.value = value;
  }

  @override
  Future<void> clear() async {
    value = null;
  }
}

class EvidenceFixture implements PostureCollector {
  String outcome = 'FAIL';
  @override
  Future<Map<String, String>> collect(List<String> codes) async => {
    for (final code in codes) code: outcome,
  };
}

void main() {
  test('explicit Wi-Fi IP pilot is bound to its private host and port', () {
    expect(VerifyConfig.privateIPv4('010.0.0.1'), isFalse);
    final pilot = VerifyConfig(
      api: Uri.parse('http://192.168.254.246:8080/v1'),
      linkHost: '192.168.254.246',
      localTest: true,
    );
    final url =
        'http://192.168.254.246:8080/onboard/6d6cf824-383a-4ee7-a31a-7f4a263e37ac?ticket=${'A' * 43}&tenant=institution';
    expect(PortalLaunch.parse(Uri.parse(url), pilot).tenant, 'institution');
    expect(
      () => PortalLaunch.parse(
        Uri.parse(url.replaceFirst(':8080', ':8081')),
        pilot,
      ),
      throwsFormatException,
    );
    expect(
      () => VerifyConfig(
        api: Uri.parse('http://8.8.8.8/v1'),
        linkHost: '8.8.8.8',
        localTest: true,
      ),
      throwsFormatException,
    );
    expect(
      () => VerifyConfig(
        api: Uri.parse('http://192.168.254.246:8080/v1'),
        linkHost: '192.168.254.246',
      ),
      throwsFormatException,
    );
  });
  final config = VerifyConfig(
    api: Uri.parse('https://api.institution.test/v1'),
    linkHost: 'verify.institution.test',
  );
  final session = '6d6cf824-383a-4ee7-a31a-7f4a263e37ac';
  final ticket = 'A' * 43;
  final link =
      'https://verify.institution.test/onboard/$session?ticket=$ticket&tenant=institution';
  test(
    'launch rejects spoofed origins, duplicate parameters and unsafe wrappers',
    () {
      expect(PortalLaunch.parse(Uri.parse(link), config).tenant, 'institution');
      expect(
        PortalLaunch.parse(
          Uri.parse('onlineverify://launch?url=${Uri.encodeComponent(link)}'),
          config,
        ).session,
        session,
      );
      for (final invalid in [
        link.replaceFirst('https:', 'http:'),
        link.replaceFirst('verify.institution.test', 'evil.test'),
        '$link&ticket=$ticket',
        '$link&tenant=evil',
        '$link#fragment',
        link.replaceFirst('/onboard/', '/other/'),
        'onlineverify://other?url=${Uri.encodeComponent(link)}',
        '$link&extra=1',
      ]) {
        expect(
          () => PortalLaunch.parse(Uri.parse(invalid), config),
          throwsFormatException,
        );
      }
    },
  );
  test(
    'expired/deenrolled/unknown server state never displays current score',
    () {
      final now = DateTime.utc(2026, 10, 26);
      final json = {
        'posture_status': 'COMPLIANT',
        'score': 100,
        'enrollment_status': 'ACTIVE',
        'valid_until': now.toIso8601String(),
      };
      expect(Compliance.fromJson(json).currentScore(now), isNull);
      expect(
        Compliance.fromJson({
          ...json,
          'score': 1000,
          'valid_until': now.add(const Duration(hours: 1)).toIso8601String(),
        }).currentStatus(now),
        'UNKNOWN',
      );
      expect(
        Compliance.fromJson({
          ...json,
          'enrollment_status': 'DE_ENROLLED',
          'valid_until': now.add(const Duration(hours: 1)).toIso8601String(),
        }).currentStatus(now),
        'UNKNOWN',
      );
      expect(
        Compliance.fromJson({...json, 'posture_status': 'ALLOW'}).status,
        'UNKNOWN',
      );
    },
  );
  test('Ed25519 SPKI and seed restoration match the Java contract', () async {
    final identity = await DeviceIdentity.generate();
    expect(base64Decode(identity.spki).length, 44);
    final restored = await DeviceIdentity.fromSeed(await identity.seed());
    expect(restored.fingerprint, identity.fingerprint);
    final message = '24online-sidecar-activate-v1:institution:$session:$ticket';
    expect(
      await Ed25519().verify(
        utf8.encode(message),
        signature: Signature(
          base64Decode(await identity.sign(message)),
          publicKey: await identity.key.extractPublicKey(),
        ),
      ),
      isTrue,
    );
  });
  test('real local HTTP enrollment, signed assessment, remediation and origin binding', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final local = VerifyConfig(
      api: Uri.parse('http://127.0.0.1:${server.port}/v1'),
      linkHost: 'verify.institution.test',
      localTest: true,
    );
    final api = NativeVerifyApi(local),
        store = MemoryStore(),
        collector = EvidenceFixture();
    final coordinator = VerifyCoordinator(
      config: local,
      api: api,
      store: store,
      collector: collector,
      platform: 'WINDOWS',
    );
    final seenAssessments = <String>{};
    String? spki;
    Map<String, dynamic> current = {
      'posture_status': 'UNKNOWN',
      'reasons': 'NO_ASSESSMENT',
      'enrollment_status': 'ACTIVE',
      'device_id': 'device1',
    };
    bool approved = false;
    final requests = server.listen((request) async {
      final raw = await utf8.decoder.bind(request).join();
      final input = raw.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(raw) as Map<String, dynamic>;
      Object output = {};
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path.endsWith('/claim')) {
        spki = input['publicKeySpki'] as String;
        final hash = await Sha256().hash(base64Decode(spki!));
        output = {
          'state': 'CLAIMED',
          'activation_challenge': ticket,
          'key_fingerprint': hash.bytes
              .map((v) => v.toRadixString(16).padLeft(2, '0'))
              .join(),
        };
      } else if (request.uri.path.endsWith('/activate')) {
        final valid = await Ed25519().verify(
          utf8.encode(
            '24online-sidecar-activate-v1:institution:$session:$ticket',
          ),
          signature: Signature(
            base64Decode(input['challengeSignature'] as String),
            publicKey: SimplePublicKey(
              base64Decode(spki!).sublist(12),
              type: KeyPairType.ed25519,
            ),
          ),
        );
        if (!approved || !valid) {
          request.response.statusCode = 409;
        } else {
          output = {
            'enrollmentNo': 'device1',
            'deviceToken': 'test-device-token',
          };
        }
      } else if (request.uri.path.endsWith('/policy')) {
        expect(request.headers.value('X-Device-Token'), 'test-device-token');
        output = {
          'version': 1,
          'checks': [
            {
              'code': 'FIREWALL',
              'enabled': true,
              'platforms': ['WINDOWS'],
            },
          ],
        };
      } else if (request.uri.path.endsWith('/assessments')) {
        expect(seenAssessments.add(input['assessmentId'] as String), isTrue);
        final millis = DateTime.parse(input['collectedAt'] as String)
            .millisecondsSinceEpoch;
        final checks = (input['checks'] as List).cast<Map>();
        final canonical =
            '24online-devicetrust-assessment-v1\ninstitution\ndevice1\n${input['assessmentId']}\n1\n$millis\n${checks.map((e) => '${e['code']}:${e['outcome']}').join('\n')}';
        expect(
          await Ed25519().verify(
            utf8.encode(canonical),
            signature: Signature(
              base64Decode(request.headers.value('X-Device-Signature')!),
              publicKey: SimplePublicKey(
                base64Decode(spki!).sublist(12),
                type: KeyPairType.ed25519,
              ),
            ),
          ),
          isTrue,
        );
        current = {
          'posture_status': collector.outcome == 'PASS'
              ? 'COMPLIANT'
              : 'NON_COMPLIANT',
          'score': collector.outcome == 'PASS' ? 100 : 0,
          'enrollment_status': 'ACTIVE',
          'device_id': 'device1',
          'valid_until': DateTime.now()
              .toUtc()
              .add(const Duration(minutes: 10))
              .toIso8601String(),
        };
        output = current;
      } else {
        output = current;
      }
      request.response.write(jsonEncode(output));
      await request.response.close();
    });
    try {
      coordinator.receive(Uri.parse(link));
      await coordinator.claim();
      expect(coordinator.stage, VerifyStage.awaitingApproval);
      await coordinator.activate();
      expect(coordinator.deviceId, isNull);
      expect(coordinator.error, isNotNull);
      approved = true;
      await coordinator.activate();
      expect(coordinator.deviceId, 'device1');
      await coordinator.scan();
      expect(coordinator.current!.score, 0);
      collector.outcome = 'PASS';
      await coordinator.scan();
      expect(coordinator.current!.score, 100);
      expect(coordinator.activity.length, 2);
      final changed = VerifyCoordinator(
        config: config,
        api: api,
        store: store,
        collector: collector,
        platform: 'WINDOWS',
      );
      await changed.initialize();
      expect(changed.deviceId, isNull);
      expect(changed.error, contains('another service'));
      changed.dispose();
      await coordinator.resetLocal();
      expect(store.value, isNull);
      expect(coordinator.deviceId, isNull);
    } finally {
      coordinator.dispose();
      api.close();
      await requests.cancel();
      await server.close(force: true);
    }
  });
  test('client refuses redirects and unbounded responses', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final local = VerifyConfig(
      api: Uri.parse('http://127.0.0.1:${server.port}/v1'),
      linkHost: 'verify.institution.test',
      localTest: true,
    );
    final api = NativeVerifyApi(local);
    server.listen((req) async {
      if (req.uri.path.endsWith('/redirect')) {
        req.response.statusCode = 302;
        req.response.headers.set('Location', 'https://evil.test');
      } else {
        req.response.write('x' * (300 * 1024));
      }
      await req.response.close();
    });
    try {
      await expectLater(
        api.request('/redirect'),
        throwsA(isA<VerifyFailure>()),
      );
      await expectLater(api.request('/large'), throwsA(isA<VerifyFailure>()));
      await expectLater(api.request('/../evil'), throwsA(isA<VerifyFailure>()));
    } finally {
      api.close();
      await server.close(force: true);
    }
  });
}
