import {readFile} from 'node:fs/promises';
import assert from 'node:assert/strict';
const {PGlite}=await import(process.env.PGLITE_MODULE||'@electric-sql/pglite');
const db=new PGlite();
const a='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',b='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',c='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
await db.exec(`create role anon;create role authenticated;create role service_role bypassrls;create schema auth;create schema storage;create table storage.objects(bucket_id text,name text);create table auth.users(id uuid primary key);create function auth.uid() returns uuid language sql as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;grant usage on schema auth to authenticated,anon;insert into auth.users values('${a}'),('${b}'),('${c}');`);
const file=async name=>readFile(new URL('../migrations/'+name,import.meta.url),'utf8');
await db.exec((await file('001_init_wedding.sql')).replace('create extension if not exists pgcrypto;',''));
const sql=await file('002_private_storage_atomic.sql');await db.exec(sql.slice(sql.indexOf('create or replace function public.is_wedding_member()'),sql.indexOf('insert into storage.buckets')));
// Neither 014 nor 015 is applied: this migration must not depend on them.
await db.exec(await file('016_home_photos.sql'));
await db.exec(`insert into public.couple_members(couple_id,user_id,display_name) values('couple','${a}','Faris'),('couple','${b}','Alyssa'),('other','${c}','X');`);
async function user(id,sql,args=[],role='authenticated'){await db.exec(`begin;set local role ${role}`);try{await db.query("select set_config('request.jwt.claim.sub',$1,true)",[id]);const r=await db.query(sql,args);await db.exec('commit');return r.rows;}catch(e){await db.exec('rollback');throw e;}}
const photo=(who,n)=>`${who}/${String(n).repeat(32)}.jpeg`,ref=name=>'storage:wedding-photos/'+name;
const set=(who,spot,value,role)=>user(who,'select public.set_home_photo($1,$2)',[spot,value],role);
const list=who=>user(who,'select spot,photo from public.home_photos order by spot');
try{
 for(const name of [photo(a,1),photo(b,2),photo(c,3)])await db.query("insert into storage.objects values('wedding-photos',$1)",[name]);
 await set(a,'hero',ref(photo(a,1)));await set(b,'bottom',ref(photo(b,2)));
 const both=[{spot:'bottom',photo:ref(photo(b,2))},{spot:'hero',photo:ref(photo(a,1))}];
 assert.deepEqual(await list(a),both);assert.deepEqual(await list(b),both);
 assert.deepEqual(await list(c),[]);assert.deepEqual(await list(''),[]);
 await assert.rejects(user(a,'select * from public.home_photos',[],'anon'));
 await assert.rejects(set(c,'hero',ref(photo(c,3))));await assert.rejects(set('','hero',null));await assert.rejects(set(a,'hero',null,'anon'));
 for(const [spot,value] of [['side',ref(photo(a,1))],[null,null],['hero',ref(photo(b,2))],['hero',ref(photo(a,9))],['hero','https://a.fr/x.jpeg']])await assert.rejects(set(a,spot,value),JSON.stringify([spot,value]));
 await assert.rejects(user(a,'delete from public.home_photos'));await assert.rejects(user(a,"update public.home_photos set photo='x'"));
 await set(b,'hero',ref(photo(b,2)));assert.equal((await list(a))[1].photo,ref(photo(b,2)));
 await set(a,'hero',null);assert.deepEqual((await list(b)).map(r=>r.spot),['bottom']);
 console.log('PASS home photos: shared by the couple, outsiders blocked, validation, replace and reset.');
}finally{await db.close();}
