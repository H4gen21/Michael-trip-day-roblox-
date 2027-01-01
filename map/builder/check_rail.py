"""Tests a map with the commuter line, without Roblox: trains, doors, clearance, and whether you can walk from the street to every platform.
usage: check_rail.py FILE [ride|fit|walk|bring|two ...]   (the parts can run side by side)"""
import sys,math,time,heapq,collections,lxml.etree as ET,numpy as np
import shapely,shapely.ops;from shapely.geometry import Polygon,Point,LineString;from shapely.strtree import STRtree
f=sys.argv[1];what=set(sys.argv[2:]) or {'ride','fit','walk','bring','two'};M=1/.28;ok=True
def say(good,*a):
    global ok
    ok&=bool(good);print('OK  ' if good else 'FAIL',*a)
hollow=set();P=[];src={};refs=set();n=0
long_=[]
for _,i in ET.iterparse(f,tag='Item',huge_tree=True):
    n+=1;refs.add(i.get('referent'));p={c.get('name'):c for c in i.find('Properties')}
    if 'size' in p and max(float(c.text) for c in p['size'])>2048: long_.append(p['Name'].text)
    if i.get('class').endswith('Script'): src[p['Name'].text]=p['Source'].text or ''
    if i.get('class')=='Folder' and p['Name'].text.startswith('Station '): hollow|={q.find("Properties/string[@name='Name']").text for q in i.iterfind('Item') if q.find("Properties/bool[@name='CanCollide']") is not None and q.find("Properties/bool[@name='CanCollide']").text=='false'}
    if i.get('class') in('Part','SpawnLocation','WedgePart') and ('CanCollide' not in p or p['CanCollide'].text=='true'):
        cf=[float(c.text) for c in p['CFrame']];P.append((p['Name'].text,cf[:3],np.array(cf[3:]).reshape(3,3),[float(c.text) for c in p['size']],i.get('class')=='WedgePart'))
say(n==len(refs),n,'items, no repeated ids');say(not long_,'no part is longer than the 2,048 studs that Studio allows',long_[:9])
odd=[(q[0],q[3]) for q in P if abs(np.linalg.det(q[2])-1)>2e-3 or max(q[3])>2048];say(not odd,len(P),'solid parts have valid shapes',odd[:4])
# outline from above, and lowest and highest point
SH=[];LO=[];HI=[]
for nm,c,r,s,wedge in P:
    k=np.array([[a,b,d] for a in(-.5,.5) for b in(-.5,.5) for d in(-.5,.5) if not wedge or b<0 or d>0])*s@r.T+c;SH.append(shapely.convex_hull(shapely.MultiPoint(k[:,[0,2]])));LO.append(k[:,1].min());HI.append(k[:,1].max())
