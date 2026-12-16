import {test} from 'node:test';
import assert from 'node:assert/strict';
import {generateKeyPairSync,verify,createHash} from 'node:crypto';
import {manifest} from './manifest.mjs';

test('the board verifies the model, version, length and hash under one P-256 signature',()=>{
  const image=Buffer.alloc(2048);
  image[0]=0xe9;
  image.write('SmartPot/esp32-ab1/42\0',128);
  const {privateKey,publicKey}=generateKeyPairSync('ec',{namedCurve:'prime256v1'});
  const m=manifest(image,42,privateKey);
  assert.equal(m.length,112);
  assert.equal(m.subarray(0,8).toString(),'SP32-AB1');
  assert.equal(m.readUInt32LE(8),42);
  assert.equal(m.readUInt32LE(12),image.length);
  assert.deepEqual(m.subarray(16,48),createHash('sha256').update(image).digest());
  const valid=(key=publicKey)=>verify('sha256',m.subarray(0,48),{key,dsaEncoding:'ieee-p1363'},m.subarray(48));
  assert(valid());
  assert(!valid(generateKeyPairSync('ec',{namedCurve:'prime256v1'}).publicKey));
  for(const i of [0,8,12,16,47,48,111]){
    m[i]^=1;
    assert(!valid());
    m[i]^=1;
  }
  assert.throws(()=>manifest(image,4,privateKey));
  assert.throws(()=>manifest(Buffer.alloc(0x1e0001),42,privateKey));
});
