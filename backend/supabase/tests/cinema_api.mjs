import assert from 'node:assert/strict';
import {cinemaRequest,movieData,positiveId} from '../functions/_shared/cinema.ts';
for(const bad of [0,-1,'1',NaN,1.5,2147483648])assert.throws(()=>positiveId(bad));
assert.throws(()=>cinemaRequest({action:'search',query:'a'}));assert.throws(()=>cinemaRequest({action:'search',query:'film',page:21}));
assert.deepEqual(cinemaRequest({action:'search',query:'  Le voyage  '}),{action:'search',query:'Le voyage',page:1});
const clean=movieData({id:1,title:'Film',poster_path:'https://evil.example/x.jpg',backdrop_path:'/fine.jpg',genres:[{name:'Drame'}],runtime:120,release_date:'2020-01-02'});
assert.equal(clean.poster_path,null);assert.equal(clean.backdrop_path,'/fine.jpg');assert.equal(clean.year,'2020');assert.deepEqual(clean.genres,['Drame']);assert.equal(movieData({id:2,runtime:0}).runtime,null);
console.log('PASS: authenticated API input validation, strict TMDB image paths, metadata normalization.');
