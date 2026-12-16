import {createServer} from 'node:http';
import {createHmac, randomBytes, timingSafeEqual} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {pathToFileURL} from 'node:url';

const routes = new Map([
  ['GET /api/reading', '/v1/latest'],
  ['POST /api/pump/start','/v1/pump/start'],
  ['POST /api/pump/stop','/v1/pump/stop'],
]);

function reading(data, now, session) {
  if (!data || !(Math.abs(now - Date.parse(data.receivedAt)) < 6000)) return {fresh:false};
  const b = Buffer.alloc(20);
  b[0] = 1;
  b[1] = (data.temperature != null && data.humidity != null ? 1 : 0) |
    (data.lux != null ? 2 : 0) | (data.soil != null && data.adc != null ? 4 : 0);
  b.writeUInt16LE(data.sequence,2);
  b.writeUInt32LE(data.uptimeMs,4);
  b.writeInt16LE(Math.round(data.temperature*100),8);
  b.writeUInt16LE(Math.round(data.humidity*100),10);
  b.writeUInt32LE(Math.round(data.lux*10),12);
  b.writeUInt16LE(Math.round(data.soil*100),16);
  b.writeUInt16LE(data.adc ?? 0,18);
  return {fresh:true,frame:[...b],pump:data.pump,control:data.control===true,session};
}

// This service is the only tunnel origin. Never proxy arbitrary paths, headers or bodies.
export function gateway({key,controller}, upstream=fetch, clock=Date.now) {
  if (![key,controller].every(x=>typeof x==='string' && /^[0-9a-f]{64}$/.test(x))) throw Error('Invalid keys');
  const session = randomBytes(16).toString('hex');
  const sign = text=>createHmac('sha256',key).update(text).digest('hex');
  const used = new Map();
  let lastStart = -Infinity;
  return async (req,res)=>{
    res.setHeader('Cache-Control','private, no-store');
    res.setHeader('Content-Type','application/json');
    const route = req.method+' '+req.url;
    const path = routes.get(route);
    if (!path) return res.writeHead(404).end();
    const now = clock();
    const nonce = req.headers['x-pot-nonce'] ?? '';
    const at = req.headers['x-pot-time'] ?? '';
    const proof = req.headers['x-pot-proof'] ?? '';
    const id = req.headers['x-pot-session'] ?? '';
    const write = req.method==='POST';
    const input = [route,at,nonce,id].join('\n');
    if (!/^[a-f0-9]{32}$/.test(nonce) || !/^\d{13}$/.test(at) ||
        !/^[a-f0-9]{64}$/.test(proof) || !timingSafeEqual(Buffer.from(proof),Buffer.from(sign(input)))) {
      return res.writeHead(401).end();
    }
    function reply(status,data={}) {
      const body = JSON.stringify(data);
      res.setHeader('X-Pot-Reply',sign([nonce,status,body].join('\n')));
      res.writeHead(status).end(body);
    }
    if (Math.abs(now-Number(at)) > (write ? 5000 : 60000)) return reply(408);
    if (write && id!==session) return reply(409);
    for (const [k,expires] of used) if (expires<now) used.delete(k);
    if (used.has(nonce)) return reply(409);
    if (used.size >= 2000) return reply(429);
    used.set(nonce,now+121000);
    if (path.endsWith('/start')) {
      if (now-lastStart<12000) return reply(429);
      lastStart=now;
    }
    try {
      const r = await upstream('http://smartpot-control-plane:30080'+path,{
        method:req.method,redirect:'error',signal:AbortSignal.timeout(2200),
        headers:write?{authorization:'Bearer '+controller}:{}
      });
      if (write) return reply(r.status===202 ? 202 : r.status===409 ? 409 : 503);
      if (!r.ok) return reply(503);
      return reply(200,reading(await r.json(),clock(),session));
    } catch { return reply(503); }
  };
}

if (import.meta.url===pathToFileURL(process.argv[1]).href) {
  const secrets=JSON.parse(readFileSync('/run/private/remote.json','utf8'));
  createServer({maxHeaderSize:8192,requestTimeout:8000,headersTimeout:6000},
    gateway(secrets)).listen(9080,'127.0.0.1');
}
