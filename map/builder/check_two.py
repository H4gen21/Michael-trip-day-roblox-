"""Two players in one world, without Roblox: the server's traffic with the side of each player on its own, and the messages
between them late and sometimes lost. Do both see the same vehicles in the same places, and the same crash?
usage: check_two.py FILE [KM]   (a map with the commute: places/full-route.rbxlx; takes the scripts from src/; about a minute)"""
import sys,re,os,glob,time,lxml.etree as ET,lupa.lua54 as lupa,mock_net
HERE=os.path.dirname(os.path.abspath(__file__));ok=True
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
L.execute(re.search(r"L\.execute\(r'''(.*?)'''\)",open(HERE+'/check.py',encoding='utf-8').read(),re.S)[1])  # the stand-in for the Roblox API of check.py
src['MainMenu']='return {loading=function() end,start=function() return false end,isOpen=function() return false end}'  # without the main menu the card asks, as these tests expect
L.execute(mock_net.LUA);G.SRC=L.table_from(src);G.KM=float(sys.argv[2]) if len(sys.argv)>2 else 24.4
L.execute(r'''
math.randomseed(3);M=1/.28;KMH=M/3.6
for i,p in ipairs(S.Players._c) do S.Players._c[i]=nil end;char.Parent=nil
Obj("TextService").Parent=nil;game:GetService("TextService").GetTextSize=function() return {X=10,Y=10} end
for n in pairs(SRC) do if n~="RouteData" then Obj(n,"ModuleScript").Parent=S.ReplicatedStorage end end
-- A world of its own for the scripts of the server and of each player: own modules, own beat, own end of the events
local function side(who)
 local got,beat={},{Heartbeat=signal(),IsServer=function() return not who end,IsClient=function() return who~=nil end}
 local env=setmetatable({},{__index=_G});local RS,ends=S.ReplicatedStorage,{}
 local storage=setmetatable({WaitForChild=function(_,n) if who and RS[n] and tostring(RS[n]._p.ClassName):find("RemoteEvent") then
   ends[n]=ends[n] or {OnClientEvent=signal(),FireServer=function(_,...) local a=table.pack(...);later(PING/2,function() RS[n].OnServerEvent:fire(who.player,table.unpack(a,1,a.n)) end) end};return ends[n] end return assert(RS[n],"no "..n) end},{__index=RS,__newindex=function(_,k,v) RS[k]=v end})
 local players=setmetatable({LocalPlayer=who and who.player},{__index=S.Players})
 local mine={RunService=beat,ReplicatedStorage=who and storage or RS,Players=who and players or S.Players}
 env.game={GetService=function(_,n) return mine[n] or game:GetService(n) end}
 env.script={WaitForChild=function(_,k) return k end};env.require=function(m) local n=type(m)=="string" and m or m.Name if not got[n] then got[n]=assert(load(assert(SRC[n],n),n,"t",env))() end return got[n] end
 return {env=env,beat=beat.Heartbeat,ends=ends,run=function(name,edit) return assert(load(edit and edit(SRC[name]) or SRC[name],name,"t",env))() end,get=function(n) return env.require({Name=n}) end}
end
-- Messages under way. PING: there and back; the small ones may be lost, or overtake each other
PING,LOSE=0.12,0.05;local mail={}
function later(t,f) mail[#mail+1]={NOW+t,f} end
local function post() local due=mail;mail={} for _,m in ipairs(due) do if m[1]<=NOW then m[2]() else mail[#mail+1]=m end end end
people={};BYTES={}
do local I=getmetatable(workspace);local old=I.__index
 I.__index=function(o,k) if k=="FireClient" then return function(self,p,...) local a=table.pack(...);local n=self._p.Name;local small=self._p.ClassName=="UnreliableRemoteEvent"
   if small then assert(a[1].size+16<=1000,"message too long");BYTES[p]=(BYTES[p] or 0)+a[1].size+16 if math.random()<LOSE then return end end
   later(PING/2+(small and math.random()*.03 or 0),function() local w=people[p] if w and w.ends[n] then w.ends[n].OnClientEvent:fire(table.unpack(a,1,a.n)) end end) end end return old(o,k) end end
server=side(nil);server.run("TrafficServer",function(s) return (s:gsub("local vehicles = {}","vehicles = {}",1)) end);vehicles=server.env.vehicles
ROUTE=server.get("RouteData");local pts=ROUTE.Points;local along={0};for i=2,#pts do along[i]=along[i-1]+math.sqrt((pts[i].x-pts[i-1].x)^2+(pts[i].z-pts[i-1].z)^2) end
local function road(s) local lo,hi=1,#pts-1 while lo<hi do local m=(lo+hi+1)//2 if along[m]<=s then lo=m else hi=m-1 end end local a,b=pts[lo],pts[lo+1];local len=math.max(along[lo+1]-along[lo],1e-6);local t=(s-along[lo])/len
 local dx,dz=(b.x-a.x)/len,(b.z-a.z)/len return a.x+(b.x-a.x)*t,a.y+(b.y-a.y)*t,a.z+(b.z-a.z)*t,dx,dz end
-- Somebody who rides along the commute, on the left, and brakes for what THEIR side shows in front of them
function join(name,s,side_)
 local w={s=s,side=side_,speed=0,want=40*KMH};local p=Obj(name,"Player",{UserId=#S.Players._c+1});p._p.PlayerGui=Obj("PlayerGui");w.player=p;w.name=name
 local c=Obj(name,"Model");local h=Obj("Humanoid","Humanoid",{Health=100});h.Parent=c;w.hrp=Obj("HumanoidRootPart","Part");w.hrp.Parent=c;c.Parent=workspace;p.Character=c;w.hum=h
 local bike=Obj(name.."_Motor","Model");bike.Parent=workspace;w.root=Obj("Root","Part");w.root.Parent=bike
 function w.put() local x,y,z,dx,dz=road(w.s);w.dx,w.dz=dx,dz;local at=CFrame.new(x-dz*w.side*M,y+1.7,z+dx*w.side*M)*CFrame.Angles(0,math.atan(-dx,-dz),0);w.root.CFrame,w.root.Position=at,at.p;w.hrp.CFrame,w.hrp.Position=at,at.p;w.hrp.AssemblyLinearVelocity=Vector3.new(dx*w.speed,0,dz*w.speed) end
 w.put();p.Parent=S.Players;local mine=side(w);w.ends,w.beat,w.get=mine.ends,mine.beat,mine.get;people[p]=w;S.Players.PlayerAdded:fire(p)
 mine.run("Traffic",function(s) return (s:gsub("local vehicles = {}","local vehicles = {} SEEN = vehicles",1)) end);w.seen=mine.env.SEEN;w.crash=mine.get("Crash");w.view=mine.get("CrashView");people[w.name]=w;return w end
function leave(w) S.Players.PlayerRemoving:fire(w.player);for i,q in ipairs(S.Players._c) do if q==w.player then table.remove(S.Players._c,i) break end end people[w.player]=nil;w.gone=true end
local function ride(w,dt)
 if w.stands then w.speed=0 w.put() return end
 local free=1e9;local r=w.root.Position
 if not w.blind then for _,v in pairs(w.seen) do if v.active and v.x then local x,z=v.x-r.X,v.z-r.Z;local f,a=x*w.dx+z*w.dz,math.abs(z*w.dx-x*w.dz);if f>0 and f<60*M and a<(v.width/2+.7)*M then free=math.min(free,f-(v.long/2+2.5)*M) end end end end
 local goal=math.min(w.want,math.sqrt(2*6*M*math.max(free,0)));w.speed=w.speed+math.max(math.min(goal-w.speed,4*M*dt),-9*M*dt);w.s=w.s+w.speed*dt;w.put()
 if not w.careful then local q=w.crash.ride(dt,w.root,Vector3.new(w.dx*w.speed,0,w.dz*w.speed)) if q and q.speed then w.speed=math.min(w.speed,q.speed) end if w.crash.isDown() or w.crash.lastHit~=w.lastHit then w.lastHit=w.crash.lastHit;w.thrown=NOW;w.stands=true end end end
COST=0
function run(seconds,each) for f=1,math.floor(seconds*30+.5) do NOW=NOW+1/30;post();for _,w in ipairs({people.ana,people.budi}) do if not w.gone then ride(w,1/30) end end
  local t=CLOCK();server.beat:fire(1/30);COST=COST+CLOCK()-t;for _,w in ipairs({people.ana,people.budi}) do if not w.gone then w.beat:fire(1/30) end end if each then each() end end end
-- How far the vehicles near a spot are from where the server has them, on the side of w
function off(w,at,reach) local all,most,n,miss=0,0,0,0 for id,v in ipairs(vehicles) do if v.active and v.x and not v.crash and (v.x-at.X)^2+(v.z-at.Z)^2<(reach*M)^2 then local c=w.seen[id] if not c or not c.active or not c.x or c.life~=v.life%256 then miss=miss+1 else local d=math.sqrt((c.x-v.x)^2+(c.z-v.z)^2)*.28;all=all+d;most=math.max(most,d);n=n+1 end end end return n,miss,n>0 and all/n or 0,most end
function between(reach) local n,only,all,most=0,0,0,0;local a,b=people.ana,people.budi;local at=a.root.Position for id,v in pairs(a.seen) do local o=b.root.Position;if v.active and v.x and (v.x-at.X)^2+(v.z-at.Z)^2<(reach*M)^2 and (v.x-o.X)^2+(v.z-o.Z)^2<(195*M)^2 then local c=b.seen[id] if not c or not c.active or not c.x or c.life~=v.life then only=only+1 else local d=math.sqrt((c.x-v.x)^2+(c.z-v.z)^2)*.28;n=n+1;all=all+d;most=math.max(most,d) end end end return n,only,n>0 and all/n or 0,most end
function near(w,reach) local n=0;local at=w.root.Position for _,v in ipairs(vehicles) do if v.active and v.x and (v.x-at.X)^2+(v.z-at.Z)^2<(reach*M)^2 then n=n+1 end end return n end
''')
L.execute(r'''
-- Every time the server lets a vehicle honk within 100 m of w: does the horn go on the side of w within a second?
HONKS={};local last={}
function listen(w) local at=w.root.Position
 for id,v in ipairs(vehicles) do local now=v.active and v.x and v.blast or 0
  if now>(last[id] or 0)+0.05 and (v.x-at.X)^2+(v.z-at.Z)^2<(100*M)^2 then HONKS[#HONKS+1]={id=id,at=NOW} end;last[id]=now end
 for _,h in ipairs(HONKS) do local c=w.seen[h.id] if not h.heard and NOW-h.at<1 and c and c.blast then h.heard=true end end end
function heard() local n,all=0,0 for _,h in ipairs(HONKS) do if NOW-h.at>=1 then all=all+1 if h.heard then n=n+1 end end end return n,all end
''')
G.CLOCK=time.perf_counter;G.ACROSS=lambda *a:False
def bytes_of(w): return G.BYTES[w.player] or 0
def average(f,secs):
    got=[];
    for _ in range(int(secs)): G.run(1);got.append(f())
    return got
