import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createHandler,validate} from '../../supabase/functions/music-catalog/handler.ts';
const json=v=>Response.json(v);
const doc=results=>({headers:{status:'success',code:0},results});
const req=body=>new Request('https://edge.example',{method:'POST',headers:{authorization:'Bearer mock-session','content-type':'application/json'},body:JSON.stringify(body)});
function harness(upstream){const calls=[];const handler=createHandler({env:n=>({SUPABASE_URL:'https://project.example',SUPABASE_ANON_KEY:'mock-key',JAMENDO_CLIENT_ID:'never-client-visible'})[n],fetch:async(url,init)=>{
 calls.push({url:new URL(url),init});if(String(url).endsWith('/user'))return json({id:'user1'});
 if(String(url).includes('/rpc/'))return json({allowed:true});return upstream(new URL(url));
 }});return {handler,calls};}
test('all extended operations fixed endpoint and ID/query validation',()=>{
 for(const operation of ['artists','albums','artist','album','artist_tracks','artist_albums','album_tracks','search_artists','search_albums']){
  const body={operation,...(operation.startsWith('search_')?{query:'Việt & %_'}:operation.includes('_')||['artist','album'].includes(operation)?{id:'42'}:{})};
  assert.ok(validate(body),operation);
  assert.equal(validate({...body,url:'https://evil.example'}),null);
 }
 for(const body of [{operation:'artist',id:'042'},{operation:'album_tracks',id:'0'},{operation:'search_artists',query:''},{operation:'albums',offset:1001},{operation:'artist_tracks',id:'1',limit:51}])assert.equal(validate(body),null);
});
test('artist/album search consumes search quota and preserves Unicode namesearch',async()=>{
 for(const operation of ['search','search_artists','search_albums']){
  const h=harness(()=>json(doc([{id:'42',name:'Tên',client_id:'hidden',bio:'not approved'}])));
  const r=await h.handler(req({operation,query:'Việt & B'}));assert.equal(r.status,200);
  assert.equal(JSON.parse(h.calls[1].init.body).p_search,true);
  assert.equal(h.calls[2].url.searchParams.get(operation==='search'?'search':'namesearch'),'Việt & B');
  const text=await r.text();assert.ok(!text.includes('never-client-visible'));assert.ok(!text.includes('client_id'));assert.ok(!text.includes('not approved'));
 }
});
test('detail/list/filter routing never accepts arbitrary host, and no quota bypass',async()=>{
 for(const [operation,path,extra] of [['artist','artists',{id:'42'}],['album','albums',{id:'42'}],['artists','artists',{}],['albums','albums',{}],['artist_tracks','tracks',{id:'42'}],['artist_albums','albums',{id:'42'}]]){
  const h=harness(()=>json(doc([{id:'42',artist_id:'9',album_id:'3',position:2}])));
  const r=await h.handler(req({operation,...extra}));assert.equal(r.status,200);
  assert.equal(h.calls.length,3);assert.equal(h.calls[2].url.origin,'https://api.jamendo.com');assert.equal(h.calls[2].url.pathname,`/v3.0/${path}/`);
  assert.equal(JSON.parse(h.calls[1].init.body).p_search,false);
  if(operation.startsWith('artist_'))assert.equal(h.calls[2].url.searchParams.get('artist_id'),'42');
 }
});
test('album tracks flatten, order by real position, page correctly and discard downloads',async()=>{
 const h=harness(url=>{assert.equal(url.pathname,'/v3.0/albums/tracks/');assert.equal(url.searchParams.get('id'),'42');
  assert.equal(url.searchParams.get('offset'),'0');assert.ok(!url.searchParams.has('_page_limit'));
  return json(doc([{id:'42',name:'Album',artist_id:'9',artist_name:'Artist',image:'https://image.example/cover',tracks:[
   {id:'3',position:3,name:'Three',audio:'https://audio.example/3',audiodownload:'private-download'},
   {id:'1',position:1,name:'One'},{id:'2',position:2,name:'Two'}]}]));});
 const response=await h.handler(req({operation:'album_tracks',id:'42',limit:2,offset:0}));assert.equal(response.status,200);
 const body=await response.json();assert.deepEqual(body.results.map(t=>t.id),['1','2']);assert.equal(body.has_more,true);
 assert.equal(body.results[0].album_id,'42');assert.equal(body.results[0].artist_id,'9');assert.equal(body.results[0].album_name,'Album');
 assert.ok(!JSON.stringify(body).includes('private-download'));
 const next=await (await h.handler(req({operation:'album_tracks',id:'42',limit:2,offset:2}))).json();
 assert.deepEqual(next.results.map(t=>t.id),['3']);assert.equal(next.has_more,false);
});
test('malformed/oversized nested albums fail safely',async()=>{
 for(const tracks of ['wrong',Array(1001).fill({id:'1'})]){
  const h=harness(()=>json(doc([{id:'42',tracks}])));assert.equal((await h.handler(req({operation:'album_tracks',id:'42'}))).status,502);
 }
});
test('extended requests still deduplicate only in flight; paging is separate',async()=>{
 let requests=0;
 const h=harness(async()=>{requests++;await new Promise(resolve=>setTimeout(resolve,10));return json(doc([{id:'42',name:'Album'}]));});
 await Promise.all([h.handler(req({operation:'albums'})),h.handler(req({operation:'albums'}))]);assert.equal(requests,1);
 await h.handler(req({operation:'albums',offset:20}));assert.equal(requests,2);
 await h.handler(req({operation:'albums'}));assert.equal(requests,3);
});
