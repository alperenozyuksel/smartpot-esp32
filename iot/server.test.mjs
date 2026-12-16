import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {createHmac} from 'node:crypto';
import {handlers,decode} from './server.mjs';

test('invalid channels, simulated data and out-of-range values',()=>{
  const frame=Buffer.alloc(21);frame[0]=1;
  assert.equal(decode(frame).lux,null);
  frame[1]=8;assert.throws(()=>decode(frame));
  frame[1]=1;frame.writeUInt16LE(10001,10);assert.throws(()=>decode(frame));
});
test('isolated authenticated ingestion and dashboard',async t=>{
  const token='a'.repeat(64);
  const {view,ingest}=handlers(token);
  const listen=async fn=>{
    const s=createServer(fn);
    await new Promise(resolve=>s.listen(0,'127.0.0.1',resolve));
    t.after(()=>s.close());
    return 'http://127.0.0.1:'+s.address().port;
  };
  const device=await listen(ingest), ui=await listen(view);
  const latest=async()=> (await fetch(ui+'/v1/latest')).json();
  assert.equal(await latest(),null);
  const body=Buffer.alloc(21);body[0]=1;body[1]=3;body.writeInt16LE(-450,8);body.writeUInt32LE(125,12);
  const post=(key,b=body)=>fetch(device+'/v1/readings',{method:'POST',headers:{Authorization:'Bearer '+key},body:b});
  assert.equal((await post('b'.repeat(64))).status,401);
  assert.equal((await post(token,body.subarray(1))).status,400);
  assert.equal((await post(token)).status,204);
  const d=await latest();
  assert.equal(d.temperature,-4.5);assert.equal(d.lux,12.5);assert.equal(d.soil,null);
  assert.equal((await fetch(device+'/v1/latest')).status,404);
  assert.equal((await fetch(ui+'/pump',{method:'POST'})).status,405);
});

test('authenticated one-shot pump commands expire and cannot survive a reboot or local toggle',async t=>{
  let now=100000;
  const token='a'.repeat(64);
  const key=createHmac('sha256',token).update('SmartPot PC v1').digest('hex');
  const {view,ingest}=handlers(token,()=>now);
  const serve=async handler=>{
    const server=createServer(handler);
    await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
    t.after(()=>server.close());
    return 'http://127.0.0.1:'+server.address().port;
  };
  const pc=await serve(view), esp=await serve(ingest);
  const command=async (action,secret=key)=>(await fetch(pc+'/v1/pump/'+action,{
    method:'POST',headers:{authorization:'Bearer '+secret}})).status;
  const frame=Buffer.alloc(21);frame[0]=1;
  const report=async (session='a-b',revision=0)=>{
    const response=await fetch(esp+'/v1/readings',{method:'POST',body:frame,headers:{
      authorization:'Bearer '+token,'X-SmartPot-Session':session,'X-SmartPot-Revision':String(revision)}});
    assert.equal(response.status,204);
    return response.headers.get('x-smartpot-pump');
  };
  assert.equal(await command('start'),409);
  await report('');
  assert.equal(await command('start'),409);
  await report();
  assert.equal(await command('start',token),401);
  assert.equal(await command('start'),202);
  assert.equal(await command('start'),409);
  assert.equal(await report(),'start');
  frame[20]=1;
  assert.equal(await report('a-b',1),null);
  assert.equal(await command('start'),409);
  assert.equal(await command('stop'),202);
  assert.equal(await report('a-b',1),'stop');
  frame[20]=0;
  await report();
  assert.equal(await command('start'),202);
  assert.equal(await command('stop'),202);
  assert.equal(await report(),'stop');
  assert.equal(await command('start'),202);
  now+=3500;
  assert.equal(await report(),null);
  assert.equal(await command('start'),202);
  assert.equal(await report('c-d'),null);
  assert.equal(await command('start'),202);
  assert.equal(await report('c-d',2),null);
  now+=6000;
  assert.equal(await command('start'),409);
});