import lupa.lua54 as lupa
L=lupa.LuaRuntime();L.execute(r'''
math.atan2=math.atan2 or math.atan;typeof=function(v) return type(v)=='table' and rawget(v,'X') and rawget(v,'Z') and 'Vector3' or type(v) end
math.clamp=function(x,a,b) return math.max(a,math.min(b,x)) end
local V={};V.__index=function(v,k) if k=="Magnitude" then return math.sqrt(v.X^2+v.Y^2+v.Z^2) end if k=="Unit" then return v/v.Magnitude end return V[k] end
local function vec(x,y,z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0},V) end
Vector3={new=vec};V.__add=function(a,b) return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end;V.__sub=function(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end;V.__unm=function(a) return vec(-a.X,-a.Y,-a.Z) end
V.__mul=function(a,s) return vec(a.X*s,a.Y*s,a.Z*s) end;V.__div=function(a,s) return a*(1/s) end
local C={};C.__index=function(c,k) if k=="Position" then return vec(c[1],c[2],c[3]) elseif k=="LookVector" then return vec(-c[6],-c[9],-c[12]) end return C[k] end
local function cf(...) return setmetatable({...},C) end
local function rot(c,v) return c[4]*v.X+c[5]*v.Y+c[6]*v.Z,c[7]*v.X+c[8]*v.Y+c[9]*v.Z,c[10]*v.X+c[11]*v.Y+c[12]*v.Z end
C.__mul=function(a,b) local x,y,z=rot(a,vec(b[1],b[2],b[3]));local o={a[1]+x,a[2]+y,a[3]+z} for i=0,2 do for j=0,2 do o[4+i*3+j]=a[4+i*3]*b[4+j]+a[5+i*3]*b[7+j]+a[6+i*3]*b[10+j] end end return setmetatable(o,C) end
function C:Inverse() local r=cf(0,0,0,self[4],self[7],self[10],self[5],self[8],self[11],self[6],self[9],self[12]);local x,y,z=rot(r,vec(self[1],self[2],self[3]));r[1],r[2],r[3]=-x,-y,-z return r end
function C:PointToObjectSpace(p) local i=self:Inverse();local x,y,z=rot(i,p) return vec(x+i[1],y+i[2],z+i[3]) end
CFrame={new=function(x,y,z) if type(x)=="table" then x,y,z=x.X,x.Y,x.Z end return cf(x or 0,y or 0,z or 0,1,0,0,0,1,0,0,0,1) end,
 lookAt=function(a,b) local b_=(a-b).Unit;local rx,rz=b_.Z,-b_.X;local m=math.sqrt(rx*rx+rz*rz);rx,rz=rx/m,rz/m;return cf(a.X,a.Y,a.Z,rx,b_.Y*rz,b_.X,0,b_.Z*rx-b_.X*rz,b_.Y,rz,-b_.Y*rx,b_.Z) end,
 Angles=function(x,y,z) local a,b=math.cos(x),math.sin(x);local c,d=math.cos(y),math.sin(y);return cf(0,0,0,c,0,d,b*d,a,-b*c,-a*d,b,a*c) end}
Font={new=function(f,w) return {Family=f,Weight=w} end,fromEnum=function(f) return {Family=f} end};Color3={fromRGB=function(...) return {...} end};UDim2={new=function(...) return {...} end};UDim=UDim2;Vector2={new=function(x,y) return {X=x,Y=y} end}
Enum=setmetatable({},{__index=function(_,k) return setmetatable({},{__index=function(_,j) return k.."."..j end}) end})
function signal() local s={h={}} function s:Connect(f) s.h[#s.h+1]=f end function s:fire(...) for _,f in ipairs(s.h) do f(...) end end return s end
local MT={};local I={};local SIG={PreRender=1,Activated=1,MouseEnter=1,MouseLeave=1,InputBegan=1,PreSimulation=1,OnServerEvent=1,OnClientEvent=1,PlayerRemoving=1}
I.__index=function(o,k) if MT[k] then return MT[k] end local s=rawget(o,"_s") if SIG[k] then s[k]=s[k] or signal() return s[k] end if o._p[k]~=nil then return o._p[k] end if k=="Position" and o._p.CFrame then return o._p.CFrame.Position end for _,c in ipairs(o._c) do if c._p.Name==k then return c end end end
I.__newindex=function(o,k,v) o._p[k]=v if k=="Parent" and v then table.insert(v._c,o) end end
function Obj(n,p) local o=setmetatable({_p=p or {},_c={},_s={}},I);o._p.Name=n return o end
Instance={new=function(c) local o=Obj(c) o._p.AbsoluteSize={X=0,Y=0} o._p.AbsolutePosition={X=0,Y=0} return o end}
function MT:WaitForChild(n) return assert(self[n],"no child "..n) end
function MT:FindFirstChild(n) return self[n] end
function MT:GetServerTimeNow() return NOW end
function MT:SetAttribute(k,v) self._p["attr_"..k]=v end
function MT:GetAttribute(k) return self._p["attr_"..k] end
function MT:FindFirstChildOfClass(n) for _,c in ipairs(self._c) do if c._p.Name==n then return c end end end
function MT:GetPropertyChangedSignal(n) self._s[n]=self._s[n] or signal() return self._s[n] end
function MT:GetChildren() return self._c end
function MT:FireClient(p,...) self.OnClientEvent:fire(...) end
function MT:FireServer(...) self.OnServerEvent:fire(player,...) end
function MT:RequestStreamAroundAsync() end
function MT:GetPlayers() return PLAYERS or {player} end
function MT:PivotTo(c) HRP.CFrame=c end
function MT:BulkMoveTo(ps,cs) for i,p in ipairs(ps) do p.CFrame=cs[i] end end
NOW=1000000;os.clock=function() return NOW end;task={delay=function(t,f) LATER=f end,spawn=function(f,...) f(...) end}
S={};game={GetService=function(_,n) S[n]=S[n] or Obj(n) return S[n] end};workspace=Obj("workspace");workspace.CurrentCamera=Obj("Camera",{CFrame=CFrame.new(0,0,0)})
Obj("RailData").Parent=game:GetService("ReplicatedStorage")
player=Obj("ran");Obj("PlayerGui").Parent=player;char=Obj("ran");hum=Obj("Humanoid",{Health=100});hum.Parent=char;HRP=Obj("HumanoidRootPart",{CFrame=CFrame.new(0,50,0)});HRP.Parent=char;player.Character=char;game:GetService("Players").LocalPlayer=player
''')
import os;sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)));import mock_net;L.execute(mock_net.TASKS);G=L.globals();G.SRC=L.table_from(src)
L.execute(r'''script={WaitForChild=function(_,k) return k end}
local loaded={};require=function(m) local n=type(m)=="string" and m or m.Name if not loaded[n] then loaded[n]=assert(load(assert(SRC[n],"no module "..tostring(n)),n))() end return loaded[n] end
for _,n in ipairs({"Hud","RailRuns","RunControl","Riders"}) do Obj(n).Parent=S.ReplicatedStorage end;RAIL=require("RailData")
game:GetService("TextService").GetTextSize=function(_,t,size,_,room) local n=0 for l in (t.."\n"):gmatch("(.-)\n") do n=n+math.max(1,math.ceil(#l*7/room.X)) end return {Y=n*size} end
assert(load(SRC.RailServer,"server"))()
local code=SRC.Trains.."\nAPI={state=state,trains=trains,carFrame=carFrame,lines=lines,nextArrival=nextArrival,services=services,clock=clock,riding=function() return riding end,status=function() return chip.label.Text end,press=function() chip.buttons[1].Activated:fire() end,at=at,pools={detailPool,simplePool,cabPool},poses=function() return poses end}"
assert(load(code,"trains"))()
function frame(dt) NOW=NOW+dt;TICK();workspace.CurrentCamera.CFrame=HRP.CFrame*CFrame.new(0,3,0);S.RunService.PreSimulation:fire(dt) end
function reset() local f=S.ReplicatedStorage.TrainShifts for k in pairs(f:GetAttributes()) do f:SetAttribute(k,nil) end end
function place(x,y,z) HRP.CFrame=CFrame.new(x,y,z) end''')
A=G.API;R=G.RAIL;tree=STRtree(SH);FLOOR=R.PlatformHeight;names=[s.name for s in R.Stations.values()]
def levels(j,x,z):
    # lowest and highest height of a part at one spot
    _,c,r,s,_=P[j];k=int(np.argmax(abs(r[1])));up=r[:,k]
    if abs(up[1])<.5: return LO[j],HI[j]
    y=c[1]+((c[0]-x)*up[0]+(c[2]-z)*up[2])/up[1];return max(LO[j],y-s[k]/2/abs(up[1])),min(HI[j],y+s[k]/2/abs(up[1]))
