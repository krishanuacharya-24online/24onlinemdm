import 'package:flutter/foundation.dart';

class VerifyConfig {
  final Uri api;
  final String linkHost;
  final Uri? portal;
  final bool localTest;
  VerifyConfig({
    required this.api,
    required this.linkHost,
    this.portal,
    this.localTest = false,
  }) {
    if ((kReleaseMode && localTest) ||
        !safeOrigin(api, localTest) ||
        api.path != '/v1' ||
        linkHost.isEmpty ||
        !RegExp(r'^[a-zA-Z0-9.-]+$').hasMatch(linkHost) ||
        (portal != null && !safeOrigin(portal!, localTest))) {
      throw const FormatException(
        'Institution configuration is missing or invalid.',
      );
    }
  }
  factory VerifyConfig.environment() {
    const portal = String.fromEnvironment('VERIFY_PORTAL_RETURN_URL');
    return VerifyConfig(
      api: Uri.parse(const String.fromEnvironment('VERIFY_API_BASE')),
      linkHost: const String.fromEnvironment('VERIFY_LINK_HOST'),
      portal: portal.isEmpty ? null : Uri.parse(portal),
      localTest: const bool.fromEnvironment('VERIFY_LOCAL_HTTP'),
    );
  }
  static bool safeOrigin(Uri uri, bool localTest) =>
      uri.host.isNotEmpty &&
      (uri.scheme == 'https' ||
          (localTest &&
              uri.scheme == 'http' &&
              (['localhost', '127.0.0.1', '::1'].contains(uri.host) ||
                  privateIPv4(uri.host)))) &&
      uri.userInfo.isEmpty &&
      !uri.hasFragment &&
      !uri.hasQuery;
  static bool privateIPv4(String host) {
    if (host.split('.').any((part) => part.length > 1 && part.startsWith('0'))) {
      return false;
    }
    final parts = host.split('.').map(int.tryParse).toList();
    if (parts.length != 4 || parts.any((v) => v == null || v < 0 || v > 255)) {
      return false;
    }
    return parts[0] == 10 ||
        (parts[0] == 192 && parts[1] == 168) ||
        (parts[0] == 172 && parts[1]! >= 16 && parts[1]! <= 31);
  }
}

class PortalLaunch {
  final String session, ticket, tenant;
  const PortalLaunch(this.session, this.ticket, this.tenant);
  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );
  static PortalLaunch parse(Uri uri, VerifyConfig config) {
    if (uri.scheme == 'onlineverify') {
      if (uri.host != 'launch' ||
          uri.path.isNotEmpty ||
          uri.userInfo.isNotEmpty ||
          uri.hasFragment ||
          uri.queryParametersAll.length != 1 ||
          uri.queryParametersAll['url']?.length != 1) {
        throw const FormatException('Invalid portal link.');
      }
      uri = Uri.parse(uri.queryParameters['url']!);
    }
    final params = uri.queryParametersAll;
    final pilot =
        config.localTest &&
        !kReleaseMode &&
        uri.scheme == 'http' &&
        VerifyConfig.privateIPv4(uri.host) &&
        uri.port == config.api.port;
    if ((!pilot && (uri.scheme != 'https' || uri.port != 443)) ||
        uri.host.toLowerCase() != config.linkHost.toLowerCase() ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        uri.pathSegments.length != 2 ||
        uri.pathSegments.first != 'onboard' ||
        !_uuid.hasMatch(uri.pathSegments.last) ||
        params.length != 2 ||
        params['ticket']?.length != 1 ||
        params['tenant']?.length != 1 ||
        !RegExp(r'^[A-Za-z0-9_-]{43}$')
            .hasMatch(params['ticket']?.single ?? '') ||
        !RegExp(r'^[a-z0-9][a-z0-9._-]{2,63}$')
            .hasMatch(params['tenant']?.single ?? '')) {
      throw const FormatException(
        'This link is not from your trusted 24online portal.',
      );
    }
    return PortalLaunch(
      uri.pathSegments.last,
      params['ticket']!.single,
      params['tenant']!.single,
    );
  }

  @override
  String toString() => 'PortalLaunch(redacted)';
}
