"""Checks the rider's own view on the motorbike (src/shared/RiderView.lua) without Roblox: camera, hands on the grips, speedometer,
free look, what the mirrors show and on which side, and that everything is put back afterwards.
usage: check_view.py [--dump FOLDER]   (the dump holds the parts and screens of every bike, for a preview)"""
import sys,re,os,glob,json,math,lupa.lua54 as lupa
HERE=os.path.dirname(os.path.abspath(__file__));ok=True
def say(good,*a):
    global ok
    ok&=bool(good);print('OK  ' if good else 'FAIL',*a,flush=True)
src={re.sub(r'(\.client|\.server)?\.lua$','',os.path.basename(f)):open(f,encoding='utf-8').read() for f in glob.glob(HERE+'/../../src/*/*.lua')}
L=lupa.LuaRuntime(unpack_returned_tuples=True);G=L.globals()
L.execute(re.search(r"L\.execute\(r'''(.*?)'''\)",open(HERE+'/check.py',encoding='utf-8').read(),re.S)[1])  # the stand-in for the Roblox API of check.py
src['MainMenu']='return {loading=function() end,start=function() return false end,isOpen=function() return false end}'  # without the main menu the card asks, as these tests expect
G.SRC=L.table_from(src)
L.execute(r'''
-- Frames that really turn in every direction, which the ones of check.py do not
local V=getmetatable(Vector3.new());local index=V.__index
function V.Cross(a,b) return Vector3.new(a.Y*b.Z-a.Z*b.Y,a.Z*b.X-a.X*b.Z,a.X*b.Y-a.Y*b.X) end;V.__unm=function(a) return a*-1 end
V.__mul=function(a,b) if type(a)=="number" then a,b=b,a end return Vector3.new(a.X*b,a.Y*b,a.Z*b) end
local C={};local function mk(...) return setmetatable({...},C) end
C.__index=function(c,k) if k=="Position" or k=="p" then return Vector3.new(c[1],c[2],c[3]) elseif k=="Rotation" then return mk(0,0,0,table.unpack(c,4,12))
 elseif k=="RightVector" then return Vector3.new(c[4],c[7],c[10]) elseif k=="UpVector" then return Vector3.new(c[5],c[8],c[11]) elseif k=="LookVector" then return Vector3.new(-c[6],-c[9],-c[12]) end return rawget(C,k) end
C.__mul=function(p,q) if getmetatable(q)==V then return Vector3.new(p[1]+p[4]*q.X+p[5]*q.Y+p[6]*q.Z,p[2]+p[7]*q.X+p[8]*q.Y+p[9]*q.Z,p[3]+p[10]*q.X+p[11]*q.Y+p[12]*q.Z) end
 local o={} for r=0,2 do o[r+1]=p[r+1]+p[4+r*3]*q[1]+p[5+r*3]*q[2]+p[6+r*3]*q[3] for k=0,2 do o[4+r*3+k]=p[4+r*3]*q[4+k]+p[5+r*3]*q[7+k]+p[6+r*3]*q[10+k] end end return mk(table.unpack(o)) end
C.__add=function(c,v) return mk(c[1]+v.X,c[2]+v.Y,c[3]+v.Z,table.unpack(c,4,12)) end
C.__eq=function(a,b) for i=1,12 do if a[i]~=b[i] then return false end end return true end
function C.Inverse(c) local r=mk(0,0,0,c[4],c[7],c[10],c[5],c[8],c[11],c[6],c[9],c[12]);local p=r*Vector3.new(c[1],c[2],c[3]);r[1],r[2],r[3]=-p.X,-p.Y,-p.Z return r end
function C.PointToWorldSpace(c,v) return c*v end;function C.PointToObjectSpace(c,v) return c:Inverse()*v end;function C.GetComponents(c) return table.unpack(c) end
CFrame={new=function(x,y,z,...) if select('#',...)==9 then return mk(x,y,z,...) end if type(x)=="table" then x,y,z=x.X,x.Y,x.Z end return mk(x or 0,y or 0,z or 0,1,0,0,0,1,0,0,0,1) end,
 Angles=function(x,y,z) local c,s=math.cos,math.sin;return mk(0,0,0,1,0,0,0,c(x),-s(x),0,s(x),c(x))*mk(0,0,0,c(y),0,s(y),0,1,0,-s(y),0,c(y))*mk(0,0,0,c(z),-s(z),0,s(z),c(z),0,0,0,1) end,
 fromMatrix=function(p,x,y,z) z=z or x:Cross(y).Unit return mk(p.X,p.Y,p.Z,x.X,y.X,z.X,x.Y,y.Y,z.Y,x.Z,y.Z,z.Z) end}
CFrame.lookAt=function(a,b) local z=(a-b).Unit;local x=Vector3.new(0,1,0):Cross(z);x=x.Magnitude<1e-6 and Vector3.new(1,0,0) or x.Unit return CFrame.fromMatrix(a,x,z:Cross(x),z) end
local tint={__index=function(c,k) if k=="Lerp" then return function(a,b,t) return Color3.new(a.R+(b.R-a.R)*t,a.G+(b.G-a.G)*t,a.B+(b.B-a.B)*t) end end end,__eq=function(a,b) return a.R==b.R and a.G==b.G and a.B==b.B end}
Color3={new=function(r,g,b) return setmetatable({R=r,G=g,B=b},tint) end,fromRGB=function(r,g,b) return setmetatable({R=r/255,G=g/255,B=b/255},tint) end};V.__eq=function(a,b) return a.X==b.X and a.Y==b.Y and a.Z==b.Z end
local I=getmetatable(workspace);local old=I.__index;local kinds={BasePart={Part=true,WedgePart=true}}
I.__index=function(o,k) if k=="PreRender" then o._s[k]=o._s[k] or signal() return o._s[k] end
 if k=="IsA" then return function(self,c) return self._p.ClassName==c or kinds[c]~=nil and kinds[c][self._p.ClassName]==true end end
 if k=="GetMouseDelta" then return function() return MOUSE end end
 if k=="GetDescendants" then return function(self) local all={} local function go(x) for _,c in ipairs(x._c) do all[#all+1]=c go(c) end end go(self) return all end end
 if k=="GetPartBoundsInBox" then return function(_,cf,size,p) local out={} for _,q in ipairs(p.FilterDescendantsInstances[1]._c) do local a=cf:PointToObjectSpace(q.Position) if math.abs(a.X)<size.X/2+q.Size.X/2 and math.abs(a.Y)<size.Y/2+q.Size.Y/2 and math.abs(a.Z)<size.Z/2+q.Size.Z/2 and #out<p.MaxParts then out[#out+1]=q end end return out end end
 return old(o,k) end
OverlapParams={new=function() return {} end};MOUSE=Vector2.new(0,0)
local make=Instance.new;ROUND={};Instance.new=function(c) local o=make(c) o._p.Parent=nil if c=="Part" then o._p.Shape=Enum.PartType.Block end o._p.Transparency=0 return o end
game:GetService("TextService").GetTextSize=function(_,t,s) return {X=10,Y=s} end
local ready={};script={WaitForChild=function(_,k) return k end};require=function(m) local n=type(m)=="string" and m or m.Name if not ready[n] then ready[n]=assert(load(assert(SRC[n],"no module "..tostring(n)),n))() end return ready[n] end
SRC.RouteData="return { StudsPerMetre = 1 / 0.28 }"
for n in pairs(SRC) do if n~="RouteData" and not S.ReplicatedStorage[n] then Obj(n).Parent=S.ReplicatedStorage end end
CARS={};ready.Crash={vehicles=function() return CARS end,isDown=function() return false end}
Items={};do local hud=require("Hud");local item=hud.item;hud.item=function(o,text,act) Items[text:match("^%a+")]=act return item(o,text,act) end end
Bikes=require("Bikes");RV=require("RiderView");GROUND_=CFrame.new(0,-1.7,0)
function block(folder,x,y,z,sx,sy,sz,r,g,b) local f=workspace[folder] if not f then f=Obj(folder,"Folder") f.Parent=workspace end local p=Instance.new("Part");p.Name="B";p.Size=Vector3.new(sx,sy,sz);p.CFrame=CFrame.new(x,y,z);p.Color=Color3.fromRGB(r,g,b);p.Material="SmoothPlastic";p.Parent=f return p end
for z=-600,600,60 do block("Scenery",0,.1,z,24,.2,60,60,60,62);for k=0,1 do block("Scenery",0,.22,z+k*30,.5,.05,12,240,240,235) end end
for z=-540,540,60 do block("Scenery",-34,14,z,30,28,44,214,196,160);block("Scenery",36,9,z+20,30,18,40,170,120,100) end;block("Ground",0,-1,0,1200,2,1200,96,140,74)
function ride(id) -- a new bike of this kind, facing -Z
 if BIKE then BIKE:Destroy() end;BIKE=Obj("ran_Motor","Model");BIKE.Parent=workspace;ROOT=Instance.new("Part");ROOT.Name="Root";ROOT.CFrame=CFrame.new(-5,2,0);ROOT.Parent=BIKE
 local looks=Obj("Looks","Folder") for _,m in ipairs(Bikes.parts(id)) do local w=Obj("Hold","Weld");w.Part0,w.Part1,w.C0=ROOT,m[1],GROUND_*m[2];w.Parent=m[1];m[1].Parent=looks end;looks.Parent=BIKE;RIDING=true end
RV.start(function() return RIDING and ROOT or nil end,function() return CARD end)
function frames(n,dt) for i=1,n do NOW=NOW+(dt or 1/60) S.RunService.PreRender:fire(dt or 1/60) end end
function key(k) S.UserInputService.InputBegan:fire({KeyCode=Enum.KeyCode[k]},false) end
function world(p) local w=p._p.Hold or p:FindFirstChild("Hold") if not (w and w.C0) then return p.CFrame end if w.Part0==ROOT then return ROOT.CFrame*w.C0 end return ROOT.CFrame*w.Part0:FindFirstChild("Turn").C0*w.C0 end
Vehicles=require("Vehicles");function car(kind,x,z,yaw) local v=Vehicles.describe({kind,kind:find("Vario") and "Ojol" or "",1,table.unpack(kind:find("Vario") and {"Ojol",1} or {})});v.id=#CARS+1;local at=CFrame.new(x,0.3,z)*CFrame.Angles(0,yaw or 0,0);local f=Obj("Traffic","Folder");Vehicles.build(v,f,at)
 for _,l in ipairs({"big","small"}) do for i,p in ipairs(v[l]) do p.CFrame=at*v[l.."At"][i] end end;v.x,v.y,v.z,v.shown,v.detailed=x,0.3,z,true,true;CARS[#CARS+1]=v return v end
function rows(list) local o={} for _,p in ipairs(list) do if p:IsA("BasePart") and p.Transparency<1 and (p._p.LocalTransparencyModifier or 0)<1 then local c=world(p) local egg=false for _,q in ipairs(p._c) do if q._p.ClassName=="SpecialMesh" then egg=true end end
 o[#o+1]={p.Name,egg and "Egg" or p.ClassName=="WedgePart" and "Wedge" or p.Shape:match("%w+$"),{table.unpack(c)},{p.Size.X,p.Size.Y,p.Size.Z},{p.Color.R,p.Color.G,p.Color.B},p.Transparency,p.Material=="Material.Neon"} end end return o end
''')
S=G.S;M=1/.28
def tolist(t):
    if lupa.lua_type(t)!='table': return t
    k=list(t.keys())
    return [tolist(t[i]) for i in range(1,len(k)+1)] if all(isinstance(q,int) for q in k) else {str(q):tolist(t[q]) for q in k}
