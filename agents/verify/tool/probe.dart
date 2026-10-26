import 'dart:convert';
import 'dart:io';

import 'package:online_verify/src/desktop_posture.dart';

Future<void> main() async {
  stdout.writeln(
    jsonEncode(
      await collect([
        'FIREWALL',
        'DISK_ENCRYPTION',
        'ANTIVIRUS',
        'SCREEN_LOCK',
        'SECURITY_PATCH',
      ]),
    ),
  );
}
