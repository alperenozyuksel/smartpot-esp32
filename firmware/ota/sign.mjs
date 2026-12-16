// Internal helper, called by release.py after checking CI and obtaining approval.
import {readFileSync, writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {join} from 'node:path';
import {manifest} from './manifest.mjs';
import {privateKey,point} from './key.mjs';

const [file,folder,version,digest]=process.argv.slice(2);
if(!/^[1-9][0-9]{0,9}$/.test(version)) throw Error('Invalid build');
const image=readFileSync(join(folder,version+'.bin'));
if(createHash('sha256').update(image).digest('hex')!==digest) throw Error('Wrong image');
const header=readFileSync(new URL('../smartpot_ble/OtaKey.h',import.meta.url),'utf8');
const pub=Buffer.from(header.match(/0x[0-9a-f]{2}/g).map(Number));
const key=privateKey(file);
if(!point(key).equals(pub) || !image.includes(pub)) throw Error('Wrong signing identity');
writeFileSync(join(folder,'stable.bin'),manifest(image,Number(version),key),{flag:'wx'});
