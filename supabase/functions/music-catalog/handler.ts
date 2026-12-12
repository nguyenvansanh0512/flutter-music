// Fetch-only core, independently testable without Deno or network.
type Options = { env: (name: string) => string | undefined; fetch: typeof fetch };
const validId = (v: unknown): v is string => typeof v === 'string' && /^[1-9][0-9]{0,19}$/.test(v);
const integer = (v: unknown, min: number, max: number) => Number.isInteger(v) && Number(v) >= min && Number(v) <= max;
export function validate(v: any): Record<string, string> | null {
  if (!v || typeof v !== 'object' || Array.isArray(v)) return null;
  const fields: Record<string,string[]> = {popular:['operation','limit','offset'],search:['operation','query','limit','offset'],track:['operation','id'],batch:['operation','ids'],new_releases:['operation','limit','offset'],genre:['operation','genre','limit','offset'],
   artists:['operation','limit','offset'],albums:['operation','limit','offset'],
   artist:['operation','id'],album:['operation','id'],
   artist_tracks:['operation','id','limit','offset'],artist_albums:['operation','id','limit','offset'],album_tracks:['operation','id','limit','offset'],
   search_artists:['operation','query','limit','offset'],search_albums:['operation','query','limit','offset']};
  if (typeof v.operation !== 'string' || !Object.hasOwn(fields,v.operation) || Object.keys(v).some(k=>!fields[v.operation].includes(k))) return null;
  if(['artists','albums','artist','album','artist_tracks','artist_albums','album_tracks','search_artists','search_albums'].includes(v.operation)) {
   const detail=['artist','album'].includes(v.operation);
   if(!integer(v.limit===undefined?20:v.limit,1,50)||!integer(v.offset===undefined?0:v.offset,0,1000))return null;
   if(['artist','album','artist_tracks','artist_albums','album_tracks'].includes(v.operation)&&!validId(v.id))return null;
   const artistEndpoint=['artists','artist','search_artists'].includes(v.operation);
   const endpoint=artistEndpoint?'artists':v.operation==='artist_tracks'?'tracks':v.operation==='album_tracks'?'albums/tracks':'albums';
   const p:Record<string,string>={_endpoint:endpoint,format:'json',limit:detail?'1':String(v.limit??20),offset:detail?'0':String(v.offset??0),order:artistEndpoint?'popularity_total':'releasedate_desc'};
   if(!artistEndpoint){p.imagesize='500';p.type=endpoint==='tracks'?'single albumtrack':'album single';}
   if(endpoint==='tracks'||endpoint==='albums/tracks')p.audioformat='mp32';
   if(detail||v.operation==='album_tracks')p.id=v.id;
   if(v.operation==='artist_tracks'||v.operation==='artist_albums')p.artist_id=v.id;
   if(v.operation==='artist_tracks')p.order='popularity_total';
   if(v.operation==='album_tracks'){
    p._page_limit=String(v.limit??20);p._page_offset=String(v.offset??0);p.limit='1';p.offset='0';p.order='track_position_asc';
   }
   if(v.operation.startsWith('search_')){
    if(typeof v.query!=='string'||!v.query.trim()||v.query.length>120||/[\x00-\x1f]/.test(v.query))return null;
    p.namesearch=v.query.trim();p.order='name_asc';
   }
   return p;
  }
  const p: Record<string,string> = {format:'json',audioformat:'mp32',imagesize:'500',type:'single albumtrack'};
  if (v.operation==='track' || v.operation==='batch') {
    const ids=v.operation==='track'?[v.id]:v.ids;
    if (!Array.isArray(ids)||!ids.length||ids.length>50||!ids.every(validId)) return null;
    p.id=[...new Set(ids)].sort().join(' '); p.limit=String(new Set(ids).size);
  } else {
    if (!integer((v.limit===undefined?20:v.limit),1,50)||!integer((v.offset===undefined?0:v.offset),0,1000)) return null;
    p.limit=String((v.limit===undefined?20:v.limit)); p.offset=String((v.offset===undefined?0:v.offset));
    p.order=v.operation==='new_releases'?'releasedate_desc':'popularity_total';
    if(v.operation==='search') {
      if(typeof v.query!=='string'||!v.query.trim()||v.query.length>120||/[\x00-\x1f]/.test(v.query)) return null;
      p.search=v.query.trim();p.order='relevance';
    }
    if(v.operation==='genre') {
      if(typeof v.genre!=='string'||!/^[a-z]{2,24}$/.test(v.genre)) return null;
      p.tags=v.genre;p.order='relevance';
    }
  }
  return p;
}
async function limitedJson(r:Response,max:number) {
  const reader=r.body?.getReader();if(!reader)throw Error('empty');
  const chunks:Uint8Array[]=[];let length=0;
  for(;;){const {done,value}=await reader.read();if(done)break;length+=value.length;if(length>max){await reader.cancel();throw Error('size');}chunks.push(value);}
  const all=new Uint8Array(length);let start=0;for(const c of chunks){all.set(c,start);start+=c.length;}
  return JSON.parse(new TextDecoder().decode(all));
}
export function createHandler(options:Options) {
  const pending=new Map<string,Promise<any>>(); // in-flight only, no catalog cache
  return async(req:Request):Promise<Response>=>{
    const origin=req.headers.get('origin');
    const allowed=(options.env('MUSIC_CATALOG_ORIGINS')??'http://127.0.0.1:5173').split(',').map(x=>x.trim());
    const cors:Record<string,string>={'Vary':'Origin','Access-Control-Allow-Headers':'authorization, apikey, content-type, x-client-info','Access-Control-Allow-Methods':'POST, OPTIONS','Access-Control-Expose-Headers':'Retry-After','Cache-Control':'no-store'};
    if(origin&&allowed.includes(origin))cors['Access-Control-Allow-Origin']=origin;
    const reply=(status:number,code:string,retry?:number)=>Response.json({error:{code,...(retry?{retry_after:retry}:{})}},{status,headers:{...cors,...(retry?{'Retry-After':String(retry)}:{})}});
    if(origin&&!allowed.includes(origin))return reply(403,'ORIGIN_DENIED');
    if(req.method==='OPTIONS')return new Response(null,{status:204,headers:cors});
    if(req.method!=='POST')return reply(405,'METHOD_NOT_ALLOWED');
    const authorization=req.headers.get('authorization')??'';
    if(!/^Bearer \S{1,8192}$/.test(authorization))return reply(401,'SESSION_REQUIRED');
    const base=options.env('SUPABASE_URL');
    const key=options.env('MUSIC_CATALOG_PUBLISHABLE_KEY')||options.env('SUPABASE_ANON_KEY');
    if(!base||!key)return reply(503,'SERVER_CONFIG');
    const headers={apikey:key,Authorization:authorization,'Content-Type':'application/json'};
    try {
      // Auth server verifies token, including signature/expiry; never trust decoded JWT.
      const auth=await options.fetch(`${base}/auth/v1/user`,{headers,signal:AbortSignal.timeout(5000),redirect:'error'});
      if(auth.status===401||auth.status===403)return reply(401,'SESSION_EXPIRED');
      if(!auth.ok)return reply(503,'AUTH_UNAVAILABLE');
      const user=await limitedJson(auth,65536);
      if(!user?.id||user.is_anonymous===true)return reply(401,'SESSION_REQUIRED');
      if(!req.headers.get('content-type')?.startsWith('application/json'))return reply(400,'INVALID_REQUEST');
      let body:any;try{body=await limitedJson(new Response(req.body),4096);}catch{return reply(400,'INVALID_REQUEST');}
      const params=validate(body);if(!params)return reply(400,'INVALID_REQUEST');
      const clientId=options.env('JAMENDO_CLIENT_ID')?.trim();
      if(!clientId)return reply(503,'JAMENDO_NOT_CONFIGURED');
      // Atomic quota in PostgreSQL under the verified caller's JWT; fail closed.
      const quota=await options.fetch(`${base}/rest/v1/rpc/consume_music_catalog_quota`,{method:'POST',headers,body:JSON.stringify({p_search:['search','search_artists','search_albums'].includes(body.operation)}),signal:AbortSignal.timeout(5000),redirect:'error'});
      if(!quota.ok)return reply(503,'QUOTA_UNAVAILABLE');
      const q=await limitedJson(quota,4096);if(typeof q?.allowed!=='boolean')return reply(503,'QUOTA_UNAVAILABLE');
      if(!q.allowed)return reply(429,'RATE_LIMITED',Math.max(1,Math.min(60,Number(q.retry_after)||60)));
      const requestKey=`${user.id}:${JSON.stringify(params)}`;
      let job=pending.get(requestKey);
      if(!job){
        job=(async()=>{
          const endpoint=params._endpoint??'tracks';
          const clean=Object.fromEntries(Object.entries(params).filter(([k])=>!k.startsWith('_')));
          const url=new URL(`https://api.jamendo.com/v3.0/${endpoint}/`);url.search=new URLSearchParams({...clean,client_id:clientId}).toString();
          const upstream=await options.fetch(url,{signal:AbortSignal.timeout(8000),redirect:'error'});
          if(upstream.status===429){
            const raw=upstream.headers.get('retry-after')??'';
            const seconds=/^\d+$/.test(raw)?Number(raw):Math.ceil((Date.parse(raw)-Date.now())/1000);
            return {status:429,code:'UPSTREAM_RATE_LIMITED',retry:Number.isFinite(seconds)?Math.max(1,Math.min(3600,seconds)):60};
          }
          if(!upstream.ok)return {status:502,code:'UPSTREAM_UNAVAILABLE'};
          const doc=await limitedJson(upstream,1024*1024);
          if(doc?.headers?.status!=='success'||String(doc?.headers?.code)!=='0'||!Array.isArray(doc.results)||doc.results.length>Number(params.limit))return {status:502,code:'UPSTREAM_INVALID'};
          let items=doc.results;let more=items.length===Number(params.limit);
          if(endpoint==='albums/tracks'){
           const album=items[0];const tracks=album?.tracks??[];
           if(!Array.isArray(tracks)||tracks.length>1000)return {status:502,code:'UPSTREAM_INVALID'};
           const ordered=tracks.map((t:any)=>({...t,artist_id:album.artist_id,artist_name:album.artist_name,album_id:album.id,album_name:album.name,image:album.image,releasedate:album.releasedate}))
            .sort((a:any,b:any)=>(Number(a.position)>0?Number(a.position):Infinity)-(Number(b.position)>0?Number(b.position):Infinity));
           const offset=Number(params._page_offset),limit=Number(params._page_limit);
           items=ordered.slice(offset,offset+limit);more=ordered.length>offset+limit;
          }
          const results=[];const fields=['id','name','artist_id','album_id','position','artist_name','album_name','duration','audio','image','album_image','releasedate','license_ccurl'];
          for(const item of items){
            if(!item||!validId(String(item.id)))return {status:502,code:'UPSTREAM_INVALID'};
            const row:Record<string,unknown>={};for(const f of fields)if(typeof item[f]==='string'||typeof item[f]==='number')row[f]=item[f];results.push(row);
          }
          return {status:200,data:{headers:{status:'success',code:0},results,has_more:more}};
        })().catch(e=>({status:e?.name==='TimeoutError'||e?.name==='AbortError'?504:502,code:'UPSTREAM_UNAVAILABLE'}));
        pending.set(requestKey,job);void job.finally(()=>pending.delete(requestKey));
      }
      const result=await job;
      return result.status===200?Response.json(result.data,{headers:cors}):reply(result.status,result.code,result.retry);
    }catch{return reply(503,'SERVICE_UNAVAILABLE');}
  };
}


