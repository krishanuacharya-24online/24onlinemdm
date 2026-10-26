import 'dart:async';

import 'package:flutter/services.dart';

import 'desktop_posture.dart'
    if (dart.library.js_interop) 'posture_stub.dart'
    as desktop;

abstract interface class PostureCollector {
  Future<Map<String, String>> collect(List<String> codes);
}

class NativePostureCollector implements PostureCollector {
  const NativePostureCollector();
  @override
  Future<Map<String, String>> collect(List<String> codes) async {
    final values = <String, String>{for (final code in codes) code: 'UNKNOWN'};
    try {
      final native = await const MethodChannel('com.e24online.verify/posture')
          .invokeMapMethod<String, String>('collect')
          .timeout(const Duration(seconds: 15));
      if (native != null) values.addAll(native);
    } on TimeoutException {
      // Timed-out evidence remains unknown.
    } on PlatformException {
      /* Permission denial is unknown evidence. */
    } on MissingPluginException {
      values.addAll(await desktop.collect(codes));
    }
    return {
      for (final code in codes)
        code:
            ['PASS', 'FAIL', 'UNKNOWN', 'NOT_SUPPORTED'].contains(values[code])
            ? values[code]!
            : 'UNKNOWN',
    };
  }
}
