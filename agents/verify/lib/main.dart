import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:app_links/app_links.dart';

import 'src/api.dart';
import 'src/launch.dart';
import 'src/coordinator.dart';
import 'src/secure_identity.dart';
import 'src/posture.dart';
import 'src/ui/verify_app.dart';
import 'src/ui/components.dart';

void main(List<String> arguments) {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    runApp(
      MaterialApp(
        theme: verifyTheme(),
        home: const Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                '24online Verify\nInstall your institution’s signed native application to check this device. The browser build does not enroll devices.',
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }
  try {
    final config = VerifyConfig.environment();
    final platform = switch (defaultTargetPlatform) {
      TargetPlatform.android => 'ANDROID',
      TargetPlatform.iOS => 'IOS',
      TargetPlatform.windows => 'WINDOWS',
      TargetPlatform.macOS => 'MACOS',
      _ => 'LINUX',
    };
    final coordinator = VerifyCoordinator(
      config: config,
      api: NativeVerifyApi(config),
      store: const SecureIdentityStore(),
      collector: const NativePostureCollector(),
      platform: platform,
    );
    Uri? initial;
    if (arguments.isNotEmpty) {
      initial = Uri.tryParse(arguments.first);
    }
    runApp(
      VerifyApp(
        coordinator: coordinator,
        links: AppLinks(),
        initialLink: initial,
      ),
    );
  } catch (_) {
    runApp(
      MaterialApp(
        theme: verifyTheme(),
        home: const Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  '24online Verify\nYour institution must configure the HTTPS service and verified link host before distributing this app. Contact your institution for the correct installer.',
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
