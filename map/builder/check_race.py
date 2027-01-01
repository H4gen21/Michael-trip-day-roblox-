"""The race mode without Roblox: the rules on the server with several riders, late joins and attempts to cheat, the saved times, and
one whole race through the real scripts of both sides.
usage: check_race.py FILE   (a map with the commute: places/world.rbxlx; takes the scripts from src/; under a minute)"""
import sys,re,os,glob,math,lxml.etree as ET,lupa.lua54 as lupa,mock_net
HERE=os.path.dirname(os.path.abspath(__file__));ok=True
def say(good,*a):
    global ok
    ok&=bool(good);print('OK  ' if good else 'FAIL',*a,flush=True)
src={}
for _,i in ET.iterparse(sys.argv[1],tag='Item',huge_tree=True):
    if i.get('class')=='ModuleScript':
        p={c.get('name'):c for c in i.find('Properties')};src[p['Name'].text]=p['Source'].text or ''
    i.clear()
for f in glob.glob(HERE+'/../../src/*/*.lua'): src[re.sub(r'(\.client|\.server)?\.lua$','',os.path.basename(f))]=open(f,encoding='utf-8').read()
STAND_IN=re.search(r"L\.execute\(r'''(.*?)'''\)",open(HERE+'/check.py',encoding='utf-8').read(),re.S)[1]
def world():
    L=lupa.LuaRuntime(unpack_returned_tuples=True);G=L.globals();G.ACROSS=lambda *a:False;G.RAY=lambda x,z,top:(top-8.7,0.,1.,0.)  # the ground is always right under the motorbike
    L.execute(STAND_IN);L.execute(mock_net.LUA);s=dict(src)
    s['MainMenu']='return {loading=function() end,start=function(g) GIVEN=g return false end,isOpen=function() return MENUOPEN==true end}'  # the main menu, as far as the race sees it
    G.SRC=L.table_from(s)
    L.execute(r'''
script={WaitForChild=function(_,k) return k end};READY={};require=function(m) local n=type(m)=="string" and m or m.Name if READY[n]==nil then READY[n]=assert(load(assert(SRC[n],"no module "..tostring(n)),n))() end return READY[n] end
for n in pairs(SRC) do if n~="RouteData" and n~="BusData" then Obj(n,"ModuleScript").Parent=S.ReplicatedStorage end end
game:GetService("TextService").GetTextSize=function(_,t,size) return {X=10,Y=size*2} end;game:GetService("RunService").IsStudio=function() return false end
-- saved times. BROKEN: the store answers with an error
SAVED={};WRITES=0;local function store(name) assert(#name<=50,"the name of the store is too long");SAVED[name]=SAVED[name] or {};local d=SAVED[name]
 return {GetAsync=function(_,k) assert(not BROKEN,"no store");return d[k] end,UpdateAsync=function(_,k,f) assert(not BROKEN,"no store");local v=f(d[k]);if v~=nil then assert(math.type(v)=="integer" and v>0,"only whole numbers") d[k]=v;WRITES=WRITES+1 end return v end,
  GetSortedAsync=function(_,up,n) assert(not BROKEN,"no store");local o={} for k,v in pairs(d) do o[#o+1]={key=k,value=v} end table.sort(o,function(a,b) return a.value<b.value end) return {GetCurrentPage=function() return o end} end} end
game:GetService("DataStoreService").GetOrderedDataStore=function(_,n) return store(n) end
S.Players.GetNameFromUserIdAsync=function(_,id) return "user"..id end
''')
    return L,G

