"""Runs src/client/Scenery.client.lua from the merged map at spots along every ride, train track and bus line, and compares
what it draws with the same map built with real parts only.
usage: check_scenery.py FILE ALLPARTS_FILE   (built with --world, and with --world --all-parts)"""
import sys,re,math,lxml.etree as ET,numpy as np,lupa.lua54 as lupa
import shapely
class Near:
    def __init__(s,p): s.t=shapely.STRtree(shapely.points(np.array(p).reshape(-1,2)))
    def __call__(s,x,z,r): return s.t.query(shapely.Point(x,z),predicate='dwithin',distance=r)
def read(f):
    P=[];src={}
    for _,i in ET.iterparse(f,tag='Item',huge_tree=True):
        p={q.get('name'):q for q in i.find('Properties')};k=i.get('class')
        if k.endswith('Script'): src[('' if k=='ModuleScript' else 'run ')+p['Name'].text]=p['Source'].text or ''
        elif k in('Part','WedgePart'):
            g=lambda n,d:p[n].text if n in p else d
            P.append(('W' if k=='WedgePart' else {'0':'S','2':'C'}.get(g('shape','1'),'B'),*[float(c.text) for c in p['CFrame']],*[float(c.text) for c in p['size']],int(g('Color3uint8','0'))&0xffffff,float(g('Transparency','0')),g('CanCollide','true')=='true' and(1+(g('CastShadow','true')=='true')),p['Name'].text))
    return P,src
A,src=read(sys.argv[1]);B,_=read(sys.argv[2])
L=lupa.LuaRuntime(unpack_returned_tuples=True);G=L.globals();G.SRC=L.table_from(src)
L.execute(r'''
local C={};local function mk(...) return setmetatable({...},C) end
C.__mul=function(p,q) local o={} for r=0,2 do o[r+1]=p[r+1]+p[4+r*3]*q[1]+p[5+r*3]*q[2]+p[6+r*3]*q[3] for k=0,2 do o[4+r*3+k]=p[4+r*3]*q[4+k]+p[5+r*3]*q[7+k]+p[6+r*3]*q[10+k] end end return mk(table.unpack(o)) end
local c,s=math.cos,math.sin
CFrame={new=function(x,y,z) return mk(x,y,z,1,0,0,0,1,0,0,0,1) end,fromOrientation=function(x,y,z) return mk(0,0,0,c(y),0,s(y),0,1,0,-s(y),0,c(y))*mk(0,0,0,1,0,0,0,c(x),-s(x),0,s(x),c(x))*mk(0,0,0,c(z),-s(z),0,s(z),c(z),0,0,0,1) end}
CFrame.Angles=function(x,y,z) return mk(0,0,0,1,0,0,0,c(x),-s(x),0,s(x),c(x))*mk(0,0,0,c(y),0,s(y),0,1,0,-s(y),0,c(y))*mk(0,0,0,c(z),-s(z),0,s(z),c(z),0,0,0,1) end
Vector3={new=function(x,y,z) return {X=x,Y=y,Z=z} end};Color3={fromRGB=function(r,g,b) return r*65536+g*256+b end}
Enum={PartType={Block="B",Ball="S",Cylinder="C"},SurfaceType={},Material={SmoothPlastic=272,GetEnumItems=function() local o={} for i=1,2000 do o[i]={Value=i} end return o end}}
ALL={};Instance={new=function(k) local o={ClassName=k} if k~="Folder" then ALL[#ALL+1]=o end return o end}
NOW=0;os.clock=function() return NOW end;workspace={};root={Position=Vector3.new(0,0,0)}
local function node(name) return setmetatable({n=name},{__index=function(_,k) if k=="WaitForChild" then return function(_,c) return SRC[c] and node(c) end end end}) end
local S={Players={LocalPlayer={GetAttribute=function() end,Character={FindFirstChild=function() return root end}}},RunService={Heartbeat={Connect=function(_,f) FRAME=f end}},ReplicatedStorage=node("")}
game={GetService=function(_,n) return S[n] end}
require=function(m) script=node(m.n) return assert(load(SRC[m.n],m.n))() end
''')
L.execute(r'''assert(load(SRC["run Scenery"],"Scenery"))()
function at(x,z,frames) root.Position=Vector3.new(x,0,z) for i=1,frames do NOW=NOW+1/60;FRAME() end end
function drawn() local o={} for _,p in ipairs(ALL) do local c=p.CFrame if c[2]<8000 then o[#o+1]={p.Name,c[1],c[2],c[3],c[4],c[5],c[6],c[7],c[8],c[9],c[10],c[11],c[12],p.Size.X,p.Size.Y,p.Size.Z,p.Color,p.Transparency,p.CanCollide and (p.CastShadow and 2 or 1)} end end return o end''')

def corners(v):  # the eight corners of a part, from its place, rotation and size
    c=np.array(v[:3]);r=np.array(v[3:12]).reshape(3,3);k=np.array([[a,b,d] for a in(-.5,.5) for b in(-.5,.5) for d in(-.5,.5)]);return k*np.array(v[12:15])@r.T+c
ways={}
for n,t in src.items():
    if n=='Points' or n.startswith('Ride_'): ways[n]=[(float(a),float(b)) for a,b in re.findall(r'x = ([-\d.]+), y = [-\d.]+, z = ([-\d.]+)',t)]
    elif n.startswith('Track_'): v=[float(q) for q in re.findall(r'-?[\d.]+',t.split('return',1)[1])];w=6 if n[6:] in('s61e','s61w','9ep','9ek') else 0;ways[n]=[(v[i],v[i+2]) for i in range(0,len(v)-w+1,w)] if w else []
M=1/.28;REAL=[q for q in A if q[-1]!='Ground'];WANT=[q for q in B if q[-1]!='Ground'];rt=Near([(q[1],q[3]) for q in REAL]);wt=Near([(q[1],q[3]) for q in WANT])
spots=[(n,p) for n,w in ways.items() for p in w[::max(1,len(w)//25)]];spots+=[(q[-1],(q[1],q[3])) for q in WANT if q[-1]=='Platform'][::25]
most=bad=seen=0;samples=[]
for n,(x,z) in spots:
    G.at(x,z,420);D=[tuple(q.values()) for q in G.drawn().values()];most=max(most,len(D))
    have=[(q[0],q[1:16],q[16],q[17],q[18]) for q in D]+[(q[0],q[1:16],q[16],q[17],q[18]) for q in(REAL[i] for i in rt(x,z,900))];tree=Near([(h[1][0],h[1][2]) for h in have])
    for i in wt(x,z,700):  # large things have to be there within 200 m, small ones within 70 m
        q=WANT[i];z_=sorted(q[13:16])
        if math.dist((x,z),(q[1],q[3]))>250 and not(z_[2]>40 or z_[2]>=11 and z_[1]>=1.5): continue
        seen+=1;k=corners(q[1:16])
        if not any(h[0]==q[0] and h[2]==q[16] and abs(h[3]-q[17])<.01 and h[4]==q[18] and (np.abs(corners(h[1])-k).max()<.05 if q[0]!='S' else True) for h in(have[j] for j in tree(q[1],q[3],.03))): bad+=1;samples.append((n,round(x),round(z),q[-1],[round(v,3) for v in q[1:16]]))
print(len(spots),'spots,',seen,'parts compared, missing or different:',bad,samples[:6]);print('most parts drawn at once',most,', made in all',len(G.ALL))
sys.exit(bad>0)