ana=G.join('ana',G.KM*1000/.28,-1.5);G.people.budi=L.table_from({'gone':True});G.run(20);alone=average(lambda:G.near(ana,150),25);b0=bytes_of(ana);G.COST=0;G.run(10);one=G.COST/300*1000;byte1=(bytes_of(ana)-b0)/10
say(max(alone)>8,f'ana rides alone: {sum(alone)/len(alone):.0f} vehicles within 150 m, {byte1/1000:.1f} KB/s, server {one:.1f} ms per frame here')
budi=G.join('budi',ana.s-45/.28,-2.2);G.run(6)
got=average(lambda:(G.near(ana,150),*G.between(120),*G.off(ana,ana.root.Position,120),*G.off(budi,ana.root.Position,120)),40)
c=lambda k:sum(g[k] for g in got)/len(got)
b0=bytes_of(ana);G.COST=0;G.run(10);two=G.COST/300*1000
say(sum(g[1] for g in got)>200 and sum(g[2] for g in got)<=.02*sum(g[1] for g in got),f'budi joins later, 45 m behind: {c(1):.0f} vehicles seen by both, {sum(g[2] for g in got)} times one that only ana sees; {c(0):.0f} within 150 m now')
say(c(3)<1 and max(g[4] for g in got)<8,f'the same vehicle is {c(3):.2f} m apart between the two screens on average, at most {max(g[4] for g in got):.1f} m; {c(7):.2f} m from where the server has it, at most {max(g[8] for g in got):.1f} m')
say((bytes_of(ana)-b0)/10<20000 and two<3*one+5,f'{(bytes_of(ana)-b0)/10/1000:.1f} KB/s for each, server {two:.1f} ms per frame here with two')
# ana rides into the car or motorbike in front
if abs(ana.s-budi.s)*.28>120: budi.s=ana.s-60/.28;G.run(3)  # held up at a light: catches up
hits=0
for go in range(6):
    ana.stands=False;ana.blind=True;ana.want=80/3.6/.28;ana.thrown=None
    L.execute('SAW=nil;FROM=NOW');before={i for i,v in G.vehicles.items() if v.crash}
    L.execute('''run(14,function() if not SAW then for id,v in ipairs(vehicles) do if v.crash and v.crash.scene then SAW={id=id,at=NOW} end end elseif not SAW.budi then local c=people.budi.seen[SAW.id] if c and c.crash then SAW.budi=NOW-SAW.at end end end)''')
    if G.SAW: break
