import {readFile} from 'node:fs/promises';
import assert from 'node:assert/strict';
const {PGlite}=await import(process.env.PGLITE_MODULE||'@electric-sql/pglite');
const db=new PGlite();
const a='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',b='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',c='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const file=async name=>readFile(new URL('../migrations/'+name+'.sql',import.meta.url),'utf8');
await db.exec(`create role anon;create role authenticated;create role service_role bypassrls;create schema auth;create table auth.users(id uuid primary key);create function auth.uid() returns uuid language sql as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;grant usage on schema auth to authenticated,anon;insert into auth.users values('${a}'),('${b}'),('${c}');
create schema storage;create table storage.buckets(id text primary key,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);create table storage.objects(bucket_id text,name text);alter table storage.objects enable row level security;create function storage.foldername(n text) returns text[] language sql as $$select string_to_array(n,'/')$$;grant usage on schema storage to authenticated;grant select,insert on storage.objects to authenticated;grant execute on function storage.foldername(text) to authenticated;
create schema vault;create table vault.decrypted_secrets(name text,decrypted_secret text);`);
await db.exec((await file('001_init_wedding')).replace('create extension if not exists pgcrypto;',''));
for(const name of ['002_private_storage_atomic','003_notifications','005_couple_vouchers','007_little_signs','009_cinema','011_daily_quiz','012_quiz_retry','013_cinema_series_notifications','015_daily_moments'])await db.exec(await file(name));
await db.exec(`insert into public.couple_members(couple_id,user_id,display_name) values('couple','${a}','Faris'),('couple','${b}','Alyssa'),('other','${c}','Autre');`);
async function user(id,sql,args=[],role='authenticated'){await db.exec(`begin;set local role ${role}`);try{await db.query("select set_config('request.jwt.claim.sub',$1,true)",[id]);const r=await db.query(sql,args);await db.exec('commit');return r.rows;}catch(e){await db.exec('rollback');throw e;}}
const q=async(sql,args=[])=>(await db.query(sql,args)).rows;
const list=who=>user(who,'select day::text,mine,theirs,partner_sent from public.list_moments()');
const send=(who,day,photo)=>user(who,'select public.send_moment($1,$2)',[day,photo]);
const upload=async(who,n)=>{const key=`${who}/${String(n).repeat(32)}`;for(const s of ['.jpeg','.thumb.png'])await user(who,"insert into storage.objects values('wedding-photos',$1)",[key+s]);return `storage:wedding-photos/${key}.jpeg`;};
const files=async who=>(await user(who,'select name from storage.objects')).length;
const queue=event=>q('select * from public.wedding_notification_queue where event=$1 order by recipient_id',[event]);
const resolve=async id=>(await q('select public.wedding_resolve_activity($1) v',[id]))[0].v;
try{
 // The draw: one a day from tomorrow to the wedding, within the Paris window.
 const plan=(await q(`select count(*)::int n,min(day)-(now() at time zone 'Europe/Paris')::date first,max(day)::text last,bool_and((opens_at at time zone 'Europe/Paris')::date=day and (opens_at at time zone 'Europe/Paris')::time between '10:00' and '21:00') ok,count(distinct (opens_at at time zone 'Europe/Paris')::time)::int spread from public.couple_moments`))[0];
 if(plan.n){assert.equal(plan.first,1);assert.equal(plan.last,'2027-01-23');assert(plan.ok);if(plan.n>5)assert(plan.spread>1);}
 // From here the days are set relative to now.
 await db.exec(`delete from public.couple_moments;insert into public.couple_moments values('2026-12-28',now()-interval '1 day'),('2026-12-29',now()-interval '1 minute'),('2026-12-30',now()+interval '1 day');`);
 assert.deepEqual((await list(a)).map(r=>r.day),['2026-12-29','2026-12-28']);
 for(const who of [c,''])await assert.rejects(list(who));
 await assert.rejects(user(a,'select * from public.list_moments()',[],'anon'));
 for(const t of ['couple_moments','couple_moment_photos'])await assert.rejects(user(a,`select * from public.${t}`));
 await assert.rejects(user(a,'select public.current_moment()'));
 // Both are called once, at the same minute, and only for the fresh moment.
 await db.query('select public.wedding_dispatch_tick()');await db.query('select public.wedding_dispatch_tick()');
 const calls=await queue('moment');assert.deepEqual(calls.map(r=>[r.recipient_id,r.actor_id,r.activity_key]),[[a,b,'2026-12-29'],[b,a,'2026-12-29']]);
 assert.deepEqual(await resolve(calls[0].id),{id:calls[0].id,entry_id:'2026-12-29',kind:'moment',author_id:b,fields:{}});
 // Faris sends first: Alyssa learns that he did, but sees neither reference nor file.
 const pa=await upload(a,1),pb=await upload(b,2),pb2=await upload(b,3);
 await assert.rejects(send(a,'2026-12-28',pa),/terminé/);await assert.rejects(send(a,'2026-12-30',pa),/terminé/);await assert.rejects(send(a,'2020-01-01',pa),/terminé/);
 for(const p of [null,pb,'https://a.fr/x.jpeg',pa.replace(/1/g,'9')])await assert.rejects(send(a,'2026-12-29',p),/Photo invalide/);
 for(const who of [c,''])await assert.rejects(send(who,'2026-12-29',pa));
 await send(a,'2026-12-29',pa);
 assert.deepEqual((await list(b))[0],{day:'2026-12-29',mine:null,theirs:null,partner_sent:true});
 assert.deepEqual((await list(a))[0],{day:'2026-12-29',mine:pa,theirs:null,partner_sent:false});
 assert.equal(await files(b),4);assert.equal(await files(a),6);
 assert.equal((await queue('moment_ready')).length,0);
 assert.equal(await resolve(calls[0].id),null);assert.notEqual(await resolve(calls[1].id),null);
 // Alyssa answers: revealed to both, and only Faris is told.
 await send(b,'2026-12-29',pb);await send(b,'2026-12-29',pb2);
 assert.deepEqual((await list(b))[0],{day:'2026-12-29',mine:pb,theirs:pa,partner_sent:true});
 assert.equal((await list(a))[0].theirs,pb);assert.equal(await files(b),6);
 const ready=await queue('moment_ready');assert.deepEqual(ready.map(r=>[r.recipient_id,r.actor_id]),[[a,b]]);assert.equal((await resolve(ready[0].id)).kind,'moment');
 // A stale call disappears once the next moment has opened.
 await db.exec(`delete from public.couple_moment_photos;update public.couple_moments set opens_at=now() where day='2026-12-30'`);assert.equal(await resolve(calls[1].id),null);
 // Earlier activities still resolve and queue as before.
 await db.exec(`insert into public.cinema_movies(tmdb_id,metadata,added_by) values(1,'{"title":"Film"}','${a}')`);
 const film=(await queue('cinema_added'))[0];assert.equal((await resolve(film.id)).fields.title,'Film');
 assert.equal((await q('select moment from public.wedding_notification_preferences')).length,0);
 console.log('PASS daily moments: draw, hidden times, sealed references and files, single final photo, notifications, existing activities.');
}finally{await db.close();}
