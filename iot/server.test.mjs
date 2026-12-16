import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {handlers,decode} from './server.mjs';

test('invalid channels, simulated data and out-of-range values',()=>{
  const frame=Buffer.alloc(21);frame[0]=1;
  assert.equal(decode(frame).lux,null);
  frame[1]=8;assert.throws(()=>decode(frame));
  frame[1]=1;frame.writeUInt16LE(10001,10);assert.throws(()=>decode(frame));
});
test('isolated authenticated ingestion and read-only dashboard',async t=>{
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
