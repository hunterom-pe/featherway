#!/bin/bash
# Verify the exported 2.0 iPhone beta locally before an App Store Connect upload.
set -euo pipefail
if [ "$#" -ne 2 ]; then
    echo 'Usage: bash Tests/release.sh /path/to/Featherway.ipa BUILD_NUMBER' >&2
    exit 2
fi
root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
ditto -x -k "$1" "$scratch"
app="$scratch/Payload/Featherway.app"
codesign --verify --deep --strict "$app"
codesign -d --entitlements - "$app" > "$scratch/entitlements"
security cms -D -i "$app/embedded.mobileprovision" > "$scratch/profile.plist"
python3 - "$app" "$root" "$scratch/profile.plist" "$2" <<'PY'
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlparse
import sys, plistlib, json
app, root, profile = map(Path, sys.argv[1:4])
info = plistlib.loads((app / 'Info.plist').read_bytes())
assert info['CFBundleShortVersionString'] == '2.0' and info['CFBundleVersion'] == sys.argv[4]
assert info['UIDeviceFamily'] == [1] and info['CFBundleSupportedPlatforms'] == ['iPhoneOS']
assert info['CFBundleIdentifier'] == 'com.huntermade.featherway'
container = 'iCloud.com.huntermade.featherway'
assert info['FeatherwayCommunityContainer'] == container
# codesign prints a typed dictionary for DER-only signatures on current macOS.
signed = (profile.parent / 'entitlements').read_bytes()
cloud = 'com.apple.developer.icloud-'
if signed.startswith(b'[Dict]'):
    values = {}
    for field in signed.decode().split('[Key] ')[1:]:
        key, body = field.split('[Value]', 1)
        values[key.strip()] = [line.strip()[9:] for line in body.splitlines()
                               if line.strip().startswith('[String] ')]
    assert values[cloud + 'container-environment'] == ['Production']
    assert values['application-identifier'] == ['5HU4WGSUWN.' + info['CFBundleIdentifier']]
else:
    values = plistlib.loads(signed)
    assert values[cloud + 'container-environment'] == 'Production'
    assert values['application-identifier'] == '5HU4WGSUWN.' + info['CFBundleIdentifier']
assert values[cloud + 'container-identifiers'] == [container]
assert values[cloud + 'services'] == ['CloudKit']
assert not any('ubiquity' in key or key == 'aps-environment' for key in values)
assert info['NSCameraUsageDescription'] and info['NSLocationWhenInUseUsageDescription']
assert info['CFBundleIcons']['CFBundlePrimaryIcon']
signing = plistlib.loads(profile.read_bytes())['Entitlements']
assert signing['application-identifier'] == '5HU4WGSUWN.' + info['CFBundleIdentifier']
assert not signing.get('get-task-allow') and signing.get('beta-reports-active')
assert container in signing[cloud + 'container-identifiers']
assert 'Production' in signing[cloud + 'container-environment']
assert signing[cloud + 'services'] == '*' or 'CloudKit' in signing[cloud + 'services']
binary = (app / info['CFBundleExecutable']).read_bytes()
assert b'FEATHERWAY_PRIVACY_CHECK' not in binary
for marker in (b'SightingSubmission', b'ApprovedSighting', b'View community sightings',
               b'Submit for review', b'Why are you reporting this sighting?', b'Block contributor'):
    assert marker in binary, marker
privacy = plistlib.loads((app/'PrivacyInfo.xcprivacy').read_bytes())
assert any(t['NSPrivacyAccessedAPIType'] == 'NSPrivacyAccessedAPICategoryUserDefaults'
           and 'CA92.1' in t['NSPrivacyAccessedAPITypeReasons'] for t in privacy['NSPrivacyAccessedAPITypes'])
assert (app/'FeatherwayBirdSpecies.mlmodelc').is_dir()
assert (app/'BirdSpeciesLicense.txt').stat().st_size > 0
assert 'Great Blue Heron' in json.loads((app/'BirdSpeciesLabels.json').read_bytes())
assert len(json.loads((app/'CourseScorecards.json').read_bytes())) >= 13

class CheckLinks(HTMLParser):
    def handle_starttag(self, tag, attrs):
        for key, value in attrs:
            if key not in ('href', 'src'): continue
            if urlparse(value).scheme in ('mailto', 'https'): continue
            assert (app/'Legal'/value).is_file(), value

for name in ('index.html','support.html','terms.html','legal.css'):
    page = app/'Legal'/name
    assert page.read_bytes() == (root/'Legal'/name).read_bytes(), name
    if name.endswith('.html'): CheckLinks().feed(page.read_text())
print('Verified distribution signature, beta profile, iPhone target, build', sys.argv[4])
print('Verified model, scorecards, privacy manifest, legal pages and production CloudKit sharing')
PY
