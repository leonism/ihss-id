#!/usr/bin/env node
import { createHash,createPrivateKey,createPublicKey,sign,verify } from 'node:crypto';
import { readFile,writeFile,lstat,readdir } from 'node:fs/promises';
import path from 'node:path';
import process from 'node:process';

export const APPROVAL_TYPE='ihss-operation-approval/v1';
export const PROVENANCE_TYPE='ihss-clone-provenance/v1';
export const BACKUP_TYPE='ihss-backup-manifest/v1';
export const SCOPES=['backup:export','clone:create','clone:read-only-verify','restore:execute','project:configure','auth:modify','storage:modify','cloudflare:deploy'];
export const CATEGORIES=['database','roles-grants-extensions-config','auth-identities','storage-metadata','storage-object-bytes','migrations-seeds','project-settings','edge-functions','external-integrations'];
const REF=/^[a-z0-9]{20}$/, HASH=/^[a-f0-9]{64}$/;
const BAD_KEY=/(password|secret|token|credential|private.?key|connection.?string|database.?url|api.?key|jwt|service.?role|authorization)/i;
const BAD_VALUE=/(postgres(?:ql)?:\/\/|bearer\s+[A-Za-z0-9._~-]+|eyJ[A-Za-z0-9_-]{10,}\.|-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----|(?:gh[pousr]_|github_pat_|sb_secret_)[A-Za-z0-9_~-]{12,})/i;
export class EvidenceError extends Error {}
function need(ok,msg){if(!ok)throw new EvidenceError(msg);}
export const sha256=b=>createHash('sha256').update(b).digest('hex');
function sort(v){return Array.isArray(v)?v.map(sort):v&&typeof v==='object'?Object.fromEntries(Object.keys(v).sort().map(k=>[k,sort(v[k])])):v;}
export const canonicalizeJson=v=>JSON.stringify(sort(v));
export function rejectSensitive(v){
 if(Array.isArray(v))v.forEach(rejectSensitive);
 else if(v&&typeof v==='object')for(const [k,x] of Object.entries(v)){need(!BAD_KEY.test(k),'sensitive manifest field rejected');rejectSensitive(x);}
 else if(typeof v==='string')need(!BAD_VALUE.test(v),'secret-like manifest value rejected');
}
function str(n,v,max=512){need(typeof v==='string'&&v.trim().length>0&&v.length<=max,n+' missing or invalid');need(!/[\u0000-\u001f\u007f]/u.test(v)&&!BAD_VALUE.test(v),n+' contains control or secret-like data');}
function ref(n,v){need(typeof v==='string'&&REF.test(v),n+' must be a 20-character lowercase project ref');}
function date(n,v){
 need(typeof v==='string'&&/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{3})?Z$/.test(v),n+' must be an ISO-8601 UTC timestamp');
 const t=Date.parse(v);need(Number.isFinite(t),n+' invalid');const norm=v.includes('.')?v:v.replace(/Z$/,'.000Z');need(new Date(t).toISOString()===norm,n+' is not a valid UTC calendar timestamp');return t;
}
export function publicKeyFingerprint(pem){const k=createPublicKey(pem);need(k.asymmetricKeyType==='ed25519','key must be Ed25519');return sha256(k.export({format:'der',type:'spki'}));}
export function signDocument(doc,pem){
 rejectSensitive(doc);const k=createPrivateKey(pem);need(k.asymmetricKeyType==='ed25519','signing key must be Ed25519');
 const fp=sha256(createPublicKey(k).export({format:'der',type:'spki'}));
 return {algorithm:'Ed25519',key_fingerprint_sha256:fp,signature_base64:sign(null,Buffer.from(canonicalizeJson(doc)),k).toString('base64')};
}
export function verifyDocument(doc,envelope,pem,trusted){
 rejectSensitive(doc);need(envelope&&envelope.algorithm==='Ed25519','signature algorithm must be Ed25519');need(typeof trusted==='string'&&HASH.test(trusted),'trusted fingerprint required');
 const fp=publicKeyFingerprint(pem);need(fp===trusted,'trusted fingerprint does not match public key');need(envelope.key_fingerprint_sha256===fp,'signature fingerprint does not match trusted key');
 need(typeof envelope.signature_base64==='string','signature missing');const sig=Buffer.from(envelope.signature_base64,'base64');
 need(sig.length===64&&sig.toString('base64')===envelope.signature_base64,'signature encoding invalid');
 need(verify(null,Buffer.from(canonicalizeJson(doc)),createPublicKey(pem),sig),'detached signature verification failed');return fp;
}
export function validateApproval(d,e,now=new Date()){
 need(d&&typeof d==='object'&&!Array.isArray(d),'approval root invalid');rejectSensitive(d);need(d.approval_type===APPROVAL_TYPE,'approval type invalid');
 for(const k of ['approval_id','approved_by','operator','approved_at','expires_at','source_project_ref','target_project_ref','target_region','region_evidence_reference','change_reference','recovery_plan_reference','data_protection_reference','rollback_authority','retention_policy_reference'])str(k,d[k],k==='target_region'?128:512);
 ref('source_project_ref',d.source_project_ref);ref('target_project_ref',d.target_project_ref);need(d.source_project_ref!==d.target_project_ref,'source and target refs must differ');
 need(Array.isArray(d.operation_scope)&&d.operation_scope.length>0,'operation_scope must be non-empty');need(new Set(d.operation_scope).size===d.operation_scope.length,'duplicate operation scope');d.operation_scope.forEach(s=>need(SCOPES.includes(s),'unsupported operation scope'));
 const at=date('approved_at',d.approved_at),ex=date('expires_at',d.expires_at),n=now instanceof Date?now.getTime():Date.parse(now);
 need(Number.isFinite(n),'verification time invalid');need(at<=n,'approval is not yet valid');need(ex>n&&ex>at,'approval expired or invalid');need(ex-at<=30*86400000,'approval exceeds 30-day validity');
 ref('expected source ref',e.sourceProjectRef);ref('expected target ref',e.targetProjectRef);
 need(d.source_project_ref===e.sourceProjectRef,'approval source ref mismatch');need(d.target_project_ref===e.targetProjectRef,'approval target ref mismatch');
 need(d.target_region===e.region,'approval region mismatch');need(d.operation_scope.length===1&&d.operation_scope[0]===e.scope,'approval must authorize exactly the requested scope');
 return {status:'PASS',approval_id:d.approval_id,scope:e.scope,expires_at:d.expires_at};
}
export function validateProvenance(d,e){
 need(d&&typeof d==='object'&&!Array.isArray(d),'provenance root invalid');rejectSensitive(d);need(d.provenance_type===PROVENANCE_TYPE,'provenance type invalid');
 for(const k of ['source_project_ref','clone_project_ref','approved_clone_project_ref','owner_approval_reference','clone_created_at','region','region_evidence_reference','backup_manifest_sha256','backup_provenance_reference','restore_rehearsal_reference','responsible_operator','result'])str(k,d[k]);
 ref('source_project_ref',d.source_project_ref);ref('clone_project_ref',d.clone_project_ref);ref('approved_clone_project_ref',d.approved_clone_project_ref);
 need(d.source_project_ref!==d.clone_project_ref&&d.approved_clone_project_ref===d.clone_project_ref,'provenance clone ref mismatch');
 need(HASH.test(d.backup_manifest_sha256)&&d.backup_manifest_sha256===d.backup_provenance_reference,'backup manifest digest mismatch');
 need(d.owner_approval_reference===d.owner_approval_reference.trim(),'owner approval reference invalid');if(e.approvalId!==undefined)need(d.owner_approval_reference===e.approvalId,'provenance owner approval reference mismatch');date('clone_created_at',d.clone_created_at);
 need(d.result==='completed','provenance result must be completed');need(d.source_project_ref===e.sourceProjectRef,'provenance source ref mismatch');
 need(d.clone_project_ref===e.targetProjectRef,'provenance target ref mismatch');need(d.region===e.region,'provenance region mismatch');
 return {status:'PASS',clone_project_ref:d.clone_project_ref,backup_manifest_sha256:d.backup_manifest_sha256};
}
async function regular(file,max=1024*1024){
 const s=await lstat(file).catch(()=>null);need(s&&s.isFile()&&!s.isSymbolicLink(),'input must be regular non-symlink file');need(s.size<=max,'input file exceeds limit');return readFile(file);
}
async function privateKeyFile(file){
 const s=await lstat(file).catch(()=>null);need(s&&s.isFile()&&!s.isSymbolicLink(),'private key must be a regular non-symlink file');
 need((s.mode&0o777)===0o600,'private key file must have mode 0600');return readFile(file);
}
export async function readJson(file){
 const bytes=await regular(file);let doc;try{doc=JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(bytes));}catch{throw new EvidenceError('input must be valid UTF-8 JSON');}return {doc,bytes};
}
async function signed(manifest,signature,key,fingerprint){
 const [{doc,bytes},sig,keyBytes]=await Promise.all([readJson(manifest),readJson(signature),regular(key)]);
 return {doc,digest:sha256(bytes),fingerprint:verifyDocument(doc,sig.doc,keyBytes,fingerprint)};
}
async function walk(root,dir=root,out=[]){
 const entries=await readdir(dir,{withFileTypes:true});entries.sort((a,b)=>a.name.localeCompare(b.name));
 for(const e of entries){const full=path.join(dir,e.name),st=await lstat(full);need(!st.isSymbolicLink(),'backup symlink rejected');
  if(st.isDirectory())await walk(root,full,out);else{need(st.isFile(),'backup files must be regular');const rel=path.relative(root,full).split(path.sep).join('/');
   need(!rel.startsWith('../')&&!path.isAbsolute(rel),'backup path escapes root');need(!/@|(?:^|[^0-9])[0-9]{10,}(?:$|[^0-9])/.test(rel),'personal-data filename rejected');
   need(!/(password|secret|token|credential|private.?key|\.env(?:$|\.)|\.pem$|\.key$)/i.test(rel),'sensitive filename rejected');need(st.size<=1024*1024*1024,'asset too large');out.push({full,rel,size:st.size});need(out.length<=10000,'too many backup assets');}}
 return out;
}
function category(rel){const c=rel.split('/')[0];need(CATEGORIES.includes(c),'unknown backup category');return c;}
export async function buildManifest(dir,{targetId,postgresMajor,generatedAt=new Date().toISOString()}){
 str('target_id',targetId,128);need(Number.isInteger(postgresMajor)&&postgresMajor>=12&&postgresMajor<=99,'invalid PostgreSQL major');date('generated_at',generatedAt);
 const root=path.resolve(dir),rs=await lstat(root).catch(()=>null);need(rs&&rs.isDirectory()&&!rs.isSymbolicLink(),'backup root must be a real directory');
 const files=await walk(root),counts=Object.fromEntries(CATEGORIES.map(c=>[c,0])),assets=[];let total=0;
 for(const f of files){const c=category(f.rel),b=await readFile(f.full);assets.push({path:f.rel,category:c,size_bytes:f.size,sha256:sha256(b)});counts[c]++;total+=f.size;}
 need(assets.length>0,'backup inventory is empty');
 return {manifest_type:BACKUP_TYPE,schema_version:1,generated_at:generatedAt,target_id:targetId,postgres_major:postgresMajor,summary:{asset_count:assets.length,total_size_bytes:total},coverage:CATEGORIES.map(c=>({category:c,status:counts[c]?'CREATED':'NOT_VERIFIED',asset_count:counts[c]})),assets};
}
async function assetPath(root,rel){
 need(typeof rel==='string'&&rel.length>0&&!rel.includes('\\'),'invalid backup path');const norm=path.posix.normalize(rel);
 need(norm===rel&&!rel.startsWith('/')&&norm!=='..'&&!norm.startsWith('../'),'backup path traversal rejected');
 const parts=rel.split('/');need(parts.every(p=>p&&p!=='.'&&p!=='..'),'backup path traversal rejected');let full=root;
 for(let i=0;i<parts.length;i++){full=path.join(full,parts[i]);const s=await lstat(full).catch(()=>null);need(s&&!s.isSymbolicLink(),'backup asset missing or symlinked');if(i<parts.length-1)need(s.isDirectory(),'backup parent invalid');else need(s.isFile(),'backup asset is not regular');}return full;
}
export async function verifyManifest(dir,m,{targetId,postgresMajor}){
 need(m&&typeof m==='object'&&!Array.isArray(m),'backup manifest root invalid');rejectSensitive(m);
 need(m.manifest_type===BACKUP_TYPE&&m.schema_version===1,'backup manifest version invalid');date('generated_at',m.generated_at);str('target_id',m.target_id,128);
 need(m.target_id===targetId,'backup target identity mismatch');need(m.postgres_major===postgresMajor,'PostgreSQL major version mismatch');
 need(Array.isArray(m.assets)&&m.assets.length>0&&m.assets.length<=10000,'invalid backup assets');
 const root=path.resolve(dir),rs=await lstat(root).catch(()=>null);need(rs&&rs.isDirectory()&&!rs.isSymbolicLink(),'backup root must be a real directory');
 const seen=new Set(),counts=Object.fromEntries(CATEGORIES.map(c=>[c,0]));let total=0;
 for(const a of m.assets){need(a&&typeof a==='object'&&typeof a.path==='string'&&!seen.has(a.path),'duplicate or invalid asset path');
  const normalized=path.posix.normalize(a.path);need(normalized===a.path&&!a.path.startsWith('/')&&normalized!=='..'&&!normalized.startsWith('../')&&!a.path.includes('\\'),'backup path traversal rejected');
  need(!/@|(?:^|[^0-9])[0-9]{10,}(?:$|[^0-9])/.test(a.path)&&!/(password|secret|token|credential|private.?key|\.env(?:$|\.)|\.pem$|\.key$)/i.test(a.path),'unsafe asset path');
  seen.add(a.path);const c=category(a.path);need(a.category===c,'asset category mismatch');need(Number.isSafeInteger(a.size_bytes)&&a.size_bytes>=0&&HASH.test(a.sha256),'invalid asset size/checksum');
  const f=await assetPath(root,a.path),s=await lstat(f);need(s.size===a.size_bytes,'backup asset size mismatch');need(sha256(await readFile(f))===a.sha256,'backup checksum mismatch');counts[c]++;total+=s.size;}
 need(m.summary&&m.summary.asset_count===m.assets.length&&m.summary.total_size_bytes===total,'backup summary mismatch');
 need(Array.isArray(m.coverage)&&m.coverage.length===CATEGORIES.length,'backup coverage incomplete');
 for(const c of CATEGORIES){const v=m.coverage.find(x=>x.category===c);need(v&&v.asset_count===counts[c]&&v.status===(counts[c]?'CREATED':'NOT_VERIFIED'),'backup coverage mismatch');}
 const actual=await walk(root);need(actual.length===seen.size&&actual.every(f=>seen.has(f.rel)),'unmanifested backup artifact');return {status:'PASS',target_id:m.target_id,postgres_major:m.postgres_major,asset_count:seen.size,total_size_bytes:total,coverage:m.coverage};
}
function parse(argv){const a={};for(let i=0;i<argv.length;i++){const k=argv[i];need(k.startsWith('--')&&k.length>2,'expected --option value');const n=k.slice(2),v=argv[i+1];need(!Object.hasOwn(a,n),'duplicate option');need(typeof v==='string'&&!v.startsWith('--'),'option value missing');a[n]=v;i++;}return a;}
function req(a,k){need(typeof a[k]==='string'&&a[k].length>0,'--'+k+' required');return a[k];}
function manual(reason){process.stdout.write(JSON.stringify({status:'MANUAL_REQUIRED',reason})+'\n');process.exitCode=3;}
export async function runCli(argv=process.argv.slice(2)){
 const cmd=argv[0],a=parse(argv.slice(1));
 if(cmd==='fingerprint'){process.stdout.write(publicKeyFingerprint(await regular(req(a,'public-key')))+'\n');return;}
 if(cmd==='sign-document'){const file=req(a,'manifest'),{doc}=await readJson(file),key=await privateKeyFile(req(a,'private-key')),out=path.resolve(req(a,'output'));need(out!==path.resolve(file),'signature output must differ from manifest');const env=signDocument(doc,key);await writeFile(out,JSON.stringify(env,null,2)+'\n',{flag:'wx',mode:0o600});process.stdout.write(JSON.stringify({status:'SIGNED',key_fingerprint_sha256:env.key_fingerprint_sha256})+'\n');return;}
 if(cmd==='verify-approval'||cmd==='verify-provenance'){const key=a['trusted-public-key'],fp=a['trusted-fingerprint'];if(!key||!fp)return manual('trusted owner public key/fingerprint not configured');const v=await signed(req(a,'manifest'),req(a,'signature'),key,fp),e={sourceProjectRef:req(a,'source-ref'),targetProjectRef:req(a,'target-ref'),region:req(a,'region')};let result;if(cmd==='verify-approval')result=validateApproval(v.doc,{...e,scope:req(a,'scope')},a.now||new Date());else{const ap=await signed(req(a,'approval-manifest'),req(a,'approval-signature'),key,fp);validateApproval(ap.doc,{...e,scope:req(a,'scope')},a.now||new Date());result=validateProvenance(v.doc,{...e,approvalId:ap.doc.approval_id});}process.stdout.write(JSON.stringify({...result,manifest_sha256:v.digest,trusted_key_fingerprint:v.fingerprint})+'\n');return;}
 if(cmd==='create-backup-manifest'){const dir=path.resolve(req(a,'directory')),out=path.resolve(req(a,'output'));need(out!==dir&&!out.startsWith(dir+path.sep),'manifest output must be outside artifact directory');const m=await buildManifest(dir,{targetId:req(a,'target-id'),postgresMajor:Number(req(a,'postgres-major')),generatedAt:a['generated-at']||new Date().toISOString()});await writeFile(out,JSON.stringify(m,null,2)+'\n',{flag:'wx',mode:0o600});if(a['signing-key']){const so=path.resolve(req(a,'signature-output'));need(so!==dir&&!so.startsWith(dir+path.sep),'signature output must be outside artifact directory');const env=signDocument(m,await privateKeyFile(a['signing-key']));await writeFile(so,JSON.stringify(env,null,2)+'\n',{flag:'wx',mode:0o600});}process.stdout.write(JSON.stringify({status:'CREATED',target_id:m.target_id,postgres_major:m.postgres_major,asset_count:m.summary.asset_count,total_size_bytes:m.summary.total_size_bytes})+'\n');return;}
 if(cmd==='verify-backup-manifest'){const {doc,bytes}=await readJson(req(a,'manifest')),r=await verifyManifest(req(a,'directory'),doc,{targetId:req(a,'expected-target'),postgresMajor:Number(req(a,'expected-postgres-major'))});if(!a.signature||!a['trusted-public-key']||!a['trusted-fingerprint']){process.stdout.write(JSON.stringify({...r,status:'MANUAL_REQUIRED',signature_status:'MANUAL_REQUIRED',manifest_sha256:sha256(bytes)})+'\n');process.exitCode=3;return;}const sig=await readJson(a.signature),key=await regular(a['trusted-public-key']),fp=verifyDocument(doc,sig.doc,key,a['trusted-fingerprint']);process.stdout.write(JSON.stringify({...r,signature_status:'PASS',manifest_sha256:sha256(bytes),trusted_key_fingerprint:fp})+'\n');return;}
 throw new EvidenceError('unsupported command');
}
if(process.argv[1]&&path.resolve(process.argv[1])===path.resolve(new URL(import.meta.url).pathname))runCli().catch(e=>{process.stderr.write('FAIL: '+(e instanceof EvidenceError?e.message:'unexpected evidence validation error')+'\n');process.exitCode=1;});
