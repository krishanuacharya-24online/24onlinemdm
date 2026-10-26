import json
from pathlib import Path
import tempfile
import unittest
from configure_native import configure


class NativeConfiguration(unittest.TestCase):
    def test_rejects_placeholder_hosts_and_fake_signing_metadata(self):
        for host in ['example.org', 'verify.example', 'local.local', 'bad/path']:
            with self.assertRaises(ValueError):
                configure(host, 'AA:' * 31 + 'AA', 'ABCDEFGHIJ.com.e24online.onlineVerify')
        with self.assertRaises(ValueError):
            configure('verify.institution.test', 'not-a-fingerprint', 'not-an-appid')

    def test_generates_precise_associations_and_is_idempotent(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            for name in ['ios/Flutter/Debug.xcconfig', 'ios/Flutter/Release.xcconfig', 'macos/Runner/Configs/AppInfo.xcconfig', 'ios/Runner.xcodeproj/project.pbxproj']:
                file = root / name
                file.parent.mkdir(parents=True, exist_ok=True)
                file.write_text('PRODUCT_BUNDLE_IDENTIFIER = com.e24online.onlineVerify;\n')
            for _ in range(2):
                configure('verify.institution.test', 'AA:' * 31 + 'AA', 'ABCDEFGHIJ.com.e24online.onlineVerify', root)
            android = json.loads((root / 'portal/.well-known/assetlinks.json').read_text())
            self.assertEqual('com.e24online.online_verify', android[0]['target']['package_name'])
            apple = json.loads((root / 'portal/.well-known/apple-app-site-association').read_text())
            self.assertEqual('/onboard/*', apple['applinks']['details'][0]['components'][0]['/'])
            self.assertEqual(1, (root / 'ios/Flutter/Debug.xcconfig').read_text().count('VERIFY_LINK_HOST'))
            self.assertEqual(1, (root / 'ios/Runner.xcodeproj/project.pbxproj').read_text().count('CODE_SIGN_ENTITLEMENTS'))


if __name__ == '__main__':
    unittest.main()