if 'fit' in what:
    # the train's outline swept along every track must not touch anything solid, and platforms must be at its doors
    for k,l in A.lines.items():
        t=l.track;pts=[(t.x[i],t.z[i]) for i in range(1,len(t.x)+1)];line=LineString(pts);ys=t.y;hits=collections.Counter();where=[];mean=lambda s:A.at(t,s).Y
        for i in range(0,int(line.length/200)+1):
            seg=shapely.ops.substring(line,i*200,min(line.length,i*200+200)) if i*200<line.length else None
            if seg is None or seg.length<1: continue
            z=seg.buffer(1.45*M,cap_style='flat');y=mean(i*200+100)
            for j in tree.query(z,predicate='intersects'):
                if LO[j]>y+8*M or HI[j]<y-8*M: continue
                q_=SH[j].intersection(z).representative_point();yy=mean(line.project(q_));lo,hi=levels(j,q_.x,q_.y)
                if lo<yy+4.6*M and hi>yy+.1*M: hits[P[j][0]]+=1;where.append((P[j][0],round(float(hi-yy)/M,2),min((round(math.dist((P[j][1][0],P[j][1][2]),(q.x,q.z))/M),q.name) for q in R.Stations.values()),round(SH[j].intersection(z).area/M/M,1)))
        say(not hits,k,f'{line.length/M/1000:.2f} km, solid things in the way:',dict(hits),where[:8])
        for st in l.stops.values():
            bad=[]
            for c in range(1,R.Cars+1):
                for zz in(-7.2,-2.4,2.4,7.2):
                    s=st.s+(R.Cars/2+.5-c)*R.CarLength+zz*M;p=A.at(t,s);q=A.at(t,s+2);u=((q.X-p.X)/2,(q.Z-p.Z)/2);sg=-1 if st.left else 1  # right of travel is (-uz, ux) in x, z
                    e=Point(p.X-u[1]*sg*2.2*M,p.Z+u[0]*sg*2.2*M);top=[HI[j]-p.Y for j in tree.query(e,predicate='intersects') if abs(HI[j]-p.Y-FLOOR)<.5]
                    if not top: bad.append((c,zz))
            say(not bad,k,st.name,'all 40 doors open onto the platform' if not bad else f'{len(bad)} of 40 doors miss the platform {bad[:3]}')
    # nobody bumps their head on the stairs: 2.1 m free above every step
    low=collections.Counter()
    for nm,c,r,s,_ in P:
        if nm not in('Stairs','Escalator'): continue
        for k in np.linspace(-.46,.46,24):
            for z in(-.35,0,.35):
                p=np.array(c)+r@np.array([k*s[0],s[1]/2,z*s[2]])
                for j in tree.query(Point(p[0],p[2]),predicate='intersects'):
                    a,b=levels(j,p[0],p[2])
                    if a<p[1]+2.1*M and b>p[1]+.35*M and P[j][0]!='Step edge': low[min((math.dist((c[0],c[2]),(q.x,q.z)),q.name) for q in R.Stations.values())[1],P[j][0]]+=1
    low={k:v for k,v in low.items() if v>1};say(not low,'2.1 m of headroom on all stairs',low)
    # overhead parts of a station can be bumped into
    soft=[k for k in hollow if any(w in k.lower() for w in('roof','canopy')) and not k.endswith(('brace','truss','edge','post'))];say(not soft,'roofs and ceilings of the stations are solid',soft)
