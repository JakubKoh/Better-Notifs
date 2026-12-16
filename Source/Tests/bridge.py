import os,json,base64,hashlib,subprocess,struct,pathlib
from pathlib import Path
import tempfile
root=Path(tempfile.mkdtemp())
base=root/'Library/Application Support/Better Notifs'
base.mkdir(exist_ok=True,parents=True)

key=json.load(open('Browser Extension/manifest.json'))['key']
id=''.join(chr(97+int(s,16)) for s in hashlib.sha256(base64.b64decode(key)).hexdigest()[:32])
print(id)
assert id in Path('Source/main.swift').read_text()
def run(arg,data):
 return subprocess.check_output(['Better Notifs.app/Contents/MacOS/bn-bridge',arg],input=data,env=dict(os.environ,HOME=str(root)))
for arg in ['finished','question','permission']:
 assert run(arg,b'{}')==b''
(base/'media-active').touch()
for kind in ['youtube','paused','finished']:
 data=json.dumps(dict(kind=kind,title="Playback test")).encode()
 assert run('chrome-extension://'+id+'/',struct.pack('<I',len(data))+data)==b'\x02\0\0\0{}'
msgs=[json.load(open(f))['kind'] for f in (base/'Inbox').glob('*.json')]
print(msgs)
assert sorted(msgs)==sorted(['finished','question','permission','youtube','paused','finished'])
