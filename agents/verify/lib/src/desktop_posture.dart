import 'dart:io';
import 'dart:convert';

Future<Map<String, String>> collect(List<String> codes) async {
  final values = <String, String>{for (final code in codes) code: 'UNKNOWN'};
  if (Platform.isWindows) {
    // Fixed commands only. No portal/user input is interpolated into commands.
    const probes = {
      'FIREWALL': r'$p=@(Get-NetFirewallProfile -PolicyStore ActiveStore -ErrorAction Stop); if($p.Count -eq 0){"UNKNOWN"}elseif(@($p | Where-Object { $_.Enabled -ne $true }).Count -eq 0){"PASS"}else{"FAIL"}',
      'DISK_ENCRYPTION': r'$v=Get-BitLockerVolume -MountPoint $env:SystemDrive -ErrorAction Stop; if(!$v){"UNKNOWN"}elseif($v.ProtectionStatus -eq "On" -and $v.VolumeStatus -eq "FullyEncrypted"){"PASS"}else{"FAIL"}',
      'ANTIVIRUS': r'$v=Get-MpComputerStatus -ErrorAction Stop; if(!$v){"UNKNOWN"}elseif($v.AntivirusEnabled -and $v.RealTimeProtectionEnabled){"PASS"}else{"FAIL"}',
    };
    for (final code in codes) {
      if (!probes.containsKey(code)) continue;
      try {
        final bytes = utf8.encode(
          '\$ErrorActionPreference="Stop"; ${probes[code]}',
        );
        // PowerShell -EncodedCommand takes UTF-16LE, preventing shell quoting ambiguity.
        final command = utf8
            .decode(bytes)
            .codeUnits
            .expand((v) => [v & 255, v >> 8])
            .toList();
        final process = await Process.start('powershell.exe', [
          '-NoProfile',
          '-NonInteractive',
          '-EncodedCommand',
          base64Encode(command),
        ], runInShell: false);
        final output = process.stdout.transform(utf8.decoder).join();
        final errors = process.stderr.drain<void>();
        final exit = await process.exitCode.timeout(
          const Duration(seconds: 10),
          onTimeout: () {
            process.kill();
            return -1;
          },
        );
        await errors;
        final result = (await output).trim();
        if (exit == 0 && ['PASS', 'FAIL', 'UNKNOWN'].contains(result)) {
          values[code] = result;
        }
      } catch (_) {
        /* Missing tools, permissions and timeouts remain UNKNOWN. */
      }
    }
  }
  if (Platform.isMacOS) {
    if (codes.contains('DISK_ENCRYPTION')) {
      final value = await fixedCommand('/usr/bin/fdesetup', ['status']);
      if (value == 'FileVault is On.') values['DISK_ENCRYPTION'] = 'PASS';
      if (value == 'FileVault is Off.') values['DISK_ENCRYPTION'] = 'FAIL';
    }
    if (codes.contains('FIREWALL')) {
      final value = await fixedCommand(
        '/usr/libexec/ApplicationFirewall/socketfilterfw',
        ['--getglobalstate'],
      );
      if (value == 'Firewall is enabled. (State = 1)') {
        values['FIREWALL'] = 'PASS';
      }
      if (value == 'Firewall is disabled. (State = 0)') {
        values['FIREWALL'] = 'FAIL';
      }
    }
  }
  if (Platform.isLinux) {
    if (codes.contains('FIREWALL')) {
      final value = await fixedCommand('/usr/sbin/ufw', ['status']);
      if (value?.split('\n').first == 'Status: active') {
        values['FIREWALL'] = 'PASS';
      }
      if (value?.split('\n').first == 'Status: inactive') {
        values['FIREWALL'] = 'FAIL';
      }
    }
    if (codes.contains('DISK_ENCRYPTION')) {
      final source = await fixedCommand('/usr/bin/findmnt', [
        '-n',
        '-o',
        'SOURCE',
        '/',
      ]);
      if (source != null &&
          RegExp(r'^/dev/[a-zA-Z0-9/_-]+$').hasMatch(source)) {
        final ancestry = await fixedCommand('/usr/bin/lsblk', [
          '-s',
          '-n',
          '-o',
          'TYPE',
          source,
        ]);
        if (ancestry?.split('\n').map((v) => v.trim()).contains('crypt') ==
            true) {
          values['DISK_ENCRYPTION'] = 'PASS';
        }
      }
    }
  }
  // Unknown means inaccessible, unsupported or outside these deliberately narrow probe scopes.
  return values;
}

Future<String?> fixedCommand(String executable, List<String> arguments) async {
  try {
    final process = await Process.start(
      executable,
      arguments,
      environment: {'LC_ALL': 'C'},
      runInShell: false,
    );
    final output = process.stdout.transform(utf8.decoder).join();
    final errors = process.stderr.drain<void>();
    final exit = await process.exitCode.timeout(
      const Duration(seconds: 8),
      onTimeout: () {
        process.kill();
        return -1;
      },
    );
    await errors;
    final value = await output;
    return exit == 0 && value.length < 8192 ? value.trim() : null;
  } catch (_) {
    return null;
  }
}
