import assert from 'node:assert/strict';
import {thoughtLabels,thoughtVariant} from '../functions/_shared/thoughts.ts';
import {pushMessage} from '../functions/_shared/push_messages.ts';
import {validate} from '../functions/_shared/policy.ts';
const members=[{id:'faris',name:'Faris'},{id:'alyssa',name:'Alyssa'}];
for(const variant of Object.keys(thoughtLabels)){
 const clean=validate('thought',{title:'Client text',variant},members,'faris');
 assert.equal(clean.variant,variant);assert.equal(clean.title,thoughtLabels[variant]);assert(Number.isFinite(Date.parse(clean.sentAt)));
 assert(pushMessage('thought','Faris','masculine',variant).body.includes(variant==='thinking'?'toi':'Faris'));
}
assert.equal(validate('thought',{title:'Old client'},members,'faris').variant,'thinking');
for(const invalid of ['constructor','__proto__','invalid',null,7,{}])assert.throws(()=>thoughtVariant(invalid));
assert.equal(pushMessage('thought','Faris','masculine','missing').body,'Faris aimerait t’avoir près de lui.');
assert.equal(pushMessage('thought','Alyssa','feminine','missing').body,'Alyssa aimerait t’avoir près d’elle.');
assert.equal(pushMessage('thought','Alyssa','feminine','goodnight').body,'Une dernière pensée d’Alyssa avant de dormir.');
assert.equal(pushMessage('thought','Faris','masculine','goodnight').body,'Une dernière pensée de Faris avant de dormir.');
assert.deepEqual(pushMessage('thought','Faris','masculine'),pushMessage('thought','Faris','masculine','unknown'));
assert.equal(pushMessage('thought','Faris','masculine','annoyed').body,'Faris : tu m’énerves');
assert.equal(pushMessage('thought','Alyssa','feminine','annoyed').body,'Alyssa : tu m’énerves');
console.log('PASS: six validated variants, legacy clients, invalid input, gender and notification copy.');
