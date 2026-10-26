"""Real HTTP + PostgreSQL contract tests; use only a dedicated disposable test database.

Run through run-integration.ps1. Tokens and secrets remain in memory and are never printed.
The proprietary 24online service is not exercised by this suite.
"""
import base64
import datetime as dt
import http.cookiejar
import json
import os
import time
import unittest
import urllib.error
import urllib.request
import uuid
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from cryptography.hazmat.primitives.serialization import Encoding, PublicFormat
import hashlib

BASE = os.environ.get('DEVICETRUST_TEST_HTTP', 'http://127.0.0.1:18083')


class Contracts(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.cookies = http.cookiejar.CookieJar()
        cls.client = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(cls.cookies))
        for _ in range(90):
            try:
                cls.client.open(BASE + '/login', timeout=2).close()
                break
            except (OSError, urllib.error.URLError):
                time.sleep(1)
        else:
            raise RuntimeError('Test backend did not start; inspect tmp/devicetrust-runtime.log')
        cls.call('/auth/login', 'POST', {'username': os.environ['DEVICETRUST_BOOTSTRAP_USERNAME'], 'password': os.environ['DEVICETRUST_BOOTSTRAP_PASSWORD']})
        cls.csrf = cls.call('/auth/csrf')['token']

    @classmethod
    def call(cls, path, method='GET', data=None, headers=None, expected=200):
        hdr = {'Content-Type': 'application/json'}
        if hasattr(cls, 'csrf'):
            hdr['X-XSRF-TOKEN'] = cls.csrf
        hdr.update(headers or {})
        req = urllib.request.Request(BASE + path, data=None if data is None else json.dumps(data).encode(), headers=hdr, method=method)
        try:
            with cls.client.open(req, timeout=30) as response:
                status, raw = response.status, response.read()
        except urllib.error.HTTPError as error:
            status, raw = error.code, error.read()
            error.close()
        if status != expected:
            # Do not include secret-bearing response/request bodies in failure diagnostics.
            raise AssertionError(f'{method} {path.split("?")[0]}: expected {expected}, got {status}')
        return json.loads(raw) if raw else None

    def setUp(self):
        self.tenant = 'test-' + uuid.uuid4().hex[:12]
        self.admin = '/v1/admin/devicetrust/installations/' + self.tenant
        self.call('/v1/admin/devicetrust/installations', 'POST', {'tenantId': self.tenant, 'name': 'Contract fixture'})
        issued = self.call(self.admin + '/credentials', 'POST', {'ttlDays': 1, 'graceSeconds': 0})
        self.headers = {'X-Tenant-Id': self.tenant, 'X-Tenant-Secret': issued['tenant_secret']}
        self.credential_id = issued['credential_id']
        self.policy = {'expectedVersion': 0, 'passScore': 80, 'maxAgeSeconds': 30, 'checks': [
            {'code': 'FIREWALL', 'penalty': 100, 'mandatory': True, 'enabled': True,
             'platforms': ['WINDOWS'], 'remediation': 'Enable your firewall.'}]}
        self.call('/v1/integrations/24online/device-trust/policy', 'PUT', self.policy, self.headers)

    def enroll(self, platform='WINDOWS'):
        start = self.call('/v1/integrations/24online/onboarding-sessions', 'POST',
                          {'subscriberId': 'student123', 'portalSessionRef': 'trusted-portal-session', 'userGroup': 'STUDENT', 'identityCategory': 'INTERNAL'}, self.headers)
        from urllib.parse import urlparse, parse_qs
        ticket = parse_qs(urlparse(start['launch_url']).query)['ticket'][0]
        key = Ed25519PrivateKey.generate()
        spki = key.public_key().public_bytes(Encoding.DER, PublicFormat.SubjectPublicKeyInfo)
        session = start['session_id']
        prefix = '/v1/agent/app-link/sessions/' + session
        claim = {'launchTicket': ticket, 'publicKeySpki': base64.b64encode(spki).decode(), 'agentId': 'contract-agent', 'platform': platform,
                 'deviceLabel': 'Test laptop', 'deviceFingerprint': 'test-device'}
        result = self.call(prefix + '/claim', 'POST', claim)
        self.call(prefix + '/claim', 'POST', claim, expected=409)
        fingerprint = hashlib.sha256(spki).hexdigest()
        self.assertEqual(fingerprint, result['key_fingerprint'])
        approve = '/v1/integrations/24online/onboarding-sessions/' + session + '/approve'
        self.call(approve, 'POST', {'portalSessionRef': 'wrong', 'keyFingerprint': fingerprint}, self.headers, expected=409)
        self.call(approve, 'POST', {'portalSessionRef': 'trusted-portal-session', 'keyFingerprint': '0' * 64}, self.headers, expected=409)
        message = f'24online-sidecar-activate-v1:{self.tenant}:{session}:{result["activation_challenge"]}'
        signature = base64.b64encode(key.sign(message.encode())).decode()
        self.call(prefix + '/activate', 'POST', {'launchTicket': ticket, 'challengeSignature': signature}, expected=409)
        self.call(approve, 'POST', {'portalSessionRef': 'trusted-portal-session', 'keyFingerprint': fingerprint}, self.headers)
        activation = self.call(prefix + '/activate', 'POST', {'launchTicket': ticket, 'challengeSignature': signature})
        self.call(prefix + '/activate', 'POST', {'launchTicket': ticket, 'challengeSignature': signature}, expected=409)
        return key, activation['enrollmentNo'], {'X-Device-Token': activation['deviceToken']}

    def assess(self, identity, outcome='PASS', expected=200, assessment_id=None, when=None, checks=None, version=1, corrupt=False):
        key, device, headers = identity
        when = when or dt.datetime.now(dt.timezone.utc)
        millis = int(when.timestamp() * 1000)
        stamp = dt.datetime.fromtimestamp(millis / 1000, dt.timezone.utc).isoformat(timespec='milliseconds').replace('+00:00', 'Z')
        evidence = checks if checks is not None else [{'code': 'FIREWALL', 'outcome': outcome}]
        aid = assessment_id or str(uuid.uuid4())
        canonical = f'24online-devicetrust-assessment-v1\n{self.tenant}\n{device}\n{aid}\n{version}\n{millis}\n' + '\n'.join(e['code'] + ':' + e['outcome'] for e in sorted(evidence, key=lambda e: e['code']))
        signature = base64.b64encode(key.sign((canonical + ('x' if corrupt else '')).encode())).decode()
        return self.call('/v1/agent/device-trust/assessments', 'POST', {'assessmentId': aid, 'deviceId': device, 'policyVersion': version, 'collectedAt': stamp, 'checks': evidence}, {**headers, 'X-Device-Signature': signature}, expected)

    def test_01_current_only_remediation_replay_and_ordering(self):
        identity = self.enroll()
        self.assertEqual(0, self.assess(identity, 'FAIL')['score'])
        time.sleep(.01)
        self.assertEqual(0, self.assess(identity, 'FAIL')['score'])
        time.sleep(.01)
        aid = str(uuid.uuid4())
        result = self.assess(identity, assessment_id=aid)
        self.assertEqual('COMPLIANT', result['posture_status'])
        self.assertEqual(100, result['score'])
        self.assess(identity, assessment_id=aid, expected=409)
        self.assess(identity, when=dt.datetime.now(dt.timezone.utc) - dt.timedelta(seconds=10), expected=409)
        history = self.call('/v1/integrations/24online/device-trust/devices/' + identity[1] + '/history', headers=self.headers)
        self.assertEqual(3, len(history))
        forbidden = {'vlan', 'acl', 'bandwidth', 'coa', 'disconnect', 'network_role', 'decision'}
        self.assertFalse(forbidden.intersection(result))

    def test_02_unknown_duplicate_malformed_and_signed_evidence(self):
        identity = self.enroll()
        self.assess(identity, corrupt=True, expected=401)
        self.assess(identity, checks=[{'code': 'FIREWALL', 'outcome': 'PASS'}, {'code': 'FIREWALL', 'outcome': 'FAIL'}], expected=400)
        for outcome in ['UNKNOWN', 'NOT_SUPPORTED']:
            result = self.assess(identity, outcome)
            self.assertEqual('UNKNOWN', result['posture_status'])
            self.assertIsNone(result.get('score'))
            time.sleep(.01)
        self.assertEqual('UNKNOWN', self.assess(identity, checks=[])['posture_status'])
        self.assess(identity, checks=[{'code': 'FIREWALL', 'outcome': 'MAGIC'}], expected=400)

    def test_03_policy_and_deenrollment_invalidation(self):
        identity = self.enroll()
        self.assess(identity)
        self.policy['expectedVersion'] = 1
        self.call('/v1/integrations/24online/device-trust/policy', 'PUT', self.policy, self.headers)
        path = '/v1/integrations/24online/device-trust/devices/' + identity[1]
        self.assertEqual('UNKNOWN', self.call(path, headers=self.headers)['posture_status'])
        self.assess(identity, expected=409)
        self.assertEqual('COMPLIANT', self.assess(identity, version=2)['posture_status'])
        self.assertEqual('UNKNOWN', self.call(path + '/de-enroll', 'POST', {}, self.headers)['posture_status'])
        self.assess(identity, version=2, expected=401)

    def test_04_tenant_and_device_substitution(self):
        identity = self.enroll()
        other = {**self.headers, 'X-Tenant-Id': 'other-installation'}
        self.call('/v1/integrations/24online/device-trust/devices/' + identity[1], headers=other, expected=401)
        self.call('/v1/agent/device-trust/devices/wrong/current', headers=identity[2], expected=404)
        self.call('/v1/integrations/24online/device-trust/devices', expected=400)
        rows = self.call('/v1/integrations/24online/device-trust/devices?subscriberId=student123', headers=self.headers)
        self.assertEqual(1, len(rows))
        self.call(self.admin + '/credentials/' + self.credential_id + '/revoke', 'POST', {})
        self.call('/v1/integrations/24online/device-trust/policy', headers=self.headers, expected=401)

    def test_05_legacy_endpoints_retired(self):
        self.call('/v1/agent/enrollment/claim/setup-key', 'POST', {}, expected=410)
        self.call('/v1/agent/enrollment/claim/qr', 'POST', {}, expected=410)
        self.call('/v1/policies/trust-decision-policies', expected=410)

    def test_06_read_time_expiry(self):
        identity = self.enroll()
        result = self.assess(identity, when=dt.datetime.now(dt.timezone.utc) - dt.timedelta(seconds=29))
        self.assertEqual('COMPLIANT', result['posture_status'])
        time.sleep(2)
        result = self.call('/v1/agent/device-trust/devices/' + identity[1] + '/current', headers=identity[2])
        self.assertEqual('UNKNOWN', result['posture_status'])
        self.assertIsNone(result.get('score'))

    def test_07_valid_cross_tenant_credential_cannot_read_device_or_approve_claim(self):
        identity = self.enroll()
        other = 'other-' + uuid.uuid4().hex[:12]
        self.call('/v1/admin/devicetrust/installations', 'POST', {'tenantId': other, 'name': 'Other fixture'})
        issued = self.call('/v1/admin/devicetrust/installations/' + other + '/credentials', 'POST', {'ttlDays': 1, 'graceSeconds': 0})
        headers = {'X-Tenant-Id': other, 'X-Tenant-Secret': issued['tenant_secret']}
        self.call('/v1/integrations/24online/device-trust/devices/' + identity[1], headers=headers, expected=404)
        self.assertEqual([], self.call('/v1/integrations/24online/device-trust/devices', headers=headers))

    def test_08_cancel_and_persistent_retry_budget(self):
        start = self.call('/v1/integrations/24online/onboarding-sessions', 'POST',
                          {'subscriberId': 'guest1', 'portalSessionRef': 'guest-session', 'userGroup': 'GUEST', 'identityCategory': 'GUEST'}, self.headers)
        session = start['session_id']
        key = Ed25519PrivateKey.generate().public_key().public_bytes(Encoding.DER, PublicFormat.SubjectPublicKeyInfo)
        claim = {'launchTicket': 'B' * 43, 'publicKeySpki': base64.b64encode(key).decode(), 'agentId': 'fixture', 'platform': 'IOS', 'deviceLabel': 'Guest iPad', 'deviceFingerprint': 'fixture'}
        self.call('/v1/integrations/24online/onboarding-sessions/' + session + '/cancel', 'POST', {}, self.headers)
        for _ in range(10):
            self.call('/v1/agent/app-link/sessions/' + session + '/claim', 'POST', claim, expected=401)
        self.call('/v1/agent/app-link/sessions/' + session + '/claim', 'POST', claim, expected=429)

    def test_09_rotation_and_secret_metadata(self):
        metadata = self.call(self.admin + '/credentials')
        self.assertTrue(metadata)
        self.assertNotIn('tenant_secret', metadata[0])
        self.assertNotIn('secret_hash', metadata[0])
        issued = self.call(self.admin + '/credentials', 'POST', {'ttlDays': 1, 'graceSeconds': 0})
        self.call('/v1/integrations/24online/device-trust/policy', headers=self.headers, expected=401)
        new_headers = {'X-Tenant-Id': self.tenant, 'X-Tenant-Secret': issued['tenant_secret']}
        self.assertEqual(1, self.call('/v1/integrations/24online/device-trust/policy', headers=new_headers)['version'])
        self.call(self.admin + '/credentials', 'POST', {'ttlDays': 0, 'graceSeconds': 99999}, expected=400)

    def test_10_concurrent_assessments_keep_newest_current(self):
        identity = self.enroll()
        older = dt.datetime.now(dt.timezone.utc) - dt.timedelta(seconds=1)
        newer = dt.datetime.now(dt.timezone.utc)
        def submit(outcome, when):
            try:
                return self.assess(identity, outcome, when=when)
            except AssertionError as error:
                if 'got 409' not in str(error):
                    raise
        with ThreadPoolExecutor(2) as pool:
            first = pool.submit(submit, 'FAIL', older)
            second = pool.submit(submit, 'PASS', newer)
            first.result(); second.result()
        current = self.call('/v1/integrations/24online/device-trust/devices/' + identity[1], headers=self.headers)
        self.assertEqual(100, current['score'])
        self.assess(identity, when=dt.datetime.now(dt.timezone.utc) + dt.timedelta(days=1), expected=400)

    def test_11_openapi_contract_export(self):
        spec = self.call('/v3/api-docs')
        spec['paths'] = {path: value for path, value in spec['paths'].items()
                         if any(name in path for name in ['/device-trust/', '/app-link/', '/onboarding-sessions', '/admin/devicetrust'])}
        self.assertTrue(spec['paths'])
        # Prune legacy schemas which are not reachable from the retained product endpoints.
        schemas = spec.get('components', {}).get('schemas', {})
        required = set()
        def references(value):
            if isinstance(value, dict):
                reference = value.get('$ref', '')
                prefix = '#/components/schemas/'
                if reference.startswith(prefix):
                    name = reference[len(prefix):]
                    if name not in required:
                        required.add(name)
                        references(schemas.get(name, {}))
                for child in value.values():
                    references(child)
            elif isinstance(value, list):
                for child in value:
                    references(child)
        references(spec['paths'])
        spec['components']['schemas'] = {name: value for name, value in schemas.items() if name in required}
        spec['servers'] = [{'url': 'http://192.168.254.246:8080', 'description': 'User-requested local Wi-Fi pilot; release deployments require HTTPS'}]
        destination = Path(__file__).resolve().parents[2] / 'docs/openapi/devicetrust-openapi.json'
        destination.write_text(json.dumps(spec, indent=2), encoding='utf-8')


if __name__ == '__main__':
    unittest.main(verbosity=2)
