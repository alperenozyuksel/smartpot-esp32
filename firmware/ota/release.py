"""Check the current CI run. Signing and deployment require explicit owner approval."""
import argparse
import hashlib
import io
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.request
import zipfile

from candidate import APP, BOOT, MERGED, TABLE, gate, require, validate

ROOT = Path(__file__).resolve().parents[2]
REPO = 'alperenozyuksel/smartpot-esp32'

def github(path):
    return subprocess.check_output([os.getenv('SMARTPOT_GH','gh'),'api',f'repos/{REPO}/{path}'],cwd=ROOT)

def data(path):
    return json.loads(github(path))

def check_run(run_id):
    route=f'actions/runs/{run_id}'
    run=data(route)
    head=data('commits/main')['sha']
    gate(run,data(route+'/jobs?filter=latest&per_page=100')['jobs'],head)
    require(run['repository']['full_name']==REPO and run['id']==run_id,'Unexpected run')
    require(subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT,text=True).strip()==head,
            'Sync the local release tools to the verified commit')
    require(not subprocess.check_output(['git','status','--porcelain','--','firmware','.github/workflows'],cwd=ROOT),
            'Use clean firmware and workflow sources')
    return run

def download(run,folder):
    artifacts=data(f"actions/runs/{run['id']}/artifacts?per_page=100")['artifacts']
    items=[a for a in artifacts if a['name']=='esp32-firmware' and not a['expired']]
    require(len(items)==1,'Missing or ambiguous CI artifact')
    art=items[0]
    payload=github(f"actions/artifacts/{art['id']}/zip")
    require('sha256:'+hashlib.sha256(payload).hexdigest()==art['digest'],'GitHub artifact digest mismatch')
    with zipfile.ZipFile(io.BytesIO(payload)) as z:
        for name in (APP,BOOT,TABLE,MERGED):
            require(z.namelist().count(name)==1 and z.getinfo(name).file_size<=4194304,'Invalid artifact')
            (folder/name).write_bytes(z.read(name))
    return validate(folder, run['run_number'])

def get(url):
    request=urllib.request.Request(url,headers={'User-Agent':'SmartPot-Release','Accept-Encoding':'identity'})
    with urllib.request.urlopen(request,timeout=25) as r:
        blob=r.read(1966081)
        require(r.status==200 and r.url==url and r.headers.get('Content-Length')==str(len(blob)),
                'Incompatible response')
        return blob

def publish(folder,private,run,digest):
    build=run['run_number']
    host=(private/'host').read_text().strip()
    require(re.fullmatch(r'[a-z0-9-]+\.[a-z0-9-]+\.workers\.dev',host),'Invalid workers.dev hostname')
    origin='https://smartpot-ota.'+host.split('.',1)[1]+'/'
    previous=private/'published-build.txt'
    require(not previous.exists() or build>int(previous.read_text()),'Already published or obsolete')
    print('Destination',origin)
    phrase=f'YAYINLA {build} {digest[:12]}'
    require(input(f'Tüm uyumlu kartlar için onayla ({phrase}): ').strip()==phrase,'Cancelled')
    require(check_run(run['id'])['run_attempt']==run['run_attempt'],'Run changed, check again')
    require(validate(folder,build)==digest,'Application changed')
    public=folder/'public'
    public.mkdir()
    name=f'{build}.bin'
    shutil.copyfile(folder/APP,public/name)
    subprocess.run(['node',str(ROOT/'firmware/ota/sign.mjs'),str(private/'ota.dpapi'),
                    str(public),str(build),digest],check=True)
    config=folder/'wrangler.json'
    config.write_text(json.dumps({'name':'smartpot-ota','compatibility_date':'2025-09-01',
                                  'assets':{'directory':'./public'},'workers_dev':True,'preview_urls':False}))
    wrangler=os.getenv('SMARTPOT_WRANGLER','wrangler')
    subprocess.run([wrangler,'deploy','--config',str(config),'--no-autoconfig'],cwd=folder,check=True)
    previous.write_text(str(build))
    for attempt in range(5):
        try:
            if all(get(origin+n)==(public/n).read_bytes() for n in ('stable.bin',name)):
                print('HTTPS release verified',build,digest)
                return
        except (OSError,ValueError):
            pass
        time.sleep(4)
    raise RuntimeError('Deployed, but unable to confirm the HTTPS files. Check the live channel.')

def main():
    cli=argparse.ArgumentParser()
    cli.add_argument('run',type=int)
    cli.add_argument('--save',type=Path,help='Save a verified USB candidate outside Git')
    cli.add_argument('--publish',type=Path,metavar='PRIVATE',help='Prompt for fleet publication approval')
    args=cli.parse_args()
    run=check_run(args.run)
    with tempfile.TemporaryDirectory() as tmp:
        folder=Path(tmp)
        digest=download(run,folder)
        print('CI passed',run['html_url'],flush=True)
        print('ESP32 build',run['run_number'],run['head_sha'],'SHA256',digest,flush=True)
        if args.save:
            require(not args.save.resolve().is_relative_to(ROOT),'Save outside Git')
            shutil.copytree(folder,args.save)
        if args.publish:
            publish(folder,args.publish.resolve(),run,digest)
        else:
            print('No signing or publication requested.')

if __name__=='__main__':
    main()
