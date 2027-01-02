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
// Sans 017 : les deux mises à jour sont indépendantes. Relançable.
const sql=await file('018_word_game');await db.exec(sql);await db.exec(sql);
await db.exec(`insert into public.couple_members(couple_id,user_id,display_name) values('couple','${a}','Faris'),('couple','${b}','Alyssa'),('other','${c}','Autre');`);
async function user(id,text,args=[],role='authenticated'){await db.exec(`begin;set local role ${role}`);try{await db.query("select set_config('request.jwt.claim.sub',$1,true)",[id]);const r=await db.query(text,args);await db.exec('commit');return r.rows;}catch(e){await db.exec('rollback');throw e;}}
const rpc=async(who,name,...args)=>(await user(who,`select public.${name}(${args.map((_,i)=>'$'+(i+1)).join(',')}) v`,args))[0].v;
const q=async(text,args=[])=>(await db.query(text,args)).rows;
const queue=event=>q('select * from public.wedding_notification_queue where event=$1 order by created_at',[event]);
const resolve=async id=>(await q('select public.wedding_resolve_activity($1) v',[id]))[0].v;
let n=0;const id=()=>`00000000-0000-4000-8000-${String(++n).padStart(12,'0')}`;
const create=(who,word,hint=null,key=id())=>rpc(who,'word_game_create',key,word,hint);
const guess=(who,game,letter)=>rpc(who,'word_game_guess',game,letter);
const play=async(who,game,letters)=>{let v;for(const l of letters)v=await guess(who,game,l);return v;};
const secret=(v,word)=>assert(!JSON.stringify(v).toLowerCase().includes(word.toLowerCase()),JSON.stringify(v));
try{
 // Écrire : l'auteur voit son mot, l'autre ne reçoit que les cases.
 const one=id();let g=await create(a,"  L’été  à Saint-Malo ! ",' La mer ',one);
 assert.equal(g.word,'L’été à Saint-Malo !');assert.equal(g.hint,'La mer');assert.equal(g.mine,true);assert.equal(g.guesser,'Alyssa');
 let v=await rpc(b,'word_game_get',one);
 assert.equal(v.word,null);assert.equal(v.mine,false);secret(v,'été');secret(v,'malo');
 assert.deepEqual(v.cells,[null,'’',null,null,null,' ',null,' ',null,null,null,null,null,'-',null,null,null,null,' ','!']);
 // Même demande renvoyée : rien en double. Un deuxième mot attend son tour.
 assert.equal((await create(a,'autre',null,one)).word,'L’été à Saint-Malo !');
 await assert.rejects(create(a,'Deuxième'),/attend encore/);
 assert.equal((await queue('word_game')).length,1);
 // Aucun accès direct ni aux fonctions internes, ni pour une personne extérieure.
 for(const who of [a,b])await assert.rejects(user(who,'select * from public.word_games'),/permission/);
 await assert.rejects(user(b,"update public.word_games set status='won'"),/permission/);
 await assert.rejects(rpc(b,'word_game_view',one),/permission/);await assert.rejects(rpc(b,'word_game_fold','x'),/permission/);
 for(const who of [c,'']){await assert.rejects(rpc(who,'word_game_get',one),/refusé/);await assert.rejects(rpc(who,'word_game_list'),/refusé/);await assert.rejects(guess(who,one,'E'),/refusé/);await assert.rejects(create(who,'mot'),/refusé/);}
 await assert.rejects(user(a,'select public.word_game_list()',[],'anon'),/permission/);
 await assert.rejects(guess(a,one,'E'),/n’existe plus/); // l'auteur ne joue pas son propre mot
 // La notification désigne la partie, jamais le mot ni l'indice.
 const invite=(await queue('word_game'))[0];assert.deepEqual([invite.actor_id,invite.recipient_id],[a,b]);
 const job=await resolve(invite.id);assert.deepEqual(job,{id:invite.id,entry_id:one,kind:'word_game',author_id:a,fields:{}});
 // Accents : E, é ou É ouvrent les mêmes cases. Répéter une lettre ne coûte rien.
 v=await guess(b,one,'é');assert.equal(v.letters,'E');assert.equal(v.cells[2],'é');assert.equal(v.cells[4],'é');assert.equal(v.mistakes,0);
 v=await guess(b,one,'E');assert.equal(v.letters,'E');
 assert.equal(await resolve(invite.id),null); // déjà commencé : plus d'invitation
 v=await guess(b,one,'z');assert.equal(v.mistakes,1);v=await guess(b,one,'Z');assert.equal(v.mistakes,1);
 for(const bad of ['','EA','1','-','ж',null])await assert.rejects(guess(b,one,bad),/seule lettre/);
 // Reprise : tout est retrouvé à la réouverture, et l'auteur suit l'avancée.
 v=await rpc(b,'word_game_get',one);assert.equal(v.letters,'EZ');assert.equal(v.mistakes,1);assert.equal(v.word,null);secret(v,'malo');
 assert.equal((await rpc(b,'word_game_list'))[0].word,null);assert.equal((await rpc(a,'word_game_get',one)).letters,'EZ');
 // Victoire : tout se dévoile, l'auteur est prévenu une seule fois.
 v=await play(b,one,'LTASINMO');assert.equal(v.status,'won');assert.equal(v.word,'L’été à Saint-Malo !');assert(!v.cells.includes(null));assert(v.finished_at);
 assert.equal((await guess(b,one,'X')).letters,v.letters);
 let done=await queue('word_game_done');assert.deepEqual(done.map(r=>[r.actor_id,r.recipient_id]),[[b,a]]);assert.deepEqual((await resolve(done[0].id)).fields,{won:true});
 // Chacun son tour, et même en même temps. Défaite au septième pétale, pas avant.
 const two=id();await create(b,'Cœur',null,two);await create(a,'Habibi');
 v=await rpc(a,'word_game_get',two);assert.equal(v.cells.length,5);
 v=await play(a,two,'OEZXWVKJ');assert.equal(v.mistakes,6);assert.equal(v.status,'playing');assert.deepEqual(v.cells,[null,'o','e',null,null]);
 v=await guess(a,two,'Q');assert.equal(v.status,'lost');assert.equal(v.mistakes,7);assert.equal(v.word,'Cœur');
 done=await queue('word_game_done');assert.equal(done.length,2);assert.deepEqual((await resolve(done[1].id)).fields,{won:false});
 const three=id();await create(b,'ÇA ÏÜÑ ÿ',null,three);v=await play(a,three,'CAIUNY');assert.equal(v.status,'won');assert.equal(v.mistakes,0);
 // Accents décomposés (copier-coller) et tirets longs.
 const four=id();v=await create(b,'e\u0301te\u0301 — la\u0300',null,four);assert.equal(v.word,'été - là');
 // Partie en cours en premier.
 const all=await rpc(a,'word_game_list');assert.equal(all.length,5);assert.deepEqual(all.map(x=>x.status==='playing'),[true,true,false,false,false]);
 // Mots refusés, avec une explication.
 await play(a,four,'ETLA');
 for(const [word,why] of [['a',/deux lettres/],['12 !',/deux lettres/],['',/deux lettres/],[null,/deux lettres/],['❤️ toi',/seulement/],['حبيبي',/seulement/],['x'.repeat(41),/40/]])await assert.rejects(create(b,word),why);
 await assert.rejects(create(b,'mot','i'.repeat(81)),/80/);
 // Les autres activités se résolvent toujours.
 await db.exec(`insert into public.cinema_movies(tmdb_id,metadata,added_by) values(1,'{"title":"Film"}','${a}')`);
 assert.equal((await resolve((await queue('cinema_added'))[0].id)).fields.title,'Film');
 await db.exec(`insert into public.couple_moments values('2026-12-01',now()) on conflict do nothing;delete from public.couple_moments where day<>'2026-12-01';`);
 await db.query('select public.wedding_dispatch_tick()');assert.equal((await resolve((await queue('moment'))[0].id)).kind,'moment');
 await db.exec(sql);assert.equal((await rpc(a,'word_game_list')).length,5); // relancer conserve les parties
 console.log('PASS mot mystère : secret, accents, erreurs, victoire, défaite, reprise, tours, accès, notifications, relance.');
}finally{await db.close();}
