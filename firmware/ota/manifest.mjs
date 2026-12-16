import {createHash, sign, verify} from 'node:crypto';

export function manifest(image, build, key) {
  if (!Number.isSafeInteger(build) || build < 1 || build > 0xffffffff ||
      image.length < 1024 || image.length > 0x1e0000 || image[0] !== 0xe9 ||
      !image.includes(Buffer.from('SmartPot/esp32-ab1/' + build + '\0'))) {
    throw Error('Wrong ESP32 application or build number');
  }
  const header=Buffer.alloc(48);
  header.write('SP32-AB1');
  header.writeUInt32LE(build,8);
  header.writeUInt32LE(image.length,12);
  createHash('sha256').update(image).digest().copy(header,16);
  const format={key,dsaEncoding:'ieee-p1363'};
  const signature=sign('sha256',header,format);
  if(signature.length!==64 || !verify('sha256',header,format,signature)) throw Error('Signing failed');
  return Buffer.concat([header,signature]);
}
