import {readFile} from 'node:fs/promises';import assert from 'node:assert/strict';
const {PGlite}=await import(process.env.PGLITE_MODULE||'@electric-sql/pglite');const db=new PGlite();
const a='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',b='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',c='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
await db.exec(`create role anon;create role authenticated;create role service_role bypassrls;create schema auth;create table auth.users(id uuid primary key);create function auth.uid() returns uuid language sql as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;grant usage on schema auth to authenticated,anon;insert into auth.users values('${a}'),('${b}'),('${c}');`);
await db.exec((await readFile(new URL('../migrations/001_init_wedding.sql',import.meta.url),'utf8')).replace('create extension if not exists pgcrypto;',''));
const sql=await readFile(new URL('../migrations/002_private_storage_atomic.sql',import.meta.url),'utf8');await db.exec(sql.slice(sql.indexOf('create or replace function public.is_wedding_member()'),sql.indexOf('insert into storage.buckets')));
for (const migration of ['003_notifications','005_couple_vouchers','007_little_signs']) await db.exec(await readFile(new URL('../migrations/'+migration+'.sql',import.meta.url),'utf8'));
await db.exec(await readFile(new URL('../migrations/009_cinema.sql',import.meta.url),'utf8'));await db.exec(await readFile(new URL('../migrations/011_daily_quiz.sql',import.meta.url),'utf8'));await db.exec(await readFile(new URL('../migrations/012_quiz_retry.sql',import.meta.url),'utf8'));
await db.exec(await readFile(new URL('../migrations/013_cinema_series_notifications.sql',import.meta.url),'utf8'));
await db.exec(`insert into public.couple_members(couple_id,user_id,display_name) values('couple','${a}','Faris'),('couple','${b}','Alyssa');insert into public.cinema_movies(tmdb_id,metadata,added_by) values(1,'{}','${a}'),(2,'{}','${b}');`);
async function user(id,sql,args=[]){await db.exec('begin;set local role authenticated');try{await db.query("select set_config('request.jwt.claim.sub',$1,true)",[id]);const r=await db.query(sql,args);await db.exec('commit');return r.rows;}catch(e){await db.exec('rollback');throw e;}}
const rpc=async(who,name,args=[])=>{const r=await user(who,`select public.${name}(${args.map((_,i)=>'$'+(i+1)).join(',')}) as value`,args);return r[0].value;};
try{
 assert.equal((await user(c,'select * from public.cinema_movies')).length,0);await assert.rejects(rpc(c,'cinema_watch',[1,true]));await assert.rejects(user(a,"insert into public.cinema_movies values(3,'{}',null)"));
 const rid=crypto.randomUUID();assert.equal(await rpc(a,'cinema_start_round',[rid,[1,2]]),rid);assert.equal(await rpc(b,'cinema_start_round',[crypto.randomUUID(),[2]]),rid);
 await rpc(a,'cinema_vote',[rid,1,true]);await rpc(a,'cinema_vote',[rid,1,true]);await rpc(b,'cinema_vote',[rid,1,true]);await rpc(b,'cinema_vote',[rid,1,true]);
 assert.equal((await user(a,'select status from public.cinema_rounds'))[0].status,'matched');await assert.rejects(rpc(a,'cinema_vote',[rid,2,true]));
 await assert.rejects(rpc(a,'cinema_review',[1,5,'Super']));await rpc(a,'cinema_watch',[1,true]);await rpc(a,'cinema_review',[1,5,'Super']);await rpc(b,'cinema_review',[1,3,'Bien']);await rpc(a,'cinema_review',[1,4,'Modifié']);
 assert.equal((await user(b,'select rating from public.cinema_reviews where user_id=$1',[b]))[0].rating,3);await assert.rejects(rpc(a,'cinema_review',[1,6,'Non']));await assert.rejects(user(a,'update public.cinema_reviews set rating=1'));
 const second=await rpc(a,'cinema_start_round',[crypto.randomUUID(),[1,2]]);assert.deepEqual((await user(a,'select movie_ids from public.cinema_rounds where id=$1',[second]))[0].movie_ids,[2]);await rpc(a,'cinema_vote',[second,2,false]);await rpc(b,'cinema_vote',[second,2,false]);assert.equal((await user(a,'select status from public.cinema_rounds where id=$1',[second]))[0].status,'closed');
 const catalogue=JSON.parse(await readFile(new URL('../seeds/daily_quizzes_v1.json',import.meta.url),'utf8'));assert.equal(catalogue.length,20);assert.equal(catalogue.flatMap(q=>q.questions).length,100);for(const q of catalogue.flatMap(q=>q.questions)){assert.equal(q.options.length,4);assert.equal(new Set(q.options).size,4);if(q.kind==='preference')assert.equal(q.correct,undefined);else assert(q.correct>=0&&q.correct<4&&q.explanation);}
 await assert.rejects(rpc(c,'daily_quiz_get'));await assert.rejects(user(a,'select * from public.daily_quiz_answers'));await assert.rejects(user(a,'select * from public.daily_quiz_catalog'));
 let quiz=await rpc(a,'daily_quiz_get');const day=quiz.day;assert.equal(quiz.revealed,false);assert.equal(quiz.participants.find(p=>p.id===b).answers,null);
 await assert.rejects(rpc(a,'daily_quiz_get',['2999-01-01']));await assert.rejects(rpc(a,'daily_quiz_save',[day,'[0,1,null,2,3]',0,true]));await assert.rejects(rpc(a,'daily_quiz_save',[day,'[0,1,7,2,3]',0,false]));
 quiz=await rpc(a,'daily_quiz_save',[day,'[0,1,null,null,null]',0,false]);assert.equal(quiz.version,1);await rpc(a,'daily_quiz_save',[day,'[0,1,null,null,null]',0,false]);await assert.rejects(rpc(a,'daily_quiz_save',[day,'[1,1,null,null,null]',0,false]));
 const hidden=await rpc(b,'daily_quiz_get',[day]);assert.equal(hidden.participants.find(p=>p.id===a).progress,2);assert.equal(hidden.participants.find(p=>p.id===a).answers,null);
 quiz=await rpc(a,'daily_quiz_save',[day,'[0,1,2,3,0]',1,true]);assert.equal(quiz.submitted,true);await rpc(a,'daily_quiz_save',[day,'[0,1,2,3,0]',1,true]);await assert.rejects(rpc(a,'daily_quiz_save',[day,'[1,1,2,3,0]',2,true]));
 await rpc(b,'daily_quiz_save',[day,'[1,2,3,0,1]',0,false]);quiz=await rpc(b,'daily_quiz_save',[day,'[1,2,3,0,1]',0,true]);assert.equal(quiz.revealed,true);assert.deepEqual(quiz.participants.find(p=>p.id===a).answers,[0,1,2,3,0]);
 // Freeze deterministic older history around the Paris day; trivia key is hidden until BOTH finish.
 await db.exec("update public.daily_quiz_settings set starts_on=(now() at time zone 'Europe/Paris')::date-25");
 const triviaDay=(await db.query("select ((now() at time zone 'Europe/Paris')::date-20)::text as day")).rows[0].day;
 let trivia=await rpc(a,'daily_quiz_get',[triviaDay]);assert(trivia.questions.every(q=>q.kind==='trivia'&&q.correct===undefined));
 await rpc(a,'daily_quiz_save',[triviaDay,'[1,3,1,2,3]',0,true]);trivia=await rpc(b,'daily_quiz_get',[triviaDay]);assert(trivia.questions.every(q=>q.correct===undefined));
 trivia=await rpc(b,'daily_quiz_save',[triviaDay,'[0,0,0,0,0]',0,true]);assert(trivia.questions.every(q=>Number.isInteger(q.correct)&&q.explanation));
 const history=await rpc(a,'daily_quiz_history',[0]);assert.equal(history.days.length,20);assert.equal(history.has_more,true);assert.equal((await rpc(a,'daily_quiz_history',[1])).days.length,6);
 // The transactional outbox emits only real transitions, never retries.
 const queue=async(event)=> (await db.query('select * from public.wedding_notification_queue where event=$1',[event])).rows;
 assert.equal((await queue('cinema_added')).length,2);
 assert.equal((await queue('cinema_invite')).length,2);
 assert.equal((await queue('cinema_match')).length,2);
 const turn=(await queue('quiz_turn')).find(q=>q.activity_key===day);
 assert.equal(turn.recipient_id,b);
 const ready=(await queue('quiz_ready')).find(q=>q.activity_key===day);
 assert.equal(ready.recipient_id,a);
 assert.equal((await db.query('select public.wedding_resolve_activity($1) as value',[turn.id])).rows[0].value,null);
 assert.equal((await db.query('select public.wedding_resolve_activity($1) as value',[ready.id])).rows[0].value.kind,'quiz');
 await assert.rejects(user(a,'select * from public.wedding_notification_queue'));
 await assert.rejects(rpc(a,'wedding_schedule_activity_reminders'));
 await assert.rejects(rpc(a,'wedding_resolve_activity',[ready.id]));
 // A TV show and film with identical TMDB source ids remain independent.
 await db.exec(`insert into public.cinema_movies(tmdb_id,metadata,added_by) values(-1,'{"title":"Série"}','${a}');`);
 const media=(await db.query('select tmdb_id,media_type,source_id from public.cinema_movies where source_id=1 order by tmdb_id')).rows;
 assert.deepEqual(media.map(m=>m.media_type),['tv','movie']);
 await rpc(a,'cinema_watch',[-1,true]);await rpc(a,'cinema_review',[-1,5,'La série']);
 assert.equal((await user(a,'select rating from public.cinema_reviews where tmdb_id=1 and user_id=$1',[a]))[0].rating,4);
 await rpc(a,'cinema_watch',[-1,false]);
 const seriesRound=await rpc(a,'cinema_start_round',[crypto.randomUUID(),[-1]]);
 await rpc(a,'cinema_vote',[seriesRound,-1,true]);await rpc(b,'cinema_vote',[seriesRound,-1,true]);
 assert.equal((await user(a,'select selected_id from public.cinema_rounds where id=$1',[seriesRound]))[0].selected_id,-1);
 // No reminders by default. Configure a time equal to the current Paris minute.
 await db.exec(`insert into public.wedding_notification_preferences(user_id,enabled) values('${a}',true),('${b}',true);`);
 await db.query('select public.wedding_schedule_activity_reminders()');
 assert.equal((await queue('cinema_reminder')).length,0);
 await db.exec(`update public.wedding_notification_preferences set quiz_reminder=true,cinema_reminder=true,quiz_reminder_time=to_char(now() at time zone 'Europe/Paris','HH24:MI'),cinema_reminder_time=to_char(now() at time zone 'Europe/Paris','HH24:MI');`);
 await db.query('select public.wedding_schedule_activity_reminders()');
 await db.query('select public.wedding_schedule_activity_reminders()');
 assert.equal((await queue('cinema_reminder')).length,2);
 assert.equal((await queue('quiz_reminder')).length,0); // Both already finished today.
 const reminder=(await queue('cinema_reminder'))[0];
 assert.equal((await db.query('select public.wedding_resolve_activity($1) as value',[reminder.id])).rows[0].value.kind,'cinema');
 await db.exec(`update public.wedding_notification_preferences set cinema_reminder_time=to_char((now() at time zone 'Europe/Paris')+interval '1 minute','HH24:MI');`);
 assert.equal((await db.query('select public.wedding_resolve_activity($1) as value',[reminder.id])).rows[0].value,null);
 await db.exec("update public.wedding_notification_queue set created_at=now()-interval '21 minutes' where event='cinema_reminder'");
 assert.equal((await db.query('select public.wedding_resolve_activity($1) as value',[reminder.id])).rows[0].value,null);
 // Fresh unfinished quiz: only the unfinished user receives a reminder.
 await db.exec(`delete from public.daily_quiz_answers where day='${day}' and user_id='${b}'`);
 await db.query('select public.wedding_schedule_activity_reminders()');
 assert.equal((await queue('quiz_reminder')).length,1);assert.equal((await queue('quiz_reminder'))[0].recipient_id,b);
 console.log('PASS: series id isolation; notification recipients, idempotency, privacy, skipped stale events, opt-in reminders, Paris time, reminder deduplication and completion suppression.');
 console.log('PASS: cinema RLS, shared rounds, idempotent votes, watched filters, private reviews; 100 questions, server privacy, answer-key secrecy, version conflicts, single submission, missed-day history.');
}finally{await db.close();}
