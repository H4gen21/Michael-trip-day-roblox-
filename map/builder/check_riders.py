"""Two players in one train and in one bus of the timetable, without Roblox: the scripts run once for the server and once for the
screen of each player, and what crosses the network is late. Does each see the other where they really are in the car?
usage: check_riders.py FILE   (a map with trains, buses or both; takes the scripts from src/)"""
import sys,re,os,glob,lxml.etree as ET,lupa.lua54 as lupa,mock_net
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
L.execute(re.search(r"L\.execute\(r'''(.*?)'''\)",open(HERE+'/check_rail.py',encoding='utf-8').read(),re.S)[1])  # the stand-in for the Roblox API of check_rail.py
L.execute(mock_net.TASKS);G.SRC=L.table_from(src)
L.execute(r'''
math.randomseed(1);math.atan2=math.atan2 or math.atan;typeof=function(v) return type(v)=="table" and rawget(v,"X") and rawget(v,"Z") and "Vector3" or type(v) end
do local C=getmetatable(CFrame.new(0,0,0));function C:PointToWorldSpace(p) return (self*CFrame.new(p)).Position end end
-- PING: one way, for messages and for where a character is. LOSE: the share of small messages that never arrive
PING,LOSE=0.2,0.05;local mail={};function later(f) mail[#mail+1]={NOW+PING,f} end
local function post() local due=mail;mail={} for _,m in ipairs(due) do if m[1]<=NOW then m[2]() else mail[#mail+1]=m end end end
local I=getmetatable(player);local old=I.__index;local people={};PEOPLE=people
I.__index=function(o,k)
 if k=="PreRender" or k=="Triggered" or k=="PlayerAdded" or k=="CharacterAdded" then local s=rawget(o,"_s");s[k]=s[k] or signal() return s[k] end
 if k=="FireClient" then return function(self,p,...) local a=table.pack(...) if self._p.Class=="UnreliableRemoteEvent" and math.random()<LOSE then return end
  later(function() local w=people[p] for i=1,a.n do if people[a[i]] and people[a[i]]~=w then a[i]=w.sees[a[i]] end end if w.ends[self._p.Name] then w.ends[self._p.Name].OnClientEvent:fire(table.unpack(a,1,a.n)) end end) end end
 return old(o,k) end
Instance.new=function(c) return Obj(c,{Class=c,AbsoluteSize={X=0,Y=0},AbsolutePosition={X=0,Y=0},Size={Y=2}}) end
game:GetService("TextService").GetTextSize=function() return {X=10,Y=10} end
S.ReplicatedStorage._c={};for n in pairs(SRC) do Obj(n).Parent=S.ReplicatedStorage end;PLAYERS={}
local function character(name) local c=Obj(name);local h=Obj("Humanoid",{Health=100,HipHeight=2,Sit=false});h.Parent=c;local b=Obj("HumanoidRootPart",{Size={Y=2}});b.Parent=c;b.CFrame=CFrame.new(0,50,0);return c,b,h end
-- The same object, but with some things of its own; its functions still work on the real one
local function through(base,own) return setmetatable(own,{__index=function(t,k) local v=base[k] if type(v)=="function" then return function(self,...) if self==t then self=base end return v(self,...) end end return v end,__newindex=function(_,k,v) base[k]=v end}) end
-- A world of its own for the scripts of the server and of each player
function side(w)
 local got,beat={},{PreSimulation=signal(),PreRender=signal(),IsServer=function() return not w end,IsClient=function() return w~=nil end};local RS=game:GetService("ReplicatedStorage")
 local env=setmetatable({},{__index=_G})
 local function find(_,n) if w and RS[n] and tostring(RS[n]._p.Class):find("RemoteEvent") then
   w.ends[n]=w.ends[n] or {OnClientEvent=signal(),FireServer=function(_,...) local a=table.pack(...);if RS[n]._p.Class=="UnreliableRemoteEvent" and math.random()<LOSE then return end later(function() RS[n].OnServerEvent:fire(w.player,table.unpack(a,1,a.n)) end) end};return w.ends[n] end return RS[n] end
 local storage=through(RS,{WaitForChild=function(s,n) return assert(find(s,n),"no "..n) end,FindFirstChild=find})
 local players=w and through(S.Players,{LocalPlayer=w.player,PlayerAdded=signal(),PlayerRemoving=signal(),GetPlayers=function() local o={} for _,p in ipairs(PLAYERS) do o[#o+1]=p==w.player and p or w.sees[p] end return o end}) or S.Players
 local mine={RunService=beat,ReplicatedStorage=w and storage or RS,Players=players}
 env.game={GetService=function(_,n) return mine[n] or game:GetService(n) end};env.script={WaitForChild=function(_,k) return k end}
 -- what a player's scripts put into the world is only there for them
 local camera=Obj("Camera",{CFrame=CFrame.new(0,0,0)});if w then w.camera=camera;env.workspace=through(workspace,{CurrentCamera=camera}) end
 env.require=function(m) local n=type(m)=="string" and m or m.Name if not got[n] then got[n]=assert(load(assert(SRC[n],"no module "..n),n,"t",env))() end return got[n] end
 return {env=env,beat=beat,run=function(name,more) return assert(load(SRC[name]..(more or ""),name,"t",env))() end}
end
server=side(nil)
if SRC.RailData then server.run("RailServer") end;if SRC.BusData then server.run("BusServer") end
function join(name) local p=Obj(name);Obj("PlayerGui").Parent=p;local w={player=p,name=name,ends={},sees={},past={}};local c;c,w.body,w.hum=character(name);p.Character=c;people[p]=w;people[#people+1]=w;PLAYERS[#PLAYERS+1]=p
 -- how the others see this player: the same attributes, but a body of its own that the network moves
 function w.shadow(of) local q=setmetatable({_p={Name=of.name},_c={},_s={}},I);local ch,b,h=character(of.name);rawset(q,"GetAttribute",function(_,k) return of.player:GetAttribute(k) end);q.Character=ch;w.sees[of.player]=q;people[q]=nil return q end
 return w end
ana,budi=join("ana"),join("budi");ana.shadow(budi);budi.shadow(ana)
for _,w in ipairs(people) do w.side=side(w)
 if SRC.RailData then w.side.run("Trains","\nTRAINS={state=state,trains=trains,carFrame=carFrame,clock=clock,riding=function() return riding end,name=Runs.name}") end
 if SRC.BusData then w.side.run("Bus","\nBUSES={lines=lines,buses=buses,busFrame=busFrame,clock=clock,riding=function() return riding end,name=Runs.name}") end end
function frame(dt) NOW=NOW+dt;post();TICK()
 for _,w in ipairs(people) do local at=w.body.CFrame;w.past[#w.past+1]={NOW,at};while w.past[2] and w.past[2][1]<=NOW-PING do table.remove(w.past,1) end end
 for _,w in ipairs(people) do for of,q in pairs(w.sees) do q.Character.HumanoidRootPart.CFrame=people[of].past[1][2] end end
 for _,w in ipairs(people) do w.camera.CFrame=w.body.CFrame*CFrame.new(0,3,0);w.side.beat.PreSimulation:fire(dt);w.side.beat.PreRender:fire(dt) end end
-- How far from their real place in the car w sees the other one, in metres; without the correction it would be `late`
function miss(w,of,car) local real=car():PointToObjectSpace(of.body.Position);local seen=car():PointToObjectSpace(w.sees[of.player].Character.HumanoidRootPart.CFrame.Position)
 return (real-seen).Magnitude*.28,(car():PointToObjectSpace(of.past[1][2].Position)-real).Magnitude*.28 end
function ride(car,seconds,each) local most,late,sum,n=0,0,0,0 for i=1,math.floor(seconds*30) do frame(1/30) if each then each(i/30) end if i>45 then for _,p in ipairs({{ana,budi},{budi,ana}}) do local d,l=miss(p[1],p[2],car);most,late,sum,n=math.max(most,d),math.max(late,l),sum+d,n+1 end end end return most,late,sum/n end
function aboard(which) return ana.side.env[which].riding()~=nil and budi.side.env[which].riding()~=nil end
''')
if G.SRC['RailData']:
    L.execute(r'''local T=ana.side.env.TRAINS;local R=ana.side.env.require("RailData");local M=R.StudsPerMetre;local function pick() for _,o in ipairs(T.trains(T.clock())) do if not o.at and o.speed>12*M then return o end end end
local o repeat NOW=NOW+5;o=pick() until o;K=o.k;function CAR(c) return T.carFrame(T.state(K,T.clock()),c) end
local function put(w,c,x,z) local cf=CAR(c)*CFrame.new(x*M,R.PlatformHeight+3,z*M);w.body.CFrame=cf end
put(ana,3,-.4,2);put(budi,3,.4,-2.8);for i=1,3 do frame(1/30) end;SPEED=0
MOST,LATE,MEAN=ride(function() return CAR(3) end,25,function() SPEED=math.max(SPEED,T.state(K,T.clock()).speed/M*3.6) end);IN=aboard("TRAINS")
-- budi walks up and down the car
local b=budi.body;WALK=ride(function() return CAR(3) end,8,function(t) b.CFrame=b.CFrame*CFrame.new(0,0,(t%4<2 and 1 or -1)*1.4*M/30) end)
-- ana gets off: the others see her where the network has her again
ana.body.CFrame=CFrame.new(0,500,0);for i=1,45 do frame(1/30) end;OFF=(budi.sees[ana.player].Character.HumanoidRootPart.CFrame.Position-Vector3.new(0,500,0)).Magnitude''')
    say(G.IN and G.LATE>1.5 and G.MOST<.1,f'train, both standing, up to {G.SPEED:.0f} km/h: each sees the other {G.MOST:.2f} m off at most; {G.LATE:.1f} m without the correction')
    say(G.WALK<1.5,f'budi walks through the car: {G.WALK:.2f} m off at most');say(G.OFF<1,'who got off is shown where they are')
