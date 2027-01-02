"""The race mode without Roblox: the rules on the server with several riders and attempts to cheat, the saved times, lobbies over
several servers with a teleport and a memory store that only exist here, and one whole race through the real scripts of both sides.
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
    s['MainMenu']='return {loading=function() end,start=function(g) GIVEN=g return false end,isOpen=function() return MENUOPEN==true end,race=function() LOBBYMENU=(LOBBYMENU or 0)+1 end}'  # the main menu, as far as the race sees it
    G.SRC=L.table_from(s)
    L.execute(r'''
script={WaitForChild=function(_,k) return k end};READY={};require=function(m) local n=type(m)=="string" and m or m.Name if READY[n]==nil then READY[n]=assert(load(assert(SRC[n],"no module "..tostring(n)),n))() end return READY[n] end
for n in pairs(SRC) do if n~="RouteData" and n~="BusData" then Obj(n,"ModuleScript").Parent=S.ReplicatedStorage end end
game:GetService("TextService").GetTextSize=function(_,t,size) return {X=10,Y=size*2} end;game:GetService("RunService").IsStudio=function() return STUDIO==true end;rawset(Enum,"RenderPriority",{Camera={Value=200},Last={Value=2000}});S.RunService.BindToRenderStep=function() end
game:GetService("HttpService").GenerateGUID=function(_,b) assert(b==false);GUIDS=(GUIDS or 0)+1 return "guid"..GUIDS end
-- saved times. BROKEN: the store answers with an error
SAVED={};WRITES=0;local function store(name) assert(#name<=50,"the name of the store is too long");SAVED[name]=SAVED[name] or {};local d=SAVED[name]
 return {GetAsync=function(_,k) assert(not BROKEN,"no store");return d[k] end,UpdateAsync=function(_,k,f) assert(not BROKEN,"no store");local v=f(d[k]);if v~=nil then assert(math.type(v)=="integer" and v>0,"only whole numbers") d[k]=v;WRITES=WRITES+1 end return v end,
  GetSortedAsync=function(_,up,n) assert(not BROKEN,"no store");local o={} for k,v in pairs(d) do o[#o+1]={key=k,value=v} end table.sort(o,function(a,b) return a.value<b.value end) return {GetCurrentPage=function() return o end} end} end
game:GetService("DataStoreService").GetOrderedDataStore=function(_,n) return store(n) end
S.Players.GetNameFromUserIdAsync=function(_,id) return "user"..id end
''')
    return L,G

# 1. The rules, with motorbikes that only exist as positions
RULES=r'''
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
function grid(course,rules,...) local l={} for i,n in ipairs({...}) do l[i]=P[n] end;rules.over=function() OVER=(OVER or 0)+1 end;HEAT=R.begin(l,course,rules) return HEAT end
function begin(name,course,rules) NOW=NOW+2;grid(course,rules or {},name);ready(name);run(4.2);assert(not BIKE[P[name]].Root.Anchored,"never let go") end
function out(name) local l=last(name,"out") return l and l[3] end;function clear() LOG={} end
'''
L,G=world();L.execute(RULES+'''for i,n in ipairs({"ana","budi","citra"}) do join(n,i) end''')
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
L.execute('''clear();NOW=NOW+2;grid(B,{},"ana");ready("ana");run(1);run(2,rider("ana",B,30,2*M));ask("ana","leave");run(5)''')
say(not L.eval('out("ana")') and L.eval('P.ana:GetAttribute("Mode")')=='FreeRoam' and L.eval('P.ana:GetAttribute("RaceRide")') is None,'leaving during the countdown')
# a hiccup, a fall and a way back are allowed
L.execute('''clear();begin("ana",A);local s=2*M;local n=0;run(A.length/(50/3.6)+12,function(dt) n=n+1 if n<200 or n>300 then if n==301 then s=s+50/3.6*M*5 end s=rider("ana",A,50,s)(dt) end if n==600 then s=s-15*M end if n>=800 and n<1000 then BIKE[P.ana].Seat.Occupant=nil;s=s-50/3.6*M*dt else BIKE[P.ana].Seat.Occupant=P.ana.Character.Humanoid end end)''')
say(L.eval('last("ana","finish")') and not L.eval('out("ana")'),'5 s without connection, a fall and 10 s off the motorbike: still finishes')
# two riders
L.execute('''clear();NOW=NOW+2;grid(A,{},"ana","budi");H=BIKE[P.ana].Root.Anchored and BIKE[P.budi].Root.Anchored;APART=(BIKE[P.ana].Root.Position-BIKE[P.budi].Root.Position).Magnitude*.28
 ready("ana");run(5);NOTYET=last("ana","count");ready("budi");run(.1);GO1,GO2=last("ana","count"),last("budi","count");HELD=BIKE[P.ana].Root.Anchored;OVER=0
 run(4);local a,b=rider("ana",A,50,2*M,-.9),rider("budi",A,60,2*M,.9);local f=function(dt) a(dt) b(dt) end;run(20,f);PA,PB=last("ana","place"),last("budi","place");run(A.length/(60/3.6)-17,f);HALF=OVER;run(A.length/(50/3.6)-A.length/(60/3.6)+2,f);FA,FB=last("ana","finish"),last("budi","finish")''')
say(G.H and 1.5<G.APART<4,f'both stand still at the start, {G.APART:.1f} m apart')
say(not G.NOTYET and G.GO1[3]==G.GO2[3] and G.HELD,'it waits for the slowest to load, and both go at the same moment')
say(G.PA[3]==2 and G.PB[3]==1 and G.PA[4]==2 and G.FB[4]==1 and G.FA[4]==2 and G.FA[3]>G.FB[3],f'places on the way and at the finish: budi {G.FB[3]:.1f} s, ana {G.FA[3]:.1f} s')
say(G.HALF==0 and G.OVER==1,'the race is over once, after the last one')
L.execute('''clear();NOW=NOW+2;OVER=0;grid(B,{},"ana","budi");ready("ana");run(46);O3=out("budi");O4=last("ana","count");S.Players.PlayerRemoving:fire(P.ana);run(1)''')
say(G.O3=='load' and G.O4 and G.OVER==1,'who never loads is left behind after 45 s, and the last one who leaves the game ends the race')
L.execute('''clear();P.ana:SetAttribute("Bike",CAR);grid(A,{},"ana","budi","citra");local a,b,c=BIKE[P.ana].Root.Position,BIKE[P.budi].Root.Position,BIKE[P.citra].Root.Position;W1,W2=(a-b).Magnitude*.28,(a-c).Magnitude*.28;P.ana:SetAttribute("Bike",nil);R.stop(HEAT);O5=out("citra");run(1)''' .replace('CAR',"(function() local B=require('Bikes') for _,id in ipairs(B.Order) do if B.kind(id)=='car' then return id end end end)()"))
say(G.W1>2.3 and G.W2>5 and G.O5=='ended',f'with a car in it they stand {G.W1:.1f} m beside and {G.W2:.1f} m behind each other; the host can end it')
L.execute('''clear();local n=0 for _ in pairs(SAVED) do n=n+1 end;begin("ana",A,{items=true});run(A.length/(50/3.6)+3,rider("ana",A,50,2*M));I1,I2=last("ana","finish"),last("ana","board");begin("ana",A,{clear=true});run(A.length/(50/3.6)+3,rider("ana",A,50,2*M));I3=last("ana","board");local m=0 for _ in pairs(SAVED) do m=m+1 end;I4=m-n
 for _,junk in ipairs({5,{},"x",true,0/0}) do ask("ana",junk);ask("ana","board",junk);NOW=NOW+2 end''')
say(G.I1 and not G.I2 and G.I3 and G.I3[3]==G.A.id+'_clear' and G.I3[6] is None and G.I4==1,'no best time with items, and a list of its own for empty roads')
# item boxes
L.execute('''clear();math.randomseed(5);grid(B,{items=true},"ana","budi","citra");ready("ana","budi","citra");run(4.2);BX=last("ana","boxes")[3];NB=#BX;CLOSE=math.huge;SIDE=0
 for _,p in ipairs(BX) do for _,e in ipairs({0,B.length*M}) do local a=C.at(B,e);CLOSE=math.min(CLOSE,(Vector3.new(a.x,a.y,a.z)-p).Magnitude/M) end end
 local a=rider("ana",B,50,2*M,0);run(150,function(dt) a(dt) end);GOT=0;for _,l in ipairs(LOG) do if l[1]=="ana" and l[2]=="item" and l[3] then GOT=GOT+1 end end;H1=HEAT.riders[1];HAS=H1.item;BOXED=last("budi","box")
 ask("ana","use");USED=last("budi","used");ask("ana","use");N=0;for _,l in ipairs(LOG) do if l[1]=="budi" and l[2]=="used" then N=N+1 end end''')
say(G.NB>20 and G.CLOSE>100 and G.GOT==1 and G.HAS and G.BOXED,f'{G.NB} item boxes on {G.B.length/1000:.1f} km, none within {G.CLOSE:.0f} m of the start or finish; a rider who holds an item takes no second one')
say(G.USED[3].Name=='ana' and G.USED[4]==G.HAS and G.N==1,'an item works once, and everyone is told')
L.execute('''function use(name,id) local r for _,q in ipairs(HEAT.riders) do if q.player==P[name] then r=q end end;r.item=id;ask(name,"use") end;function slowed(name) local l=last(name,"slowed") return l and l[3] end
 clear();run(1);use("budi","Rain");RA,RB,RC_=slowed("ana"),slowed("budi"),slowed("citra");use("ana","Helmet");use("budi","Rain");BL=last("ana","blocked");clear();use("budi","Rain");AG=slowed("ana")
 clear();use("budi","Horn");HA,HC=slowed("ana"),slowed("citra")
 clear();use("ana","Bump");TR=last("ana","trap");local t=TR[4];local d=C.at(B,2100*M);run(1);OWN=slowed("ana");P.budi.Character=P.budi.Character;local q=HEAT.riders[2];q.pos=Vector3.new(t.X-10,t.Y,t.Z);BIKE[P.budi].Root.Position=Vector3.new(t.X+10,t.Y,t.Z);run(.1);HB,GONE_=slowed("budi"),last("ana","untrap")
 R.stop(HEAT);local c={Fuel=0,Helmet=0,Bump=0,Horn=0,Rain=0};local function odds(rank,n) local out={} for k in pairs(c) do out[k]=0 end;local h={riders={},results={}};for i=1,n do h.riders[i]={rank=i} end;for i=1,2000 do local k=require("RaceItemServer").pick({heat=h},h.riders[rank]);out[k]=out[k]+1 end return out end;O1,O5,OA=odds(1,5),odds(5,5),odds(1,1)''')
say(G.RA=='Rain' and not G.RB and G.RC_ is None and G.BL and G.BL[3]=='Rain' and G.AG=='Rain','rain hits only who is ahead, and a helmet blocks it once')
say(G.HA is None and G.HC=='Horn','the horn reaches who is close, not who is far away')
say(G.TR and not G.OWN and G.HB=='Bump' and G.GONE_,'the speed bump hits the next one over it, not who dropped it, and is gone then')
say(G.O1.Rain==0 and G.O5.Rain>300 and G.O5.Fuel>2*G.O1.Fuel and G.OA.Fuel==2000,f'the last one gets more speed: {dict(G.O1)} for the first, {dict(G.O5)} for the last')
L.execute('''BROKEN=true;warn=function(w) WARNED=w end;clear();begin("citra",A);run(A.length/(50/3.6)+3,rider("citra",A,50,2*M));BB=last("citra","board")''')
say(G.BB and G.BB[5] and len(list(G.BB[4].values()))>=2 and G.WARNED and not G.R.saving(),'without a data store the times of this visit still show')
# 2. Lobbies over several servers
STORE={};TELE=[]
def server(name,private=None,studio=False,owner=0):
    L,G=world();G.STUDIO=studio;G.PRIVATE=private or '';G.OWNER=owner
    G.SET=lambda k,v,t,sort:STORE.__setitem__(k,(dict(v.items()),G.NOW+t,sort));G.DEL=lambda k:STORE.pop(k,None)
    G.ALL=lambda n:L.table_from([L.table_from({'key':k,'value':L.table_from(v),'sortKey':s}) for k,(v,end,s) in sorted(STORE.items(),key=lambda e:-e[1][2])[:n]])
    G.GONE=lambda who,id,data:TELE.append((name,who,id,dict(data.items()) if data else {}))
    L.execute(RULES+r'''
game.PlaceId,game.PrivateServerId,game.PrivateServerOwnerId=7,PRIVATE,OWNER
game:GetService("MemoryStoreService").GetSortedMap=function(_,n) return {SetAsync=function(_,k,v,t,s) assert(not DOWN,"down");assert(t>0 and math.type(s)=="integer");SET(k,v,t,s) end,RemoveAsync=function(_,k) DEL(k) end,GetRangeAsync=function(_,d,n) assert(not DOWN,"down");READS=(READS or 0)+1 return ALL(n) end} end
local old=Instance.new;Instance.new=function(c,...) if c~="TeleportOptions" then return old(c,...) end return {SetTeleportData=function(self,d) self.data=d end} end
local T=game:GetService("TeleportService");T.TeleportInitFailed=signal();T.TeleportAsync=function(_,place,who,o) assert(place==7 and #who==1);assert(not STUCK,"stuck");GONE(who[1].Name,o.ReservedServerId,o.data) end
LB=require("RaceLobby");LB.start(R,{event=MENU})
function come(name,id,data) local old=Obj;local p=Obj(name,"Player",{UserId=id});p.DisplayName=name:upper();p.GetJoinData=function() return {TeleportData=data} end;local c=Obj(name,"Model");p.Character=c;Obj("Humanoid").Parent=c;p.Parent=S.Players;P=P or {};P[name]=p;S.Players.PlayerAdded:fire(p) return p end
function leave(name) local p=P[name];p.Parent=nil;S.Players.PlayerRemoving:fire(p) end
function room(name) local l=last(name,"room") return l and l[3] end
function say(name,...) NOW=NOW+1;ask(name,...) end
''')
    G.A=next(c for c in G.C.list().values() if c.name=='Stasiun Palmerah to BINA Syahdan')
    return L,G
def go(to,i=-1):  # the player of a teleport arrives
    _,who,_,data=TELE[i];L,G=to;G.come(who,{'ana':1,'budi':2,'citra':3,'dewi':4}[who],L.table_from(data))
N=server('normal');NL,NG=N
NL.execute('''for i,n in ipairs({"ana","budi","citra","dewi"}) do come(n,i) end;say("ana","create",{course=A.id,max=2,npc=false,junk=1},"Vario125")''')
say(len(TELE)==1 and TELE[0][1:3]==('ana','guid1') and TELE[0][3]['max']==2 and TELE[0][3]['vehicle']=='Vario125' and not NL.eval('room("ana")') and NL.eval('last("ana","going")'),'creating a lobby sends the host to a new reserved server')
R1=server('race','guid1');RL,RG=R1;go(R1);NL.execute('leave("ana")')
rm=RL.eval('room("ana")')
say(rm and rm.host==1 and rm.max==2 and rm.npc is False and rm.course==RG.A.id and RL.eval('P.ana:GetAttribute("NoTraffic")') and RL.eval('P.ana:GetAttribute("Bike")')=='Vario125' and RL.eval('workspace:GetAttribute("RaceServer")') and not NL.eval('workspace:GetAttribute("RaceServer")'),'the race server opens the lobby with its rules, without traffic, and with the vehicle from the menu')
RL.execute('run(5)');say(list(STORE)==['guid1'] and STORE['guid1'][0]['count']==1 and STORE['guid1'][0]['host']=='ANA','it is in the list for the other servers')
NL.execute('say("budi","list")');l=NL.eval('last("budi","lobbies")')[3]
say(len(l)==1 and l[1].host=='ANA' and l[1].id=='guid1' and l[1].count==1,'a player on a normal server sees it')
NL.execute('READS=0;for i=1,7 do say("budi","list");say("citra","list") end');say(NG.READS<=2,f'14 looks at the list within 14 s read it {NG.READS} times')
NL.execute('say("budi","enter","guid1","Scoopy");say("citra","enter","guid1")')
say([t[1:3] for t in TELE[1:]]==[('budi','guid1'),('citra','guid1')],'two players go for the last place')
go(R1,1);go(R1,2);NL.execute('leave("budi");leave("citra")')
say(len(RL.eval('room("budi")').members)==2 and TELE[-1][0]=='race' and TELE[-1][1:3]==('citra',None) and 'full' in TELE[-1][3]['notice'],'the second of them is sent back, and told why')
RL.execute('leave("citra");run(5)');NL.execute('NOW=NOW+10;say("dewi","enter","guid1")');say(len(TELE)==4 and 'full' in NL.eval('last("dewi","failed")')[3],'a full lobby takes nobody')
RL.execute('clear();say("budi","start");B1=last("budi","grid");say("budi","settings",{course=A.id,max=9,npc=true});B2=room("budi");say("ana","settings",{course=A.id,max=1,npc=true});B3=room("budi")')
say(not RG.B1 and not RG.B2 and RG.B3.max==2 and RG.B3.npc and not RL.eval('P.budi:GetAttribute("NoTraffic")'),'only the host changes the rules or starts, and never below the players who are there')
RL.execute('clear();say("ana","start");G1,G2=last("ana","grid"),last("budi","grid");RC1=room("ana").racing;run(5);say("budi","exit");OUT=room("ana")');say(RG.G1 and RG.G2 and RG.RC1 and STORE['guid1'][0]['racing'] and TELE[-1][1:3]==('budi',None),'the host starts the race for both; who leaves goes to a normal server')
RL.execute('leave("budi");ready("ana");run(5);run(A.length/(50/3.6)+3,rider("ana",A,50,2*M));AFTER=room("ana");FIN=last("ana","finish")');say(RG.FIN and RG.AFTER and not RG.AFTER.racing and len(RG.AFTER.members)==1,'after the finish the lobby is ready for the next race')
RL.execute('clear();say("ana","start");say("ana","start");A1=last("ana","grid");run(1);say("ana","stop");A2=room("ana").racing');say(RG.A1 and not RG.A2,'alone it can start over at once, and the host can end it')
RL.execute('STUCK=true;WARN=warn;warn=function() end;clear();say("ana","exit");F1=last("ana","failed");F2=R.spot(P.ana);say("ana","start");F3=last("ana","grid");STUCK=false');say(RG.F1 and RG.F3,'a teleport that fails leaves the player in the lobby')
RL.execute('run(1);S.Players.PlayerRemoving:fire(P.ana);');say(not STORE,'an empty lobby leaves the list')
NL.execute('DOWN=true;warn=function() end;NOW=NOW+10;clear();say("dewi","list")');say(NL.eval('last("dewi","lobbies")')[4] is True,'without the memory store the list says so')
RL.execute('for _,junk in ipairs({5,{},"x",true,0/0}) do for _,w in ipairs({"create","enter","vehicle","settings","start","stop","exit","list"}) do come("x",9,junk);say("x",w,junk,junk) end end');say(True,'nonsense does nothing')
V=server('bought','vip',owner=5);V[0].execute('come("ana",1)');say(not V[0].eval('workspace:GetAttribute("RaceServer")') and not V[0].eval('room("ana")'),'a private server that somebody bought is a normal one')
# Studio: the lobbies are on the server itself
L,G=server('studio',None,True);n=len(TELE)
L.execute('''for i,n in ipairs({"ana","budi","citra"}) do come(n,i) end;say("ana","create",{course=A.id,max=3,npc=false},"Vario125");say("budi","list");local id=last("budi","lobbies")[3][1].id;say("budi","enter",id);S1=room("ana");say("ana","exit");S2=room("budi");S3=last("ana","room")[3]
 say("budi","start");S4=last("budi","grid");MENU.OnServerEvent:fire(P.budi,"mode","FreeRoam");S5=R.spot(P.budi);say("citra","list");S6=#last("citra","lobbies")[3]''')
say(len(TELE)==n and len(G.S1.members)==2 and G.S2.host==2 and G.S3 is None and G.S4 and G.S5 is None and G.S6==0 and not L.eval('P.budi:GetAttribute("NoTraffic")'),'in Studio it all happens on one server; the next one becomes host, and free roam in the menu leaves')
# 3. One race through the scripts of both sides, in a lobby on the same server as in Studio
L,G=world();G.STUDIO=True;L.execute(mock_net.TASKS)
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
A=C.get("Stasiun Palmerah to BINA Syahdan");row("Race lobbies").button.Activated:fire();RC.lobby("create",{course=A.id,max=3,npc=true},"Scoopy");run(.6);LC=chip("Race");ROOM=RC.room;RC.lobby("start");run(.6)
ST=RC.state;NEAR=(bike().Root.Position-Vector3.new(A.points[1].x,A.points[1].y,A.points[1].z)).Magnitude*.28;HELD=bike().Root.Anchored
run(1);ST2,T2=RC.state,chip("Race");S.UserInputService.InputBegan:fire({KeyCode=Enum.KeyCode.R},false);run(1);BIG=player.PlayerGui.RaceCount.Count.Text;BIGV=player.PlayerGui.RaceCount.Count.Visible;HELD2=bike().Root.Anchored;run(3)
ST3=RC.state;HELD3=bike().Root.Anchored;T3=chip("Race");B3=chip("Bike");GATE=workspace.Checkpoint and #workspace.Checkpoint._c;SKIP=row("Skip").shown;LEAVE=row("Leave the race").shown
local s=3*M;local function ride(dt) s=s+14*M*dt;local a=C.at(A,math.min(s,A.length*M));local r=bike().Root;r.Position=Vector3.new(a.x,a.y+1.7,a.z);HRP.Position=r.Position;r.CFrame=CFrame.new(a.x,a.y+1.7,a.z);r.AssemblyLinearVelocity=Vector3.new(a.dx*14*M,0,a.dz*14*M) end
run(100,ride);T4=chip("Race");run(A.length/14-95,ride)
ST5,T5=RC.state,chip("Race");CARD=player.PlayerGui.RaceTimes.Times;CV=CARD.Visible;NAMES=CARD.Lines.Names.Text;CL=CARD.Lines.Clocks.Text;G5=workspace.Checkpoint._p.Parent
local _,c=chip("Race");BTN=c.Frame._c;AGAIN=nil;for _,b in ipairs(BTN) do if b.Text=="Race again" and b.Visible then b.Activated:fire() break end end
ST6=RC.state;CV2=CARD.Visible;run(1.5);ST7=RC.state;row("Leave the race").button.Activated:fire();run(3);ST8=RC.state;HELD8=bike().Root.Anchored;MODE=player:GetAttribute("Mode");T8=chip("Race");SKIP8=row("Leave the race").shown
''')
say('km' in G.FREE and G.ST in('loading','count') and G.NEAR<8 and G.HELD,f'picked in the menu: the motorbike stands {G.NEAR:.1f} m from the start, held')
say(G.ST2=='count' and G.HELD2 and G.BIGV and G.BIG in '123',f'the countdown shows {G.BIG}, and R does not get away from it')
say(G.ST3=='run' and not G.HELD3 and G.GATE==3 and not G.SKIP and G.LEAVE,'it goes, with a gate at the next checkpoint, without Skip ahead')
print('     on the way:',repr(G.T3),repr(G.B3),repr(G.T4));print('     at the end:',repr(G.T5),repr(G.NAMES),repr(G.CL))
say(G.ST5=='finished' and G.CV and '(you)' in G.NAMES and 'On time' in G.T5 and 'first time' in G.T5 and G.G5 is None,'the finish shows the time and the best times')
say(G.ST6 in('open','loading','count') and not G.CV2 and G.ST7=='count' and G.ST8 is None and not G.HELD8 and G.MODE=='FreeRoam' and 'lobby' in G.T8 and not G.SKIP8,'again, and then left: back in the lobby with a motorbike that rides')
say(G.LOBBYMENU==2 and 'You can start' in G.LC and G.ROOM.host,'the menu opens the lobbies, and leaving a race goes back to the lobby')
# with the menu open and another motorbike: the race waits until the menu is gone
L.execute(r'''
MENUOPEN=true;B=C.get("Sumarekan Mall to BINA Alam Sutera by the small road");run(1);RC.lobby("vehicle","Vario125");RC.lobby("settings",{course=B.id,max=2,npc=false});run(1);RC.lobby("start");run(3);N1,L1=RC.state,GIVEN.state();W=player:GetAttribute("RaceRide");local p=B.points[1];N2=(bike().Root.Position-Vector3.new(p.x,p.y,p.z)).Magnitude*.28;LK=bike():GetAttribute("Looks");NT=player:GetAttribute("NoTraffic")
run(5);N3=RC.state;MENUOPEN=false;run(6);N4=RC.state;N5=bike().Root.Anchored
local v for _,q in ipairs(GIVEN.vehicles) do if q.id=="Vario125" then v=q end end
MENUOPEN=true;task.spawn(GIVEN.go,v,v.starts[1]);run(2);N6=RC.state;N7=player:GetAttribute("Mode");N8=RC.room''')
say(G.N1=='loading' and G.L1==1 and G.N2<8 and G.LK=='Vario125' and 'small road' in G.W and G.NT,f'started from the lobby screen: a {G.LK} {G.N2:.1f} m from the start, and the loading screen can end')
L.execute(r'''
MENUOPEN=false;RC.lobby("create",{course=A.id,max=1,npc=false,items=true},"Scoopy");run(.5);RC.lobby("start");run(8);I1=RC.state;local s=150*M;run(3,function(dt) s=s+14*M*dt;local a=C.at(A,s);local r=bike().Root;r.Position=Vector3.new(a.x,a.y+1.7,a.z);HRP.Position=r.Position;r.CFrame=CFrame.new(a.x,a.y+1.7,a.z);r.AssemblyLinearVelocity=Vector3.new(a.dx*14*M,0,a.dz*14*M) end)
I2=0;for _,p in ipairs(workspace._c) do if p.Name=="Parcel" and p.Parent then I2=I2+1 end end;V=require("RaceItemClient");SL=player.PlayerGui.RaceItems.Item
V.hear("item","Fuel");I3=SL.Visible and SL.Text;V.hear("used",player,"Fuel");local top=100;local v=90;for i=1,60 do v=RC.ride(v,top,1,.05) end;I4=v;NOW=NOW+5;V.hear("item",nil);V.hear("slowed","Bump",player);for i=1,20 do v=RC.ride(v,top,1,.05) end;I5=v;NOW=NOW+2;I6=RC.ride(50,top,1,.05);V.hear("slowed","Rain",player);run(.1);I7=player.PlayerGui.RaceItems.Rain.Visible;V.hear("trap",1,Vector3.new(0,0,0),Vector3.new(0,0,1));I8=workspace["Polisi tidur"]~=nil
RC.leave();run(.5);I9=SL.Visible or player.PlayerGui.RaceItems.Rain.Visible or workspace["Polisi tidur"] and workspace["Polisi tidur"].Parent~=nil;I10=RC.ride(200,top,1,.05)''')
say(G.I1=='run' and G.I2>0 and 'FULL TANK' in G.I3,f'{G.I2} parcels are drawn near the rider, and the item shows: {G.I3!r}')
say(abs(G.I4-135)<1 and G.I5<30 and G.I6==50 and G.I7 and G.I8 and not G.I9 and G.I10==200,f'full tank: {G.I4:.0f} % of the top speed, a speed bump: {G.I5:.0f} %; all of it is gone after the race')
say(G.N3=='loading' and G.N4=='run' and not G.N5 and G.N6 is None and G.N7=='FreeRoam' and G.N8 is None,'it starts only after the menu has closed, and free roam in the menu ends it')
print('ALL OK' if ok else 'SOMETHING FAILED');sys.exit(not ok)