def gui(name): return next((g for g in G.player.PlayerGui._c.values() if g._p.Name=='Rider '+name),None)
def parts(name): return [p for p in (G.BIKE['Rider view'] or L.eval('{_c={}}'))._c.values() if p._p.Name==name]
def mm(v): return round(v*280)
dump=sys.argv[sys.argv.index('--dump')+1] if '--dump' in sys.argv else None
R=G.BikesOrder=[id for id in G.Bikes.Order.values() if G.Bikes.kind(id)=="bike"]  # cars have their own camera, CarView
hrp=G.HRP;hrp._p.ClassName='Part'
G.car('Xpander',-5+9,38);G.car('Vario125',-5-5,22);G.car('Brio',-4,75);G.car('Pajero',-2,-40)
for id in R:
    print(id);RV=G.RV;RV.ride(0,0,0,0,0);G.ride(id);G.frames(90)
    say(not RV.on() and G.workspace.CurrentCamera._p.CameraType!='CameraType.Scriptable','starts in the usual view from outside')
    bar=next(p for p in G.BIKE.Looks._c.values() if p._p.Name=='Mirror glass');was=was0=G.world(bar)
    RV.ride(5*M/3.6,.4,0,0,0);G.frames(60);say(math.dist(list(G.world(bar).values()),list(was.values()))>.1,'handlebar turns, also seen from outside');RV.ride(0,0,0,0,0);G.frames(120);say(math.dist(list(G.world(bar).values()),list(was.values()))<1e-3,'and comes back')
    RV.toggle();G.frames(90)
    cam=G.workspace.CurrentCamera;eye=G.ROOT.CFrame.PointToObjectSpace(G.ROOT.CFrame,cam.CFrame.Position)
    say(RV.on() and cam.CameraType=='CameraType.Scriptable' and hrp.LocalTransparencyModifier==1,f'V: camera at the eyes, {(eye.Y+1.7)*.28:.2f} m above the road; own body hidden')
    # hands: the bar goes through the closed hand, the fingers round it
    for side,n in((-1,'left'),(1,'right')):
        grip=next(p for p in G.BIKE.Looks._c.values() if p._p.Name=='Grip' and (G.world(p).Position.X+5)*side>0);c=G.world(grip)
        near=[]
        for p in parts('Finger')+parts('Thumb'):
            q=c.PointToObjectSpace(c,G.world(p).Position)
            if abs(q.X)<.35 and math.hypot(q.Y,q.Z)<.6: near.append(math.hypot(q.Y,q.Z)-p.Size.Y/2-grip.Size.Y/2)
        say(len(near)>20 and -.004*M<min(near)<.006*M,f'{n} hand: {len(near)} pieces of fingers, the closest {mm(min(near))} mm from the grip')
    count=len([p for p in G.BIKE['Rider view']._c.values()]);say(count<140,count,'parts in the own view')
    # speedometer
    for kmh in(0,60,95):
        RV.ride(kmh/3.6*M,0,0,1 if kmh else 0,0);G.frames(8)
        if id.startswith(("Scoopy","Beat")): r=[f for f in gui('speedometer')._c.values() if f._p.ClassName=='Frame' and f._p.Rotation and f._p.BackgroundTransparency==1][0].Rotation;say(abs(r-(-120+240*kmh/140))<.5,f'{kmh} km/h: needle at {r:.0f} degrees')
        else: t=[f.Text for f in gui('speedometer')._c.values() if f._p.ClassName=='TextLabel'];say(str(kmh) in t,f'{kmh} km/h: shows',t[0])
    # mirrors
    RV.ride(30/3.6*M,0,0,.5,0);G.frames(120);seen={}
    for n in('left mirror','right mirror'):
        v=next(q for q in gui(n)._c.values() if q._p.ClassName=='ViewportFrame');cam_=v.CurrentCamera;things=[q for q in v._c.values() if q._p.ClassName in('Part','WedgePart')];cars=[f for f in v._c.values() if f._p.ClassName=='Folder'];wide=gui(n).CanvasSize.X/gui(n).CanvasSize.Y;f=math.tan(math.radians(cam_.FieldOfView/2));at={}
        for c in cars:
            q=[p.CFrame.Position for p in c._c.values()];m=G.Vector3.new(*(sum(getattr(p,a) for p in q)/len(q) for a in 'XYZ'));o=cam_.CFrame.PointToObjectSpace(cam_.CFrame,m);at[len(q)]=(round(-m.X+0,1),round(m.Z,1),round(o.X/abs(o.Z)/f/wide,2),round(o.Y/abs(o.Z)/f,2))
        seen[n]=at;print('     ',n,len(things),'things,',{k:v_ for k,v_ in at.items()},'(x, z of each vehicle, then where in the glass: -1 left to 1 right, -1 low to 1 high)')
        say(15<len(things)<=86 and all(z>0 for _,z,_,_ in at.values()),n,'shows road and buildings, and no vehicle that is ahead')
        say(all(abs(y_)<1 for *_,y_ in at.values()) and cam_.CFrame.LookVector.Z>.9,'looks back')
        if len(at)>1:  # in a mirror what is further right is further right, seen from the bike
            by=sorted(at.values(),key=lambda q:math.atan2(q[0]+5,q[1]));say([q[2] for q in by]==sorted(q[2] for q in by),'left and right as in a mirror')
    allof=[q for a in seen.values() for q in a.values() if abs(q[2])<1];say(any(q[0]>0 for q in seen['right mirror'].values()) and any(q[0]<-8 for q in seen['left mirror'].values()),'the car on the right shows in the right mirror, the motorbike on the left in the left one')
    # what it costs: few new pictures, never two in one frame, fewer when the game is slow, and none when switched off
    views=[next(q for q in gui(n)._c.values() if q._p.ClassName=='ViewportFrame') for n in('left mirror','right mirror')]
    def pictures(n,dt):
        two=0;total=0
        for k in range(n):
            G.ROOT.CFrame=G.CFrame.new(-5,2,-.01*(k%50+1));old=[v.CurrentCamera.CFrame for v in views];G.frames(1,dt);new=sum(list(v.CurrentCamera.CFrame.values())!=list(o.values()) for v,o in zip(views,old));total+=new;two+=new>1
        return total/n/dt/2,two
    fast,two=pictures(300,1/60);pictures(300,1/28);slow,_=pictures(150,1/28);pictures(400,1/60);again,_=pictures(150,1/60);say(8<fast<=12.5 and not two and slow<5.5 and again>8,f'pictures per second in each mirror: {fast:.1f} at 60 fps, {slow:.1f} at 28 fps, {again:.1f} at 60 again; never both in one frame')
    item=lambda: G.Items['Mirrors'];item()();none,_=pictures(60,1/60);say(none==0 and not views[0].Visible,'mirrors off in the menu: no pictures');item()();G.frames(30);say(views[0].Visible and pictures(60,1/60)[0]>5,'and on again')
    G.ROOT.CFrame=G.CFrame.new(-5,2,0);G.frames(30)
    if dump:
        os.makedirs(dump,exist_ok=True)
        def guis():
            o={}
            for g in G.player.PlayerGui._c.values():
                if not g._p.Name.startswith('Rider ') : continue
                def node(e):
                    p=e._p;d={'c':p.ClassName}
                    for k in('Text','TextSize','Rotation','BackgroundTransparency','FieldOfView'):
                        if p[k] is not None: d[k]=p[k]
                    for k in('Position','Size'):
                        if p[k] is not None and p.ClassName!='SurfaceGui': d[k]=tolist(p[k])
                    for k in('BackgroundColor3','TextColor3'):
                        if p[k] is not None: d[k]=[p[k].R,p[k].G,p[k].B]
                    r=next((q for q in e._c.values() if q._p.ClassName=='UICorner'),None)
                    if r: d['round']=list(r.CornerRadius.values())[1]
                    if p.ClassName=='ViewportFrame':
                        every=[q for q in e._c.values()]+[q for f in e._c.values() if f._p.ClassName=='Folder' for q in f._c.values()]
                        d['parts']=tolist(G.rows(L.table_from([q for q in every if q._p.ClassName in('Part','WedgePart')])));d['camera']=tolist(p.CurrentCamera.CFrame);d['FieldOfView']=p.CurrentCamera.FieldOfView
                    else: d['kids']=[node(q) for q in e._c.values() if q._p.ClassName!='UICorner']
                    return d
                a=g.Adornee;o[g._p.Name]=dict(at=tolist(G.world(a)),size=[a.Size.X,a.Size.Y,a.Size.Z],canvas=[g.CanvasSize.X,g.CanvasSize.Y],tree=node(g))
            return o
        for pose,args in(('ride',(42/3.6*M,.02,0,.5,0)),('brake',(20/3.6*M,.3,0,0,1))):
            RV.ride(*args);G.frames(60)
            every=[*G.BIKE.Looks._c.values(),*G.BIKE['Rider view']._c.values()]+[p for f in('Scenery','Ground') for p in G.workspace[f]._c.values()]+[p for v in G.CARS.values() for l in(v.big,v.small) for p in l.values()]
            json.dump(dict(camera=tolist(cam.CFrame),parts=tolist(G.rows(L.table_from(every))),guis=guis()),open(f'{dump}/{id}-{pose}.json','w'))
    # free look
    was=cam.CFrame;G.key('C');G.MOUSE=G.Vector2.new(60,0);G.frames(10);say(cam.CFrame.LookVector.X>.8 and S.UserInputService.MouseBehavior=='MouseBehavior.LockCenter','C: the mouse turns the head to the right')
    G.CARD=True;G.frames(1);say(S.UserInputService.MouseBehavior=='MouseBehavior.Default','an open menu gets the mouse back');G.CARD=False
    G.MOUSE=G.Vector2.new(0,0);G.key('C');G.frames(90);say(abs(cam.CFrame.LookVector.X)<.01 and S.UserInputService.MouseBehavior=='MouseBehavior.Default','C again: eyes on the road')
    # a fall or getting off, and on again
    RV.ride(0,.4,0,0,1);G.frames(60);G.RIDING=False;G.frames(2);say(not RV.on() and hrp.LocalTransparencyModifier==0 and cam.CameraType=='CameraType.Custom' and gui('speedometer') is None and G.BIKE['Rider view'] is None,'off the bike: everything is put back')
    G.RIDING=True;G.frames(30);say(RV.on() and gui('speedometer') is not None,'on again: still the view that was chosen');RV.ride(0,0,0,0,0);G.frames(120);say(math.dist(list(G.world(bar).values()),list(was0.values()))<1e-3,'and the handlebar is still straight');RV.toggle();G.frames(2);say(not RV.on(),'V again: outside')
print('ALL OK' if ok else 'SOMETHING FAILED');sys.exit(not ok)
