import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createHmac,randomBytes} from 'node:crypto';
import worker, {Pot} from './worker.mjs';

test('cloud checks both credentials and delivers one command only to the same device session', async()=>{
  const env={DEVICE_TOKEN:'b'.repeat(64),APP_KEY:'c'.repeat(64)};
  let pot=new Pot({},env);
  env.POTS={idFromName:k=>k,get:()=>pot};
  const send=(path,options)=>worker.fetch(new Request('https://example.test'+path,options),env);
  const hmac=s=>createHmac('sha256',env.APP_KEY).update(s).digest('hex');
  const report=(session='aa-bb',running=0,revision='0')=>send('/v1/readings',{
    method:'POST',body:new Uint8Array([1,...Array(19).fill(0),running]),headers:{
      'authorization':'Bearer '+env.DEVICE_TOKEN,'x-smartpot-revision':revision,
      'x-smartpot-session':session,'content-length':'21'}});
  const app=async(path='/api/reading',session='',nonce=randomBytes(16).toString('hex'),time=Date.now())=>{
    const method=path==='/api/reading'?'GET':'POST';
    const res=await send(path,{method,headers:{'x-pot-session':session,'x-pot-time':String(time),
      'x-pot-nonce':nonce,'x-pot-proof':hmac([method+' '+path,time,nonce,session].join('\n'))}});
    const body=await res.text();
    assert.equal(res.headers.get('x-pot-reply'),hmac([nonce,res.status,body].join('\n')));
    return {...JSON.parse(body),status:res.status};
  };
  assert.equal((await send('/api/reading')).status,401);
  assert.equal((await send('/v1/readings',{method:'POST'})).status,401);
  assert.equal((await app()).fresh,false);
  assert.equal((await report()).status,204);
  const live=await app();
  assert.equal(live.fresh,true);
  const start='/api/pump/start',stop='/api/pump/stop',session=live.session;
  const nonce=randomBytes(16).toString('hex');
  assert.equal((await app(start,session,undefined,Date.now()-30000)).status,408);
  assert.equal((await app(start,session,nonce)).status,202);
  assert.equal((await app(start,session,nonce)).status,409);
  assert.equal((await report()).headers.get('x-smartpot-pump'),'start');
  assert.equal((await report()).headers.get('x-smartpot-pump'),null);
  assert.equal((await app(stop,session)).status,202);
  assert.equal((await report('aa-bb',1,'1')).headers.get('x-smartpot-pump'),'stop');
  pot=new Pot({},env);
  await report();
  assert.equal((await app(start,session)).status,409);
  assert.equal((await app(start,(await app()).session)).status,202);
  assert.equal((await report('aa-cc')).headers.get('x-smartpot-pump'),null);
  pot.latest.at-=12000;
  assert.equal((await app()).fresh,false);
});

test('enrollment only on accepted device uploads, phone identity bound on requests and replies',async()=>{
  const env={DEVICE_TOKEN:'a'.repeat(64),APP_KEY:'b'.repeat(64)};
  const pot=new Pot({},env);
  env.POTS={idFromName:n=>n,get:()=>pot};
  const send=(path,opts)=>worker.fetch(new Request('https://example.test'+path,opts),env);
  const id='1'.repeat(32);
  const upload=(token,phone,version=1)=>send('/v1/readings',{method:'POST',
    body:new Uint8Array([version,...Array(20).fill(0)]),
    headers:{authorization:'Bearer '+token,'content-length':'21','x-smartpot-session':'ab-12',
      'x-smartpot-revision':'0',...(phone?{'x-smartpot-enroll':phone}:{})}});
  for(const r of [await upload(env.APP_KEY,id),await upload(env.DEVICE_TOKEN,id,2),
      await upload(env.DEVICE_TOKEN,'bad'),await upload(env.DEVICE_TOKEN)]){
    assert.equal(r.headers.get('x-smartpot-phone-key'),null);
  }
  const r=await upload(env.DEVICE_TOKEN,id);
  assert.equal(r.status,204);
  const key=r.headers.get('x-smartpot-phone-key');
  assert.match(key,/^[a-f0-9]{64}$/);
  assert.notEqual(key,env.DEVICE_TOKEN);
  assert.notEqual(key,env.APP_KEY);
  const mac=t=>createHmac('sha256',key).update(t).digest('hex');
  const app=async(phone,path='/api/reading',session='')=>{
    const nonce=randomBytes(16).toString('hex'),time=String(Date.now()),method=session?'POST':'GET';
    const response=await send(path,{method,headers:{'x-pot-phone':phone,'x-pot-time':time,
      'x-pot-nonce':nonce,'x-pot-session':session,
      'x-pot-proof':mac([method+' '+path,time,nonce,session].join('\n'))}});
    assert.equal(response.headers.get('x-smartpot-phone-key'),null);
    const text=await response.text();
    if(response.status===401) return 401;
    assert.equal(response.headers.get('x-pot-reply'),mac([nonce,response.status,text].join('\n')));
    return {status:response.status,...JSON.parse(text)};
  };
  assert.equal(await app('2'.repeat(32)),401);
  assert.equal(await app('bad'),401);
  const live=await app(id);
  assert.equal(live.fresh,true);
  assert.equal((await app(id,'/api/pump/stop',live.session)).status,202);
});
