// Real Flutter widget renders, deliberately NOT labeled installed-native screenshots.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:online_verify/src/coordinator.dart';
import 'package:online_verify/src/models/compliance.dart';
import 'package:online_verify/src/secure_identity.dart';
import 'package:online_verify/src/ui/verify_app.dart';

import 'screens_test.dart' show fixture;

void main() {
  testWidgets('capture all major screens with the Flutter renderer', (
    tester,
  ) async {
    final font = File('C:/Windows/Fonts/segoeui.ttf');
    if (font.existsSync()) {
      final loader = FontLoader('Roboto')
        ..addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())));
      await loader.load();
    }
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    tester.view.physicalSize = const Size(430, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final c = fixture();
    Future<void> capture(String name) async {
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('widget-renders/$name.png'),
      );
    }

    Future<void> mount() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(VerifyApp(coordinator: c, initialize: false));
      await tester.pump();
    }

    Future<void> openHelp() async {
      await tester.tap(find.text('Help'));
      await tester.pumpAndSettle();
    }

    await mount();
    await capture('01-welcome');
    c.stage = VerifyStage.linkReceived;
    c.tenant = 'institution';
    c.notifyListeners();
    await capture('02-link-received');
    c.identity = await DeviceIdentity.generate();
    c.stage = VerifyStage.awaitingApproval;
    c.notifyListeners();
    await capture('03-fingerprint-approval');
    c.stage = VerifyStage.activating;
    c.busy = true;
    c.notifyListeners();
    await capture('04-activating');
    c.stage = VerifyStage.ready;
    c.busy = false;
    c.deviceId = 'test-device-id';
    c.notifyListeners();
    await capture('05-home-no-posture');
    c.stage = VerifyStage.scanning;
    c.busy = true;
    c.notifyListeners();
    await capture('06-scanning');
    c.stage = VerifyStage.ready;
    c.busy = false;
    for (final status in ['COMPLIANT', 'NON_COMPLIANT', 'UNKNOWN']) {
      c.current = Compliance(
        status: status,
        reasons: status == 'NON_COMPLIANT' ? 'FIREWALL:FAIL' : '',
        enrollment: 'ACTIVE',
        device: 'test-device-id',
        score: status == 'COMPLIANT' ? 100 : 60,
        policyVersion: 3,
        validUntil: DateTime.utc(2099),
        findings: status == 'NON_COMPLIANT'
            ? [
                {
                  'code': 'FIREWALL',
                  'outcome': 'FAIL',
                  'remediation': 'Turn on the firewall in your device security settings, then check again.',
                },
              ]
            : [],
      );
      c.notifyListeners();
      await capture(status.toLowerCase());
    }
    c.current = Compliance(
      status: 'NON_COMPLIANT',
      reasons: 'FIREWALL:FAIL',
      enrollment: 'ACTIVE',
      device: 'test-device-id',
      findings: [
        {
          'code': 'FIREWALL',
          'outcome': 'FAIL',
          'remediation': 'Turn on your firewall, then check again.',
        },
      ],
    );
    c.notifyListeners();
    await tester.pump();
    await tester.ensureVisible(find.text('View remediation guidance'));
    await tester.tap(find.text('View remediation guidance'));
    await tester.pumpAndSettle();
    await capture('10-remediation');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Activity'));
    await tester.pumpAndSettle();
    await capture('11-empty-activity');
    c.activity.add(c.current!);
    c.notifyListeners();
    await capture('12-activity');
    await tester.tap(find.byTooltip('Device details'));
    await tester.pumpAndSettle();
    await capture('13-device-details');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await openHelp();
    await capture('14-help');
    await tester.tap(find.text('Wi-Fi & VPN setup'));
    await tester.pumpAndSettle();
    await capture('15-certificate-handoff');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Privacy'));
    await tester.pumpAndSettle();
    await capture('16-privacy');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Reset local enrollment'));
    await tester.tap(find.text('Reset local enrollment'));
    await tester.pumpAndSettle();
    await capture('17-local-reset-warning');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    c.error =
        'Unable to connect securely. Check your connection and try again.';
    await mount();
    await capture('18-connectivity-error');
    tester.view.physicalSize = const Size(1280, 1000);
    c.error = null;
    await mount();
    await capture('19-desktop-home');
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  }, skip: !const bool.fromEnvironment('CAPTURE_SCREENS'));
}