# 1. The rules, with motorbikes that only exist as positions
L,G=world()
L.execute(r'''
for i in ipairs(S.Players._c) do S.Players._c[i]=nil end
LOG={};do local I=getmetatable(workspace);local old=I.__index;I.__index=function(o,k) if k=="FireClient" then return function(_,p,...) LOG[#LOG+1]={p.Name,...} end elseif k=="FireAllClients" then return function(_,...) LOG[#LOG+1]={"all",...} end elseif k=="SetNetworkOwner" then return function() end end return old(o,k) end end
M=1/.28;C=require("RaceCourses");BIKE={};MENU=Obj("BikeEvent");R=require("RaceServer")
R.start({event=MENU,bike=function(p) return BIKE[p] end,give=function(p,cf) local m=Obj(p.Name.."_Motor");m.Parent=workspace;local r=Obj("Root","Part");r.CFrame,r.Position,r.Anchored=cf,cf.p,true;r.Parent=m;local s=Obj("Seat");s.Parent=m;s.Occupant=p.Character.Humanoid;BIKE[p]=m end})
E=S.ReplicatedStorage.RaceEvent
function join(name,id) local p=Obj(name,"Player",{UserId=id});local c=Obj(name,"Model");p.Character=c;Obj("Humanoid").Parent=c;p.Parent=S.Players;P=P or {};P[name]=p return p end
function ask(name,...) E.OnServerEvent:fire(P[name],...) end
function last(name,what) for i=#LOG,1,-1 do local l=LOG[i] if l[1]==name and l[2]==what then return l end end end
function run(t,each) for i=1,math.floor(t*20+.5) do NOW=NOW+.05;if each then each(.05) end S.RunService.Heartbeat:fire(.05) end end
-- rides at a speed in km/h along the course, or off it: side in metres
function rider(name,course,kmh,s,side) return function(dt) s=s+kmh/3.6*M*dt;local a=C.at(course,math.min(s,course.length*M));local r=BIKE[P[name]].Root;side=side or 0;r.Position=Vector3.new(a.x-a.dz*side*M,a.y+2.4,a.z+a.dx*side*M);return s end end
function ready(...) for _,n in ipairs({...}) do ask(n,"ready") end end
-- one rider alone goes through the start; gives back the time since go
function begin(name,course) NOW=NOW+2;ask(name,"join",course.id,true);ready(name);run(4.2);assert(not BIKE[P[name]].Root.Anchored,"never let go") end
function out(name) local l=last(name,"out") return l and l[3] end;function clear() LOG={} end
for i,n in ipairs({"ana","budi","citra"}) do join(n,i) end
''')
C=list(G.C.list().values());ids={c.id for c in C}
print('\n'.join(f'     {c.name}: {c.length/1000:.1f} km, late after {G.C.clock(c.late)}, {len(list(G.C.checks(c).values()))-1} checkpoints' for c in C))
say(len(ids)==len(C)>=8 and all(len(i)<=40 for i in ids) and all(len(list(G.C.checks(c).values()))>=2 or c.length<2500 for c in C),f'{len(C)} courses with different ids')
say(C[0].name==G.require('RouteData').Name and abs(C[0].late-3000)<1 and G.C.get(C[0].name).id==C[0].id,'the commute is the first one, late after 50 minutes, also found by its name')
cut=[(p.x,p.z) for p in G.require('RouteData').Shortcuts[1].values()];near=min(math.dist((c.x,c.z),q) for c in G.C.checks(C[0]).values() for q in (cut[0],cut[-1]))*.28
say(near>=39,f'no checkpoint at the ends of the shortcut, the closest is {near:.0f} m away')
G.A=next(c for c in C if c.name=='Stasiun Palmerah to BINA Syahdan');G.B=next(c for c in C if 'by the small road' in c.name)
L.execute('''begin("ana",A);local go=rider("ana",A,50,2*M);run(A.length/(50/3.6)+3,go);F=last("ana","finish")''')
f=G.F;want=(G.A.length-2-15)/(50/3.6)
say(f and abs(f[3]-want)<.6 and f[4]==1 and f[5]==1,f'alone at a steady 50 km/h: {f and round(f[3],2)} s, {want:.2f} s expected')
b=L.eval('last("ana","board")');say(b and b[5]==b[4][1].ms and b[6] is None and L.eval('SAVED[next(SAVED)]["1"]')==b[5],'the time is saved and comes back as the best one')
L.execute('''clear();begin("ana",A);local go=rider("ana",A,40,2*M);run(A.length/(40/3.6)+3,go)''')
b=L.eval('last("ana","board")');say(b and b[5]==b[6] and L.eval('SAVED[next(SAVED)]["1"]')==b[5] and G.WRITES==1,'a slower time does not replace it')
# cheating
def cheat(name,code,why):
    L.execute('clear();'+code);say(L.eval('out("ana")')==why and L.eval('last("ana","finish")') is None,f'{name}: ends with {L.eval("out(%r)"%"ana")}')
