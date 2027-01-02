"""Tests driving the Transjakarta bus, without Roblox: every line from stop to stop with its doors, the way back to a motorbike,
cars on the toll road behind the bus, and what traffic does around it.
usage: check_drive.py FILE   (a map with the commute and the bus lines: places/world.rbxlx; takes the scripts from src/)"""
import sys,re,math,os,glob,lxml.etree as ET,numpy as np,lupa.lua54 as lupa
HERE=os.path.dirname(os.path.abspath(__file__));M=1/.28;ok=True
def say(good,*a):
    global ok
    ok&=bool(good);print('OK  ' if good else 'FAIL',*a,flush=True)
src={}
for _,i in ET.iterparse(sys.argv[1],tag='Item',huge_tree=True):
    if i.get('class').endswith('Script'):
        p={c.get('name'):c for c in i.find('Properties')};src[p['Name'].text]=p['Source'].text or ''
    i.clear()
for f in glob.glob(HERE+'/../../src/*/*.lua'): src[re.sub(r'(\.client|\.server)?\.lua$','',os.path.basename(f))]=open(f,encoding='utf-8').read()
L=lupa.LuaRuntime(unpack_returned_tuples=True);G=L.globals()
road=[]  # the height of the road: that of the closest point of a bus line or ride
def ray(x,z,top):
    i,j=int(x//60),int(z//60);k=[q for a in(-1,0,1) for b in(-1,0,1) for q in cells.get((i+a,j+b),())]
    for p in sorted((road[q] for q in k),key=lambda p:(p[0]-x)**2+(p[2]-z)**2):
        if p[1]<=top: return p[1],0.,1.,0.
G.SLABS=0;BUMPS=[]
def slabs(x,z,top):  # road slabs that lie .46 stud higher than the road, 40 studs on and 40 off
    q=ray(x,z,top);h=0
    for bx,by,bz,ux,uz,half,kind in BUMPS:
        a=abs((x-bx)*ux+(z-bz)*uz)/M
        if a<1.3 and abs((x-bx)*uz-(z-bz)*ux)<half and q and abs(q[0]-by)<12: long,high=(1.3,.15) if kind=='tall' else (1.05,.08);h=max(h,high*M*min(1,max(0,(long-a)/(long-.4))))  # a ramp up, a flat top, a ramp down
    return q and (q[0]+(G.SLABS if int((x+z)//40)%2 else 0)+h,*q[1:])
G.RAY=slabs;G.ACROSS=lambda *a:False
check=open(HERE+'/check.py',encoding='utf-8').read()
L.execute(re.search(r"L\.execute\(r'''(.*?)'''\)",check,re.S)[1])  # the stand-in for the Roblox API of check.py
import mock_net;L.execute(mock_net.LUA)
src['MainMenu']='return {loading=function() end,start=function() return false end,isOpen=function() return false end}'  # without the main menu the card asks, as these tests expect
G.SRC=L.table_from(src)
L.execute(r'''
table.clone=function(t) local c={} for k,v in pairs(t) do c[k]=v end return c end;table.clear=function(t) for k in pairs(t) do t[k]=nil end end
script={WaitForChild=function(_,k) return k end}
local ready={};require=function(m) local n=type(m)=="string" and m or m.Name if not ready[n] then ready[n]=assert(load(assert(SRC[n],"no module "..tostring(n)),n))() end return ready[n] end
local I=getmetatable(player);local old=I.__index;I.__index=function(o,k) if k=="PreSimulation" or k=="PreRender" or k=="PreSimulation" or k=="Triggered" then o._s[k]=o._s[k] or signal() return o._s[k] end if k=="GetServerTimeNow" then return function() return NOW end end if k=="IsServer" then return function() return true end end return old(o,k) end
typeof=function(v) return type(v)=="table" and rawget(v,"X") and "Vector3" or type(v) end
for n in pairs(SRC) do if n~="RouteData" and n~="Bus" and n~="Hud" and n~="Scenery" then Obj(n).Parent=game:GetService("ReplicatedStorage") end end;Obj("Hud").Parent=S.ReplicatedStorage
do local new=CFrame.new;CFrame.new=function(x,y,z) if type(x)=="table" then return new(x.X,x.Y,x.Z) end return new(x or 0,y or 0,z or 0) end end
game:GetService("TextService").GetTextSize=function(_,t,size,_,room) return {Y=size*2} end
player.DisplayName="ran";player.CameraMinZoomDistance,player.CameraMaxZoomDistance=0.5,128
LATER={};task.delay=function(t,f) LATER[#LATER+1]={NOW+t,f} end
do local I=getmetatable(player);local old=I.__index;I.__index=function(o,k) local own=rawget(o,"own");if own and own[k]~=nil then return own[k] end return old(o,k) end end -- methods of one object
ROUTE=require("RouteData");BUS=require("BusData")''')
BUMPS+=[(b.x,b.y,b.z,b.ux,b.uz,b.half,b.kind) for b in (G.ROUTE.Bumps.values() if G.ROUTE.Bumps else []) if b.kind!='rumble']
road=np.array([(p.x,p.y,p.z) for r in [G.ROUTE.Points,*[q.points for q in G.ROUTE.Rides.values()]] for p in r.values()]+[tuple(v[k:k+3]) for l in G.BUS.Lines.values() for v in [list(l.track.values())] for k in range(0,len(v),6)])
fine=[road[:1]]
for a,b in zip(road,road[1:]):
    d=math.dist(a,b)
    if d<400: fine.append(a+(b-a)*np.linspace(0,1,int(d/8)+2)[1:,None])
road=np.concatenate(fine).tolist();cells={}
for k,q in enumerate(road): cells.setdefault((int(q[0]//60),int(q[2]//60)),[]).append(k)
L.execute(r'''
assert(load(SRC.BikeServer,"server"))()
Obj("BusEvent").Parent=S.ReplicatedStorage;S.ReplicatedStorage.BusEvent.FireClient=function() end
assert(load(SRC.BikeClient.."\nAPI={speed=function() return speed end,setSpeed=function(v) speed=v end,yaw=function() return yaw end,setYaw=function(v) yaw=v end,busRides=busRides,ride=function() return ride end,served=served,status=status,doors=useDoors,back=backToRoad,arrive=arrive,rides=rides}","client"))()
math.randomseed(1)
-- vehicles: those of the server, which every player sees
do local s=SRC.TrafficServer:gsub("local vehicles = {}","vehicles = {}",1)
-- HOP: the bus is put down right behind someone on purpose. After a real skip the game takes away the traffic around the player.
local n,m,k;s,n=s:gsub("local moved = p%.pos and","local moved = HOP and 0 or p.pos and");local c=SRC.Traffic c,m=c:gsub("local moved = lastPos and","local moved = not HOP and lastPos and");assert(n==1 and m==1)
assert(load(s,"traffic server"))();assert(load(c,"traffic"))() end
workspace:SetAttribute("BusClockStart",NOW);do local f=Obj("BusShifts","Folder");f.Parent=S.ReplicatedStorage;rawset(f,"own",{GetAttributes=function() return {} end,AttributeChanged=signal()}) end;require("BusSeats").serve();require("Riders").serve() -- what BusServer does first
assert(load(SRC.Bus.."\nTOLL={held=held,lanes=lanes,at=at,cars=carPool,folder=folder}","bus"))()
function grab() B=workspace["ran_Motor"];R=B.Root;SEAT=hum.SeatPart;assert(SEAT and SEAT.Parent==B and not R.Anchored,"not seated") R.Position=R.CFrame.p;HRP.Position=R.Position;R.AssemblyMass=20;R.AssemblyLinearVelocity=Vector3.new();if B.Body then B.Body.Position=R.Position;B.Body.CFrame=R.CFrame end;workspace.CurrentCamera.CFrame=R.CFrame end
grab()
function step(dt,th,st,free) NOW=NOW+dt;SEAT.ThrottleFloat,SEAT.SteerFloat=th,st;S.RunService.PreSimulation:fire(dt);S.RunService.Heartbeat:fire(dt)
 for i=#LATER,1,-1 do if LATER[i][1]<=NOW then table.remove(LATER,i)[2]() end end
 local v=R.Velocity.VectorVelocity;local y=R.Upright.CFrame.yaw;local p=R.Position;local x,z=p.X+v.X*dt,p.Z+v.Z*dt;local h=(RAY(x,z,p.Y+7) or p.Y-1.7)+1.7 if B.Body and R.Velocity.MaxAxesForce.Y>0 then h=p.Y+v.Y*dt end
 VY=(h-p.Y)/dt;OVER=h-1.7-(RAY(x,z,p.Y+7) or h-1.7)
 R.Position=Vector3.new(x,h,z);HRP.Position=R.Position;R.AssemblyLinearVelocity=Vector3.new(v.X,0,v.Z);R.CFrame=CFrame.new(x,h,z)*CFrame.Angles(0,y,0);HRP.AssemblyLinearVelocity=R.AssemblyLinearVelocity;if B.Body then B.Body.Position=R.Position;B.Body.CFrame=R.CFrame end;workspace.CurrentCamera.CFrame=R.CFrame
 return x,z,y,API.speed() end
function press(k) S.UserInputService.InputBegan:fire({KeyCode=Enum.KeyCode[k]},false);S.UserInputService.InputEnded:fire({KeyCode=Enum.KeyCode[k]},false) end
CARD=player.PlayerGui.BikePicker["Pick a bike"]
function text() return player.PlayerGui.Hud.Status.Bike.TextLabel.Text end
function buttons() local o={} for _,b in ipairs(API.status.buttons) do if b.Visible then o[#o+1]=b.Text end end return table.concat(o," | ") end
function openLeaf() local n=0 for _,p in ipairs(B.Looks._c) do if p.Hold and p.Hold.C0 then n=n+1 end end return n end''')
bikeparts=len(list(G.B.Looks._c.values()));say(True,'starts on the motorbike,',bikeparts,'parts; bus lines in the card:',[r.name for r in G.API.busRides.values()])
P=lambda:(G.R.Position.X,G.R.Position.Z)
def drive(ride,secs=2400,stops=True,dt=1/20):
    """An ordinary driver: looks ahead along the line, slows for bends and stops at every stop."""
    pts=np.array([(p.x,p.z) for p in ride.points.values()]);al=np.r_[0,np.cumsum(np.hypot(*np.diff(pts,axis=0).T))];st=[(s.name,al[s.point-1]) for s in ride.sections.values()]
    t=0;k=0;off=0;i0=0;top=0;texts=[];per=0;over={}
    at=lambda s:(np.interp(s,al,pts[:,0]),np.interp(s,al,pts[:,1]))
    while t<secs and k<len(st):
        x,z=P();a=max(0,i0-10);seg=slice(a,min(len(pts)-1,i0+40));A=pts[seg];D=pts[1:][seg]-A;w=np.clip(((x-A[:,0])*D[:,0]+(z-A[:,1])*D[:,1])/np.maximum((D**2).sum(1),1e-9),0,1);d=np.hypot(A[:,0]+D[:,0]*w-x,A[:,1]+D[:,1]*w-z);j=int(d.argmin());i0=a+j;s=al[i0]+w[j]*math.hypot(*D[j]);off=max(off,d[j])
        yaw,v=G.API.yaw(),G.API.speed();back=(x+math.sin(yaw)*3.4*M,z+math.cos(yaw)*3.4*M);ahead=max(7*M,v*.9);q=at(s+ahead-3.4*M);want=math.atan2(-(q[0]-back[0]),-(q[1]-back[1]));e=(want-yaw+math.pi)%(2*math.pi)-math.pi
        wheel=math.degrees(math.atan(2*6*M*math.sin(-e)/ahead));most=min(42,math.degrees(math.atan(11*6*M/max(v*v,1))));steer=max(-1,min(1,wheel/most))
        lim=80/3.6*M
        for f in(0,8,16,28,42,60):
            p=[at(s+f*M+g) for g in(-5*M,0,5*M)];h=[math.atan2(p[1][0]-p[0][0],p[1][1]-p[0][1]),math.atan2(p[2][0]-p[1][0],p[2][1]-p[1][1])];c=abs((h[1]-h[0]+math.pi)%(2*math.pi)-math.pi)/(5*M)
            if c>1e-5: lim=min(lim,math.sqrt(9/c+2*15*f*M))
        left=st[k][1]-s;lim=min(lim,math.sqrt(2*12*max(left,0)))
        if left<1.5*M and v<1*M and v>-.1:
            while G.API.speed()>0: G.step(dt,-1,0) if G.API.speed()>1.2 else G.step(dt,0,0)
            G.step(dt,0,0);was=(G.text(),G.buttons());G.press('F');G.step(dt,0,0);texts.append((st[k][0],was,G.text(),G.buttons()))
            for _ in range(40): G.step(dt,0,0)
            k+=1
            if k==len(st): break
            x0=P();G.step(dt,1,0)
            for _ in range(int(.9/dt)): G.step(dt,1,0)
            assert math.dist(x0,P())<.5,'drives off with open doors'
            t+=3;continue
        th=1 if v<lim-2 else -1 if v>lim+1 else 0
        G.step(dt,th,steer);t+=dt;top=max(top,v)
        for n_,b in enumerate(BUMPS):
            if abs(b[0]-x)<30 and abs(b[2]-z)<30 and math.dist((b[0],b[2]),(x,z))<max(2*M,b[5]) and abs((x-b[0])*b[3]+(z-b[2])*b[4])<2*M: over[n_]=(round(v/M*3.6),round(min(over.get(n_,(0,999))[1],G.API.speed()/M*3.6)))
    return dict(minutes=round(t/60,1),stops=k,of=len(st),off=round(off/M,2),top=round(top/M*3.6),texts=texts,bumps=len(over),slowest_after_a_bump=min((q[1] for q in over.values()),default=None),fastest_after_a_bump=max((q[1] for q in over.values()),default=None))
def pick(name):
    L.execute('NOW=NOW+3');G.press('B')
    for t in list(G.CARD.Vehicles._c.values()):
        if t.ClassName=='TextButton' and t.TextLabel.Text==name: t.Activated.fire(t.Activated)
def line(n): [b.Activated.fire(b.Activated) for b in list(G.CARD.Lines._c.values())[n-1:n]]
for n,r in enumerate(list(G.API.busRides.values()),1):
    pick('Drive the bus');assert G.CARD.Lines.Visible;line(n);G.grab();G.step(1/20,0,0)
    p0=r.points[1];say(G.B.Body is not None and math.dist(P(),(p0.x,p0.z))<1 and not G.CARD.Visible,r.name,'- bus of',len(list(G.B.Looks._c.values())),'parts at the first stop;',repr(G.text()))
    if n==1: say(True,'camera keeps',G.player.CameraMinZoomDistance,'studs back at first, V looks from the seat:',(G.press('V'),G.player.CameraMaxZoomDistance)[1],(G.press('V'),G.player.CameraMaxZoomDistance)[1])
    d=drive(r);x=d.pop('texts');say(d['stops']==d['of'] and d['off']<1.6 and 'last stop' in G.text(),d,repr(G.text()),'|',G.buttons())
    if n==1:
        for q in x[:2]+x[-1:]: print('     ',q)
    say(len(list(G.API.served.values()))==d['of'],'doors opened at every stop')
# passengers: ana gets on the bus that ran drives, changes seats and gets off; and sits down in a bus of the timetable
L.execute(r"""
ana=Obj("ana","Player",{UserId=6,DisplayName="ana"});do local c=Obj("ana","Model");anaHum=Obj("Humanoid","Humanoid",{Health=100,HipHeight=2});anaHum.Parent=c;anaBody=Obj("HumanoidRootPart","Part",{Size=Vector3.new(2,2,1)});anaBody.Parent=c;c.PrimaryPart=anaBody;ana.Character=c;anaChar=c end
rawset(S.Players,"own",{GetPlayerFromCharacter=function(_,c) return c==anaChar and ana or player end});table.find=table.find or function(t,v) for i,x in ipairs(t) do if x==v then return i end end end
local function sit(seat,h) if h.SeatPart then return end local w=Obj("SeatWeld","Weld");w.Parent=seat;h.SeatPart=seat;h.Sit=true;seat.Occupant=h
 rawset(w,"own",{Destroy=function() seat._p.Occupant=nil;h._p.SeatPart=nil;for i,c in ipairs(seat._c) do if c==w then table.remove(seat._c,i) end end;seat:GetPropertyChangedSignal("Occupant"):fire() end});seat:GetPropertyChangedSignal("Occupant"):fire() end
for _,c in ipairs(B._c) do if c.Name:find("^Passenger") then rawset(c,"own",{Sit=function(...) sit(...) end}) elseif c.Name=="Door" then DOOR=DOOR or c.ProximityPrompt end end
owner=nil;DOOR.Enabled=true;DOOR.Triggered:fire(ana);first=anaHum.SeatPart;RANS=owner==player
""");say(G.first is not None and G.RANS,'ana gets on and sits on',G.first and G.first.Name,'- ran still drives');first=G.first and G.first.Name
L.execute('S.ReplicatedStorage.BikeEvent.OnServerEvent:fire(ana,"next seat")');say(G.anaHum.SeatPart is not None and G.anaHum.SeatPart.Name!=first and G.first.Occupant is None,'next seat:',G.anaHum.SeatPart and G.anaHum.SeatPart.Name)
# In Studio SeatPart is empty some frames before the weld is gone; whoever is moved in between takes the whole bus along
L.execute("""workspace.CurrentCamera.Focus=CFrame.new(0,0,0);do local weld=anaHum.SeatPart.SeatWeld;weld.Part1=anaBody;anaHum.SeatPart=nil;local stay=CFrame.new(R.Position.X,R.Position.Y,R.Position.Z);anaBody.CFrame=stay;anaBody.Position=stay.p
 local spawn,wait,run=task.spawn,task.wait;task.spawn=function(f) run=coroutine.create(f);assert(coroutine.resume(run)) end;task.wait=function() coroutine.yield() end -- frame by frame here
 local function frames(n) for i=1,n do if coroutine.status(run)=="suspended" then assert(coroutine.resume(run)) end end end
 require("BusDrive").getOff(B,anaHum);frames(4);HOLDS=anaBody.CFrame==stay;weld:Destroy();frames(10);MOVED=anaBody.CFrame~=stay and coroutine.status(run)=="dead";task.spawn,task.wait=spawn,wait end""")
say(G.HOLDS and G.MOVED,'getting off: stays put while the seat still holds on:',G.HOLDS,', at the kerb after that:',G.MOVED)
L.execute(r"""SPOTS={}
EYES={};for i,side in ipairs({0,-1,1}) do local cam=workspace.CurrentCamera;cam.Focus=CFrame.new(0,0,0);cam.CFrame=CFrame.new(0,0,16);S.ReplicatedStorage.BikeEvent.OnServerEvent:fire(player,"doors",side);anaBody.CFrame=R.CFrame;anaBody.Position=nil;require("BusDrive").getOff(B,anaHum);local q=R.CFrame:PointToObjectSpace(cam.CFrame.p);EYES[i]=string.format('%.1f %.1f',q.X*.28,-q.Z*.28);q=R.CFrame:PointToObjectSpace(anaBody.CFrame.p);SPOTS[i]=(q.X<0 and "left" or "right")..string.format(" %.1f m, %.1f m ahead, %.1f m up",math.abs(q.X)*.28,-q.Z*.28,(q.Y+1.7-3)*.28) end
S.ReplicatedStorage.BikeEvent.OnServerEvent:fire(player,"doors",0)""");w=list(G.SPOTS.values());say(w[0].startswith('left 2.2 m, 4.2') and w[1]==w[0] and w[2].startswith('right 2.1 m, -0.4'),'gets off with the doors shut, open at the kerb, open at a platform:',w)
L.execute(r"""SLABS=.46;API.setSpeed(0);last,jolt,high=0,0,0;for i=1,600 do step(1/60,1,0);if i>30 then jolt=math.max(jolt,math.abs(VY-last));high=math.max(high,math.abs(OVER)) end last=VY end;SLABS=0;for i=1,200 do step(1/20,-1,0) if API.speed()<=0 then break end end""")
say(G.jolt<4 and G.high<1,f'over edges of 0.46 stud, up to 60 km/h: up or down speed changes by {G.jolt:.1f} studs/s at most, {G.high:.2f} stud from the road')
L.execute(r"""
if not S.ReplicatedStorage:FindFirstChild("BusSeatEvent") then require("BusSeats").serve() end;local keep,char=S.Players._p.LocalPlayer,anaChar;S.Players._p.LocalPlayer=ana;ana.Parent=S.Players
local seats=require("BusSeats").client();local at,shown=CFrame.new(100,5,100),0
local ev=S.ReplicatedStorage.BusSeatEvent;local fs=ev.FireServer;rawset(ev,"own",{FireServer=function(self,...) self.OnServerEvent:fire(ana,...) end})
local place=require("BusModel").Seats[4];anaBody.CFrame=at*place*CFrame.new(0,2,0);anaBody.Position=anaBody.CFrame.p;anaHum.Sit=false
R1=seats.hold("s61e/1",at);local prompt for _,c in ipairs(workspace._c) do if c.Name=="Bus seat" then prompt=c.ProximityPrompt end end -- the last one: hers
;E1=prompt.Enabled
prompt.Triggered:fire(ana);SEATED=ana:GetAttribute("BusSeat");local far=CFrame.new(300,5,40)*CFrame.Angles(0,1,0);local s=seats.hold("s61e/1",far);MISS=s and (s.p-(far*place).p).Magnitude;E2=prompt.Enabled
ev.OnServerEvent:fire(player,"s61e/1",4);STOLEN=player:GetAttribute("BusSeat")
NOW=NOW+1;S2=seats.hold("s61e/1",far)~=nil;rawset(anaHum,"own",{Sit=false});local up=seats.hold("s61e/1",far);rawset(anaHum,"own",nil);UP=up and far:PointToObjectSpace(up.p);AFTER=ana:GetAttribute("BusSeat");LAST=seats.hold("s61e/1",far)
prompt.Triggered:fire(ana);seats.hold("s61e/1",far);seats.hold(nil,nil);GONE=ana:GetAttribute("BusSeat")
S.Players._p.LocalPlayer=keep;ana.Parent=nil;for i,c in ipairs(S.Players._c) do if c==ana then table.remove(S.Players._c,i) end end
""");say(G.R1 is None and G.E1 and G.SEATED=='s61e/1#4','timetable bus: "Sit down" gives seat',G.SEATED);say(G.MISS is not None and G.MISS<2 and not G.E2 and G.S2 and G.STOLEN is None,'stays on it while the bus drives and turns, nobody else gets it')
say(G.UP is not None and abs(G.UP.X)<.1 and G.AFTER is None and G.LAST is None and G.GONE is None,'stands up in the aisle; the seat is free again, also when the bus is gone')
eyes=[tuple(map(float,e.split())) for e in G.EYES.values()];say(all(abs(x)>1.6 for x,_ in eyes) and [x<0 for x,_ in eyes]==[True,True,False],'camera after getting off, metres right and ahead of the middle of the bus:',eyes)
# the driver's view: a tall player's eye ends up at the same spot behind the glass
L.execute(r"""local BD=require("BusDrive");local CF=getmetatable(CFrame.new(0,0,0));CF.VectorToObjectSpace=CF.VectorToObjectSpace or function(c,v) return CFrame.Angles(0,-c.yaw,0):PointToWorldSpace(v) end;local V3=getmetatable(Vector3.new())
SUBJ=hum.SeatPart;workspace.CurrentCamera.CameraSubject=SUBJ;hum.CameraOffset=Vector3.new();local cam=workspace.CurrentCamera;local function look() local o=cam.CameraSubject==hum and hum.CameraOffset or Vector3.new();cam.CFrame=R.CFrame*CFrame.new(2.7+o.X,6.5+o.Y,-18+o.Z);cam.Focus=cam.CFrame end
BD.view(B,hum,true);for i=1,30 do look();S.RunService.PreRender:fire(1/60) end;local q=R.CFrame:PointToObjectSpace(cam.CFrame.p);EYE=string.format("%.2f %.2f %.2f",q.X*.28,(q.Y+1.7)*.28,-q.Z*.28);GLASS=nil;for _,p in ipairs(B.Looks._c) do if p.Name=="Windscreen" then GLASS=p.LocalTransparencyModifier end end
BD.view(B,hum,false);BACK=hum.CameraOffset.Magnitude+(cam.CameraSubject==SUBJ and SUBJ and 0 or 1)""");say(max(abs(float(a)-b) for a,b in zip(G.EYE.split(),(.45,2.19,5.5)))<.03 and G.GLASS==1 and G.BACK==0,"driver's eye, metres right, up and ahead:",G.EYE)
# hits, off the road and back
L.execute('NOW=NOW+3');G.press('R');G.step(1/20,0,0);say('Drive again' in G.buttons(),'after R at the last stop:',repr(G.text()),G.buttons())
L.execute('H=S.UserInputService;H.InputBegan:fire({KeyCode=Enum.KeyCode.H},false);n=0;for _,s in ipairs(S.SoundService._c) do if s.IsPlaying then n=n+1 end end;H.InputEnded:fire({KeyCode=Enum.KeyCode.H})');say(G.n>=3,'horn: sounds at once',G.n)
G.press('B');say(G.CARD.Visible,'card opens')
pick('Skupi') if any(t.ClassName=='TextButton' and t.TextLabel.Text=='Skupi' for t in G.CARD._c.values()) else pick(G.require('Bikes').name('Scoopy2017'))
G.grab();say(G.B.Body is None and G.API.ride().line is None and len(list(G.B.Looks._c.values()))==bikeparts,'back on a motorbike',repr((G.step(1/20,0,0),G.text())[1]))
# through the traffic of the commute with the bus: everyone keeps off it
pick('Drive the bus');line(1);G.grab();L.execute('NOW=NOW+3;for _,r in ipairs(require({Name="Hud"}).rows) do if r.button.Text==ROUTE.Name then r.button.Activated:fire() end end');G.grab()
say(G.B.Body is not None and G.API.ride().line is None,'the bus on the commute:',repr((G.step(1/20,0,0),G.text())[1]))
L.execute('''Crash=require({Name="Crash"});DEEP={}
-- vehicles that overlap the outline of the bus by more than a hand, both turned the way they stand; and those close to it.
-- DEEP: per vehicle the deepest overlap in metres, for how many frames, and where it was seen (metres ahead and right of the middle, its angle, both speeds in km/h)
function near(M) local n,c=0,0 local y=R.CFrame.yaw;local fx,fz=-math.sin(y),-math.cos(y) for _,v in ipairs(vehicles) do if v.active and v.x and not v.crash and v.yaw then
 local x,z=v.x-R.Position.X,v.z-R.Position.Z;if math.abs(x*fx+z*fz)<30*M then c=c+1 end
 if x*x+z*z<(14*M)^2 then local gx,gz=-math.sin(v.yaw),-math.cos(v.yaw);local box={{fx,fz,6,1.25},{gx,gz,v.long/2,v.width/2}};local deep=1e9
  for _,q in ipairs({{fx,fz},{-fz,fx},{gx,gz},{-gz,gx}}) do local r=0 for _,b in ipairs(box) do r=r+b[3]*math.abs(b[1]*q[1]+b[2]*q[2])+b[4]*math.abs(b[1]*q[2]-b[2]*q[1]) end deep=math.min(deep,r-math.abs(x*q[1]+z*q[2])/M) end
  if deep>0.1 then n=n+1;local e=DEEP[v] or {deep=0,frames=0,first=string.format("%s %.1f ahead %.2f right angle %.2f v%.0f bus%.0f",v.kind,(x*fx+z*fz)/M,(z*fx-x*fz)/M,(v.yaw-y+math.pi)%(2*math.pi)-math.pi,v.speed/M*3.6,API.speed()/M*3.6)} DEEP[v]=e;e.frames=e.frames+1;if deep>e.deep then e.deep=deep;e.at=string.format("%.1f ahead %.2f right v%.0f bus%.0f",(x*fx+z*fz)/M,(z*fx-x*fz)/M,v.speed/M*3.6,API.speed()/M*3.6) end end end end end return n,c end
HITS={};local ride=Crash.ride;Crash.ride=function(dt,r,g,b) local h=ride(dt,r,g,b) if h then HITS[#HITS+1]=h.speed or 0 end return h end''')
r=list(G.API.rides.values())[0];pts=np.array([(p.x,p.z) for p in r.points.values()]);al=np.r_[0,np.cumsum(np.hypot(*np.diff(pts,axis=0).T))]
def lane(s,side=1.9*M):  # left of the middle, as the bus is 2.5 m wide
    a=np.array([np.interp(s,al,pts[:,k]) for k in(0,1)]);b=np.array([np.interp(s+4*M,al,pts[:,k]) for k in(0,1)]);d=(b-a)/max(math.dist(a,b),1e-6);return a+np.array([d[1],-d[0]])*side
s=0;inside=0;frames=0;close=0;t=0;stand=0;behind=0
def follow(kmh,secs):
    global s,inside,frames,close,t,stand
    for _ in range(int(secs*20)):
        x,z=P();k=np.arange(max(0,s-5*M),s+25*M,M);k=k[np.argmin([math.dist(lane(q),(x,z)) for q in k])];s=k
        yaw,v=G.API.yaw(),G.API.speed();ahead=max(8*M,v*.8);q=lane(s+ahead);e=(math.atan2(-(q[0]-x),-(q[1]-z))-yaw+math.pi)%(2*math.pi)-math.pi
        fx,fz=-math.sin(yaw),-math.cos(yaw);gap=1e9
        for c in [tuple(c.values()) for c in G.snap().values()]:
            f,a=(c[3]-x)*fx+(c[4]-z)*fz,abs((c[4]-z)*fx-(c[3]-x)*fz)
            if 0<f and a<(2.5 if c[1]=='Car' else 2)*M: gap=min(gap,f-(9 if c[1]=='Car' else 8)*M)
        lim=min(kmh/3.6*M,math.sqrt(2*12*max(gap,0)));G.step(1/20,1 if v<lim-2 else -1 if v>lim+1 and v>0 else 0,max(-1,min(1,-math.degrees(math.atan(2*6*M*math.sin(e)/ahead))/min(42,math.degrees(math.atan(66*M/max(v*v,1)))))))
        i,c=G.near(M);inside+=i;close+=c;frames+=1;t+=.05;stand+=v<1
L.execute("snap=function() local o={} for i,v in ipairs(vehicles) do if v.active and v.x then o[#o+1]={i,v.kind,v.manner,v.x,v.z,v.speed} end end return o end")
follow(35,150);deepest=max([e.deep for e in G.DEEP.values()] or [0]);say(inside/frames<.05 and deepest<1.2,f'35 km/h for 150 s, {s/M/1000:.2f} km: {close/frames:.1f} vehicles within 30 m, {inside} of them touching the bus over {frames} frames, deepest {deepest:.2f} m, frames held or bumped {len(list(G.HITS.values()))}, standing {stand/20:.0f} s')
# In a bend a standing bus can leave too little room: then they brush past it after a while, up to 0.35 m deep (see `pressed` in TrafficServer)
inside=frames=close=0;L.execute('HITS={};DEEP={}')
for _ in range(1200): G.step(1/20,-1 if G.API.speed()>1 else 0,0);i,c=G.near(M);inside+=i;close+=c;frames+=1
deepest=max([e.deep for e in G.DEEP.values()] or [0]);say(deepest<.4,f'standing still for 60 s: {close/frames:.1f} vehicles within 30 m, {inside} touching the bus over {frames} frames, deepest {deepest:.2f} m, bumps {len(list(G.HITS.values()))}')
# into cars and motorbikes at speed, at 75 km/h, up to six of each: they are wrecks, the driver stays in the seat and the bus goes on
# Only vehicles with nobody else within 30 m: the bus is put down right behind them, and would stand in someone else.
L.execute('''HOME=R.CFrame;HOMEYAW=API.yaw()
function ram(kind) for try=1,60 do NOW=NOW+3
 if try==1 then API.setSpeed(0);API.setYaw(HOMEYAW);R.Position=HOME.Position;R.CFrame=HOME;HRP.Position=R.Position;B.Body.Position=R.Position;B.Body.CFrame=HOME end -- waits on the road, where vehicles come by
 for i=1,20 do step(1/20,API.speed()>1 and -1 or 0,0) end;V=nil
 for _,v in ipairs(vehicles) do if v.active and v.x and v.yaw and not v.crash and v.kind==kind and not v.uturn and not v.rammed then local alone=true
  for _,o in ipairs(vehicles) do if o~=v and o.active and o.x and (o.x-v.x)^2+(o.z-v.z)^2<(30/.28)^2 then alone=false break end end
  if alone then V=v break end end end
 if V then break end end
if not V then return nil end
V.rammed=true;local back=(6+V.long/2+3)/.28;local dx,dz=-math.sin(V.yaw),-math.cos(V.yaw)
local fast=75/3.6/.28;API.setYaw(V.yaw);API.setSpeed(fast);R.Position=Vector3.new(V.x-dx*back,V.y+1.7,V.z-dz*back);R.CFrame=CFrame.new(R.Position.X,R.Position.Y,R.Position.Z)*CFrame.Angles(0,V.yaw,0);R.AssemblyLinearVelocity=Vector3.new(dx*fast,0,dz*fast);HRP.Position=R.Position;HRP.AssemblyLinearVelocity=R.AssemblyLinearVelocity;B.Body.Position=R.Position;B.Body.CFrame=R.CFrame
HOP=true;local was=V.speed;HITS={};local t,before=0,0
while t<4 and not V.crash and V.active do before=API.speed()*.28*3.6;step(1/60,1,0);t=t+1/60 end
local f=((V.x-R.Position.X)*dx+(V.z-R.Position.Z)*dz)*.28;local a=math.abs((V.z-R.Position.Z)*dx-(V.x-R.Position.X)*dz)*.28
local through=not V.crash and V.active and f<0 and a<1 -- behind the front of the bus and in its way, unhurt
local out={V.crash~=nil,through,was*.28*3.6,before-API.speed()*.28*3.6,not Crash.isDown() and hum.SeatPart~=nil,f,a,#HITS};HOP=nil;for i=1,40 do step(1/20,-1,0) end;return table.unpack(out) end''')
for kind in('Car','Motorbike'):
    got=[q for q in (G.ram(kind) for _ in range(6)) if q]
    say(got and any(q[0] for q in got) and not any(q[1] for q in got) and all(q[4] and (not q[0] or q[3]<15) for q in got),f'drives at {len(got)} of kind {kind} at 75 km/h: {sum(q[0] for q in got)} wrecks, {sum(q[1] for q in got)} driven through; their km/h, km/h the bus lost in the hit, m ahead, m aside, hits:',[tuple(round(v,1) for v in(q[2],q[3],q[5],q[6],q[7])) for q in got])
# the signals, on a new bus: the stand-in does not move welded parts along
L.execute('NOW=NOW+3');pick(G.require('Bikes').name('Scoopy2017'));G.grab();L.execute('NOW=NOW+3');pick('Drive the bus');line(1);G.grab();G.step(1/20,0,0)
L.execute('''SIDES={};for _,k in ipairs({{"Z",-1},{"X",1}}) do S.UserInputService.InputBegan:fire({KeyCode=Enum.KeyCode[k[1]]},false);NOW=NOW+0.1;S.RunService.Heartbeat:fire(0.1);local n,far=0,0
local m=workspace["ran_Motor"];for _,p in ipairs(m.Looks._c) do for _,g in ipairs(p._c) do if g.Name=="Turn signal" then n=n+1;local at=m.Root.CFrame:PointToObjectSpace(p.Position);if at.X*k[2]<=0 or at.Y>4.3 then far=far+1 end end end end
SIDES[#SIDES+1]=n;SIDES[#SIDES+1]=far;S.UserInputService.InputBegan:fire({KeyCode=Enum.KeyCode[k[1]]},false) end''');q_=list(G.SIDES.values());say(q_[0]==q_[2]==5 and q_[1]==q_[3]==0,'turn signals of the bus: lamps left',q_[0],'right',q_[2],', on the wrong side or too high',q_[1]+q_[3])
# off the bus: the camera comes back to the usual distance, and after that the player zooms freely
L.execute("hum.SeatPart=nil;hum.Seated:fire(false,nil)");zoom=lambda:(G.player.CameraMinZoomDistance,G.player.CameraMaxZoomDistance);off=zoom()
for _ in range(60): L.execute("step(1/60,0,0)")
say(off==(12,16) and zoom()==(.5,128),'camera limits right after getting off, and a second later:',off,zoom())
print('ALL OK' if ok else 'SOMETHING FAILED');sys.exit(not ok)
