"""Generate local device secrets once, in a private directory outside git."""
import ipaddress
import os
from pathlib import Path
import secrets
import subprocess
import sys

ip = ipaddress.IPv4Address(sys.argv[1])
folder = Path(sys.argv[2]).resolve()
if folder.is_relative_to(Path(__file__).resolve().parents[1]):
    raise SystemExit('Use a private folder outside the repository')
folder.mkdir(mode=0o700, exist_ok=False)
os.chdir(folder)

def openssl(*args):
    subprocess.run(['openssl', *args],check=True)

Path('config.cnf').write_text(f"""[req]
prompt=no
distinguished_name=dn
[dn]
CN=SmartPot Local CA
[ca_cert]
basicConstraints=critical,CA:TRUE,pathlen:0
keyUsage=critical,keyCertSign,cRLSign
subjectKeyIdentifier=hash
[server]
basicConstraints=CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=IP:{ip},DNS:{ip}
""")
for name in ['ca','tls']:
    openssl('ecparam','-genkey','-noout','-name','prime256v1','-out',name+'.key')
openssl('req','-config','config.cnf','-new','-x509','-days','3650','-key','ca.key',
        '-extensions','ca_cert','-out','ca.crt')
openssl('req','-config','config.cnf','-new','-key','tls.key','-subj',f'/CN={ip}','-out','server.csr')
openssl('x509','-req','-in','server.csr','-CA','ca.crt','-CAkey','ca.key','-CAcreateserial',
        '-days','825','-extfile','config.cnf','-extensions','server','-out','tls.crt')
Path('token').write_text(secrets.token_hex(32))
Path('endpoint').write_text(f'https://{ip}:8443/v1/readings')