if 'ride' in what:
    # the whole day: every published time is kept, trains never jump or meet, and doors only open when standing still
    import csv,os
    book={r['number']:r for r in csv.DictReader(open(os.path.dirname(os.path.abspath(__file__))+'/data/timetable.csv',encoding='utf-8'))};S=A.services;late=[];seen=set();fast=0;jump=0;wild=[];pos=collections.defaultdict(list);kinds=collections.Counter()
    for i in range(1,len(S)+1):
        q=S[i];last=None
        for p in(q.east,q.west):
            if not p: continue
            seen.add(p.number);r=book[p.number]
            for m,a in p.arrive.items():
                n=p.stops[m].name;x=a if m==p.last and not p.legs[len(p.legs)].leaves else p.leave[m];w=r[n];late+=[(p.number,n,w,x)] if w=='-' or int(x//60)%1440!=int(w[:2])*60+int(w[3:]) else []
            if sum(v!='-' for k,v in r.items() if k in names)!=len(list(p.arrive.keys())): late.append((p.number,'stops'))
            for g in p.legs.values(): fast=max(fast,g.v or 0)
        t=math.ceil(q.begin/2)*2;turned=0
        while t<q.finish:
            o=A.state(i,t);here=(o.s,o.line.name,o.line.track)
            if last and last[1]==here[1]: jump=max(jump,abs(here[0]-last[0]))
            elif last: a,b=A.at(last[2],last[0]),A.at(here[2],here[0]);turned=math.dist((a.X,a.Z),(b.X,b.Z))
            if o.doors>0 and o.speed>0 or turned>3: wild.append((i,t))
            pos[t].append((i,o.line.name,o.s));last=here;t+=2
    say(len(seen)==len(book) and not late,f'{len(seen)} trains of the published timetable keep their minute at every station',late[:5])
    say(jump<=fast*2+1 and fast/M*3.6<100 and not wild,f'top speed {fast/M*3.6:.0f} km/h, largest step in 2 s {jump/M:.0f} m, doors closed while moving',wild[:3])
    ln={k:l.track.length for k,l in A.lines.items()};near=(9e9,)
    for t,o in pos.items():
        lane=collections.defaultdict(list)
        for i,n,s in o:
            lane[n[:4]].append((s,i,n[4:]))
        for d,v in lane.items():
            v.sort()
            for a,b in zip(v,v[1:]):
                if a[2]!=b[2] and min(ln[d+'5']-a[0],a[0])<900*M: continue  # side by side at Tanah Abang
                near=min(near,((b[0]-a[0])/M,t,A.services[a[1]][1] if 0 else a[1],b[1],d))
    say(near[0]>R.Cars*R.CarLength/M+60,'closest two trains on one track come, front to front, in metres:',near)
    # at every station the button brings the train to Tanah Abang to the platform the player is put on
    far=[]
    for st in R.Stations.values():
        G.place(st.px,st.py+3,st.pz);G.frame(1/30);G.frame(.6);A.press();o=[]
        for i in range(900):
            G.frame(1/5);o=[o for o in A.trains(A.clock()).values() if o.at and o.doors==1 and o.line.stops[o.at].name==st.name and (o.line.east or st.name=='Tanah Abang')]
            if o: break
        side=[abs(A.carFrame(q,c).PointToObjectSpace(A.carFrame(q,c),G.CFrame.new(st.px,st.py,st.pz).Position).X)/M for q in o for c in range(1,R.Cars+1)]
        if not side or min(side)>5.5 or st.name!='Tanah Abang' and not any(q.line.east for q in o): far.append((st.name,[q.line.name for q in o],side and round(min(side),1)))
    say(not far,'the next train stops beside the player at all stations',far);G.reset()
    # board at Jatake, ride to the end, skipping between stops, then walk out
    st=R.Stations[1];G.place(st.px,st.py,st.pz);G.frame(1/30);G.frame(.3);w0=A.status();A.press();
    T0=time.time();b=None
    for i in range(3000):
        G.frame(1/20)
        o=[o for o in A.trains(A.clock()).values() if o.at and o.doors==1 and o.line.east and o.line.stops[o.at].name=='Jatake']
        if o: b=o[0];break
    say(b,'waiting at Jatake shows:',w0.replace('\n',' | '),'and the train comes when called')
    cf=A.carFrame(b,5);G.HRP.CFrame=L.eval('function(a,b) return a*b end')(cf,G.CFrame.new(0.2*M,FLOOR+3,1*M));k=b.k;seen=[];off=0;texts=[]
    while time.time()-T0<75:
        before=G.HRP.CFrame.Position;G.frame(1/30);r=A.riding()
        if not r: break
        o=A.state(k,A.clock())
        if not o.line.east: seen.append('Tanah Abang') if len(seen)==10 else None;break
        q=A.carFrame(o,5).PointToObjectSpace(A.carFrame(o,5),G.HRP.CFrame.Position);off=max(off,abs(q.X-.2*M),abs(q.Z-M))
        if o.at and (not seen or seen[-1]!=o.line.stops[o.at].name): seen.append(o.line.stops[o.at].name);texts.append(A.status())
        if len(seen)<11 and (o.at and o.doors==1 or not o.at and o.speed>8*M): A.press()
        elif len(seen)==11 and o.doors==1: break
    say(seen==names and off<.5,f'rode {len(seen)} stops from {seen[0]} to {seen[-1]}, drifted {off:.2f} studs inside the car');print('     signs read:',texts[1:3],A.status().replace('\n',' | '))
    say(G.player._p['attr_OnTrain'],'the bike script can tell the player is on a train')
    # a train that ends at Serpong puts its last riders on the platform, and the button helps someone off the tracks
    i=next(i for i in range(1,len(S)+1) if S[i].east and S[i].east.number=='1673');p=S[i].east;st=next(s for s in R.Stations.values() if s.name=='Serpong')
    G.place(0,5000,0);G.frame(p.finish-20-A.clock());G.frame(1/30);G.HRP.CFrame=L.eval('function(a,b) return a*b end')(A.carFrame(A.state(i,A.clock()),5),G.CFrame.new(0,FLOOR+3,M));G.frame(1/30);G.frame(1/30);on=A.riding();G.frame(.3);text=A.status()
    for _ in range(60): G.frame(.5)
    q=G.HRP.CFrame.Position;say(on and not A.riding() and math.hypot(q.X-st.px,q.Z-st.pz)<3*M,'a train that ends at Serpong leaves its rider on the platform:',text.replace('\n',' | '))
    s=next(x.s for x in A.lines.east5.stops.values() if x.name=='Serpong');c=A.at(A.lines.east5.track,s);G.place(c.X,st.py-M+3,c.Z);G.frame(1/30);G.frame(.3);G.frame(2);G.frame(.3);A.press();q=G.HRP.CFrame.Position
    say(math.hypot(q.X-st.px,q.Z-st.pz)<3*M,'the button brings someone on the tracks back to the platform')
    made=[p.made for p in A.pools.values()];say(made[0]<=12,'cars made (detailed, plain, cabs):',made)
if 'walk' in what:
    # flood fill on half-metre squares: a step up of at most 0.5 m, 1.7 m of headroom, from outside each station to its platforms
    only=[w for w in sys.argv[2:] if w in names]
    for st in R.Stations.values():
        if only and st.name not in only: continue
        cx,cz=st.x,st.z;W=170*M;g=.4*M;box=shapely.box(cx-W,cz-W,cx+W,cz+W);J=[j for j in tree.query(box)];n=int(2*W/g);cells=collections.defaultdict(list);yard=st.y
        for j in J:
            if P[j][0]=='Ground': continue
            c,r,s=np.array(P[j][1]),P[j][2],np.array(P[j][3]);x0,z0,x1,z1=SH[j].bounds;fat=.45*M/2.6
            xs=np.arange(max(0,int((x0-fat-cx+W)/g)),min(n-1,int((x1+fat-cx+W)/g)+1)+1);zs=np.arange(max(0,int((z0-fat-cz+W)/g)),min(n-1,int((z1+fat-cz+W)/g)+1)+1)
            if not len(xs) or not len(zs): continue
            X,Z=np.meshgrid(cx-W+(xs+.5)*g,cz-W+(zs+.5)*g,indexing='ij');near=shapely.distance(SH[j],shapely.points(X,Z))
            # height of the part's top and underside above each square
            up=r[:,1];dy=((c[0]-X)*up[0]+(c[2]-Z)*up[2])/up[1]+c[1] if abs(up[1])>.5 else None
            top=dy+s[1]/2/up[1] if dy is not None else np.full(X.shape,HI[j]);bot=dy-s[1]/2/up[1] if dy is not None else np.full(X.shape,LO[j])
            for a,b in zip(*np.nonzero(near<=fat)): cells[xs[a],zs[b]].append((float(np.clip(bot[a,b],LO[j],HI[j])),float(np.clip(top[a,b],LO[j],HI[j])),near[a,b]<=g*.2))
        head=1.7*M;step=.55*M
        def stand(c):
            o=[]
            v=cells.get(c,());
            for h in [yard]+[t for _,t,on in v if on]:
                if not any(b<h+head and t>h+step*.6 for b,t,_ in v): o.append(h)
            return o
        memo={};S_=lambda c:memo.setdefault(c,None) or memo.__setitem__(c,stand(c)) or memo[c]
        start=[(i,j) for i in(1,n-2) for j in range(1,n-1,9)]+[(i,j) for j in(1,n-2) for i in range(1,n-1,9)];Q=collections.deque((c,h) for c in start for h in S_(c) if abs(h-yard)<.3);seen=set((c,round(h,1)) for c,h in Q)
        # the tracks are out of bounds: walking across the rails does not count
        rail=[LineString([(l.track.x[i],l.track.z[i]) for i in range(1,len(l.track.x)+1)]).intersection(box).buffer(1.5*M) for l in A.lines.values()];ban=shapely.union_all(rail);shapely.prepare(ban);wk=shapely.union_all([SH[j] for j in J if P[j][0]=='Walkway']) if any(P[j][0]=='Walkway' for j in J) else Point(0,0);bad={}
        def banned(c,h):
            if h>yard+4*M: return False
            if c not in bad: p=Point(cx-W+(c[0]+.5)*g,cz-W+(c[1]+.5)*g);bad[c]=ban.intersects(p) and not wk.intersects(p)
            return bad[c]
        while Q:
            c,h=Q.popleft()
            for d in((1,0),(-1,0),(0,1),(0,-1)):
                e=(c[0]+d[0],c[1]+d[1])
                if not(0<=e[0]<n and 0<=e[1]<n): continue
                for h2 in S_(e):
                    k=(e,round(h2,1))
                    if k not in seen and -3*M<h2-h<step and not banned(e,h2): seen.add(k);Q.append((e,h2))
        if 'map' in what:  # picture of where you can walk, coloured by height
            import matplotlib;matplotlib.use('Agg');import matplotlib.pyplot as plt;im=np.full((n,n),np.nan)
            for (a,b),h in sorted(seen,key=lambda q:q[1]): im[b,a]=(h-yard)/M
            plt.figure(figsize=(16,16));plt.imshow(im,cmap='turbo');[plt.plot((np.array(SH[j].exterior.xy[0])-cx+W)/g,(np.array(SH[j].exterior.xy[1])-cz+W)/g,'k',lw=.5) for j in J if P[j][0]!='Ground' and SH[j].geom_type=='Polygon'];plt.xlim(0,n);plt.ylim(n,0);plt.savefig('/tmp/walk_'+st.name+'.png',dpi=70)
        plats=[j for j in J if P[j][0]=='Platform'];res=[]
        # count platform pieces reached
        groups=[]
        for u in getattr(shapely.union_all([SH[j].buffer(.3) for j in plats]),'geoms',[shapely.union_all([SH[j].buffer(.3) for j in plats])]):
            js=[j for j in plats if u.intersects(Point(P[j][1][0],P[j][1][2]))];got=0
            for j in js: c=(int((P[j][1][0]-cx+W)/g),int((P[j][1][2]-cz+W)/g));got+=any(((c[0]+a,c[1]+b),round(HI[j],1)) in seen or ((c[0]+a,c[1]+b),round(HI[j]+.1,1)) in seen or ((c[0]+a,c[1]+b),round(HI[j]-.1,1)) in seen for a in range(-2,3) for b in range(-2,3))
            groups.append((got,len(js)))
        used=[q for q in groups if q[1]>3];say(sum(q[0]>=.7*q[1] for q in used)>=(2 if st.name!='Tanah Abang' else 1) and (all(q[0] for q in used) or st.name=='Tanah Abang'),st.name,'platform pieces you can walk to from the street, per platform:',groups)
if 'bring' in what:
    # calls to one place after another, as fast as a player can: each one has to work, and trains never end up inside each other
    import random;rnd=random.Random(4);L.execute(r'''
reset();TOLD={};local I=getmetatable(player);local old=I.__index;I.__index=function(o,k) if k=="FireClient" then return function(_,p,...) TOLD[#TOLD+1]=table.concat({...}," ") end end return old(o,k) end
function call(st,east) TOLD={};local v=Vector3.new(st.px,st.py+3,st.pz);HRP.CFrame=CFrame.new(v);S.ReplicatedStorage.RailEvent.OnServerEvent:fire(player,"bring",st.name,east) end''')
    def apart():  # metres between the middles of the closest two trains on one track
        o=[(q.line.name,q.s/M) for q in A.trains(A.clock()).values()];return min((abs(a[1]-b[1]) for i,a in enumerate(o) for b in o[:i] if a[0]==b[0]),default=1e9)
    waits=[];said=collections.Counter();near=1e9;sts=[s for s in G.RAIL.Stations.values()];n0=len(A.trains(A.clock()))
    for n in range(160):
        st=sts[rnd.randrange(len(sts))] if n>=60 else sts[n//12];east=rnd.random()<.5 if n>=60 else n%12<9
        if st.name=='Jatake': east=True
        if st.name=='Tanah Abang': east=False
        w0=A.nextArrival(east,st.name,A.clock())[0]
        if w0 is None: continue
        G.call(st,east);w=A.nextArrival(east,st.name,A.clock())[0];said.update(G.TOLD.values())
        if w0>20: waits.append((round(w),st.name,east,round(w0)))
        for _ in range(rnd.choice([1,8,30,45])): G.NOW+=2;G.TICK();near=min(near,apart())
    say(max(waits)[0]<=90,len(waits),'calls, the train is there after',round(sum(w[0] for w in waits)/len(waits)),'s on average; the longest:',sorted(waits)[-3:],'messages:',dict(said),'trains out:',n0,'then',len(A.trains(A.clock())))
    say(near>G.RAIL.Cars*G.RAIL.CarLength/M,f'the closest two trains came to each other: {near:.0f} m between their middles')
if 'two' in what:
    # two players in one train, a third at a station: it only moves ahead when most of those aboard want it, and for all of them
    L.execute(r'''
reset();TOLD={};local I=getmetatable(player);local old=I.__index;I.__index=function(o,k) if k=="FireClient" then return function(_,p,...) TOLD[#TOLD+1]={p.Name,...} end end return old(o,k) end
local function person(name) local p=Obj(name);local c=Obj(name);local b=Obj("HumanoidRootPart");b.Parent=c;Obj("Humanoid").Parent=c;p.Character=c;p.Parent=S.Players;return p,b end
ANA,ANAS=person("ana");BUDI,BUDIS=person("budi");CICI,CICIS=person("cici");EVENT=S.ReplicatedStorage.RailEvent;PLAYERS={ANA,BUDI,CICI}
function ask(p,...) NOW=NOW+1 TICK() seat() EVENT.OnServerEvent:fire(p,...) end
local wait,k repeat NOW=NOW+30 local _;wait,_,_,k=API.nextArrival(true,"Jurangmangu",API.clock()) until wait>70;NOW=NOW+wait-70;K=k -- on its way to that station
function seat() local o=API.state(K,API.clock()) for i,b in ipairs({ANAS,BUDIS}) do if not b.out then local cf=API.carFrame(o,3+i);b.CFrame=cf;b.Position=cf.Position+Vector3.new(0,RAIL.PlatformHeight,0) end end end
function ahead() return S.ReplicatedStorage.TrainShifts:GetAttribute("k"..K) or 0 end
function told() local o={} for _,q in ipairs(TOLD) do o[#o+1]=table.concat(q," ",1,#q) end TOLD={} table.sort(o) return table.concat(o,", ") end
for _,s in ipairs(RAIL.Stations) do if s.name=="Jurangmangu" then CICIS.CFrame=CFrame.new(s.px,s.py+3,s.pz);CICIS.Position=Vector3.new(s.px,s.py+3,s.pz) end end''')
    G.ask(G.ANA,'aboard',f'k{G.K}');G.ask(G.BUDI,'aboard',f'k{G.K}');G.ask(G.CICI,'aboard',f'k{G.K}')
    say(G.ANA.GetAttribute(G.ANA,'OnTrain') and G.BUDI.GetAttribute(G.BUDI,'OnTrain') and not G.CICI.GetAttribute(G.CICI,'OnTrain'),'ana and budi are aboard; cici, who only says so, is not')
    G.ask(G.CICI,'bring','Jurangmangu',True);say(G.ahead()==0 and G.told()=='cici taken','cici cannot bring a train that others ride in')
    L.execute('local f=S.ReplicatedStorage.TrainShifts;for d=0,300 do f:SetAttribute("k"..K,-d);local o=API.state(K,API.clock());if o.at and o.plan.stops[o.at].name=="Sudimara" then f:SetAttribute("k"..K,-d+8) break end end;HELD=ahead()') # they just left Sudimara
    L.execute('local s for _,q in ipairs(RAIL.Stations) do if q.name=="Sudimara" then s=q end end;CICIS.CFrame=CFrame.new(s.px,s.py+3,s.pz);CICIS.Position=Vector3.new(s.px,s.py+3,s.pz)')
    G.told();G.ask(G.CICI,'bring','Sudimara',True);w=A.nextArrival(True,'Sudimara',A.clock());say(G.told()=='cici behind' and G.ahead()==G.HELD and 60<w[0]<130,f'cici calls the train behind them: it comes in {w[0]:.0f} s, and cici is told why');G.reset()
    G.ask(G.ANA,'skip');a=G.ahead();q=G.told();say(a==0 and q=='ana votes 1 2, budi votes 1 2','ana wants to skip ahead, the train waits for budi:',q)
    G.ask(G.BUDI,'skip');[G.ask(G.CICI,'nothing') for _ in range(2)];o=A.nextArrival(True,'Jurangmangu',A.clock());say(G.ahead()>20 and 0<o[0]<=10,f'budi too: {G.ahead():.0f} s ahead for everyone, at the station in {o[0]:.0f} s')
    L.execute('ANAS.out=true;ANAS.Position=Vector3.new(0,0,0)');G.ask(G.ANA,'aboard',None);G.ask(G.ANA,'skip');b=G.ahead();G.ask(G.BUDI,'aboard',f'k{G.K}');say(not G.ANA.GetAttribute(G.ANA,'OnTrain') and G.ahead()==b,'ana gets off and has no say any more')
    for _ in range(12): G.ask(G.CICI,'nothing')
    say(not G.BUDI.GetAttribute(G.BUDI,'OnTrain'),'budi, who was not heard of for a while, no longer counts');G.reset()
sys.exit(not ok)
