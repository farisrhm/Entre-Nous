import {readFile} from 'node:fs/promises';
import assert from 'node:assert/strict';
const {PGlite}=await import(process.env.PGLITE_MODULE||'@electric-sql/pglite');
const db=new PGlite();
const a='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',b='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',c='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
await db.exec(`create role anon;create role authenticated;create role service_role bypassrls;create schema auth;create table auth.users(id uuid primary key);create function auth.uid() returns uuid language sql as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;grant usage on schema auth to authenticated,anon;insert into auth.users values('${a}'),('${b}'),('${c}');`);
const file=async name=>readFile(new URL('../migrations/'+name,import.meta.url),'utf8');
await db.exec((await file('001_init_wedding.sql')).replace('create extension if not exists pgcrypto;',''));
const sql=await file('002_private_storage_atomic.sql');await db.exec(sql.slice(sql.indexOf('create or replace function public.is_wedding_member()'),sql.indexOf('insert into storage.buckets')));
// A controllable clock makes the Paris-midnight boundary testable on any date.
const migration=await file('014_calendar_surprises.sql');assert(migration.includes('or now()>='));
await db.exec("create function public.test_now() returns timestamptz language sql stable as $$select current_setting('test.now')::timestamptz$$;");
await db.exec(migration.replace('or now()>=','or public.test_now()>='));
await db.exec(`insert into public.couple_members(couple_id,user_id,display_name) values('couple','${a}','Faris'),('couple','${b}','Alyssa'),('other','${c}','Faris');`);
let clock='2026-12-28T22:59:59Z';
async function user(id,sql,args=[],role='authenticated'){await db.exec(`begin;set local role ${role}`);try{await db.query("select set_config('request.jwt.claim.sub',$1,true),set_config('test.now',$2,true)",[id,clock]);const r=await db.query(sql,args);await db.exec('commit');return r.rows;}catch(e){await db.exec('rollback');throw e;}}
const save=(who,day,v={})=>{const s={title:'Titre',message:'Un mot',link:null,label:null,photo:null,...v};return user(who,'select public.save_calendar_surprise($1,$2,$3,$4,$5,$6)',[day,s.title,s.message,s.link,s.label,s.photo]);};
const days=async who=>(await user(who,'select day from public.calendar_surprises order by day')).map(r=>r.day);
try{
 const photo=`storage:wedding-photos/${a}/${'0'.repeat(32)}.jpeg`;
 for(const day of [1,4,5,30])await save(a,day,{link:'https://j-29.netlify.app/?a=1',label:'Ouvrir',photo});
 assert.deepEqual(await days(a),[1,4,5,30]);
 assert.deepEqual(await days(b),[1,4]);
 clock='2026-12-28T23:00:00Z';assert.deepEqual(await days(b),[1,4,5]);
 clock='2027-01-22T22:59:59Z';assert.deepEqual(await days(b),[1,4,5]);
 clock='2027-01-22T23:00:00Z';assert.deepEqual(await days(b),[1,4,5,30]);
 assert.deepEqual(await days(c),[]);assert.deepEqual(await days(''),[]);
 await assert.rejects(user(a,'select * from public.calendar_surprises',[],'anon'));
 for(const who of [b,c,'']){await assert.rejects(save(who,6));await assert.rejects(user(who,'select public.reset_calendar_surprise(1)'));}
 await assert.rejects(user(a,"update public.calendar_surprises set title='x'"));await assert.rejects(user(a,'delete from public.calendar_surprises'));
 await save(a,4,{title:'  Nouveau  '});
 assert.deepEqual(await user(b,'select title,link,photo from public.calendar_surprises where day=4'),[{title:'Nouveau',link:null,photo:null}]);
 for(const [day,v] of [[0],[31],[6,{title:' '}],[6,{title:null}],[6,{message:''}],[6,{message:'x'.repeat(4001)}],[6,{link:'http://a.fr'}],[6,{link:'javascript:alert(1)'}],[6,{link:'https://u:p@a.fr'}],[6,{label:' '}],[6,{photo:'https://a.fr/x.jpeg'}],[6,{photo:photo.replace(a,b)}]])await assert.rejects(save(a,day,v),JSON.stringify([day,v]));
 await user(a,'select public.reset_calendar_surprise(4)');assert.deepEqual(await days(b),[1,5,30]);
 console.log('PASS calendar surprises: author-only writes, locked envelopes hidden until Paris midnight, RLS, validation, replace and reset.');
}finally{await db.close();}
