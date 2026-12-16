"""Offline checks shared by the CI gate and the release workstation."""
import hashlib
from pathlib import Path
import struct
import sys

APP = 'smartpot_ble.ino.bin'
TABLE = 'smartpot_ble.ino.partitions.bin'
BOOT = 'smartpot_ble.ino.bootloader.bin'
MERGED = 'smartpot_ble.ino.merged.bin'
TARGET = 'esp32-ab1'
JOBS = {'android','ios','telemetry','esp32','ota-candidate'}

def require(ok, reason):
    if not ok:
        raise ValueError(reason)

def gate(run, jobs, head):
    require(run['event']=='push' and run['head_branch']=='main' and
            run['head_sha']==head and run['path']=='.github/workflows/smartpot.yml' and
            run['status']=='completed' and run['conclusion']=='success',
            'Select a successful main push for the current source')
    passed={job['name'] for job in jobs if job['conclusion']=='success'}
    require(JOBS <= passed, 'Required jobs did not all pass')
    require(0 < run['run_number'] <= 0xffffffff, 'Build number out of bounds')

def image_ok(data):
    return len(data)>1024 and data[0]==0xe9 and data[12:14]==b'\0\0' and data[23]==1 and hashlib.sha256(data[:-32]).digest()==data[-32:]

def validate(folder, build):
    app=(folder/APP).read_bytes()
    table=(folder/TABLE).read_bytes()
    boot=(folder/BOOT).read_bytes()
    merged=(folder/MERGED).read_bytes()
    require(image_ok(app) and len(app)<=0x1e0000,'Invalid or oversized application')
    require(image_ok(boot) and len(boot)<=0x7000,'Invalid bootloader')
    require(f'SmartPot/{TARGET}/{build}\0'.encode() in app,'Incorrect build marker')
    require(len(table)==3072,'Invalid partition table length')
    entries=[struct.unpack_from('<HBBII',table,i*32) for i in range(4)]
    require(entries==[(0x50aa,1,2,0x9000,0x5000),(0x50aa,1,0,0xe000,0x2000),
                      (0x50aa,0,16,0x10000,0x1e0000),(0x50aa,0,17,0x1f0000,0x1e0000)],
            'Wrong NVS, OTA metadata or A/B slots')
    for pos,blob in ((0x1000,boot),(0x8000,table),(0x10000,app)):
        require(merged[pos:pos+len(blob)]==blob,'Unexpected merged layout')
    require(hashlib.sha256(merged[0xe000:0x10000]).hexdigest() ==
            'f94c5d786a7a8fab06ac5d10e33bf37711a6697636dc037559ea19cc410a17f0','Invalid OTA initialization')
    return hashlib.sha256(app).hexdigest()

if __name__=='__main__':
    print('Verified OTA candidate SHA256',validate(Path(sys.argv[1]),int(sys.argv[2])))
