"""Check the four local release assets before staging and again on Actions."""
import hashlib
import plistlib
import re
import sys
import zipfile
from pathlib import Path

def require(ok, message):
    if not ok:
        raise SystemExit(message)

def verify(folder):
    info = plistlib.loads(Path('Info.plist').read_bytes())
    version = info['CFBundleShortVersionString']
    require(re.fullmatch(r'(0|[1-9]\d*)(\.(0|[1-9]\d*)){2}', version), 'Invalid version')
    files = ['AK.zip', 'AK.zip.sig', f'Anthropic-Killer-for-Mac-{version}.dmg']
    for name in files + ['SHA256SUMS']:
        path = folder / name
        require(path.is_file() and not path.is_symlink() and path.stat().st_size, name)
    lines = (folder / 'SHA256SUMS').read_text().splitlines()
    expected = [hashlib.sha256((folder / f).read_bytes()).hexdigest() + '  ' + f for f in files]
    require(sorted(lines) == sorted(expected), 'Checksum or asset list mismatch')
    with zipfile.ZipFile(folder / 'AK.zip') as archive:
        require(plistlib.loads(archive.read('AK/Anthropic Killer for Mac.app/Contents/Info.plist')) == info,
                'App metadata mismatch')
        require(archive.read('AK/baseline.json') == Path('rules/baseline.json').read_bytes(), 'Range baseline mismatch')
        for name in ['ranges', 'guard', 'monitor', 'setup', 'update', 'public.key']:
            require(archive.read('AK/' + name) == Path(name).read_bytes(), name + ' mismatch')
    return files + ['SHA256SUMS']

if __name__ == '__main__':
    verify(Path(sys.argv[1]))
