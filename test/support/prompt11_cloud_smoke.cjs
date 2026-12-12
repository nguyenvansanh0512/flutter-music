// Read-only cloud audit. Never logs configuration values, headers, tokens or bodies.
const fs=require('fs');
const config=Object.fromEntries(fs.readFileSync('.env','utf8').split(/\r?\n/).filter(l=>/^\w+=/.test(l.trim())).map(l=>{const i=l.indexOf('=');return[l.slice(0,i).trim(),l.slice(i+1).trim().replace(/^['"]|['"]$/g,'')]}));
const root=config.SUPABASE_URL,key=config.SUPABASE_ANON_KEY;
const headers={apikey:key,Authorization:'Bearer '+key,'Content-Type':'application/json'};
const results=[];
async function probe(name,path,init={},summarize=()=>({})){
 const start=performance.now();
 try{const r=await fetch(root+path,{headers,...init,signal:AbortSignal.timeout(15000)});
 let data;try{data=await r.json()}catch{};
 results.push({name,status:r.status,ms:Math.round(performance.now()-start),code:typeof data?.code==='string'?data.code:undefined,...summarize(data,r)});
 }catch{results.push({name,status:'NETWORK_ERROR_OR_TIMEOUT',ms:Math.round(performance.now()-start)})}
}
(async()=>{
 if(!root?.startsWith('https://')||!key)throw Error('Missing public Supabase configuration');
 await probe('Auth settings','/auth/v1/settings');
 await probe('Native Songs schema 007','/rest/v1/Songs?select=id,artist_id,album_id,track_number,album&limit=1',{},d=>({nativeRowPresent:Array.isArray(d)&&d.length>0}));
 await probe('Favorites anonymous','/rest/v1/Favorites?select=source,source_id,song_id&limit=1',{},d=>({visibleRows:Array.isArray(d)?d.length:undefined}));
 await probe('Playlist anonymous','/rest/v1/playlists?select=id&limit=1',{},d=>({visibleRows:Array.isArray(d)?d.length:undefined}));
 await probe('History anonymous','/rest/v1/listening_history?select=id&limit=1',{},d=>({visibleRows:Array.isArray(d)?d.length:undefined}));
 await probe('admin_users anonymous','/rest/v1/admin_users?select=user_id&limit=1',{},d=>({visibleRows:Array.isArray(d)?d.length:undefined}));
 await probe('is_admin anonymous','/rest/v1/rpc/is_admin',{method:'POST',body:'{}'},d=>({isAdmin:d===true}));
 await probe('010 overview anonymous denied','/rest/v1/rpc/admin_catalog_overview',{method:'POST',body:'{}'});
 await probe('010 song page anonymous denied','/rest/v1/rpc/admin_song_page',{method:'POST',body:'{}'});
 for(const bucket of ['songs','song-covers','lyrics']){
  await probe('Bucket read '+bucket,'/storage/v1/bucket/'+bucket,{},(d,r)=>r.ok?{public:d?.public,fileSizeLimit:d?.file_size_limit??null,allowedMimeTypes:d?.allowed_mime_types??null}:{});
 }
 const origin='http://127.0.0.1:5173';
 await probe('Edge CORS preflight','/functions/v1/music-catalog',{method:'OPTIONS',headers:{Origin:origin,'Access-Control-Request-Method':'POST','Access-Control-Request-Headers':'authorization,apikey,content-type'}},(_,r)=>({originAllowed:r.headers.get('access-control-allow-origin')===origin}));
 for(const invalid of [false,true]){
  await probe('Edge '+(invalid?'invalid session':'anonymous'),' /functions/v1/music-catalog'.trim(),{method:'POST',headers:{...headers,Origin:origin,...(invalid?{Authorization:'Bearer invalid-session'}:{})},body:JSON.stringify({operation:'popular',limit:1})});
 }
 fs.writeFileSync('docs/prompt11-cloud.json',JSON.stringify({mode:'anonymous/read-only; no business writes',activeMetadataRequests:2,limit:20,results},null,2));
 console.log(JSON.stringify({mode:'anonymous read-only',activeMetadataRequests:2,results},null,2));
})().catch(()=>{console.error('Read-only smoke could not run; no secret details emitted.');process.exitCode=1});
