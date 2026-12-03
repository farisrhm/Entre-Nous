import {readFile} from 'node:fs/promises';
import assert from 'node:assert/strict';
const {PGlite}=await import(process.env.PGLITE_MODULE||'@electric-sql/pglite');
const db=new PGlite();
const a='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',b='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',c='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
await db.exec(`create role anon;create role authenticated;create role service_role bypassrls;create schema auth;create table auth.users(id uuid primary key);create function auth.uid() returns uuid language sql as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;grant usage on schema auth to authenticated,anon;insert into auth.users values('${a}'),('${b}'),('${c}');`);
for(const name of ['001_init_wedding.sql','003_notifications.sql','005_couple_vouchers.sql'])await db.exec((await readFile(new URL('../migrations/'+name,import.meta.url),'utf8')).replace('create extension if not exists pgcrypto;',''));
const sql=await readFile(new URL('../migrations/002_private_storage_atomic.sql',import.meta.url),'utf8');await db.exec(sql.slice(sql.indexOf('create or replace function public.is_wedding_member()'),sql.indexOf('insert into storage.buckets')));
await db.exec(await readFile(new URL('../migrations/007_little_signs.sql',import.meta.url),'utf8'));
await db.exec(`insert into public.couple_members(couple_id,user_id,display_name) values('couple','${a}','Faris'),('couple','${b}','Alyssa'),('other','${c}','Other');`);
async function user(id,sql,args=[]){await db.exec('begin;set local role authenticated');try{await db.query("select set_config('request.jwt.claim.sub',$1,true)",[id]);const r=await db.query(sql,args);await db.exec('commit');return r.rows;}catch(e){await db.exec('rollback');throw e;}}
const g={version:1,strokes:[[[.1,.2,0],[.2,.3,120]],[[.8,.7,2300],[.9,.8,2800]]]};
const other={version:1,strokes:[[[.5,.5,0],[.3,.5,500]]]};
const send=(who,id,gesture=g,reply=false)=>user(who,'select public.send_little_sign($1,$2,$3)',[id,gesture,reply]);
try{
 const id=crypto.randomUUID();await send(a,id);await send(a,id);
 assert.equal((await user(b,'select * from public.little_signs')).length,1);
 assert.equal((await user(c,'select * from public.little_signs')).length,0);
 await assert.rejects(send(c,crypto.randomUUID()));await assert.rejects(send('',crypto.randomUUID()));
 await assert.rejects(send(b,id));await assert.rejects(send(a,id,other));await assert.rejects(send(a,id,other,true));
 await send(b,id,other,true);await send(b,id,other,true);await assert.rejects(send(b,id,g,true));
 const s=(await user(a,'select * from public.little_signs'))[0];assert.deepEqual(s.gesture,g);assert.deepEqual(s.reply,other);
 assert.deepEqual((await db.query('select event,recipient_id from public.wedding_notification_queue order by event')).rows,[{event:'sign',recipient_id:b},{event:'sign_reply',recipient_id:a}]);
 await user(a,'select public.favorite_little_sign($1,true)',[id]);await user(a,'select public.favorite_little_sign($1,true)',[id]);
 assert.equal((await user(a,'select * from public.little_sign_favorites')).length,1);assert.equal((await user(b,'select * from public.little_sign_favorites')).length,0);
 await assert.rejects(user(c,'select public.favorite_little_sign($1,true)',[id]));
 await assert.rejects(user(a,"update public.little_signs set reply='{}'"));await assert.rejects(user(b,'delete from public.little_signs'));await assert.rejects(user(a,'select * from public.wedding_notification_queue'));
 await send(b,crypto.randomUUID());
 for(const bad of [{strokes:g.strokes},{version:1,strokes:[]},{version:1,strokes:[[]]},{version:1,strokes:[[[2,0,0]]]},{version:1,strokes:[[[0,0,2]]]},{version:1,strokes:[[[0,0,0],[0,0,120001]]]},{version:1,strokes:[[[0,0,0],[0,0,12.5]]]},{version:1,strokes:[[[0,0,0],[0,0,20],[0,0,10]]]},{version:1,strokes:[Array.from({length:6001},()=>[0,0,0])]}])await assert.rejects(send(a,crypto.randomUUID(),bad));
 console.log('PASS signs: two-way exchange, immutable ownership, RLS, favorites isolation, idempotent retries, temporal validation and exactly-once outbox.');
}finally{await db.close();}
