// Keep the release key with the approving Windows user, outside Git and CI.
import {generateKeyPairSync, createPrivateKey, createPublicKey} from 'node:crypto';
import {readFileSync, writeFileSync} from 'node:fs';
import {execFileSync} from 'node:child_process';
import {resolve, relative, isAbsolute} from 'node:path';
import {fileURLToPath} from 'node:url';

const root = fileURLToPath(new URL('../../', import.meta.url));
function protect(bytes, method) {
  const script = [
    "$ErrorActionPreference='Stop'",
    'Add-Type -AssemblyName System.Security',
    '$b=[Convert]::FromBase64String([Console]::In.ReadToEnd())',
    '$r=[Security.Cryptography.ProtectedData]::'+method+'($b,$null,[Security.Cryptography.DataProtectionScope]::CurrentUser)',
    '[Console]::Write([Convert]::ToBase64String($r))',
  ].join(';');
  return Buffer.from(execFileSync('powershell.exe',['-NoProfile','-NonInteractive','-Command',script],
    {input:bytes.toString('base64'),windowsHide:true,encoding:'utf8'}),'base64');
}
export function privateKey(file) {
  const bytes=protect(readFileSync(file),'Unprotect');
  try {return createPrivateKey({key:bytes,format:'der',type:'pkcs8'});}
  finally {bytes.fill(0);}
}
export function point(key) {
  const {crv,x,y}=createPublicKey(key).export({format:'jwk'});
  if(crv!=='P-256') throw Error('Expected P-256');
  return Buffer.concat([Buffer.of(4),Buffer.from(x,'base64url'),Buffer.from(y,'base64url')]);
}
if(process.argv[1] && resolve(process.argv[1])===fileURLToPath(import.meta.url)){
  const file=resolve(process.argv[2]);
  const rel=relative(root,file);
  if(!rel.startsWith('..\\')&&!isAbsolute(rel)) throw Error('Select a new file outside the repository');
  const {privateKey:key}=generateKeyPairSync('ec',{namedCurve:'prime256v1'});
  const bytes=key.export({format:'der',type:'pkcs8'});
  writeFileSync(file,protect(bytes,'Protect'),{flag:'wx',mode:0o600});
  bytes.fill(0);
  if(!point(privateKey(file)).equals(point(key))) throw Error('Key round trip failed');
  const pub=[...point(key)].map(b=>'0x'+b.toString(16).padStart(2,'0'));
  writeFileSync(resolve(root,'firmware/smartpot_ble/OtaKey.h'),
    '#pragma once\n// Public P-256 key for this installation. Replace for independent deployments.\n'+
    'static constexpr unsigned char otaPublicKey[65] = {'+pub.join(',')+'};\n',{flag:'wx'});
}
