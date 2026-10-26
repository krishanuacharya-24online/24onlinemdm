import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:online_verify/src/api.dart';
import 'package:online_verify/src/coordinator.dart';
import 'package:online_verify/src/launch.dart';
import 'package:online_verify/src/models/compliance.dart';
import 'package:online_verify/src/ui/verify_app.dart';

import 'contract_test.dart' show MemoryStore, EvidenceFixture;

class NoNetwork implements VerifyApi {
  @override
  Future<Map<String, dynamic>> request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? data,
    String? token,
    String? signature,
  }) async => {};
}

VerifyCoordinator fixture() => VerifyCoordinator(
  config: VerifyConfig(
    api: Uri.parse('https://institution.test/v1'),
    linkHost: 'verify.institution.test',
  ),
  api: NoNetwork(),
  store: MemoryStore(),
  collector: EvidenceFixture(),
  platform: 'WINDOWS',
);
void main() {
  for (final width in [360.0, 1280.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('screens fit at width $width and text scale $scale', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 1000);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.platformDispatcher.clearTextScaleFactorTestValue();
        });
        final c = fixture();
        for (final stage in VerifyStage.values) {
          c.stage = stage;
          c.deviceId = [VerifyStage.ready, VerifyStage.scanning].contains(stage)
              ? 'device1'
              : null;
          await tester.pumpWidget(VerifyApp(coordinator: c, initialize: false));
          await tester.pump();
          expect(tester.takeException(), isNull);
        }
        for (final status in ['COMPLIANT', 'NON_COMPLIANT', 'UNKNOWN']) {
          c.stage = VerifyStage.ready;
          c.deviceId = 'device1';
          c.current = Compliance(
            status: status,
            reasons: '',
            enrollment: 'ACTIVE',
            device: 'device1',
            score: 100,
            validUntil: DateTime.now().add(const Duration(minutes: 10)),
          );
          c.notifyListeners();
          await tester.pump();
          expect(tester.takeException(), isNull);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        c.dispose();
      });
    }
  }
  testWidgets(
    'three tabs, help pages, device details and deliberate local reset',
    (tester) async {
      final c = fixture()
        ..deviceId = 'device1'
        ..stage = VerifyStage.ready;
      await tester.pumpWidget(VerifyApp(coordinator: c, initialize: false));
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Activity'), findsOneWidget);
      expect(find.text('Help'), findsOneWidget);
      await tester.tap(find.text('Activity'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No checks in this session'), findsOneWidget);
      await tester.tap(find.text('Help'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wi-Fi & VPN setup'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No certificate has been installed'),
        findsOneWidget,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Reset local enrollment'));
      await tester.tap(find.text('Reset local enrollment'));
      await tester.pumpAndSettle();
      expect(c.deviceId, 'device1');
      expect(
        find.textContaining('It does not delete your server record'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(c.deviceId, 'device1');
      await tester.tap(find.text('Reset local enrollment'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset this app'));
      await tester.pumpAndSettle();
      expect(c.deviceId, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
    },
  );
}
