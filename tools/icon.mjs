// SPDX-License-Identifier: AGPL-3.0-only
// Original PairDeck mark in three Apple asset variants. No external artwork.
import { deflateSync } from 'node:zlib';
import { writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';

const out=process.argv[2];
if (!out) throw new Error('output directory required');
mkdirSync(out,{recursive:true});
const size=1024;
const table=Uint32Array.from({length:256},(_,i)=>{
  let x=i;for(let j=0;j<8;j++)x=x&1?0xedb88320^(x>>>1):x>>>1;return x>>>0;
});
function be(n) { const b=Buffer.alloc(4); b.writeUInt32BE(n>>>0);return b; }
function chunk(type, data){
  const body=Buffer.concat([Buffer.from(type),data]);let crc=-1;
  for(const c of body) crc=table[(crc^c)&255]^(crc>>>8);
  return Buffer.concat([be(data.length),body,be(crc^-1)]);
}
const mix=(a,b,n)=>a.map((v,i)=>v*(1-n)+b[i]*n);
const clamp=x=>Math.min(1, Math.max(0, x));
function rr(x,y,cx,cy,w,h,r) {
  let a=Math.abs(x-cx)-w/2+r,b=Math.abs(y-cy)-h/2+r;
  return clamp(.5-(Math.hypot(Math.max(0,a),Math.max(0,b))+Math.min(0,Math.max(a,b))-r));
}
function render(variant) {
  const dark=variant==='dark', tinted=variant==='tinted';
  const bytes=Buffer.alloc(size*(size*3+1)); let n=0;
  for(let j=0;j<size;j++) {
    bytes[n++]=0;
    for(let i=0;i<size;i++) {
      const x=i+.5,y=j+.5,t=clamp((y+x*.36)/1393);
      const base=tinted?[12,12,12]:dark?mix([19,43,49],[6,15,22],t):mix([13,92,92],[4,33,49],t);
      const a=rr(x,y+.21*(x-350),348,455,283,536,70);
      const b=rr(x,y+.21*(x-674),676,569,283,536,70);
      const inkA=tinted?[245,245,245]:mix([248,255,241],[187,250,228],t);
      const inkB=tinted?[166,166,166]:mix([120,255,205],[25,191,169],t);
      let color=mix(mix(base,inkA,a),inkB,b);
      const slit=rr(x,y+.21*(x-350),348,268,137,29,14.5)+rr(x,y+.21*(x-676),676,382,137,29,14.5);
      color=mix(color,base,slit);
      for(const v of color)bytes[n++]=Math.round(v);
    }
  }
  const png=Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),
    chunk('IHDR',Buffer.concat([be(size),be(size),Buffer.from([8,2,0,0,0])])),
    chunk('IDAT',deflateSync(bytes,{level:9})),chunk('IEND',Buffer.alloc(0))]);
  const filename='PairDeck-'+variant+'.png';
  writeFileSync(join(out,filename),png,{flag:'wx'});
  return {filename,idiom:'universal',platform:'ios',size:'1024x1024',
    ...(variant==='light'?{}:{appearances:[{appearance:'luminosity',value:variant}]})};
}
writeFileSync(join(out,'Contents.json'),JSON.stringify({
  images:['light','dark','tinted'].map(render),info:{author:'PairDeck',version:1}
},null,2)+'\n',{flag:'wx'});
