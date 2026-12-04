import {readFile} from 'node:fs/promises';
import assert from 'node:assert/strict';
const {PGlite}=await import(process.env.PGLITE_MODULE||'@electric-sql/pglite');const db=new PGlite();
const a='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',b='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',c='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
await db.exec(`create role anon;create role authenticated;create role service_role bypassrls;create schema auth;create table auth.users(id uuid primary key);create function auth.uid() returns uuid language sql as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;grant usage on schema auth to authenticated,anon;insert into auth.users values('${a}'),('${b}'),('${c}');`);
await db.exec((await readFile(new URL('../migrations/001_init_wedding.sql',import.meta.url),'utf8')).replace('create extension if not exists pgcrypto;',''));
const sql=await readFile(new URL('../migrations/002_private_storage_atomic.sql',import.meta.url),'utf8');await db.exec(sql.slice(sql.indexOf('create or replace function public.is_wedding_member()'),sql.indexOf('insert into storage.buckets')));
await db.exec(await readFile(new URL('../migrations/008_memory_comments.sql',import.meta.url),'utf8'));
await db.exec(`insert into public.couple_members(couple_id,user_id,display_name) values('couple','${a}','Faris'),('couple','${b}','Alyssa');insert into public.wedding_entries(key,entry_id,kind,author_id,fields) values('memory:m','m','memory','${a}','{}'),('letter:l','l','letter','${a}','{}');`);
async function user(id,sql,args=[]){await db.exec('begin;set local role authenticated');try{await db.query("select set_config('request.jwt.claim.sub',$1,true)",[id]);const r=await db.query(sql,args);await db.exec('commit');return r.rows;}catch(e){await db.exec('rollback');throw e;}}
const save=(who,id,body='Un beau souvenir',version=0,memory='m')=>user(who,'select public.save_memory_comment($1,$2,$3,$4)',[id,memory,body,version]);
const remove=(who,id,version=1)=>user(who,'select public.delete_memory_comment($1,$2,$3)',[id,'m',version]);
try{
 const id=crypto.randomUUID(),id2=crypto.randomUUID();await save(a,id);await save(a,id);await save(b,id2,'Moi aussi');assert.equal((await user(a,'select * from public.memory_comments')).length,2);assert.equal((await user(b,'select * from public.memory_comments')).length,2);assert.equal((await user(c,'select * from public.memory_comments')).length,0);
 await assert.rejects(save(c,crypto.randomUUID()));await assert.rejects(save('',crypto.randomUUID()));await assert.rejects(save(b,id,'Intrusion',1));await assert.rejects(remove(b,id));
 await save(a,id,'Mes nouveaux mots',1);await save(a,id,'Mes nouveaux mots',1);await assert.rejects(save(a,id,'Modification périmée',1));await assert.rejects(remove(a,id,1));
 const edited=(await user(b,'select * from public.memory_comments where id=$1',[id]))[0];assert.equal(edited.version,2);assert.equal(edited.body,'Mes nouveaux mots');
 await assert.rejects(save(a,crypto.randomUUID(),'   '));await assert.rejects(save(a,crypto.randomUUID(),'\n\t'));await assert.rejects(save(a,crypto.randomUUID(),'x'.repeat(2001)));await assert.rejects(save(a,crypto.randomUUID(),'Texte',0,'l'));await assert.rejects(save(a,crypto.randomUUID(),'Texte',0,'missing'));
 await assert.rejects(user(a,"update public.memory_comments set body='Nope'"));await assert.rejects(user(a,'delete from public.memory_comments'));
 await remove(a,id,2);await remove(a,id,2);await assert.rejects(save(a,id,'Ressuscité',2));
 await db.exec("delete from public.wedding_entries where key='memory:m'");assert.equal((await db.query('select * from public.memory_comments')).rows.length,0);
 console.log('PASS: shared thread, own-only edits/deletes, RLS, retry idempotency, stale-version conflicts, validation and cascade deletion.');
}finally{await db.close();}
