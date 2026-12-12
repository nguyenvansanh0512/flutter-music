// Preserve the owner's .env. Only public client configuration may be bundled.
const fs=require('fs');
const allowed=new Set(['SUPABASE_URL','SUPABASE_ANON_KEY','SONGS_BUCKET','COVERS_BUCKET','LYRICS_BUCKET']);
function publicEnvironment(source){
 const found=new Set();
 const lines=source.replace(/^\uFEFF/,'').split(/\r?\n/).filter(line=>{
  const match=line.match(/^\s*([A-Z_]+)\s*=/);
  if(!match||!allowed.has(match[1]))return false;
  found.add(match[1]);return true;
 });
 if(!found.has('SUPABASE_URL')||!found.has('SUPABASE_ANON_KEY'))throw Error('Missing public Supabase configuration in .env');
 const key=lines.find(line=>/^\s*SUPABASE_ANON_KEY\s*=/.test(line)).split('=').slice(1).join('=').trim().replace(/^['"]|['"]$/g,'');
 let publicKey=key.startsWith('sb_publishable_');
 try{publicKey ||= JSON.parse(Buffer.from(key.split('.')[1],'base64url').toString('utf8')).role==='anon';}catch{}
 if(!publicKey)throw Error('Only a Supabase publishable/anon key may be bundled.');
 return '# Generated public configuration. No Admin identity or server secrets.\n'+lines.join('\n')+'\n';
}
if(require.main===module){
 fs.writeFileSync('.env.public',publicEnvironment(fs.readFileSync('.env','utf8')));
 console.log('Prepared .env.public (values hidden; source .env unchanged).');
}
module.exports={publicEnvironment,allowed};
