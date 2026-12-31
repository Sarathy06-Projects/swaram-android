"""Check the actual Play install against the release bundle before promoting it."""
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path


def run(*args):
    return subprocess.check_output(args, text=True).strip()


def client(path):
    with zipfile.ZipFile(path) as archive:
        lib, = [n for n in archive.namelist() if n.endswith('/arm64-v8a/libapp.so')]
        ids = set(re.findall(rb'\d+-[a-z0-9]+\.apps\.googleusercontent\.com', archive.read(lib)))
        if len(ids) != 1:
            sys.exit(f'{path.name}: expected one embedded Google client ID, found {len(ids)}')
        return ids.pop().decode()


package = 'com.swaram.voiceapp'
bundle = Path(__file__).resolve().parents[1] / 'build/app/outputs/bundle/release/app-release.aab'
adb = Path(shutil.which('adb')).resolve()
signer = max((adb.parents[1] / 'build-tools').glob('*/apksigner.bat'),
             key=lambda p: tuple(map(int, re.findall(r'\d+', p.parent.name))))
info = run(adb, 'shell', 'dumpsys', 'package', package)
if 'installerPackageName=com.android.vending' not in info:
    sys.exit('Install Swaram from the Google Play test link first.')
version = re.search(r'versionCode=(\d+)', info)[1]
paths = run(adb, 'shell', 'pm', 'path', package).replace('package:', '').splitlines()
with tempfile.TemporaryDirectory() as temp:
    for name in ('base.apk', 'split_config.arm64_v8a.apk'):
        remote = next((p for p in paths if p.endswith('/' + name)), None)
        if not remote:
            sys.exit('This check requires an arm64 Play split install.')
        run(adb, 'pull', remote, Path(temp) / name)
    sdk = run(adb, 'shell', 'getprop', 'ro.build.version.sdk')
    cert = run(signer, 'verify', '--min-sdk-version', sdk, '--max-sdk-version', sdk,
               '--print-certs', Path(temp) / 'base.apk')
    digest = re.search(r'^(?:V[\d.]+ Signer:|Signer #1) certificate SHA-1 digest: ([0-9a-fA-F]{40})', cert, re.M)[1]
    installed = client(Path(temp) / 'split_config.arm64_v8a.apk')
candidate = client(bundle)
print(f'{package} Play code {version}, signer SHA-1 {bytes.fromhex(digest).hex(":").upper()}')
print(f'Play client {installed}\nBundle client {candidate}')
if digest.lower() != '370c91fb6b38ce9dfb92a809650b0dc6152b97df':
    sys.exit('Different Play signer. Verify the signing key and Android OAuth registration.')
if installed != candidate:
    sys.exit('Client changed. Verify the Web OAuth client and production audience before release.')
print('Compare with Google Cloud and production GOOGLE_CLIENT_ID. Test sign-in on the candidate Play version.')
