import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:app_links/app_links.dart';
import 'package:url_launcher/url_launcher.dart';

import '../coordinator.dart';
import '../models/compliance.dart';
import 'components.dart';

class VerifyApp extends StatefulWidget {
  final VerifyCoordinator coordinator;
  final AppLinks? links;
  final Uri? initialLink;
  final bool initialize;
  const VerifyApp({
    super.key,
    required this.coordinator,
    this.links,
    this.initialLink,
    this.initialize = true,
  });
  @override
  State<VerifyApp> createState() => _VerifyAppState();
}

class _VerifyAppState extends State<VerifyApp> {
  StreamSubscription<Uri>? subscription;
  @override
  void initState() {
    super.initState();
    subscription = widget.links?.uriLinkStream.listen(
      widget.coordinator.receive,
      onError: (_) {},
    );
    if (widget.initialize) {
      widget.coordinator.initialize().then((_) async {
        if (widget.initialLink != null && mounted) {
          widget.coordinator.receive(widget.initialLink!);
        }
        try {
          final uri = await widget.links?.getInitialLink();
          if (uri != null && mounted) widget.coordinator.receive(uri);
        } catch (_) {
          /* Welcome remains available. */
        }
      });
    }
  }

  @override
  void dispose() {
    subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '24online Verify',
    theme: verifyTheme(),
    debugShowCheckedModeBanner: false,
    home: VerifyShell(coordinator: widget.coordinator),
  );
}

class VerifyShell extends StatefulWidget {
  final VerifyCoordinator coordinator;
  const VerifyShell({super.key, required this.coordinator});
  @override
  State<VerifyShell> createState() => _VerifyShellState();
}

