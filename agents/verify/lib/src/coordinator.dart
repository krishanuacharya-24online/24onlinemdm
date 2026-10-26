import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'api.dart';
import 'launch.dart';
import 'secure_identity.dart';
import 'posture.dart';
import 'models/compliance.dart';

enum VerifyStage {
  welcome,
  linkReceived,
  awaitingApproval,
  activating,
  ready,
  scanning,
}

class VerifyCoordinator extends ChangeNotifier {
  final VerifyConfig config;
  final VerifyApi api;
  final IdentityStore store;
  final PostureCollector collector;
  final String platform;
  VerifyStage stage = VerifyStage.welcome;
  PortalLaunch? launch;
  DeviceIdentity? identity;
  String? deviceId, _token, _challenge, tenant;
  String? error;
  bool busy = false;
  Compliance? current;
  final List<Compliance> activity = [];
  late final Timer _ticker;
  VerifyCoordinator({
    required this.config,
    required this.api,
    required this.store,
    required this.collector,
    required this.platform,
  }) {
    _ticker = Timer.periodic(
      const Duration(seconds: 5),
      (_) => notifyListeners(),
    );
  }
  Future<void> initialize() async {
    await _run(() async {
      final saved = await store.read();
      if (saved == null) return;
      final data = jsonDecode(saved) as Map<String, dynamic>;
      if (data['origin'] != config.api.toString()) {
        throw const VerifyFailure(
          'This device belongs to another service. Reset local enrollment before changing institution.',
        );
      }
      identity = await DeviceIdentity.fromSeed(data['seed'] as String);
      deviceId = data['device'] as String;
      _token = data['token'] as String;
      tenant = data['tenant'] as String;
      stage = VerifyStage.ready;
      await _refresh();
    });
  }

  void receive(Uri uri) {
    if (busy) return;
    try {
      final incoming = PortalLaunch.parse(uri, config);
      if (deviceId != null) {
        throw const VerifyFailure(
          'This device is already enrolled. Return to your institution to change enrollment.',
        );
      }
      if (incoming.session == launch?.session) return;
      launch = incoming;
      identity = null;
      _challenge = null;
      tenant = incoming.tenant;
      error = null;
      stage = VerifyStage.linkReceived;
    } on FormatException {
      error = 'This is not a valid link from your trusted 24online portal.';
    } on VerifyFailure catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> claim() => _run(() async {
    final session = launch;
    if (session == null || stage != VerifyStage.linkReceived) return;
    identity = await DeviceIdentity.generate();
    final result = await api.request(
      '/agent/app-link/sessions/${session.session}/claim',
      method: 'POST',
      data: {
        'launchTicket': session.ticket,
        'publicKeySpki': identity!.spki,
        'agentId': '24online-verify-0.3.0',
        'platform': platform,
        'deviceLabel': '$platform device',
        'deviceFingerprint': identity!.fingerprint,
      },
    );
    if (result['state'] != 'CLAIMED' ||
        result['key_fingerprint'] != identity!.fingerprint ||
        result['activation_challenge'] is! String ||
        !RegExp(r'^[A-Za-z0-9_-]{43}$')
            .hasMatch(result['activation_challenge'] as String)) {
      throw const VerifyFailure(
        'The service could not verify the device key. Get a new portal link.',
      );
    }
    _challenge = result['activation_challenge'] as String;
    stage = VerifyStage.awaitingApproval;
  });
  Future<void> activate() => _run(() async {
    final session = launch;
    if (session == null || identity == null || _challenge == null) return;
    stage = VerifyStage.activating;
    notifyListeners();
    try {
      final signature = await identity!.sign(
        '24online-sidecar-activate-v1:${session.tenant}:${session.session}:$_challenge',
      );
      final result = await api.request(
        '/agent/app-link/sessions/${session.session}/activate',
        method: 'POST',
        data: {'launchTicket': session.ticket, 'challengeSignature': signature},
      );
      if (result['enrollmentNo'] is! String ||
          result['deviceToken'] is! String) {
        throw const VerifyFailure(
          'Activation returned an invalid device credential.',
        );
      }
      await store.write(
        jsonEncode({
          'origin': config.api.toString(),
          'seed': await identity!.seed(),
          'device': result['enrollmentNo'],
          'token': result['deviceToken'],
          'tenant': session.tenant,
        }),
      );
      deviceId = result['enrollmentNo'] as String;
      _token = result['deviceToken'] as String;
      launch = null;
      _challenge = null;
      stage = VerifyStage.ready;
      await _refresh();
    } catch (_) {
      stage = VerifyStage.awaitingApproval;
      rethrow;
    }
  });
  Future<void> refresh() => _run(_refresh);
  Future<void> _refresh() async {
    if (deviceId == null || _token == null) return;
    try {
      current = Compliance.fromJson(
        await api.request(
          '/agent/device-trust/devices/${Uri.encodeComponent(deviceId!)}/current',
          token: _token,
        ),
      );
    } catch (_) {
      current = current?.invalidated();
      rethrow;
    }
  }

  Future<void> scan() => _run(() async {
    if (deviceId == null || identity == null || _token == null) return;
    stage = VerifyStage.scanning;
    notifyListeners();
    try {
      final policy = await api.request(
        '/agent/device-trust/devices/${Uri.encodeComponent(deviceId!)}/policy',
        token: _token,
      );
      final version = (policy['version'] as num).toInt();
      if (version < 1) {
        throw const VerifyFailure(
          'Your institution has not published a device policy. Contact support.',
        );
      }
      final rules = (policy['checks'] as List).whereType<Map>().where(
        (r) =>
            r['enabled'] == true && (r['platforms'] as List).contains(platform),
      );
      final codes = rules.map((r) => r['code'] as String).toList()..sort();
      final values = await collector.collect(codes);
      final now = DateTime.now().toUtc();
      final id = const Uuid().v4();
      final checks = codes
          .map((code) => {'code': code, 'outcome': values[code] ?? 'UNKNOWN'})
          .toList();
      final message =
          '24online-devicetrust-assessment-v1\n$tenant\n$deviceId\n$id\n$version\n${now.millisecondsSinceEpoch}\n${checks.map((e) => '${e['code']}:${e['outcome']}').join('\n')}';
      current = Compliance.fromJson(
        await api.request(
          '/agent/device-trust/assessments',
          method: 'POST',
          token: _token,
          signature: await identity!.sign(message),
          data: {
            'assessmentId': id,
            'deviceId': deviceId,
            'policyVersion': version,
            'collectedAt': DateTime.fromMillisecondsSinceEpoch(
              now.millisecondsSinceEpoch,
              isUtc: true,
            ).toIso8601String(),
            'checks': checks,
          },
        ),
      );
      activity.insert(0, current!);
      if (activity.length > 100) activity.removeLast();
    } catch (_) {
      current = current?.invalidated();
      rethrow;
    } finally {
      stage = VerifyStage.ready;
    }
  });
  Future<void> resetLocal() => _run(() async {
    await store.clear();
    _token = null;
    identity = null;
    deviceId = null;
    launch = null;
    _challenge = null;
    tenant = null;
    current = null;
    activity.clear();
    stage = VerifyStage.welcome;
  });
  Future<void> _run(Future<void> Function() work) async {
    if (busy) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await work();
    } on VerifyFailure catch (e) {
      error = e.message;
    } catch (_) {
      error = 'The device check could not finish. Try again or contact your institution.';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }
}