if G.SRC['BusData']:
    L.execute(r'''local T=ana.side.env.BUSES;local R=ana.side.env.require("BusData");local M=R.StudsPerMetre;local function pick() for _,o in ipairs(T.buses(T.clock())) do if not o.at and o.speed>8*M then return o end end end
local o repeat NOW=NOW+5;o=pick() until o;local key=T.name(o.line,o.due);function BUS() for _,q in ipairs(T.buses(T.clock())) do if T.name(q.line,q.due)==key then return T.busFrame(q) end end end
local function put(w,x,z) w.body.CFrame=BUS()*CFrame.new(x*M,R.Floor*M+3,z*M) end
put(ana,0,1);put(budi,0,-2);for i=1,3 do frame(1/30) end
MOST,LATE,MEAN=ride(BUS,20);IN=aboard("BUSES")
ana.ends.BusSeatEvent:FireServer(key,4);budi.ends.BusSeatEvent:FireServer(key,7);for i=1,20 do for _,w in ipairs(PEOPLE) do if w.player:GetAttribute("BusSeat") then w.hum.Sit=true end end frame(1/30) end
SEATS=tostring(ana.player:GetAttribute("BusSeat")).." and "..tostring(budi.player:GetAttribute("BusSeat"))
SAT,SATLATE=ride(BUS,15);SIT=ana.player:GetAttribute("BusSeat")~=nil and budi.player:GetAttribute("BusSeat")~=nil''')
    say(G.IN and G.LATE>1 and G.MOST<.15,f'bus, both standing: each sees the other {G.MOST:.2f} m off at most; {G.LATE:.1f} m without the correction')
    say(G.SIT and G.SAT<.15,f'bus, both sitting ({G.SEATS}): {G.SAT:.2f} m off at most; {G.SATLATE:.1f} m without the correction')
    # the server and every player work out the buses on their own: also someone who joins later has each one in the same place
    L.execute(r'''for i=1,150 do frame(1/30) end;cici=join("cici");cici.side=side(cici);cici.side.run("Bus","\nBUSES={lines=lines,buses=buses,clock=clock,name=Runs.name}")
local R=server.env.require("BusRuns");local M=R.lines and server.env.require("BusData").StudsPerMetre;APART,COUNT,KNOWN=0,0,{}
for i,runs in ipairs({R,ana.side.env.BUSES,budi.side.env.BUSES,cici.side.env.BUSES}) do local n=0 for _,l in ipairs(runs.lines) do n=n+#l.bumps end KNOWN[i]=n end
for step=1,400 do NOW=NOW+3;local at={} for _,o in ipairs(R.buses(R.clock())) do at[R.name(o.line,o.due)]=o.s end
 for _,w in ipairs({ana,budi,cici}) do local T=w.side.env.BUSES;local n=0 for _,o in ipairs(T.buses(T.clock())) do local s=at[T.name(o.line,o.due)];n=n+1;COUNT=COUNT+1;APART=math.max(APART,s and math.abs(o.s-s)/M or 1e9) end end end''')
    say(G.COUNT>500 and G.APART<.01 and len(set(G.KNOWN.values()))==1,f'buses for the server, ana, budi and cici, who joins later: at most {G.APART:.2f} m apart in {G.COUNT} places; speed bumps each of them knows on the bus lines: {list(G.KNOWN.values())}')
print('ALL OK' if ok else 'SOMETHING FAILED');sys.exit(not ok)