class _VerifyShellState extends State<VerifyShell> {
  int tab = 0;
  VerifyCoordinator get c => widget.coordinator;
  Future<void> portal(BuildContext context) async {
    final uri = c.config.portal;
    if (uri == null) return;
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      /* Safe message below. */
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Open your 24online portal in your browser to continue.',
          ),
        ),
      );
    }
  }

  void page(BuildContext context, String title, Widget child) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: Text(title)),
            body: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 800),
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
  Widget heading(
    String title,
    String subtitle, {
    IconData icon = Icons.verified_user_outlined,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 48, color: verifyBlue),
      const SizedBox(height: 20),
      Text(title, style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 12),
      Text(subtitle),
    ],
  );
  Widget home(BuildContext context) {
    if (c.stage == VerifyStage.welcome) {
      return VerifyCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            heading(
              'One check. A clearer next step.',
              'Check your device security before continuing with your institution’s Wi-Fi or VPN setup.',
            ),
            const SizedBox(height: 24),
            const Text(
              '1. Sign in to your 24online portal.\n2. Choose “Check device”.\n3. Open the link in Verify.',
            ),
            if (c.config.portal != null)
              PrimaryAction('Open 24online portal', () => portal(context)),
            const SizedBox(height: 20),
            const Text(
              'No additional account is needed. Your institution defines the security checks.',
            ),
            TextButton(
              onPressed: () => page(context, 'Help', help(context)),
              child: const Text('Help & privacy'),
            ),
          ],
        ),
      );
    }
    if (c.stage == VerifyStage.linkReceived) {
      return VerifyCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            heading(
              'Your portal link is ready',
              'Verify will create a device key. You will confirm its fingerprint in your authenticated 24online portal.',
            ),
            const SizedBox(height: 16),
            Text('Installation: ${c.tenant ?? ''}'),
            PrimaryAction('Check this device', c.busy ? null : c.claim),
          ],
        ),
      );
    }
    if ([
      VerifyStage.awaitingApproval,
      VerifyStage.activating,
    ].contains(c.stage)) {
      return VerifyCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            heading(
              c.stage == VerifyStage.activating
                  ? 'Activating your device'
                  : 'Confirm your device fingerprint',
              'Compare this entire fingerprint with the one shown in your 24online portal. Approve only if they match.',
            ),
            const SizedBox(height: 24),
            SelectableText(
              c.identity?.fingerprint ?? '',
              style: const TextStyle(fontFamily: 'monospace', fontSize: 16),
            ),
            const SizedBox(height: 20),
            const Text(
              'After approval in the portal, return here and activate.',
            ),
            PrimaryAction(
              'I approved it — activate',
              c.busy ? null : c.activate,
            ),
            if (c.config.portal != null)
              TextButton(
                onPressed: c.busy ? null : () => portal(context),
                child: const Text('Return to portal'),
              ),
          ],
        ),
      );
    }
    if (c.stage == VerifyStage.scanning) {
      return VerifyCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            heading(
              'Checking your device',
              'Collecting the checks your institution supports on this platform. Unavailable evidence stays unknown.',
            ),
            const SizedBox(height: 24),
            const LinearProgressIndicator(),
          ],
        ),
      );
    }
    if (c.current == null || c.current?.reasons == 'NO_ASSESSMENT') {
      return VerifyCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            heading(
              'Ready for your first check',
              'Your device is enrolled. Run a fresh security check to see your current result.',
            ),
            PrimaryAction('Check device now', c.busy ? null : c.scan),
          ],
        ),
      );
    }
    return result(context, c.current!);
  }

  Widget result(BuildContext context, Compliance assessment) {
    final status = assessment.currentStatus(DateTime.now().toUtc());
    final score = assessment.currentScore(DateTime.now().toUtc());
    final compliant = status == 'COMPLIANT', failed = status == 'NON_COMPLIANT';
    final color = compliant
        ? const Color(0xff17643a)
        : failed
        ? const Color(0xffa62e27)
        : const Color(0xff825b00);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VerifyCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  compliant
                      ? 'Your device is verified'
                      : failed
                      ? 'A few things need attention'
                      : 'A fresh check is needed',
                  style: Theme.of(context).textTheme.headlineMedium
                      ?.copyWith(color: color),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Current score: ${score ?? '—'} / 100',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Text(
                compliant
                    ? 'You meet your institution’s current device requirements. Return to 24online to continue onboarding.'
                    : failed
                    ? 'Follow the guidance below, then check again. A successful fresh check restores your current result.'
                    : 'Your result is unavailable, incomplete or expired. Run a new check or contact support.',
              ),
              const SizedBox(height: 16),
              Text('Policy version: ${assessment.policyVersion ?? '—'}'),
              Text(
                'Valid until: ${assessment.validUntil?.toLocal().toString() ?? '—'}',
              ),
              if (compliant && c.config.portal != null)
                PrimaryAction('Continue in 24online', () => portal(context))
              else
                PrimaryAction('Check again', c.busy ? null : c.scan),
              if (compliant && c.config.portal != null)
                TextButton(
                  onPressed: c.busy ? null : c.scan,
                  child: const Text('Run another check'),
                ),
              TextButton(
                onPressed: c.busy ? null : c.refresh,
                child: const Text('Refresh server result'),
              ),
            ],
          ),
        ),
        if (!compliant)
          ...assessment.findings
              .where((f) => f['outcome'] != 'PASS')
              .map(
                (f) => VerifyCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (f['code'] ?? 'Security check').toString().replaceAll(
                          '_',
                          ' ',
                        ),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text('Result: ${f['outcome'] ?? 'UNKNOWN'}'),
                      const SizedBox(height: 8),
                      Text(
                        (f['remediation'] ??
                                'Contact your institution for help with this check.')
                            .toString(),
                      ),
                    ],
                  ),
                ),
              ),
        TextButton(
          onPressed: () => page(
            context,
            'Remediation',
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Apply your institution’s guidance using your device settings. Verify does not change security settings for you.',
                ),
                ...assessment.findings
                    .where((f) => f['outcome'] != 'PASS')
                    .map(
                      (f) => Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Text('${f['code']}: ${f['remediation']}'),
                      ),
                    ),
                PrimaryAction(
                  'Recheck device',
                  c.busy
                      ? null
                      : () {
                          Navigator.pop(context);
                          c.scan();
                        },
                ),
              ],
            ),
          ),
          child: const Text('View remediation guidance'),
        ),
      ],
    );
  }

  Widget activity(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      heading(
        'Activity',
        'Checks completed in this app session. Historical results do not determine your current status.',
        icon: Icons.history,
      ),
      if (c.activity.isEmpty)
        const VerifyCard(
          child: Text('No checks in this session yet. Run a check from Home.'),
        ),
      ...c.activity.map(
        (a) => VerifyCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(a.status, style: Theme.of(context).textTheme.titleMedium),
              Text('At assessment: ${a.score ?? '—'} / 100'),
              Text(a.collectedAt?.toLocal().toString() ?? 'Time unavailable'),
              Text(a.reasons.isEmpty ? 'No findings' : a.reasons),
            ],
          ),
        ),
      ),
    ],
  );
  Widget help(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      heading(
        'Here to help',
        'Your institution can help with enrollment, required checks and network setup.',
        icon: Icons.help_outline,
      ),
      VerifyCard(
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.wifi),
              title: const Text('Wi-Fi & VPN setup'),
              subtitle: const Text('Continue with 24online'),
              onTap: () => page(
                context,
                'Wi-Fi & VPN setup',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Your institution’s 24online portal manages Wi-Fi, VPN and certificates. Verify reports device posture only. No certificate has been installed or issued by this app.',
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Follow the instructions in your portal. Certificate availability and installation depend on your institution and operating system.',
                    ),
                    if (c.config.portal != null)
                      PrimaryAction('Open 24online', () => portal(context)),
                  ],
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: const Text('Privacy'),
              onTap: () => page(
                context,
                'Privacy',
                const Text(
                  'Verify sends the outcomes of your institution’s configured security checks, device key, platform and label to DeviceTrust over HTTPS. It does not collect browsing history, files, messages or passwords. Assessment history is retained by your institution. Contact it for retention and deletion requests. Device keys and tokens are stored in operating system secure storage.',
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('Device details & diagnostics'),
              onTap: () => details(context),
            ),
          ],
        ),
      ),
      const VerifyCard(
        child: Text(
          'Need more help? Contact your institution’s IT support. Share your device ID and the visible result. Do not share enrollment links or credentials.',
        ),
      ),
      TextButton(
        onPressed: c.busy
            ? null
            : () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: const Text('Reset local enrollment?'),
                    content: const Text(
                      'This removes the device key and token from this app only. It does not delete your server record, de-enroll the device remotely, revoke certificates or change network access. You will need a new portal enrollment link.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        child: const Text('Reset this app'),
                      ),
                    ],
                  ),
                );
                if (confirmed == true) {
                  await c.resetLocal();
                  if (mounted) setState(() => tab = 0);
                }
              },
        child: const Text('Reset local enrollment'),
      ),
    ],
  );
  void details(BuildContext context) => page(
    context,
    'Device details',
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('24online Verify 0.3.0'),
        const SizedBox(height: 20),
        const Text('Device ID'),
        SelectableText(c.deviceId ?? 'Not enrolled'),
        TextButton(
          onPressed: c.deviceId == null
              ? null
              : () => Clipboard.setData(ClipboardData(text: c.deviceId!)),
          child: const Text('Copy device ID'),
        ),
        Text('Platform: ${c.platform}'),
        Text('Installation: ${c.tenant ?? 'Not enrolled'}'),
        Text('Subscriber: ${c.current?.subscriber ?? 'Unavailable'}'),
        Text('Group: ${c.current?.group ?? 'Unavailable'}'),
        const SizedBox(height: 20),
        const Text(
          'Diagnostics contain only this visible device information. Keys, tokens, portal tickets and raw server responses are never displayed.',
        ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final active = c.deviceId != null;
      final wide = MediaQuery.sizeOf(context).width >= 840;
      final selected = active ? tab : 0;
      final content = SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (c.error != null)
                    VerifyCard(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          c.error!,
                          style: const TextStyle(color: Color(0xffa62e27)),
                        ),
                      ),
                    ),
                  if (c.busy && c.stage != VerifyStage.scanning)
                    const LinearProgressIndicator(),
                  selected == 0
                      ? home(context)
                      : selected == 1
                      ? activity(context)
                      : help(context),
                ],
              ),
            ),
          ),
        ),
      );
      return Scaffold(
        appBar: AppBar(
          title: const Text('24online Verify'),
          actions: [
            IconButton(
              tooltip: 'Device details',
              onPressed: () => details(context),
              icon: const Icon(Icons.info_outline),
            ),
          ],
        ),
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide && active)
              NavigationRail(
                selectedIndex: selected,
                onDestinationSelected: (value) => setState(() => tab = value),
                labelType: NavigationRailLabelType.all,
                destinations: const [
                  NavigationRailDestination(
                    icon: Icon(Icons.home_outlined),
                    label: Text('Home'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.history),
                    label: Text('Activity'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.help_outline),
                    label: Text('Help'),
                  ),
                ],
              ),
            Expanded(child: content),
          ],
        ),
        bottomNavigationBar: !wide && active
            ? NavigationBar(
                selectedIndex: selected,
                onDestinationSelected: (value) => setState(() => tab = value),
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.home_outlined),
                    label: 'Home',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.history),
                    label: 'Activity',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.help_outline),
                    label: 'Help',
                  ),
                ],
              )
            : null,
      );
    },
  );
}
