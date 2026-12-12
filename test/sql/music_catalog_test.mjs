import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createHandler,validate} from '../../supabase/functions/music-catalog/handler.ts';
const json=(v,status=200,headers={})=>Response.json(v,{status,headers});
const document={headers:{status:'success',code:0},results:[{id:'42',name:'Track',audio:'https://audio.example/stream',client_id:'do-not-leak'}]};
function harness(extra={}){
 const calls=[];const env={SUPABASE_URL:'https://project.example',SUPABASE_ANON_KEY:'public-test',JAMENDO_CLIENT_ID:'server-test',...extra.env};
 const handler=createHandler({env:k=>env[k],fetch:async(url,init)=>{calls.push({url:String(url),init});
 if(String(url).endsWith('/auth/v1/user'))return extra.auth?.()??json({id:'user-a'});
 if(String(url).includes('/rpc/'))return extra.quota?.()??json({allowed:true,retry_after:0});
 return extra.upstream?.(url,init)??json(document);
 }});return {handler,calls};
}
const req=(body={operation:'popular'},headers={})=>new Request('https://edge.example',{method:'POST',headers:{authorization:'Bearer verified-by-auth','content-type':'application/json',...headers},body:JSON.stringify(body)});
test('all operations validate and arbitrary upstream/parameters are rejected',()=>{
 for(const body of [{operation:'popular'},{operation:'search',query:'Việt & B'},{operation:'track',id:'42'},{operation:'batch',ids:['42','42','43']},{operation:'new_releases'},{operation:'genre',genre:'rock'}])assert.ok(validate(body));
 for(const body of [{operation:'other'},{operation:'popular',url:'https://evil.test'},{operation:'search',query:''},{operation:'search',query:'x'.repeat(121)},{operation:'popular',limit:51},{operation:'popular',limit:'2'},{operation:'popular',offset:-1},{operation:'popular',offset:1001},{operation:'batch',ids:Array(51).fill('42')},{operation:'track',id:'042'},{operation:'genre',genre:'rock+pop'},{operation:'__proto__'}])assert.equal(validate(body),null);
});
test('valid request verifies Auth, consumes quota then calls fixed metadata endpoint',async()=>{
 const h=harness();const r=await h.handler(req());assert.equal(r.status,200);
 assert.equal(h.calls.length,3);assert.equal(new URL(h.calls[2].url).origin,'https://api.jamendo.com');
 assert.equal(new URL(h.calls[2].url).pathname,'/v3.0/tracks/');assert.ok(h.calls.every(c=>c.init.signal));
 const body=await r.text();assert.ok(!body.includes('server-test'));assert.ok(!body.includes('client_id'));
 assert.equal(r.headers.get('cache-control'),'no-store');
});
test('missing/forged/expired/anonymous sessions cannot reach upstream',async()=>{
 const h=harness();assert.equal((await h.handler(req({}, {authorization:''}))).status,401);assert.equal(h.calls.length,0);
 for(const auth of [()=>json({},401),()=>json({is_anonymous:true,id:'guest'})]){
 const x=harness({auth});assert.equal((await x.handler(req())).status,401);assert.equal(x.calls.length,1);}
});
test('OPTIONS works unauthenticated; CORS allowlist and method restrictions',async()=>{
 const h=harness();const r=await h.handler(new Request('https://edge.example',{method:'OPTIONS',headers:{origin:'http://127.0.0.1:5173'}}));assert.equal(r.status,204);assert.equal(r.headers.get('access-control-allow-origin'),'http://127.0.0.1:5173');
 assert.equal((await h.handler(req(undefined,{origin:'https://evil.example'}))).status,403);
 assert.equal((await h.handler(new Request('https://edge.example'))).status,405);assert.equal(h.calls.length,0);
});
test('invalid JSON and oversized requests never hit quota/upstream',async()=>{
 const h=harness();for(const body of ['{',' '.repeat(4097)]){
 const r=await h.handler(new Request('https://edge.example',{method:'POST',headers:{authorization:'Bearer t','content-type':'application/json'},body}));assert.equal(r.status,400);}
 assert.equal(h.calls.length,2);
});
test('missing secret and unavailable quota fail closed',async()=>{
 const h=harness({env:{JAMENDO_CLIENT_ID:''}});assert.equal((await h.handler(req())).status,503);assert.equal(h.calls.length,1);
 const x=harness({quota:()=>json({},404)});assert.equal((await x.handler(req())).status,503);assert.equal(x.calls.length,2);
});
test('DB quota and upstream 429 return Retry-After; no retry',async()=>{
 const h=harness({quota:()=>json({allowed:false,retry_after:17})});const r=await h.handler(req());assert.equal(r.status,429);assert.equal(r.headers.get('retry-after'),'17');assert.equal(h.calls.length,2);
 const x=harness({upstream:()=>new Response('raw secret',{status:429,headers:{'retry-after':'23'}})});const s=await x.handler(req());assert.equal(s.status,429);assert.equal(s.headers.get('retry-after'),'23');assert.equal(x.calls.length,3);assert.ok(!(await s.text()).includes('raw secret'));
});
test('upstream timeout/5xx/bad JSON/invalid metadata sanitized',async()=>{
 for(const [upstream,status] of [[()=>{throw new DOMException('secret','TimeoutError')},504],[()=>new Response('secret',{status:500}),502],[()=>new Response('not json secret'),502],[()=>json({headers:{status:'failed'},results:[]}),502],[()=>json({headers:{status:'success',code:0},results:[{}]}),502]]){
 const h=harness({upstream});const r=await h.handler(req());assert.equal(r.status,status);assert.ok(!(await r.text()).includes('secret'));assert.equal(h.calls.length,3);}
});
test('optional metadata absent stays usable; required ID absent rejected',async()=>{
 const h=harness({upstream:()=>json({headers:{status:'success',code:0},results:[{id:'42'}]})});assert.equal((await h.handler(req())).status,200);
});
test('identical concurrent requests deduplicate only in-flight upstream',async()=>{
 let release;const gate=new Promise(r=>release=r);let upstreamCalls=0;
 const h=harness({upstream:async()=>{upstreamCalls++;await gate;return json(document);}});
 const a=h.handler(req());const b=h.handler(req());
 while(!upstreamCalls)await new Promise(r=>setTimeout(r,1));
 await new Promise(r=>setTimeout(r,5));release();assert.equal((await a).status,200);assert.equal((await b).status,200);assert.equal(upstreamCalls,1);
 await h.handler(req());assert.equal(upstreamCalls,2);
});
