import 'dart:convert';
import 'dart:io';

import 'launch.dart';

class VerifyFailure implements Exception {
  final String message;
  final int? status;
  const VerifyFailure(this.message, [this.status]);
  @override
  String toString() => message;
}

abstract interface class VerifyApi {
  Future<Map<String, dynamic>> request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? data,
    String? token,
    String? signature,
  });
}

/// Native client: no redirects, no cross-origin paths, bounded response and deadline.
class NativeVerifyApi implements VerifyApi {
  final VerifyConfig config;
  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 12);
  NativeVerifyApi(this.config);
  @override
  Future<Map<String, dynamic>> request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? data,
    String? token,
    String? signature,
  }) async {
    try {
      if (!path.startsWith('/') ||
          path.contains('..') ||
          path.contains('?') ||
          path.contains('#') ||
          path.contains('://')) {
        throw const VerifyFailure('Invalid service request.');
      }
      final uri = config.api.replace(path: config.api.path + path);
      final request = await _client
          .openUrl(method, uri)
          .timeout(const Duration(seconds: 12));
      request.followRedirects = false;
      request.headers.contentType = ContentType.json;
      if (token != null) request.headers.set('X-Device-Token', token);
      if (signature != null) {
        request.headers.set('X-Device-Signature', signature);
      }
      if (data != null) request.add(utf8.encode(jsonEncode(data)));
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      if (response.statusCode >= 300) {
        await response.drain<void>().timeout(const Duration(seconds: 3));
        throw VerifyFailure(switch (response.statusCode) {
          401 => 'Your device authorization could not be verified. Return to 24online for help.',
          409 => 'The session or policy changed. Refresh the check or obtain a new portal link.',
          410 => 'This enrollment link expired. Get a new link from 24online.',
          429 => 'Too many requests. Wait a minute and try again.',
          _ => 'The service could not complete the request. Please try again.',
        }, response.statusCode);
      }
      final bytes = <int>[];
      await for (final chunk in response.timeout(const Duration(seconds: 20))) {
        if (bytes.length + chunk.length > 256 * 1024) {
          throw const VerifyFailure('The service response was too large.');
        }
        bytes.addAll(chunk);
      }
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) {
        throw const VerifyFailure('The service returned an invalid result.');
      }
      return decoded;
    } on VerifyFailure {
      rethrow;
    } catch (_) {
      throw const VerifyFailure(
        'Unable to connect securely. Check your connection and try again.',
      );
    }
  }

  void close() => _client.close(force: true);
}
