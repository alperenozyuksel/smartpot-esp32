import {createHmac, randomBytes, timingSafeEqual} from 'node:crypto';
import {Buffer} from 'node:buffer';

const paths = ['GET /api/reading','POST /api/pump/start','POST /api/pump/stop'];
const matches = (a,b) => a.length===b.length && timingSafeEqual(Buffer.from(a),Buffer.from(b));
const empty = status => new Response(null,{status,headers:{'cache-control':'no-store'}});
const sign = (key,text)=>createHmac('sha256',key).update(text).digest('hex');

// Per-phone signing keys. Only the authenticated device receives a key.
const phoneKey=(token,id)=>sign(token,'smartpot/phone/v1\n'+id);
const validId=id=>/^[a-f0-9]{32}$/.test(id);

// Live samples, nonces and commands intentionally expire on object restart.
export default {
  async fetch(req,env) {
    if (!/^[0-9a-f]{64}$/.test(env.DEVICE_TOKEN??'') || !/^[0-9a-f]{64}$/.test(env.APP_KEY??'')) return empty(503);
    const url=new URL(req.url);
    if (url.search || (url.protocol!=='https:' && url.hostname!=='127.0.0.1')) return empty(404);
    const route=req.method+' '+url.pathname;
    if(route==='POST /v1/readings') {
      const auth=req.headers.get('authorization')??'';
      if(!/^Bearer [a-f0-9]{64}$/.test(auth) || !matches(auth,'Bearer '+env.DEVICE_TOKEN)) return empty(401);
      const enroll=req.headers.get('x-smartpot-enroll');
      if(enroll!==null && !validId(enroll)) return empty(400);
      if(req.headers.get('content-length')!=='21') return empty(400);
    } else if(paths.includes(route)){
      const h=name=>req.headers.get('x-pot-'+name)??'';
      const phone=req.headers.get('x-pot-phone');
      if(phone!==null && !validId(phone)) return empty(401);
      const key=phone ? phoneKey(env.DEVICE_TOKEN,phone) : env.APP_KEY;
      const proof=h('proof'),nonce=h('nonce'),at=h('time'),id=h('session');
      if(!/^[0-9a-f]{64}$/.test(proof)||!/^[0-9a-f]{32}$/.test(nonce)||!/^\d{13}$/.test(at)||
         !matches(proof,sign(key,[route,at,nonce,id].join('\n')))) return empty(401);
    } else return empty(404);
    return env.POTS.get(env.POTS.idFromName('smartpot')).fetch(req);
  }
};

export class Pot {
  constructor(ctx,env) {
    this.key=env.APP_KEY;
    this.device=env.DEVICE_TOKEN;
    this.used=new Map();
    this.session=randomBytes(16).toString('hex');
    this.lastStart=0;
  }

  async fetch(req) {
    const path=new URL(req.url).pathname;
    if(path==='/v1/readings'){
      const session=req.headers.get('x-smartpot-session')??'';
      const revision=req.headers.get('x-smartpot-revision')??'';
      const packet=new Uint8Array(await req.arrayBuffer());
      if(!/^[a-f0-9]{1,8}-[a-f0-9]{1,8}$/.test(session)||!/^\d{1,10}$/.test(revision)||
         packet.length!==21||packet[0]!==1||packet[1]>7||packet[20]>1) return empty(400);
      const now=Date.now();
      const frame=[...packet.slice(0,20)], pump=Boolean(packet[20]);
      this.latest={frame,pump,session,revision,at:now};
      const cmd=this.pending;
      this.pending=null;
      const headers={'cache-control':'no-store'};
      const enroll=req.headers.get('x-smartpot-enroll');
      if(enroll) headers['X-SmartPot-Phone-Key']=phoneKey(this.device,enroll);
      if(cmd && cmd.session===session && now<cmd.expires &&
         (cmd.action==='stop'||(!pump&&revision===cmd.revision))) headers['X-SmartPot-Pump']=cmd.action;
      return new Response(null,{status:204,headers});
    }
    const now=Date.now(), nonce=req.headers.get('x-pot-nonce');
    const phone=req.headers.get('x-pot-phone');
    const key=phone ? phoneKey(this.device,phone) : this.key;
    const reply=(status,data={})=>{
      const body=JSON.stringify(data);
      return new Response(body,{status,headers:{
        'content-type':'application/json','cache-control':'no-store',
        'X-Pot-Reply':sign(key,[nonce,status,body].join('\n')),
      }});
    };
    const write=req.method==='POST';
    if(Math.abs(now-Number(req.headers.get('x-pot-time')))>(write?5000:60000)) return reply(408);
    for(const [key,expiry] of this.used) if(expiry<now) this.used.delete(key);
    if(this.used.has(nonce)) return reply(409);
    if(this.used.size>=2000) return reply(429);
    this.used.set(nonce,now+121000);
    const data=this.latest;
    const fresh=data && now-data.at<11000;
    if(!write) return reply(200,fresh?{fresh:true,frame:data.frame,pump:data.pump,control:true,
      session:this.session}:{fresh:false});
    if(!fresh||req.headers.get('x-pot-session')!==this.session) return reply(409);
    const action=path.split('/').pop();
    if(action==='start'){
      if(data.pump || (this.pending && now<this.pending.expires)) return reply(409);
      if(now-this.lastStart<12000) return reply(429);
      this.lastStart=now;
    }
    this.pending={action,session:data.session,revision:data.revision,expires:now+5500};
    return reply(202);
  }
}