cheat('jumps 600 m ahead','begin("ana",B);local go=rider("ana",B,50,2*M);run(20,go);run(1,rider("ana",B,50,900*M))','jump')
cheat('rides at 200 km/h','begin("ana",B);run(80,rider("ana",B,200,2*M))','jump')
cheat('jumps 80 m every second','begin("ana",B);local s=2*M;local n=0;run(80,function() n=n+1 if n%20==0 then s=s+80*M;rider("ana",B,0,s)(0) end end)','jump')
cheat('a position that is no number','begin("ana",B);run(5,rider("ana",B,50,2*M));BIKE[P.ana].Root.Position=Vector3.new(0/0,0,0/0);run(1)','jump')
cheat('changes to the other motorbike','begin("ana",B);run(5,rider("ana",B,50,2*M));P.ana:SetAttribute("Bike","Vario125");run(1);P.ana:SetAttribute("Bike",nil)','vehicle')
L.execute('clear();begin("ana",B);run(B.length/(60/3.6)+3,rider("ana",B,60,2*M,60))')
say(not L.eval('last("ana","finish")') and not L.eval('last("ana","pass")'),'riding 60 m beside the road passes nothing')
L.execute('''clear();begin("ana",B);local go=rider("ana",B,60,2*M);local k=C.checks(B)[1];run((k.s/M+200)/(60/3.6),go);N1=last("ana","pass")[3]
 local back=rider("ana",B,-60,k.s+200*M);run(300/(60/3.6),back);N2=last("ana","pass")[3];ask("ana","finish",1);ask("ana","pass",9)''')
say(G.N1==2 and G.N2==2 and not L.eval('last("ana","finish")'),'riding back through a checkpoint counts once, and a player cannot report a finish')
L.execute('''clear();NOW=NOW+2;ask("ana","join",B.id,true);ready("ana");run(1);run(2,rider("ana",B,30,2*M));ask("ana","leave");run(5)''')
say(not L.eval('out("ana")') and L.eval('P.ana:GetAttribute("Mode")')=='FreeRoam' and L.eval('P.ana:GetAttribute("RaceRide")') is None,'leaving during the countdown')
# a hiccup, a fall and a way back are allowed
L.execute('''clear();begin("ana",A);local s=2*M;local n=0;run(A.length/(50/3.6)+12,function(dt) n=n+1 if n<200 or n>300 then if n==301 then s=s+50/3.6*M*5 end s=rider("ana",A,50,s)(dt) end if n==600 then s=s-15*M end if n>=800 and n<1000 then BIKE[P.ana].Seat.Occupant=nil;s=s-50/3.6*M*dt else BIKE[P.ana].Seat.Occupant=P.ana.Character.Humanoid end end)''')
say(L.eval('last("ana","finish")') and not L.eval('out("ana")'),'5 s without connection, a fall and 10 s off the motorbike: still finishes')
# three riders
L.execute('''clear();NOW=NOW+2;ask("ana","join",A.id);run(3);INV=last("budi","open");ask("budi","join",A.id);run(5);H=BIKE[P.ana].Root.Anchored and BIKE[P.budi].Root.Anchored;APART=(BIKE[P.ana].Root.Position-BIKE[P.budi].Root.Position).Magnitude*.28
 ask("budi","start");run(1);EARLY=last("ana","loading");ask("ana","start");run(.1);LATER=last("ana","loading");ready("ana");run(5);NOTYET=last("ana","count");ask("citra","join",A.id,true);ready("budi");run(.1);GO1,GO2=last("ana","count"),last("budi","count");HELD=BIKE[P.ana].Root.Anchored
 run(4);local a,b=rider("ana",A,50,2*M,-.9),rider("budi",A,60,2*M,.9);local f=function(dt) a(dt) b(dt) end;run(20,f);PA,PB=last("ana","place"),last("budi","place");run(A.length/(50/3.6)-15,f);FA,FB=last("ana","finish"),last("budi","finish")''')
