#!/usr/bin/env python3
"""Inspect a prepared iPhone archive; this does not replace Apple's signed validation."""
import json
import plistlib
import subprocess
import sys
from pathlib import Path

archive = Path(sys.argv[1]).resolve()
mode = sys.argv[2] if len(sys.argv) > 2 else '--unsigned'
apps = list((archive / 'Products/Applications').glob('*.app'))
if len(apps) != 1:
    raise SystemExit('Expected one app under archive/Products/Applications')
app = apps[0]
with (app / 'Info.plist').open('rb') as handle:
    info = plistlib.load(handle)
with (app / 'PrivacyInfo.xcprivacy').open('rb') as handle:
    privacy = plistlib.load(handle)
policy = json.loads((app / 'PrivacyPolicy.json').read_text())
checks = []
def check(condition, name):
    if not condition:
        raise SystemExit('FAIL: ' + name)
    checks.append(name)

check(info['CFBundleIdentifier'] == 'com.senthilshelke.LocationRecap', 'Stable release bundle identifier')
check(info.get('CFBundleDisplayName') == 'Location Recap', 'App display name')
check(info.get('CFBundleShortVersionString') == '0.1.0', 'Release version')
check(str(info.get('CFBundleVersion', '')).isdigit() and int(info['CFBundleVersion']) > 0, 'Positive build number')
check('iPhoneOS' in info.get('CFBundleSupportedPlatforms', []), 'iPhone device archive')
check(info.get('MinimumOSVersion') == '17.0', 'iOS 17 deployment target')
check(bool(info.get('NSLocationWhenInUseUsageDescription')) and bool(info.get('NSLocationAlwaysAndWhenInUseUsageDescription')), 'Both location permission descriptions')
check('location' in info.get('UIBackgroundModes', []), 'Background location capability')
check(info.get('ITSAppUsesNonExemptEncryption') is False, 'System-encryption-only declaration')
icons = info.get('CFBundleIcons', {}).get('CFBundlePrimaryIcon', {})
check(icons.get('CFBundleIconName') == 'AppIcon' and bool(icons.get('CFBundleIconFiles')), 'Compiled primary app icon')
check((app / 'Assets.car').is_file(), 'Compiled asset catalog')
check(privacy.get('NSPrivacyTracking') is False, 'No cross-app advertising tracking')
reasons = {item['NSPrivacyAccessedAPIType']: item['NSPrivacyAccessedAPITypeReasons'] for item in privacy.get('NSPrivacyAccessedAPITypes', [])}
check('CA92.1' in reasons.get('NSPrivacyAccessedAPICategoryUserDefaults', []), 'App-owned preferences required reason')
check(privacy.get('NSPrivacyCollectedDataTypes') == [], 'Manifest matches local-only developer data handling')
check(len(policy.get('sections', [])) >= 8 and policy.get('appName') == 'Location Recap', 'Bundled offline privacy policy')
check((archive / 'dSYMs' / (app.name + '.dSYM')).is_dir(), 'Crash-symbol archive')
binary = (app / info['CFBundleExecutable']).read_bytes()
check(b'--map-cluster-preview' not in binary, 'DEBUG-only launch fixture excluded')
if mode == '--signed':
    subprocess.run(['codesign', '--verify', '--deep', '--strict', str(app)], check=True)
    check((app / 'embedded.mobileprovision').exists(), 'Signed provisioning profile')
report = {
    'archive': str(archive), 'mode': mode, 'bundleID': info['CFBundleIdentifier'],
    'version': info['CFBundleShortVersionString'], 'build': info['CFBundleVersion'],
    'checksPassed': checks,
    'notValidated': ['Paid-team distribution signing and App Store Connect upload' if mode != '--signed' else 'App Store Connect distribution signing/export and upload', 'App-name / bundle-ID availability in the owner account', 'Apple external beta review', 'Overnight and commute battery/reliability field trial']
}
(archive.parent / (archive.stem + '-validation.json')).write_text(json.dumps(report, indent=2) + '\n')
print(json.dumps(report, indent=2))
