"""Package existing verified artifacts locally; never creates signing credentials."""
from pathlib import Path
import hashlib, json, zipfile
web=Path('build/web')
apk=Path('build/app/outputs/flutter-apk/app-release.apk')
out=Path('build/handover'); out.mkdir(parents=True,exist_ok=True)
assert (web/'index.html').is_file() and apk.is_file()
files=sorted(p for p in web.rglob('*') if p.is_file())
assert not any(p.name=='.env' for p in files)
archive=out/'web-release.zip'
with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED) as z:
    for p in files: z.write(p,p.relative_to(web).as_posix())
with zipfile.ZipFile(archive) as z:
    assert z.testzip() is None
    assert 'index.html' in z.namelist() and 'assets/.env.public' in z.namelist()
    assert len(z.namelist())==len(files)
result={'productionReady':False,'androidSigning':'Android Debug (verified separately); internal demo only','artifacts':[{'path':str(p),'sizeBytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()} for p in [archive,apk]],'webFileCount':len(files)}
(out/'manifest.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
(out/'SHA256SUMS.txt').write_text(''.join(a['sha256']+'  '+a['path']+'\n' for a in result['artifacts']),encoding='utf-8')
(out/'READ_BEFORE_DISTRIBUTION.txt').write_text('INTERNAL DEMO ONLY: app-release.apk uses Android Debug signing. Production signing, brand/domain and cloud acceptance are pending. See docs/PROMPT_12_REPORT.md and docs/DEPLOYMENT_GUIDE.md.\n',encoding='utf-8')
Path('docs/prompt12-artifacts.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
print(json.dumps(result,indent=2))
