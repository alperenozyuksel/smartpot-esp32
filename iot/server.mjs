import http from 'node:http';
import https from 'node:https';
import {readFileSync} from 'node:fs';
import {createHmac,timingSafeEqual} from 'node:crypto';
import {pathToFileURL} from 'node:url';

export function decode(b) {
  if (b.length !== 21 || b[0] !== 1 || b[1] > 7 || b[20] > 1) throw Error('frame');
  const field = (mask, offset, scale, min, max, signed=false) => {
    if (!(b[1] & mask)) return null;
    const raw = offset === 12 ? b.readUInt32LE(offset) :
      signed ? b.readInt16LE(offset) : b.readUInt16LE(offset);
    const value = raw / scale;
    if (value < min || value > max) throw Error('range');
    return value;
  };
  return {
    sequence: b.readUInt16LE(2), uptimeMs: b.readUInt32LE(4),
    temperature: field(1,8,100,-40,80,true), humidity: field(1,10,100,0,100),
    lux: field(2,12,10,0,100000), soil: field(4,16,100,0,100),
    adc: field(4,18,1,0,4095), pump: Boolean(b[20]),
  };
}

export function handlers(token, now = Date.now) {
  if (!/^[a-f0-9]{64}$/.test(token)) throw Error('Missing or invalid device token');
  const expected = Buffer.from('Bearer ' + token);
  const controller = Buffer.from('Bearer ' + createHmac('sha256',token).update('SmartPot PC v1').digest('hex'));
  let session, revision, pending, lastSeen;
  const valid = (req, secret) => {
    const auth = Buffer.from(req.headers.authorization ?? '');
    return auth.length === secret.length && timingSafeEqual(auth,secret);
  };
  let latest = null;
  const page = readFileSync(new URL('./index.html',import.meta.url));
  return {
    async ingest(req,res) {
      const end = code => res.writeHead(code).end();
      if (req.url !== '/v1/readings' || req.method !== 'POST') return end(404);
      if (!valid(req,expected)) return end(401);
      if (req.headers['content-length'] !== '21') return end(400);
      try {
        const chunks = [];
        for await (const part of req) chunks.push(part);
        const sample = decode(Buffer.concat(chunks));
        session = req.headers['x-smartpot-session'];
        revision = req.headers['x-smartpot-revision'];
        lastSeen = now();
        const control = /^[a-f0-9]{1,8}-[a-f0-9]{1,8}$/.test(session ?? '') &&
                        /^\d{1,10}$/.test(revision ?? '');
        latest = {...sample, control, receivedAt: new Date(lastSeen).toISOString()};
        const cmd = pending;
        pending = null;
        if (control && cmd && cmd.session === session && lastSeen < cmd.expires &&
            (cmd.action === 'stop' || (revision === cmd.revision && !sample.pump))) {
          res.setHeader('X-SmartPot-Pump',cmd.action);
        }
        end(204);
      } catch { end(400); }
    },
    view(req,res) {
      res.setHeader('Cache-Control','no-store');
      if (req.method === 'POST' && ['/v1/pump/start','/v1/pump/stop'].includes(req.url)) {
        if (!valid(req,controller)) return res.writeHead(401).end();
        const action = req.url.split('/').pop();
        const time = now();
        if (!latest?.control || time - lastSeen >= 6000 ||
            (action === 'start' && (latest.pump || (pending && time < pending.expires)))) {
          return res.writeHead(409).end();
        }
        pending = {action,session,revision,expires:time+3500};
        return res.writeHead(202).end();
      }
      if (req.method !== 'GET') return res.writeHead(405).end();
      if (req.url === '/healthz') return res.end('ok');
      if (req.url === '/v1/latest') {
        res.setHeader('Content-Type','application/json');
        return res.end(JSON.stringify(latest));
      }
      if (req.url !== '/') return res.writeHead(404).end();
      res.setHeader('Content-Type','text/html; charset=utf-8');
      res.end(page);
    },
  };
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const read = name => readFileSync('/run/keys/'+name);
  const {ingest,view} = handlers(read('token').toString().trim());
  const server = https.createServer({key:read('tls.key'),cert:read('tls.crt'),minVersion:'TLSv1.2',
    requestTimeout:10000,handshakeTimeout:10000},ingest);
  server.on('tlsClientError', err => console.warn('Telemetry TLS failure',err.code || 'incomplete'));
  server.listen(8443);
  http.createServer(view).listen(8080);
}