say(G.INV and G.INV[4].Name=='ana' and G.H and 1.5<G.APART<4,f'budi is invited, both stand still at the start, {G.APART:.1f} m apart')
say(not G.EARLY and G.LATER and not G.NOTYET and G.GO1[3]==G.GO2[3] and G.HELD,'only who opened the race starts it, it waits for the slowest to load, and both go at the same moment')
say(G.PA[3]==2 and G.PB[3]==1 and G.PA[4]==2 and G.FB[4]==1 and G.FA[4]==2 and G.FA[3]>G.FB[3],f'places on the way and at the finish: budi {G.FB[3]:.1f} s, ana {G.FA[3]:.1f} s')
L.execute('''ask("citra","leave");clear();NOW=NOW+2;ask("ana","join",B.id);ask("budi","join",B.id);run(19);O1=last("ana","loading");run(2);O2=last("ana","loading");ready("ana");run(46);O3=out("budi");O4=last("ana","count");S.Players.PlayerRemoving:fire(P.ana);run(1)''')
say(not G.O1 and G.O2 and G.O3=='load' and G.O4,'the race closes after 20 s, and who never loads is left behind after 45 s')
L.execute('''clear();NOW=NOW+2;MENU.OnServerEvent:fire(P.ana,"mode","Race",A.name);MODE=P.ana:GetAttribute("Mode")..","..P.ana:GetAttribute("RaceRide");GR=last("ana","grid");MENU.OnServerEvent:fire(P.ana,"mode","FreeRoam");M2=P.ana:GetAttribute("Mode");MENU.OnServerEvent:fire(P.ana,"mode","Race","a bus line");GR2=R.spot(P.ana)
 for _,junk in ipairs({5,{},"x",true,0/0}) do ask("ana","join",junk);ask("ana",junk);ask("ana","board",junk);NOW=NOW+2 end''')
