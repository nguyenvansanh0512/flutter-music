// Reports counts/paths only, never credential values.
const fs=require('fs'),path=require('path'),zlib=require('zlib');
const parse=s=>Object.fromEntries(s.split(/\r?\n/).filter(l=>/^\w+=/.test(l.trim())).map(l=>{const i=l.indexOf('=');return[l.slice(0,i).trim(),l.slice(i+1).trim().replace(/^['"]|['"]$/g,'')]}));
const config=parse(fs.readFileSync('.env','utf8'));
const safeKeys=new Set(['SUPABASE_URL','SUPABASE_ANON_KEY','SONGS_BUCKET','COVERS_BUCKET','LYRICS_BUCKET']);
const unexpectedEnvKeys=Object.keys(config).filter(k=>!safeKeys.has(k));
function walk(dir){return fs.existsSync(dir)?fs.readdirSync(dir,{withFileTypes:true}).flatMap(e=>e.isDirectory()?walk(path.join(dir,e.name)):[path.join(dir,e.name)]):[]}
const findings=[];
for(const file of [...walk('lib'),...walk('supabase'),...walk('docs')].filter(f=>/\.(dart|ts|sql|md|log|json|txt)$/i.test(f))){
 const source=fs.readFileSync(file,'utf8');let privilegedJWTs=0;
 for(const match of source.matchAll(/eyJ[A-Za-z0-9_-]+\.([A-Za-z0-9_-]+)\.[A-Za-z0-9_-]{12,}/g)){
  try{const data=JSON.parse(Buffer.from(match[1],'base64url').toString('utf8'));if(['service_role','authenticated'].includes(data.role))privilegedJWTs++;}catch{}
 }
 if(privilegedJWTs)findings.push({file,privilegedJWTs});
}
const bundle=fs.existsSync('build/web/main.dart.js')?fs.readFileSync('build/web/main.dart.js'):null;
let localId='';try{localId=String(JSON.parse(fs.readFileSync('.jamendo.local.json','utf8')).JAMENDO_CLIENT_ID??'')}catch{}
let configuredRole=config.SUPABASE_ANON_KEY?.startsWith('sb_publishable_')?'publishable':'unknown';try{configuredRole=JSON.parse(Buffer.from(config.SUPABASE_ANON_KEY.split('.')[1],'base64url').toString()).role}catch{}
const buildFiles=walk('build/web');
const configAssets=buildFiles.filter(f=>/[/\\]\.env(?:\.public)?$/.test(f));
const bundledConfiguration=configAssets.map(file=>({file,keys:Object.keys(parse(fs.readFileSync(file,'utf8')))}));
const adminIdentityInBundle=!!config.ADMIN_EMAIL&&[bundle,...configAssets.map(f=>fs.readFileSync(f))].filter(Boolean).some(bytes=>bytes.includes(Buffer.from(config.ADMIN_EMAIL)));
const result={envUnexpectedKeyNames:unexpectedEnvKeys,configuredSupabaseRole:configuredRole,bundledConfiguration,adminIdentityInBundle,
 privilegedTokenFindings:findings,knownJamendoIdInMainBundle:localId&&bundle?bundle.includes(Buffer.from(localId)):'NOT_CHECKED',
 knownJamendoIdInBundledEnv:localId&&configAssets.length?configAssets.some(f=>fs.readFileSync(f).includes(Buffer.from(localId))):'NOT_CHECKED',
 build:{fileCount:buildFiles.length,totalBytes:buildFiles.reduce((n,f)=>n+fs.statSync(f).size,0),mainJsBytes:bundle?.length,mainJsGzipBytes:bundle?zlib.gzipSync(bundle).length:undefined},
 scope:'Heuristic token scan and known local Client ID check; not a complete secret or screenshot OCR audit.'};
const output=process.argv[2]??'docs/prompt11-security.json';fs.writeFileSync(output,JSON.stringify(result,null,2));console.log(JSON.stringify(result,null,2));
