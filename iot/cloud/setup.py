"""Private per-installation credentials. Do not share the whole directory."""
import argparse, json, re, secrets, time
from pathlib import Path

parser=argparse.ArgumentParser()
parser.add_argument('private',type=Path)
parser.add_argument('--host',help='Worker hostname without https://')
parser.add_argument('--port',help='Provision an attached SmartPot over USB')
args=parser.parse_args()
folder=args.private.resolve()
if folder.is_relative_to(Path(__file__).resolve().parents[2]):
    parser.error('Choose a private folder outside Git')
folder.mkdir(mode=0o700,parents=True,exist_ok=True)
def create(name,content):
    path=folder/name
    if not path.exists():
        with path.open('x',encoding='ascii') as f: f.write(content)
    return path.read_text().strip()

keys=json.loads(create('secrets.json',json.dumps({
    'DEVICE_TOKEN':secrets.token_hex(32),'APP_KEY':secrets.token_hex(32)})))
owner=create('WiFi-owner.txt','SPW1.'+secrets.token_hex(32))
if args.host:
    match=re.fullmatch(r'([a-z0-9-]{1,63}\.[a-z0-9-]{1,63})\.workers\.dev',args.host)
    if not match: parser.error('Invalid workers.dev hostname')
    (folder/'host').write_text(args.host)
    (folder/'SmartPot-invite.txt').write_text('SP3.'+match[1]+'.'+keys['APP_KEY'])
if args.port:
    import serial
    host=(folder/'host').read_text().strip()
    if not re.fullmatch(r'[a-z0-9-]{1,63}\.[a-z0-9-]{1,63}\.workers\.dev',host):
        parser.error('Invalid hostname')
    command=('CLOUD1 '+host+','+keys['DEVICE_TOKEN']+','+owner.removeprefix('SPW1.')+'\n').encode()
    with serial.Serial(None,115200,timeout=.4,write_timeout=3) as uart:
        uart.dtr=uart.rts=False
        uart.port=args.port
        uart.open()
        end=time.monotonic()+16
        while time.monotonic()<end:
            line=uart.readline()
            if line.startswith(b'#') and b'flags=' in line: break
        else: raise SystemExit('No SmartPot running on this port')
        uart.write(command)
        end=time.monotonic()+6
        while time.monotonic()<end:
            line=uart.readline()
            if line.startswith(b'CLOUD1 saved'):
                uart.rts=True
                time.sleep(.2)
                uart.rts=False
                print('Saved cloud settings. Restarting.')
                break
        else: raise SystemExit('No confirmation from the firmware')