S_=G.SAW;say(S_ is not None,f'ana rides on without looking and wrecks vehicle {S_ and S_.id}, after {go+1} tries')
if S_:
    say(S_.budi is not None and S_.budi<.5,f'budi sees the same wreck {S_.budi if S_.budi is None else round(S_.budi,2)} s after the server has it')
    v=G.vehicles[S_.id]
    d=[len(list((w.seen[S_.id].dents or L.table()).values())) for w in(ana,budi)];say(d[0]==d[1]>0,f'dents on it: {d[0]} for ana, {d[1]} for budi')
    if abs(ana.s-budi.s)*.28>200: budi.s=ana.s-150/.28  # held up on the way, and too far off to see it
    budi.stands=True;L.execute('run(12,function() listen(people.budi) end)')
    if v.crash and v.crash.scene:
        n=[[len(list(s.people.values())) for s in w.view.current().values()] for w in(ana,budi)];say(n[0]==n[1] and n[0] and n[0][0]>=4,f'people round it: {n[0]} for ana, {n[1]} for budi')
    n,miss,mean,most=G.off(budi,budi.root.Position,100);say(miss<=1 and mean<1.2,f'the jam behind it, for budi: {n} vehicles, {miss} missing, {mean:.2f} m off')
for _ in range(4):  # horns are rare: listens on in the jam until there were a few
    if G.heard()[1]>=3: break
    budi.stands=True;L.execute('run(15,function() listen(people.budi) end)')
n,all_=G.heard();say(all_>0 and n>=.9*all_,f'horns near budi: the server let {all_} honk, {n} of them sound for budi')
G.leave(ana);G.run(8);n,miss,mean,most=G.off(budi,budi.root.Position,100);say(n>0 and miss<=1,f'ana leaves: budi still has {n} vehicles around, {miss} missing')
L.execute('function out() local n=0 for _,v in ipairs(vehicles) do if v.active and not v.crash then n=n+1 end end return n end;people.budi.player:SetAttribute("NoTraffic",true)')
G.run(1);a=G.out();G.run(5);b=G.out();L.execute('people.budi.player:SetAttribute("NoTraffic",nil)');G.run(10);say(a==b==0 and G.out()>20,f'a race lobby without traffic: {a} vehicles after 1 s, {b} after 6 s, and {G.out()} once it is on again')
print('ALL OK' if ok else 'SOMETHING FAILED');sys.exit(not ok)
