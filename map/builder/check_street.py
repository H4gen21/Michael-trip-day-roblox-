"""Runs src/client/Street.client.lua from a place file along a ride and checks what it draws.
usage: check_street.py FILE [Points | Ride_<id>] [--at KM | --xz X Z  --dump parts.json]   (the dump holds the parts around that spot, for a preview)"""
import sys,re,math,json,time,argparse,lxml.etree as ET,lupa.lua54 as lupa,shapely
A=argparse.ArgumentParser();A.add_argument('file');A.add_argument('ride',nargs='?',default='Points');A.add_argument('--at',type=float);A.add_argument('--xz',type=float,nargs=2);A.add_argument('--dump');a=A.parse_args()
src={}
for i in ET.parse(a.file,ET.XMLParser(huge_tree=True)).getroot().iter('Item'):
    if i.get('class') in('ModuleScript','LocalScript'): p={c.get('name'):c.text for c in i.find('Properties')};src[p['Name']]=p['Source']
L=lupa.LuaRuntime(unpack_returned_tuples=True);G=L.globals();G.SRC=L.table_from(src)
L.execute(r'''
unpack=table.unpack; math.atan2=function(a,b) return math.atan(a,b) end; math.clamp=function(x,a,b) return math.max(a,math.min(b,x)) end
local V={};V.__index=function(v,k) if k=="Magnitude" then return math.sqrt(v.X^2+v.Y^2+v.Z^2) end if k=="Unit" then return v/v.Magnitude end end
Vector3={new=function(x,y,z) return setmetatable({X=x,Y=y,Z=z},V) end}
V.__add=function(a,b)return Vector3.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end;V.__sub=function(a,b)return Vector3.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
V.__mul=function(a,s)return Vector3.new(a.X*s,a.Y*s,a.Z*s)end;V.__div=function(a,s)return a*(1/s)end
local C={};C.__index=function(c,k) if k=="Position" then return Vector3.new(c[1],c[2],c[3]) end end
local function mk(x,y,z,a,b,c,d,e,f,g,h,i) return setmetatable({x,y,z,a,b,c,d,e,f,g,h,i},C) end
C.__mul=function(p,q) local o={}
 for r=0,2 do o[r+1]=p[r+1]+p[4+r*3]*q[1]+p[5+r*3]*q[2]+p[6+r*3]*q[3] for k=0,2 do o[4+r*3+k]=p[4+r*3]*q[4+k]+p[5+r*3]*q[7+k]+p[6+r*3]*q[10+k] end end return mk(unpack(o)) end
CFrame={new=function(x,y,z) return mk(x,y,z,1,0,0,0,1,0,0,0,1) end,
 Angles=function(x,y,z) local c,s=math.cos,math.sin;return mk(0,0,0,1,0,0,0,c(x),-s(x),0,s(x),c(x))*mk(0,0,0,c(y),0,s(y),0,1,0,-s(y),0,c(y))*mk(0,0,0,c(z),-s(z),0,s(z),c(z),0,0,0,1) end,
 lookAt=function(a,b) local d=(a-b).Unit;local r=Vector3.new(d.Z,0,-d.X).Unit;local u=Vector3.new(d.Y*r.Z-d.Z*r.Y,d.Z*r.X-d.X*r.Z,d.X*r.Y-d.Y*r.X);return mk(a.X,a.Y,a.Z,r.X,u.X,d.X,r.Y,u.Y,d.Y,r.Z,u.Z,d.Z) end}
Color3={fromRGB=function(r,g,b)return r*65536+g*256+b end};UDim2={new=function()end}
Enum=setmetatable({},{__index=function()return setmetatable({},{__index=function(_,k)return k end})end})
ALL={};Instance={new=function(c) local o={ClassName=c};if c:find("Part") then ALL[#ALL+1]=o end return o end}
os.clock=function() return NOW end;NOW=0
root={Position=Vector3.new(0,0,0)}
local S={Players={LocalPlayer={GetAttribute=function() end,Character={FindFirstChild=function() return root end}}},RunService={Heartbeat={Connect=function(_,f) FRAME=f end}},ReplicatedStorage={WaitForChild=function(_,k)return k end}}
game={GetService=function(_,n)return S[n]end};workspace={}
script={WaitForChild=function(_,k) return k end}
require=function(m) return assert(load(assert(SRC[m],"no module "..m),m))() end
local D=require("RouteData");require=function() return D end
assert(load(SRC.Street,"street"))()
function at(x,z,n) root.Position=Vector3.new(x,0,z);for i=1,n do NOW=NOW+1/60;FRAME() end end
function parts() local o={} for _,p in ipairs(ALL) do local c=p.CFrame;if c and c[2]<8000 then local text,ink;if p.Name=="Sign" then text=TEXT(p) end
 o[#o+1]={c[1],c[2],c[3],p.Size.X,p.Size.Y,p.Size.Z,c[4],c[5],c[6],c[7],c[8],c[9],c[10],c[11],c[12],p.Color,p.Name,text or false,p.Transparency or 0} end end return o end
function count() local n=0 for _,p in ipairs(ALL) do if p.CFrame[2]<8000 then n=n+1 end end return n end
''')
L.execute('local old=Instance.new;LB={};function TEXT(p) return LB[p] or "" end;Instance.new=function(c) local o=old(c);if c=="TextLabel" then local s={};return setmetatable(s,{__newindex=function(t,k,v) rawset(t,k,v) if k=="Parent" then GUI=v;v.label=t end end}) end return o end')
L.execute('function TEXT(p) for _,g in ipairs(GUIS or {}) do if g.Parent==p then return g.label.Text.."\\1"..string.format("%06x",g.label.TextColor3) end end return "" end;local old=Instance.new;GUIS={};Instance.new=function(c) local o=old(c);if c=="SurfaceGui" then GUIS[#GUIS+1]=o end return o end')
pt=[tuple(map(float,m)) for m in re.findall(r'x = ([-\d.]+), y = ([-\d.]+), z = ([-\d.]+)',src[a.ride])]
rl=shapely.LineString([(p[0],p[2]) for p in pt]);M=1/.28
get=lambda:[list(p.values()) for p in G.parts().values()]
if a.dump:
    q=shapely.Point(a.xz) if a.xz else rl.interpolate(a.at*1000*M);G.at(q.x,q.y,300);json.dump([[*p[:16],{'Wedge':'W','Crown':'S','Cylinder':'C'}.get(p[16],'B'),p[17],p[18]] for p in get()],open(a.dump,'w'));print(G.count(),'parts');sys.exit()
# ride at 90 km/h: how many parts, and nothing in the rider's way
most=n=0;block={};t0=time.time();s=0
while s<rl.length:
    q=rl.interpolate(s);G.at(q.x,q.y,20);s+=30;c=0
    if int(s/30)%12==0:
        c=G.count();most=max(most,c)
        y=min(pt,key=lambda p:math.hypot(p[0]-q.x,p[2]-q.y))[1]
        for p in get():
            if math.hypot(p[0]-q.x,p[2]-q.y)>200 or p[18]==1: continue
            ex=[sum(abs(p[6+r*3+k])*p[3+k]/2 for k in range(3)) for r in range(3)]
            if p[1]-ex[1]>y+3*M or p[1]+ex[1]<y+1 or max(ex[0],ex[2])>25: continue
            d=rl.distance(shapely.Point(p[0],p[2]))
            if d<1.2*M: block.setdefault(p[16],set()).add((round(p[0]),round(p[2])))
print(f'{a.ride}: {rl.length/M/1000:.1f} km, most parts at once {most}, made in all {len(G.ALL)}, signs {len(G.GUIS)}, in the way of the ride',{k:(len(v),sorted(v)[:4]) for k,v in block.items()},f'{time.time()-t0:.0f} s')
