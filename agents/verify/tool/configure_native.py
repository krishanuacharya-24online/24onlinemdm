"""Generate association metadata from actual owned host and release signing identities.

This does not prove domain ownership, publish files, sign an app or validate device links.
"""
import argparse
import json
from pathlib import Path
import re


def configure(host, android_sha256, apple_app_id, root=None):
    if not re.fullmatch(r'[a-z0-9](?:[a-z0-9.-]*[a-z0-9])?', host) or '.' not in host or host.endswith(('.invalid', '.example', '.local')) or host in {'example.org', 'example.com'}:
        raise ValueError('Supply the actual owned HTTPS association hostname')
    if not re.fullmatch(r'(?:[A-Fa-f0-9]{2}:){31}[A-Fa-f0-9]{2}', android_sha256):
        raise ValueError('Supply the real SHA-256 release signing certificate fingerprint')
    if not re.fullmatch(r'[A-Z0-9]{10}\.[a-zA-Z0-9.-]+', apple_app_id):
        raise ValueError('Supply Apple TEAMID.bundle.identifier')
    root = root or Path(__file__).resolve().parents[1]
    association = root / 'portal' / '.well-known'
    association.mkdir(parents=True, exist_ok=True)
    (association / 'assetlinks.json').write_text(json.dumps([{'relation': ['delegate_permission/common.handle_all_urls'], 'target': {
        'namespace': 'android_app', 'package_name': 'com.e24online.online_verify', 'sha256_cert_fingerprints': [android_sha256.upper()]}}], indent=2))
    (association / 'apple-app-site-association').write_text(json.dumps({'applinks': {'details': [{'appIDs': [apple_app_id], 'components': [{'/': '/onboard/*'}]}]}}, indent=2))
    for xcconfig in ['ios/Flutter/Debug.xcconfig', 'ios/Flutter/Release.xcconfig', 'macos/Runner/Configs/AppInfo.xcconfig']:
        path = root / xcconfig
        content = re.sub(r'^VERIFY_LINK_HOST = .*\n?', '', path.read_text(), flags=re.M)
        path.write_text(content.rstrip() + '\nVERIFY_LINK_HOST = ' + host + '\n')
    pbx = root / 'ios/Runner.xcodeproj/project.pbxproj'
    content = pbx.read_text()
    content = content.replace('PRODUCT_BUNDLE_IDENTIFIER = com.e24online.onlineVerify;', 'CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;\n\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.e24online.onlineVerify;') if 'CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;' not in content else content
    pbx.write_text(content)
    bundle_id = apple_app_id.split('.', 1)[1]
    content = re.sub(r'PRODUCT_BUNDLE_IDENTIFIER = [A-Za-z0-9.]+;(?!.*RunnerTests)',
                     lambda match: match.group(0) if 'RunnerTests' in match.group(0) else 'PRODUCT_BUNDLE_IDENTIFIER = ' + bundle_id + ';', content)
    pbx.write_text(content)
    app_info = root / 'macos/Runner/Configs/AppInfo.xcconfig'
    app_info.write_text(re.sub(r'^PRODUCT_BUNDLE_IDENTIFIER = .*$', 'PRODUCT_BUNDLE_IDENTIFIER = ' + bundle_id, app_info.read_text(), flags=re.M))


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--link-host', required=True)
    parser.add_argument('--android-sha256', required=True)
    parser.add_argument('--apple-app-id', required=True)
    args = parser.parse_args()
    configure(args.link_host, args.android_sha256, args.apple_app_id)
    print('Generated association files. Publish them on the owned HTTPS host and test signed links on devices.')
