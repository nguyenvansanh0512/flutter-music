// Read-only local heuristic audit. Never print configuration values or credentials.
const fs=require('fs'),cp=require('child_process'),crypto=require('crypto');
const files=cp.execFileSync('git',['ls-files','--cached','--others','--exclude-standard','-z']).toString().split('\0').filter(p=>p&&fs.existsSync(p));
const env=Object.fromEntries(fs.readFileSync('.env','utf8').replace(/^\uFEFF/,'').split(/\r?\n/).filter(s=>/^\w+=/.test(s)).map(s=>{const i=s.indexOf('=');return [s.slice(0,i),s.slice(i+1).trim().replace(/^['"]|['"]$/g,'')]}));
let jamendo='';try{jamendo=String(JSON.parse(fs.readFileSync('.jamendo.local.json','utf8').replace(/^\uFEFF/,'' )).JAMENDO_CLIENT_ID??'')}catch{}
const needles=[env.ADMIN_EMAIL,jamendo,...Object.entries(env).filter(([k,v])=>/PASSWORD|SECRET|SERVICE_ROLE|ACCESS_TOKEN/.test(k)&&v).map(([,v])=>v)].filter(v=>v&&v.length>=6);
const findings=[];
function inspect(file){const bytes=fs.readFileSync(file);if(bytes.includes(0))return;const text=bytes.toString();let n=0;
 for(const v of needles)if(text.includes(v))n++;
 n+=(text.match(/-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----/g)||[]).length;
 n+=(text.match(/\bsb_secret_[A-Za-z0-9_-]{16,}/g)||[]).length;
 for(const m of text.matchAll(/eyJ[A-Za-z0-9_-]+\.([A-Za-z0-9_-]+)\.[A-Za-z0-9_-]{12,}/g)){try{if(['service_role','authenticated'].includes(JSON.parse(Buffer.from(m[1],'base64url').toString()).role))n++}catch{}}
 if(n)findings.push({file,count:n});}
for(const file of files.filter(f=>/\.(dart|ts|js|cjs|mjs|json|md|sql|yaml|yml|toml|xml|properties|txt|html|example)$/i.test(f)))inspect(file);
const ignored=['.env','.env.public','.jamendo.local.json','android/key.properties','android/test.jks','build/web/index.html'];
const ignoreResults=Object.fromEntries(ignored.map(p=>{try{cp.execFileSync('git',['check-ignore','-q','--',p]);return[p,true]}catch{return[p,false]}}));
const forbiddenTracked=cp.execFileSync('git',['ls-files','-z']).toString().split('\0').filter(p=>/(^|\/)\.env(?:\.|$)/.test(p)&&p!=='.env.example'||/\.(?:jks|keystore|apk|aab)$/.test(p)||/(^|\/)key\.properties$|^(?:build|\.dart_tool)\//.test(p));
const hash=crypto.createHash('sha256').update(fs.readFileSync('.env')).digest('hex'); const baseline='.dart_tool/prompt12-env.sha256'; if(!fs.existsSync(baseline))fs.writeFileSync(baseline,hash);
const result={filesReviewed:files.length,findings,forbiddenTracked,ignoreResults,sourceEnvUnchangedSinceAudit:fs.readFileSync(baseline,'utf8')===hash,scope:'Heuristic text + known local value scan; no credential values, no OCR/Git history/index certification.'};
fs.writeFileSync('docs/prompt12-source-security.json',JSON.stringify(result,null,2));
console.log(JSON.stringify(result,null,2));
fs.writeFileSync('docs/prompt12-git-files.txt',cp.execFileSync('git',['status','--short','--untracked-files=all']).toString());
if(findings.length||forbiddenTracked.length||Object.values(ignoreResults).some(v=>!v))process.exitCode=1;

