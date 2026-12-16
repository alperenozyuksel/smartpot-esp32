import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {createHmac,randomBytes} from 'node:crypto';
import {gateway} from './remote.mjs';

test('only fresh signed requests reach fixed routes and a start cannot be replayed',async t=>{
  const key='f'.repeat(64), controller='a'.repeat(64), calls=[];
  let now=Date.now();
  const app=gateway({key,controller},async (url,options)=>{
    calls.push(url);
    if (options.method==='GET') {
      assert.equal(options.headers.authorization,undefined);
      return Response.json({sequence:256,uptimeMs:1234,temperature:-2.5,humidity:54,
        lux:300,soil:null,adc:null,pump:false,control:true,receivedAt:new Date(now).toISOString()});
    }
    assert.equal(options.headers.authorization,'Bearer '+controller);
    return new Response('',{status:202});
  },()=>now);
  const s=createServer(app);
  await new Promise(ok=>s.listen(0,'127.0.0.1',ok));
  t.after(()=>s.close());
  const base='http://127.0.0.1:'+s.address().port;
  const sign=text=>createHmac('sha256',key).update(text).digest('hex');
  const get='/api/reading', start='/api/pump/start', stop='/api/pump/stop';
  assert.equal((await fetch(base+get)).status,401);
  assert.equal((await fetch(base+start,{method:'POST'})).status,401);
  assert.equal((await fetch(base+'/v1/latest')).status,404);
  assert.equal((await fetch(base+get+'?x=1')).status,404);
  assert.equal(calls.length,0);
  const request=async(path,session='',nonce=randomBytes(16).toString('hex'),at=now)=>{
    const method=path===get?'GET':'POST';
    const proof=sign([method+' '+path,at,nonce,session].join('\n'));
    const res=await fetch(base+path,{method,headers:{
      'x-pot-proof':proof,'x-pot-time':String(at),'x-pot-session':session,'x-pot-nonce':nonce}});
    const body=await res.text();
    assert.equal(res.headers.get('x-pot-reply'),sign([nonce,res.status,body].join('\n')));
    return {status:res.status,...JSON.parse(body)};
  };
  const r=await request(get);
  assert.equal(r.status,200);
  assert.equal(r.frame.length,20);
  assert.equal(r.frame[1],3);
  assert.equal(Buffer.from(r.frame).readInt16LE(8),-250);
  assert.equal((await request(start)).status,409);
  assert.equal((await request(start,r.session,undefined,now-6000)).status,408);
  const nonce=randomBytes(16).toString('hex');
  assert.equal((await request(start,r.session,nonce)).status,202);
  assert.equal((await request(start,r.session,nonce)).status,409);
  assert.equal((await request(start,r.session)).status,429);
  assert.equal((await request(stop,r.session)).status,202);
  assert.deepEqual(calls.map(u=>new URL(u).pathname),['/v1/latest','/v1/pump/start','/v1/pump/stop']);
});
