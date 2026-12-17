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
for arg in ['finished','question','permission','failed']:
 assert run(arg,b'{}')==b''
(base/'media-active').touch()
for kind in ['youtube','paused','finished']:
 data=json.dumps(dict(kind=kind,title="Playback test")).encode()
 assert run('chrome-extension://'+id+'/',struct.pack('<I',len(data))+data)==b'\x02\0\0\0{}'
msgs=[json.load(open(f))['kind'] for f in (base/'Inbox').glob('*.json')]
print(msgs)
assert sorted(msgs)==sorted(['finished','question','permission','failed','youtube','paused','finished'])

# Exercise the native port, including command ordering and cleanup on tab close.
import socket,time
with tempfile.TemporaryDirectory(dir='/tmp') as tmp:
    key="0123456789abcdef"
    path=Path(tmp)/"Library/Application Support/Better Notifs/Inbox"/key
    with subprocess.Popen(['Better Notifs.app/Contents/MacOS/bn-bridge','chrome-extension://'+id+'/'],
                          stdin=subprocess.PIPE,stdout=subprocess.PIPE,env=dict(os.environ,HOME=tmp)) as port:
        data=json.dumps('controls-'+key).encode()
        port.stdin.write(struct.pack('<I',len(data))+data)
        port.stdin.flush()
        for _ in range(100):
            if path.exists():break
            time.sleep(.02)
        with socket.socket(socket.AF_UNIX,socket.SOCK_DGRAM) as sender:
            for n in [0,1,2]: sender.sendto(bytes([n]),str(path))
        import select
        assert select.select([port.stdout],[],[],3)[0]
        assert port.stdout.read(15)==b''.join(struct.pack('<I',1)+bytes([48+n]) for n in range(3))
        port.stdin.close()
        assert port.wait(timeout=3)==0 and not path.exists()
print("PASS native playback commands")

session="5b94b6ad-5c45-4f35-bb21-21ea03fa69b7"
run('failed',json.dumps(dict(session_id=session,prompt="private")).encode())
assert {"session":session,"kind":"failed"} in [json.load(open(f)) for f in (base/'Inbox').glob('*.json')]
