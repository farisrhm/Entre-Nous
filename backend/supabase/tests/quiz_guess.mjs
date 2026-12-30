import {readFile} from 'node:fs/promises';import assert from 'node:assert/strict';
const {PGlite}=await import(process.env.PGLITE_MODULE||'@electric-sql/pglite');const db=new PGlite();
const a='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',b='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',c='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const read=name=>readFile(new URL('../migrations/'+name+'.sql',import.meta.url),'utf8');
await db.exec(`create role anon;create role authenticated;create role service_role bypassrls;create schema auth;create table auth.users(id uuid primary key);create function auth.uid() returns uuid language sql as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;grant usage on schema auth to authenticated,anon;insert into auth.users values('${a}'),('${b}'),('${c}');`);
await db.exec((await read('001_init_wedding')).replace('create extension if not exists pgcrypto;',''));
const member=await read('002_private_storage_atomic');await db.exec(member.slice(member.indexOf('create or replace function public.is_wedding_member()'),member.indexOf('insert into storage.buckets')));
for(const m of ['003_notifications','005_couple_vouchers','007_little_signs','009_cinema','011_daily_quiz','012_quiz_retry','013_cinema_series_notifications'])await db.exec(await read(m));
await db.exec(`insert into public.couple_members(couple_id,user_id,display_name) values('couple','${a}','Faris'),('couple','${b}','Alyssa');`);
async function rpc(who,name,args=[]){await db.exec('begin;set local role authenticated');try{await db.query("select set_config('request.jwt.claim.sub',$1,true)",[who]);const r=await db.query(`select public.${name}(${args.map((_,i)=>'$'+(i+1)).join(',')}) as value`,args);await db.exec('commit');return r.rows[0].value;}catch(e){await db.exec('rollback');throw e;}}
try{
 // Avant : quelques jours d'ancien quiz, dont hier terminé à deux et aujourd'hui simplement ouvert.
 await db.exec("update public.daily_quiz_settings set starts_on=(now() at time zone 'Europe/Paris')::date-3");
 const old=await rpc(a,'daily_quiz_get');const day=old.day;assert.match(old.quiz_id,/^v1-/);
 const shift=n=>new Date(Date.parse(day)+n*864e5).toISOString().slice(0,10);
 await rpc(a,'daily_quiz_save',[shift(-1),'[0,1,2,3,0]',0,true]);await rpc(b,'daily_quiz_save',[shift(-1),'[0,1,2,3,1]',0,true]);
 const sql=await read('017_quiz_guess');await db.exec(sql);await db.exec(sql); // relançable
 const seed=JSON.parse(await readFile(new URL('../seeds/daily_quizzes_v2.json',import.meta.url),'utf8'));
 assert.equal(seed.length,60);assert.equal((await db.query('select count(*)::int n from public.daily_quiz_catalog where edition=2')).rows[0].n,60);
 // Même question, deux points de vue ; rien ne fuit avant la fin.
 const qa=await rpc(a,'daily_quiz_get'),qb=await rpc(b,'daily_quiz_get');
 assert.equal(qa.quiz_id,'v2-01');assert.equal(qa.score,null);assert.equal(qa.points,null);
 for(let i=0;i<4;i++){const s=seed[0].questions[i],mine=s.subject===0;assert.equal(qa.questions[i].subject,mine?a:b);
  assert.equal((mine?qa:qb).questions[i].prompt,s.prompt);assert.match((mine?qb:qa).questions[i].prompt,mine?/Faris|L’autre/:/Alyssa|L’autre/);assert.equal(qa.questions[i].guess,undefined);}
 assert.deepEqual(qa.questions[4].options.slice(0,2),['Faris','Alyssa']);
 await rpc(a,'daily_quiz_save',[day,'[0,1,2,3,0]',0,true]);
 const waiting=await rpc(b,'daily_quiz_get');assert.equal(waiting.participants.find(p=>p.id===a).answers,null);assert.equal(waiting.points,null);assert.equal(waiting.duel.guesses,0);
 const done=await rpc(b,'daily_quiz_save',[day,'[0,1,0,0,0]',0,true]);
 assert.deepEqual(done.points,[true,true,false,false,true]);assert.equal(done.score,3);
 const now=await rpc(a,'daily_quiz_get');
 // Questions 1 et 3 sur Faris (Alyssa devine), 2 et 4 sur Alyssa (Faris devine).
 assert.deepEqual(now.duel.points,{[a]:1,[b]:1});assert.equal(now.duel.guesses,4);assert.equal(now.duel.streak,2);
 // Les anciens jours restent intacts, sans score.
 const yesterday=await rpc(a,'daily_quiz_get',[shift(-1)]);assert.match(yesterday.quiz_id,/^v1-/);assert.equal(yesterday.revealed,true);assert.equal(yesterday.score,null);
 const history=await rpc(a,'daily_quiz_history',[0]);assert.equal(history.days[0].score,3);assert.equal(history.days[0].questions,undefined);assert.equal(history.days.length,4);
 // Un quiz commencé n'est pas remplacé si on relance le script.
 await db.exec(sql);assert.equal((await rpc(a,'daily_quiz_get')).score,3);
 // Tous les quiz s'affichent des deux côtés, sans repère oublié.
 await db.exec('delete from public.daily_quiz_answers;delete from public.daily_quiz_days');
 await db.exec("update public.daily_quiz_settings set starts_on=(now() at time zone 'Europe/Paris')::date-61,v2_from=(now() at time zone 'Europe/Paris')::date-61");
 const ids=[];for(let i=-61;i<=0;i++)for(const who of[a,b]){const q=await rpc(who,'daily_quiz_get',[shift(i)]);if(who===a)ids.push(q.quiz_id);assert.equal(q.questions.length,5);for(const text of q.questions.flatMap(x=>[x.prompt,...x.options]))assert(!/[{}]|\b(de|que) Alyssa|\b(d|qu)’Faris/.test(text),text);assert(q.questions.every(x=>x.correct===undefined&&x.explanation===undefined));}
 assert.equal(new Set(ids.slice(0,60)).size,60);assert.equal(ids[60],ids[0]);
 // Culture : un point si l'un des deux trouve.
 const t=seed[2].questions[4];assert.equal(t.kind,'trivia');const wrong=(t.correct+1)%4;
 await rpc(a,'daily_quiz_save',[shift(-59),`[0,0,0,0,${t.correct}]`,0,true]);const r=await rpc(b,'daily_quiz_save',[shift(-59),`[1,1,1,1,${wrong}]`,0,true]);
 assert.deepEqual(r.points,[false,false,false,false,true]);assert.equal(r.questions[4].correct,t.correct);assert.equal((await rpc(a,'daily_quiz_get')).duel.streak,0);
 await assert.rejects(rpc(c,'daily_quiz_get'));await assert.rejects(rpc(a,'daily_quiz_duel'));
 console.log('PASS: quiz v2, deux points de vue, secret, score, duel, série, historique, relance sans danger.');
}finally{await db.close();}
