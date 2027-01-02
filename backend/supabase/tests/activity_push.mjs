import assert from 'node:assert/strict';
import {pushMessage} from '../functions/_shared/push_messages.ts';
import {preferencePatch} from '../functions/_shared/notification_preferences.ts';
for(const event of ['quiz_turn','quiz_ready','quiz_reminder','cinema_added','cinema_invite','cinema_match','cinema_reminder','moment','moment_ready','word_game','word_game_done']) {
 const m=pushMessage(event,'Alyssa','feminine',{title:'Le voyage',answers:'PRIVATE',comment:'PRIVATE',word:'PRIVATE',hint:'PRIVATE'});
 assert(m.title&&m.body);assert(!JSON.stringify(m).includes('PRIVATE'));
}
assert.match(pushMessage('cinema_added','Faris','masculine',{title:'Interstellar'}).body,/Faris.*Interstellar/);
assert.match(pushMessage('cinema_added','Alyssa','feminine',{media_type:'tv'}).body,/une série/);
assert.deepEqual(preferencePatch({preferences:{quiz:true,moment:false,cinema_reminder:false},reminder_times:{quiz_reminder_time:'23:59'}}),{quiz:true,moment:false,cinema_reminder:false,quiz_reminder_time:'23:59'});
assert.notEqual(pushMessage('word_game_done','Alyssa','feminine',{won:true}).title,pushMessage('word_game_done','Alyssa','feminine',{won:false}).title);
assert.deepEqual(preferencePatch({preferences:{word_game:false}}),{word_game:false});
for(const time of ['24:00','9:00','12:60','00:00:00',null,true]) assert.throws(()=>preferencePatch({reminder_times:{quiz_reminder_time:time}}));
assert.throws(()=>preferencePatch({preferences:{user_id:'other'}}));
assert.throws(()=>preferencePatch({preferences:{quiz:'true'}}));
assert.throws(()=>preferencePatch({reminder_times:[]}));
assert.deepEqual(preferencePatch({}),{});
console.log('PASS: activity push copy protects quiz answers; strict preference types and reminder hours.');
