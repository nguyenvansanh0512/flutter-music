"""Inspect built APK only. Never print configuration values or credentials."""
import hashlib
import json
import sys
import zipfile
from pathlib import Path

def env(text):
    return {line.split('=', 1)[0].strip(): line.split('=', 1)[1].strip().strip('\"\'')
            for line in text.splitlines() if '=' in line and not line.lstrip().startswith('#')}

apk = Path(sys.argv[1] if len(sys.argv) > 1 else 'build/app/outputs/flutter-apk/app-debug.apk')
allowed = {'SUPABASE_URL', 'SUPABASE_ANON_KEY', 'SONGS_BUCKET', 'COVERS_BUCKET', 'LYRICS_BUCKET'}
source = env(Path('.env').read_text(encoding='utf-8-sig'))
client_id = ''
try:
    client_id = str(json.loads(Path('.jamendo.local.json').read_text(encoding='utf-8-sig')).get('JAMENDO_CLIENT_ID', ''))
except (OSError, ValueError):
    pass
with zipfile.ZipFile(apk) as archive:
    names = archive.namelist()
    public = env(archive.read('assets/flutter_assets/.env.public').decode('utf-8'))
    assert set(public) <= allowed and {'SUPABASE_URL', 'SUPABASE_ANON_KEY'} <= set(public)
    assert 'assets/flutter_assets/.env' not in names, 'Raw env bundled'
    assert public['SUPABASE_ANON_KEY'].startswith('sb_publishable_') or public['SUPABASE_ANON_KEY'].startswith('eyJ')
    needles = [v.encode() for v in [source.get('ADMIN_EMAIL', ''), client_id] if v]
    inspected = [n for n in names if (n.startswith('assets/flutter_assets/') and n.endswith(('.env.public', 'kernel_blob.bin', '.dill', '.json', '.js'))) or (n.startswith('lib/') and n.endswith('/libapp.so'))]
    assert not any(needle in archive.read(name) for name in inspected for needle in needles), 'Private identity / known Client ID found'
    result = {'apk': str(apk), 'sizeBytes': apk.stat().st_size,
              'sha256': hashlib.sha256(apk.read_bytes()).hexdigest(),
              'abis': sorted({n.split('/')[1] for n in names if n.startswith('lib/') and n.endswith('/libflutter.so')}),
              'rawEnvBundled': False, 'publicConfigKeys': sorted(public),
              'adminIdentityOrKnownJamendoIdFound': False,
              'configAndKernelEntriesInspected': len(inspected),
              'scope': 'Artifact structure/config/known-value scan; not authenticated runtime or full static security analysis.'}
Path(sys.argv[2] if len(sys.argv) > 2 else 'docs/prompt11_1-apk-inspection.json').write_text(json.dumps(result, indent=2), encoding='utf-8')
print(json.dumps(result, indent=2))