say(G.MODE=='Race,'+G.A.name and G.GR and G.M2=='FreeRoam' and G.GR2 is None,'the message of the main menu starts and ends a race; nonsense does nothing')
L.execute('''BROKEN=true;warn=function(w) WARNED=w end;clear();begin("citra",A);run(A.length/(50/3.6)+3,rider("citra",A,50,2*M));BB=last("citra","board")''')
say(G.BB and G.BB[5] and len(list(G.BB[4].values()))>=2 and G.WARNED and not G.R.saving(),'without a data store the times of this visit still show')
# 2. One race through the scripts of both sides, started from the menu of the ride
L,G=world();L.execute(mock_net.TASKS)
L.execute(r'''
GROUND=Obj('Ground');GROUND.Parent=workspace;player._p.Parent=nil
assert(load(SRC.BikeServer,"server"))();assert(load(SRC.BikeClient,"client"))()
H=require("Hud");RC=require("RaceClient");C=require("RaceCourses");M=1/.28
function row(t) for _,r in ipairs(H.rows) do if r.button.Text:find(t,1,true) then return r end end end
function chip(n) for _,c in ipairs(player.PlayerGui.Hud.Status._c) do if c.Name==n then return c.TextLabel.Text,c end end end
function bike() for i=#workspace._c,1,-1 do if workspace._c[i].Name=="ran_Motor" then return workspace._c[i] end end end
function settle() local r,s=bike() and bike().Root,hum.SeatPart;if s and not s.ThrottleFloat then s.ThrottleFloat,s.SteerFloat=0,0 end;if r and r~=LASTROOT then LASTROOT=r;r.Position=r.CFrame.p;HRP.Position=r.Position;r.AssemblyMass=20;r.AssemblyLinearVelocity=Vector3.new() end end
function run(t,each) for i=1,math.floor(t*20+.5) do NOW=NOW+.05;if each then each(.05) end;TICK();settle();S.RunService.Heartbeat:fire(.05) end end
run(3);run(2);FREE=chip("Bike")
A=C.get("Stasiun Palmerah to BINA Syahdan");row("Stasiun Palmerah to BINA Syahdan, ").button.Activated:fire();run(.6)
ST=RC.state;NEAR=(bike().Root.Position-Vector3.new(A.points[1].x,A.points[1].y,A.points[1].z)).Magnitude*.28;HELD=bike().Root.Anchored
run(1);ST2,T2=RC.state,chip("Race");S.UserInputService.InputBegan:fire({KeyCode=Enum.KeyCode.R},false);run(1);BIG=player.PlayerGui.RaceCount.Count.Text;BIGV=player.PlayerGui.RaceCount.Count.Visible;HELD2=bike().Root.Anchored;run(3)
ST3=RC.state;HELD3=bike().Root.Anchored;T3=chip("Race");B3=chip("Bike");GATE=workspace.Checkpoint and #workspace.Checkpoint._c;SKIP=row("Skip").shown;LEAVE=row("Leave the race").shown
local s=3*M;local function ride(dt) s=s+14*M*dt;local a=C.at(A,math.min(s,A.length*M));local r=bike().Root;r.Position=Vector3.new(a.x,a.y+1.7,a.z);HRP.Position=r.Position;r.CFrame=CFrame.new(a.x,a.y+1.7,a.z);r.AssemblyLinearVelocity=Vector3.new(a.dx*14*M,0,a.dz*14*M) end
run(100,ride);T4=chip("Race");run(A.length/14-95,ride)
ST5,T5=RC.state,chip("Race");CARD=player.PlayerGui.RaceTimes.Times;CV=CARD.Visible;NAMES=CARD.Lines.Names.Text;CL=CARD.Lines.Clocks.Text;G5=workspace.Checkpoint._p.Parent
local _,c=chip("Race");BTN=c.Frame._c;AGAIN=nil;for _,b in ipairs(BTN) do if b.Text=="Race again" then b.Activated:fire() break end end
ST6=RC.state;CV2=CARD.Visible;run(1.5);ST7=RC.state;row("Leave the race").button.Activated:fire();run(3);ST8=RC.state;HELD8=bike().Root.Anchored;MODE=player:GetAttribute("Mode");T8=chip("Race");SKIP8=row("Leave the race").shown
''')
say('km' in G.FREE and G.ST in('loading','count') and G.NEAR<8 and G.HELD,f'picked in the menu: the motorbike stands {G.NEAR:.1f} m from the start, held')
say(G.ST2=='count' and G.HELD2 and G.BIGV and G.BIG in '123',f'the countdown shows {G.BIG}, and R does not get away from it')
say(G.ST3=='run' and not G.HELD3 and G.GATE==3 and not G.SKIP and G.LEAVE,'it goes, with a gate at the next checkpoint, without Skip ahead')
print('     on the way:',repr(G.T3),repr(G.B3),repr(G.T4));print('     at the end:',repr(G.T5),repr(G.NAMES),repr(G.CL))
say(G.ST5=='finished' and G.CV and '(you)' in G.NAMES and 'On time' in G.T5 and 'first time' in G.T5 and G.G5 is None,'the finish shows the time and the best times')
say(G.ST6 in('open','loading','count') and not G.CV2 and G.ST7=='count' and G.ST8 is None and not G.HELD8 and G.MODE=='FreeRoam' and not G.T8 and not G.SKIP8,'again, and then left: back to free roam with a motorbike that rides')
# the same from the main menu, with another motorbike: the race waits until the menu is gone
L.execute(r'''
MENUOPEN=true;local v for _,q in ipairs(GIVEN.vehicles) do if q.id=="Vario125" then v=q end end
local s for _,q in ipairs(v.starts) do if q.ride.name=="Sumarekan Mall to BINA Alam Sutera by the small road" and q.point==1 then s=q end end
task.spawn(GIVEN.go,v,s,"Race");run(3);N1,L1=RC.state,GIVEN.state();W=player:GetAttribute("RaceRide");local p=s.ride.points[1];N2=(bike().Root.Position-Vector3.new(p.x,p.y,p.z)).Magnitude*.28;LK=bike():GetAttribute("Looks")
run(5);N3=RC.state;MENUOPEN=false;run(6);N4=RC.state;N5=bike().Root.Anchored
MENUOPEN=true;task.spawn(GIVEN.go,v,s,"FreeRoam");run(2);N6=RC.state;N7=player:GetAttribute("Mode")''')
say(G.N1=='loading' and G.L1==1 and G.N2<8 and G.LK=='Vario125' and 'small road' in G.W,f'from the main menu: a {G.LK} {G.N2:.1f} m from the start, and the loading screen can end')
say(G.N3=='loading' and G.N4=='run' and not G.N5 and G.N6 is None and G.N7=='FreeRoam','it starts only after the menu has closed, and free roam in the menu ends it')
print('ALL OK' if ok else 'SOMETHING FAILED');sys.exit(not ok)
