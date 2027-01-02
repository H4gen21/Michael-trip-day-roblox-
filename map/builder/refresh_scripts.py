"""Puts the scripts from src/ into finished place files, the changed brand names from brandnames.py and the last touches of finish.py, and leaves the rest of the map as it is. Takes seconds instead of a full build.
usage: refresh_scripts.py FILE ...   (only maps built by the current builder: older ones do not fit the current scripts)"""
import glob,json,os,re,sys
import brandnames,finish
from xml.sax.saxutils import escape
SRC=os.path.dirname(os.path.abspath(__file__))+'/../../src'
def shared(): return sorted(os.path.basename(f)[:-4] for f in glob.glob(SRC+'/shared/*.lua'))  # modules that go in ReplicatedStorage
def read(f): return open(f,encoding='utf-8').read()
def finishes():
    """the folder Finishes (gloss of paint, chrome and wheels) from src/shared/Finishes.model.json, as an item of a place file"""
    def one(i,d):
        maps=''.join(f'<Content name="{k}"><url>{v}</url></Content>' for k,v in d['Properties'].items())
        return f'<Item class="{d["ClassName"]}" referent="finish_{i}"><Properties><string name="Name">{d["Name"]}</string>{maps}</Properties></Item>'
    return '<Item class="Folder" referent="finishes"><Properties><string name="Name">Finishes</string></Properties>'+''.join(one(i,d) for i,d in enumerate(json.loads(read(SRC+'/shared/Finishes.model.json'))['Children']))+'</Item>'
def refresh(f):
    t=read(f);done=[]
    def put(cls,name,src):
        nonlocal t
        pat=re.compile(rf'(<Item class="{cls}" referent="[^"]*"><Properties><string name="Name">{re.escape(name)}</string><ProtectedString name="Source">)[^<]*(</ProtectedString>)')
        t,n=pat.subn(lambda m:m[1]+escape(src)+m[2],t);done.extend([name]*n);return n
    for q in glob.glob(SRC+'/client/*.client.lua'): put('LocalScript',os.path.basename(q)[:-11],read(q))
    for q in glob.glob(SRC+'/server/*.server.lua'): put('Script',os.path.basename(q)[:-11],read(q))
    if 'Traffic' in done and 'TrafficServer' not in done:  # a map from before the traffic moved to the server
        head='<string name="Name">ServerScriptService</string></Properties>';assert t.count(head)==1,f
        t=t.replace(head,head+f'<Item class="Script" referent="server_Traffic"><Properties><string name="Name">TrafficServer</string><ProtectedString name="Source">{escape(read(SRC+"/server/TrafficServer.server.lua"))}</ProtectedString></Properties></Item>');done.append('TrafficServer')
    for n in shared():
        if put('ModuleScript',n,read(f'{SRC}/shared/{n}.lua')): continue
        head='<string name="Name">ReplicatedStorage</string></Properties>';assert t.count(head)==1,f
        t=t.replace(head,head+f'<Item class="ModuleScript" referent="shared_{n}"><Properties><string name="Name">{n}</string><ProtectedString name="Source">{escape(read(f"{SRC}/shared/{n}.lua"))}</ProtectedString></Properties></Item>');done.append(n)
    if '<string name="Name">Finishes</string>' in t: t=re.sub(r'<Item class="Folder" referent="finishes">.*?</Item></Item>',lambda m:finishes(),t,flags=re.S)
    else:
        head='<string name="Name">ReplicatedStorage</string></Properties>';assert t.count(head)==1,f
        t=t.replace(head,head+finishes());done.append('Finishes')
    t=finish.apply(brandnames.apply(t));open(f,'w',encoding='utf-8',newline='\n').write(t);print(f,', '.join(done))
if __name__=='__main__':
    for f in sys.argv[1:]: refresh(f)
