"""Start or stop the private SmartPot gateway. Never echo invite keys."""
import argparse, hmac, json, os, re, secrets, subprocess, time
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument('folder', type=Path, help='private provisioning folder containing token')
parser.add_argument('action', choices=['start','invite','rotate','stop'])
parser.add_argument('--fallback',action='store_true',help='Use the temporary localhost.run tunnel instead')
args = parser.parse_args()
folder=args.folder.resolve()
repo=Path(__file__).resolve().parents[1]
if folder.is_relative_to(repo):
    parser.error('Use a private directory outside the Git repository.')
os.environ['SMARTPOT_PRIVATE']=folder.as_posix()
config=folder/'remote.json'
invite=folder/'SmartPot-invite.txt'

def compose(*a, capture=False):
    result=subprocess.run(['docker','compose','-f',str(repo/'iot/remote.yaml'),
                           '-f',str(repo/'iot/fallback.yaml'),*a],
                          check=True,capture_output=capture)
    return (result.stdout or b'').decode(errors='replace')

def private_write(path, text):
    with os.fdopen(os.open(path,os.O_WRONLY|os.O_CREAT|os.O_TRUNC,0o600),'w',encoding='ascii') as f:
        f.write(text)

if args.action=='stop':
    compose('down')
    invite.unlink(missing_ok=True)
    raise SystemExit
if args.action in ('start','rotate'):
    token=(folder/'token').read_bytes().strip()
    if not re.fullmatch(rb'[a-f0-9]{64}',token):
        parser.error('Invalid device token.')
    if not config.exists() or args.action=='rotate':
        private_write(config,json.dumps(dict(key=secrets.token_hex(32),
            controller=hmac.digest(token,b'SmartPot PC v1','sha256').hex())))
    compose('stop','tunnel' if args.fallback else 'fallback')
    compose('up','-d','--build',*(['--force-recreate'] if args.action=='rotate' else []),
            'gateway','fallback' if args.fallback else 'tunnel')
prefix,service,domain=('SP2','fallback','app.lhr.life') if args.fallback else ('SP1','tunnel','trycloudflare.com')
for _ in range(30):
    logs=compose('logs','--tail','120','--no-color',service,capture=True)
    hosts=re.findall(r'https://([a-z0-9-]+)\.'+re.escape(domain)+r'\b',logs)
    if hosts:
        key=json.loads(config.read_text())['key']
        private_write(invite,prefix+'.'+hosts[-1]+'.'+key)
        print('Private invitation saved to',invite)
        break
    time.sleep(1)
else:
    raise SystemExit('No public address yet. Check docker compose logs for the tunnel.')
