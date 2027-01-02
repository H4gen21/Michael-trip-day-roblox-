import sys,math,re,lxml.etree as ET
import lupa.lua54 as lupa
import numpy as np;import shapely,shapely.ops;from shapely.geometry import Polygon,Point,LineString
import matplotlib;matplotlib.use('Agg');import matplotlib.pyplot as plt;from matplotlib.collections import PatchCollection
# usage: check.py FILE PNG [seed] [from_km] [to_km]   or: check.py FILE PNG SEED shortcut   or: check.py FILE PNG SEED ride2 [from_km] [to_km]   (a long map can be checked in parts, side by side)
f,png=sys.argv[1:3];NUM=[q for q in sys.argv[3:] if re.fullmatch(r'[\d.]+',q)];FROM=float(NUM[1])*1000/.28 if len(NUM)>2 else 0;TO=float(NUM[2])*1000/.28 if len(NUM)>2 else 1e9;root=ET.parse(f,ET.XMLParser(huge_tree=True)).getroot()
refs=[i.get('referent') for i in root.iter('Item')];assert len(refs)==len(set(refs))
def P(i,n): 
    for c in i.find('Properties'):
        if c.get('name')==n:return c
# the land first: top faces of the ground wedges and bridge decks
TP=[];TT=[];RD=[];thin=0
for i in root.iter('Item'):
    if i.get('class') not in('Part','WedgePart'):continue
    nm=P(i,'Name').text
    if nm not in('Ground','Bridge','Road') and not(nm=='Speed bump' and P(i,'CanCollide').text=='true'):continue
    cf=P(i,'CFrame');g=lambda k:float(cf.find(k).text);c=np.array([g('X'),g('Y'),g('Z')]);r=np.array([[g(f'R{a}{b}') for b in range(3)] for a in range(3)]);z=[min(float(q.text),2048)/2 for q in P(i,'size')]  # Studio cuts parts to 2048 studs
    if nm=='Road': RD.append((c,r,z));continue
    if i.get('class')=='WedgePart':  # upright side at +Z, slope faces -Z
        sx=1 if r[1][0]>0 else -1;q=[(sx*z[0],-z[1],-z[2]),(sx*z[0],-z[1],z[2]),(sx*z[0],z[1],z[2])]
    else: q=[(a*z[0],z[1],b*z[2]) for a,b in((1,1),(1,-1),(-1,-1),(-1,1))]
    q=np.array([c+r@np.array(v) for v in q]);n=np.cross(q[1]-q[0],q[2]-q[0]);n=n/np.linalg.norm(n);n=n if n[1]>0 else -n
    if n[1]<.05: continue
    TP.append((q[0],n,nm));TT.append(Polygon(q[:,[0,2]]))
LT=shapely.STRtree(TT)
def surface(x,z,top=1e9):
    # highest ground or deck below top: (height, normal, name)
    o=None
    for k in LT.query(Point(x,z),predicate='intersects'):
        p,n,nm=TP[k];y=p[1]-(n[0]*(x-p[0])+n[2]*(z-p[2]))/n[1]
        if y<=top and (o is None or y>o[0]): o=(y,n,nm)
    return o
fig,ax=plt.subplots(figsize=(15,9));PIC=[];B=[];BN=[];WB=[];DV=[];BARS={'Bump bar':[],'Bump block':[]};bad=0;spawn=None
from matplotlib.patches import Polygon as MP
for i in root.iter('Item'):
    if i.get('class') not in('Part','SpawnLocation'):continue
    cf=P(i,'CFrame');g=lambda k:float(cf.find(k).text);sz=[float(c.text) for c in P(i,'size')]
    r=[[g(f'R{a}{b}') for b in range(3)] for a in range(3)]
    det=sum(r[0][k]*(r[1][(k+1)%3]*r[2][(k+2)%3]-r[1][(k+2)%3]*r[2][(k+1)%3]) for k in range(3));bad+=abs(det-1)>1e-3 or max(sz)>2048 or min(sz)<.03
    nm=P(i,'Name').text;c=int(P(i,'Color3uint8').text);col='#%06x'%(c&0xffffff)
    if nm=='Road barrier': WB.append((g('X'),g('Y'),g('Z'),math.atan2(r[0][2],r[0][0]),*sz))  # the traffic reads these rows from the map
    if nm=='Joint':PIC.append((plt.Circle((g('X'),g('Z')),sz[1]/2),col));continue
    q=[(g('X')+r[0][0]*a*sz[0]/2+r[0][2]*b*sz[2]/2,g('Z')+r[2][0]*a*sz[0]/2+r[2][2]*b*sz[2]/2) for a,b in((1,1),(1,-1),(-1,-1),(-1,1))]
    up=abs(r[1][0])>.9;tall=sz[0] if up else sz[1]
    if up: q=list(Point(g('X'),g('Z')).buffer(sz[1]/2,quad_segs=4).exterior.coords)
    if nm in("Bump bar","Bump block"): BARS[nm].append((g("X"),g("Z")))
    if nm not in('Ground','Bridge'):PIC.append((MP(q),col))
    if P(i,'CanCollide').text=='true' and nm not in('Ground','Start','Bridge','Speed bump') and g('Y')-tall/2<12+(surface(g('X'),g('Z')) or (0,))[0]:  # higher things pass over the rider
        B.append(Polygon(q));BN.append(nm);DV+=[Polygon(q)] if nm=='Divider' else []
# the merged map keeps small parts in lists that Scenery.client.lua draws near the player: the blocks and bars before speed bumps are white there too
WHITE_L=set();SC=[P(i,'Source').text for i in root.iter('Item') if i.get('class')=='ModuleScript' and P(i,'Name').text=='Scenery' and i.getparent().get('class')=='ReplicatedStorage']
if SC:
    WHITE_L={str(k+1) for k,c in enumerate(re.findall(r'\{ "\w", (\d+),',SC[0])) if int(c)==0xf4f4f0}
    for i in root.iter('Item'):
        if i.get('class')=='ModuleScript' and re.fullmatch(r'Part\d+',P(i,'Name').text):
            for l in P(i,'Source').text.split('\n'):
                v=l.split()
                # blocks are 3 m long and .8 m wide, bars .6 m wide across a lane; the stripes on the bump itself are thinner than both
                if v and v[0] in WHITE_L and abs(float(v[5])-.012/.28)<.006: BARS['Bump block' if abs(float(v[6])-.8/.28)<.02 else 'Bump bar'].append((float(v[1]),float(v[3])))
print('bad parts',bad,'solid',len(B));assert not bad,'parts of a size or rotation that Studio changes';T=shapely.STRtree(B)
src={P(i,'Name').text:P(i,'Source').text for i in root.iter('Item') if i.get('class').endswith('Script')}
import ctypes,gc;i=cf=g=refs=None;del root;gc.collect()  # the file itself takes gigabytes: give them back before the ride
if sys.platform=='linux': ctypes.CDLL(None).malloc_trim(0)
L=lupa.LuaRuntime(unpack_returned_tuples=True)
def ray(x,z,top):
    q=surface(x,z,top) or surface(x+.05,z+.03,top) or surface(x-.05,z-.03,top);return (float(q[0]),*map(float,q[1])) if q else None
L.globals().RAY=ray;L.globals().ACROSS=lambda x,z,dx,dz:any(BN[k] in ('Divider','Road barrier') for k in T.query(LineString([(x,z),(x+dx,z+dz)]),predicate='intersects'));L.execute(r'''
math.clamp=function(x,a,b) return math.max(a,math.min(b,x)) end; unpack=table.unpack
local V={};V.__index=function(v,k) if k=="Unit" then local m=math.sqrt(v.X^2+v.Y^2+v.Z^2);return v/m end if k=="Magnitude" then return math.sqrt(v.X^2+v.Y^2+v.Z^2) end return V[k] end
Vector3={new=function(x,y,z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0},V) end}
V.__sub=function(a,b)return Vector3.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end; V.__add=function(a,b)return Vector3.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end; V.__mul=function(a,s)return Vector3.new(a.X*s,a.Y*s,a.Z*s)end; V.__div=function(a,s)return a*(1/s)end
function V.Dot(a,b)return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
local C={} -- upright frames only: position + yaw
C.__index=function(c,k) if k=="LookVector" then return Vector3.new(-math.sin(c.yaw),0,-math.cos(c.yaw)) elseif k=="Rotation" then return CFrame.Angles(0,c.yaw,0) elseif k=="Position" then return c.p end return C[k] end
function C:Lerp(b,t) return t<.5 and self or b end;function C:Inverse() return CFrame.Angles(0,-self.yaw,0)*CFrame.new(-self.p.X,-self.p.Y,-self.p.Z) end;function C:PointToWorldSpace(v) return (self*CFrame.new(v.X,v.Y,v.Z)).p end;function C:PointToObjectSpace(v) return self:Inverse():PointToWorldSpace(v) end
C.__mul=function(a,b) local s,c=math.sin(a.yaw),math.cos(a.yaw);return setmetatable({p=a.p+Vector3.new(b.p.X*c+b.p.Z*s,b.p.Y,-b.p.X*s+b.p.Z*c),yaw=a.yaw+b.yaw,roll=b.roll},C) end
CFrame={new=function(x,y,z) return setmetatable({p=Vector3.new(x,y,z),yaw=0,roll=0},C) end,Angles=function(x,y,z) return setmetatable({p=Vector3.new(),yaw=y,roll=z},C) end,
 lookAt=function(a,b) local d=b+a*-1 return setmetatable({p=a,yaw=math.atan(-d.X,-d.Z),roll=0},C) end}
math.atan2=math.atan
Font={new=function(f,w) return {Family=f,Weight=w} end,fromEnum=function(f) return {Family=f} end};Color3={new=function(r,g,b) return {R=r,G=g,B=b} end,fromRGB=function(r,g,b) return {R=r/255,G=g/255,B=b/255} end};NumberRange={new=function(...)return{...}end};NumberSequence=NumberRange;ColorSequence=NumberRange;UDim2={new=function(...)return{...}end};UDim=UDim2;Vector2={new=function(x,y)return{X=x,Y=y}end};PhysicalProperties=UDim2
Enum=setmetatable({},{__index=function(_,k)return setmetatable({},{__index=function(_,j)return k.."."..j end})end})
function signal() local s={h={}} function s:Connect(f) s.h[#s.h+1]=f return {Disconnect=function() for i,g in ipairs(s.h) do if g==f then table.remove(s.h,i) break end end end} end function s:fire(...) for _,f in ipairs(s.h) do f(...) end end return s end
local M={};local I={};I.__index=function(o,k) if (k=="AssemblyLinearVelocity" or k=="AssemblyAngularVelocity") and o._p and o._p[k]==nil then return Vector3.new() end if k=="AssemblyMass" and o._p[k]==nil then return 20 end
 if M[k] then return M[k] end
 local s=rawget(o,"_s"); if k=="Activated" or k=="MouseEnter" or k=="MouseLeave" or k=="Triggered" or k=="InputChanged" or k=="Seated" or k=="InputBegan" or k=="InputEnded" or k=="WindowFocusReleased" or k=="OnClientEvent" or k=="Heartbeat" or k=="PreRender" or k=="PreSimulation" or k=="PlayerAdded" or k=="PlayerRemoving" or k=="CharacterAdded" or k=="OnServerEvent" then s[k]=s[k] or signal() return s[k] end
 if o._p[k]~=nil then return o._p[k] end
 if k=="Position" and o._p.CFrame then return o._p.CFrame.p end
 for _,c in ipairs(o._c) do if c._p.Name==k then return c end end end
I.__newindex=function(o,k,v) o._p[k]=v; if k=="Parent" and v then table.insert(v._c,o) end end
function Obj(n,cls,p) local o=setmetatable({_p=p or {},_c={},_s={}},I);o._p.Name=n;o._p.ClassName=cls return o end
Instance={new=function(c) local o=Obj(c,c) o._p.AbsoluteSize={X=0,Y=0} o._p.AbsolutePosition={X=0,Y=0} return o end}
function M:WaitForChild(n) return assert(self[n],"no child "..n) end
function M:FindFirstChild(n) return self[n] end
function M:IsA(c) return self.ClassName==c end
function M:GetPropertyChangedSignal(n) self._s[n]=self._s[n] or signal() return self._s[n] end
function M:RequestStreamAroundAsync() end;function M:HasAppearanceLoaded() return true end;function M:GetAppliedDescription() return {BodyTypeScale=0,ProportionScale=0,Torso=0,LeftArm=0,RightArm=0,LeftLeg=0,RightLeg=0} end
function M:GetAttribute(k) return self._p["attr_"..k] end
function M:SetAttribute(k,v) self._p["attr_"..k]=v self:GetPropertyChangedSignal("attr_"..k):fire() end
function M:GetAttributeChangedSignal(k) return self:GetPropertyChangedSignal("attr_"..k) end
function M:PivotTo(cf) if self.PrimaryPart then self.PrimaryPart.CFrame=cf self.PrimaryPart.Position=cf.p end end
function M:GetChildren() return {table.unpack(self._c)} end
function M:GetDescendants() return {} end;function M:SetStateEnabled() end;function M:ChangeState() end;function M:Emit() end
function M:RegisterCollisionGroup() end;function M:CollisionGroupSetCollidable() end
function M:SetNetworkOwner(p) owner=p end
function M:GetPlayers() return self._c end
function M:GetPlayerFromCharacter(c) return player end
function M:FindFirstChildOfClass(n) for _,c in ipairs(self._c) do if c._p.ClassName==n then return c end end end
function M:FireAllClients(...) self.OnClientEvent:fire(...) end
function M:PreloadAsync(list,f) if f then for _,o in ipairs(list) do f(o.SoundId,"AssetFetchStatus.Success") end end end
function M:Play() self._p.IsPlaying=true;self._p.PlaybackLoudness=self._p.PlaybackLoudness or 0 end
function M:Stop() self._p.IsPlaying=false end
function M:Destroy() local p=self.Parent; if p then for i,c in ipairs(p._c) do if c==self then table.remove(p._c,i) break end end end self._p.Parent=nil end
function M:Clone() local o=Obj(self._p.Name,self._p.ClassName) for k,v in pairs(self._p) do if k~="Parent" then o._p[k]=v end end for _,c in ipairs(self._c) do c:Clone().Parent=o end return o end
function M:FireServer(...) self.OnServerEvent:fire(player,...) end
function M:Raycast(from,dir) if dir.Y==0 then return ACROSS(from.X,from.Z,dir.X,dir.Z) and {} or nil end if not GROUND then return nil end local y,nx,ny,nz=RAY(from.X,from.Z,from.Y) if not y or y<from.Y+dir.Y then return nil end return {Position=Vector3.new(from.X,y,from.Z),Normal=Vector3.new(nx,ny,nz)} end
RaycastParams={new=function() return {} end}
function M:Sit(h) self.Occupant=h; self:GetPropertyChangedSignal("Occupant"):fire(); h.Seated:fire(true,nil); h.SeatPart=self; h:GetPropertyChangedSignal("SeatPart"):fire() end -- as when the bike loads late: seated first, seat after
function M:BulkMoveTo(ps,cs) for i,p in ipairs(ps) do p.CFrame=cs[i] end end
os.clock=function() return NOW end; NOW=0;warn=print
WAITS=0;GROUND=nil;task={wait=function() WAITS=WAITS+1; if WAITS==50 then anchoredWithoutGround=workspace["ran_Motor"].Root.Anchored; GROUND=Obj("Ground");GROUND.Parent=workspace end end,spawn=function(f,...) f(...) end,delay=function(n,f,...) local a=table.pack(...);LATER[#LATER+1]={NOW+n,function() f(table.unpack(a,1,a.n)) end} end};LATER={}
S={};game={GetService=function(_,n) S[n]=S[n] or Obj(n,n) return S[n] end};game:GetService("RunService").IsStudio=function() return true end;rawset(Enum,"RenderPriority",{Camera={Value=200},Last={Value=2000}});S.RunService.BindToRenderStep=function() end;workspace=Obj("workspace");Obj("Terrain").Parent=workspace
Obj("RouteData").Parent=game:GetService("ReplicatedStorage");workspace.CurrentCamera=Obj("Camera","Camera",{ViewportSize=Vector2.new(844,390)})
player=Obj("ran","Player",{UserId=5,DisplayName="ran"});Obj("PlayerGui").Parent=player;char=Obj("ran","Model");hum=Obj("Humanoid","Humanoid",{Health=100});hum.Parent=char;HRP=Obj("HumanoidRootPart");HRP.CFrame=CFrame.new(0,0,0);HRP.Parent=char;char.Parent=workspace;player.Character=char;player.Parent=game:GetService("Players");S.Players._p.LocalPlayer=player
''')
import os;sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)));import mock_net;L.execute(mock_net.LUA)
src['MainMenu']='return {loading=function() end,start=function() return false end,isOpen=function() return false end}'  # without the main menu the card asks, as these tests expect
L.globals().WB=L.table_from([L.table_from(b) for b in WB]);L.execute('Obj("Landmarks").Parent=workspace;for _,b in ipairs(WB) do local o=Obj("Road barrier","Part");o.CFrame=CFrame.new(b[1],b[2],b[3])*CFrame.Angles(0,b[4],0);o.Size=Vector3.new(b[5],b[6],b[7]);o.Parent=workspace.Landmarks end')
L.globals().SRC=L.table_from(src);L.globals().SEED=int(sys.argv[3]) if len(sys.argv)>3 else 1
L.execute('''script={WaitForChild=function(_,k) return k end}
require=function(m) return assert(load(assert(SRC[m],"no module"),m))() end
local D=require("RouteData");local ready={RouteData=D};require=function(m) local n=type(m)=="string" and m or m.Name if not ready[n] then ready[n]=assert(load(assert(SRC[n],"no module "..tostring(n)),n))() end return ready[n] end;ROUTE=D
game:GetService("TextService").GetTextSize=function(_,t,size,_,room) local n=0 for l in (t.."\\n"):gmatch("(.-)\\n") do n=n+math.max(1,math.ceil(#l*7/room.X)) end return {Y=n*size} end
-- no buses here, this is the ride by motorbike; check_drive.py and check_two.py have them
for n in pairs(SRC) do if n~="RouteData" and n~="BusData" and not S.ReplicatedStorage[n] then Obj(n).Parent=S.ReplicatedStorage end end
assert(load(SRC.BikeServer,"server"))();assert(load(SRC.BikeClient,"client"))()
math.randomseed(SEED)
-- vehicles: those of the server, which every player sees; drawn: how this player's side draws them
do local src=SRC.TrafficServer:gsub("local vehicles = {}","vehicles = {}",1):gsub("local REACH = ","REACH = ",1) assert(load(src,"traffic server"))() end
do local src=SRC.Traffic:gsub("local vehicles = {}","local vehicles = {} drawn = vehicles",1) assert(load(src,"traffic"))() end
function snap() local o={} for i,v in ipairs(vehicles) do if v.active and v.x then o[#o+1]={i,v.kind,v.manner,v.x,v.z,v.speed,v.s,v.dir,v.index,v.side,v.stuck,(v.runsRed or v.sneaks or v.manner=='cutting') and 1 or 0} end end return o end
assert(anchoredWithoutGround,"bike let go before the ground was there")
function grab() B=workspace["ran_Motor"];R=B.Root;SEAT=hum.SeatPart;assert(owner==player and not R.Anchored and SEAT.Parent==B) end
grab();R.Position=R.CFrame.p;HRP.Position=R.Position;R.AssemblyMass=20;R.AssemblyLinearVelocity=Vector3.new()
function step(dt,th,st) NOW=NOW+dt;for i=#LATER,1,-1 do if LATER[i][1]<=NOW then table.remove(LATER,i)[2]() end end;SEAT.ThrottleFloat=th;SEAT.SteerFloat=st;local new=hum.SeatPart;if new and not new.ThrottleFloat then new.ThrottleFloat=0;new.SteerFloat=0 end;S.RunService.Heartbeat:fire(dt) local v=R.Velocity.VectorVelocity; return v.X,v.Z,R.Upright.CFrame.yaw end
function moved(x,z,vx,vz,y,h) h=(h or RAY(x,z,R.Position.Y+7) or R.Position.Y-1.7)+1.7 R.Position=Vector3.new(x,h,z);HRP.Position=R.Position;R.AssemblyLinearVelocity=Vector3.new(vx,0,vz) HRP.AssemblyLinearVelocity=R.AssemblyLinearVelocity R.CFrame=CFrame.new(x,h,z)*CFrame.Angles(0,y,0) end
HUD=require({Name="Hud"});function row(t) for _,r in ipairs(HUD.rows) do if r.button.Text:find(t,1,true) then return r.button end end end
CHIP=player.PlayerGui.Hud.Status.Bike;function status() return CHIP.TextLabel.Text end''')
G=L.globals();pt=[(p.x,p.z) for p in G.ROUTE.Points.values()];ry=[p.y for p in G.ROUTE.Points.values()];al=np.r_[0,np.cumsum([math.dist(a,b) for a,b in zip(pt,pt[1:])])];road_y=lambda s:float(np.interp(s,al,ry));rl=LineString(pt)
ride=next((int(q[4:]) for q in sys.argv if re.fullmatch(r'ride\d',q)),1)
if ride>1:  # one of the other rides, picked with the button
    L.execute('SEATED=hum.SeatPart;PICK=row(ROUTE.Rides[%d].name)'%(ride-1))
    L.execute('NOW=NOW+5;PICK.Activated:fire()')
    L.execute('grab();R.Position=R.CFrame.p;HRP.Position=R.Position;R.AssemblyMass=20;R.AssemblyLinearVelocity=Vector3.new()')
    q_=list(G.ROUTE.Rides.values())[ride-2].points.values();q_=[(p.x,p.z,p.y) for p in q_];pt=[p[:2] for p in q_];rl=LineString(pt);ry=[p[2] for p in q_];al=np.r_[0,np.cumsum([math.dist(a,b) for a,b in zip(pt,pt[1:])])]
    print('picked',G.PICK.Text,'bike',round(math.dist(pt[0],(G.R.Position.X,G.R.Position.Z)),1),'studs from its start')
FULL=rl
# the choice of motorbike: both can be picked while seated, and what drives the bike stays the same
L.execute("""local B2=require({Name="Bikes"});local card=player.PlayerGui.BikePicker["Pick a bike"];assert(card.Visible,"no card at the start");local seen={}
for _,id in ipairs({B2.Order[2],B2.Order[1]}) do
 local n=0 for _,t in ipairs(card.Vehicles._c) do if t.ClassName=="TextButton" then n=n+1 if B2.Order[n]==id then t.Activated:fire() end end end
 assert(player:GetAttribute("Bike")==id,"not picked");local looks,count=nil,0 for _,c in ipairs(B._c) do if c.Name=="Looks" then looks=c;count=count+1 end end
 assert(count==1 and #looks._c==#require({Name="VehicleModels"})[id].Parts and B.Root==R and hum.SeatPart==SEAT and not card.Visible);seen[#seen+1]=B2.name(id).." "..#looks._c.." parts"
end BIKES=table.concat(seen,", ")
local key={KeyCode=Enum.KeyCode.H};
local held=S.SoundService.Horn
S.UserInputService.InputBegan:fire(key,false);assert(player:GetAttribute("Horn")==true and held.IsPlaying and held.SoundId,"no horn")
NOW=NOW+2;assert(held.IsPlaying,"a held horn goes quiet");S.UserInputService.InputEnded:fire(key);assert(player:GetAttribute("Horn")==false and not held.IsPlaying,"the horn stays on")
local plays=0;for i=1,10 do S.UserInputService.InputBegan:fire(key,false);if held.IsPlaying then plays=plays+1 end;NOW=NOW+0.1;S.UserInputService.InputEnded:fire(key);assert(not held.IsPlaying) end;assert(plays==10,"taps get lost")
local U,gui=S.UserInputService,player.PlayerGui;U.TouchEnabled=true -- the open menu ends above the jump button, also after the screen changes
local touch=Obj("TouchGui");touch.Parent=gui;local jump=Obj("JumpButton","ImageButton",{AbsoluteSize={X=70,Y=70}});jump.Parent=touch
local M={KeyCode=Enum.KeyCode.P};gui.Hud.Menu.AbsolutePosition={X=0,Y=-50}
for _,h in ipairs({{375,227},{338,190},{810,542}}) do gui.ScreenSize.Screen.AbsoluteSize={X=900,Y=h[1]-58};jump.AbsolutePosition={X=0,Y=h[2]}
U.InputBegan:fire(M,false);local high=gui.Hud.Panel.Size[4];assert(-6+high<=h[2]-8 and high>=94,"the menu covers the jump button")
local G2,n=gui.Hud,0 for _,r in ipairs(HUD.rows) do if r.button.Visible then n=n+1 end end;assert(G2.More.Visible==(high<n*36),"no sign that the menu goes on")
if G2.More.Visible then for i=1,20 do G2.More.Activated:fire() end;assert(not G2.More.Visible and G2.Panel.CanvasPosition.Y==n*36-high,"the menu does not scroll to its end") end;MENU=(MENU or "")..h[1]..":"..high.." ";U.InputBegan:fire(M,false) end
-- the credits: open from the menu, name every source, fit on the screen, close again
local C=gui.CreditsCard.Credits;assert(not C.Visible,"credits open at the start")
for _,z in ipairs({{705,338},{390,844},{1180,820}}) do local s=gui.ScreenSize.Screen;s.AbsoluteSize={X=z[1],Y=z[2]};s:GetPropertyChangedSignal("AbsoluteSize"):fire();row("Credits").Activated:fire()
 assert(C.Visible and C.Size[2]<=z[1]-24 and C.Size[4]<=z[2]-24 and C.Size[2]>=300,"the credits do not fit");CREDITS=(CREDITS or "")..z[1].."x"..z[2]..":"..C.Size[2].."x"..C.Size[4].." "
 for _,b in ipairs(C._c) do if b.ClassName=="TextButton" then b.Activated:fire() end end;assert(not C.Visible,"credits do not close") end
for _,w in ipairs({"OpenStreetMap contributors","ODbL","Overture","Open Buildings","CC BY 4.0","Copernicus","KartaView","CC BY-SA 4.0","168railway"}) do assert(C.Text.TextLabel.Text:find(w,1,true),"credits miss "..w) end
U.TouchEnabled=nil;touch:Destroy()
S.ReplicatedStorage.BikeEvent:FireServer("choose bike","nonsense");assert(player:GetAttribute("Bike")==B2.Order[1])""");print('motorbikes:',G.BIKES,'| menu height by screen height:',G.MENU)
L.execute('step(1/20,1,0)');L.execute("""for i=1,40 do step(1/20,1,0) end local b=CHIP.Frame.TextButton;assert(b.Visible,"no way back while stuck")
S.UserInputService.InputBegan:fire({KeyCode=Enum.KeyCode.R},false);step(1/20,0,0);assert(not b.Visible,"the button stays after R")""");print('status box height',L.eval('CHIP.TextLabel.Size[4]'),'for',repr(G.status()));assert L.eval('CHIP.TextLabel.Size[4]')>=12+13*len(G.status().split(chr(10)))
if 'shortcut' in sys.argv:  # ride from 200 m before the shortcut, through it, and on along the route
    c=[(p.x,p.z) for p in G.ROUTE.Shortcuts[1].values()];a0,a1=rl.project(Point(c[0])),rl.project(Point(c[-1]));cut_=shapely.ops.substring
    full=rl;rl=LineString(list(cut_(rl,a0-715,a0).coords)[:-1]+c+list(cut_(rl,a1,a1+1400).coords)[1:]);FROM=1;TO=rl.length-60
x,z=G.R.Position.X,G.R.Position.Z
if FROM:
    p0,p1=rl.interpolate(FROM),rl.interpolate(FROM+10);x,z=p0.x,p0.y;G.moved(x,z,0,0,math.atan2(-(p1.x-x),-(p1.y-z)),road_y(FULL.project(p0)));L.execute('S.UserInputService.InputBegan:fire({KeyCode=Enum.KeyCode.R},false)')
    x,z=G.R.CFrame.p.X,G.R.CFrame.p.Z;G.moved(x,z,0,0,G.R.CFrame.yaw)
track=[(x,z)];yaw=G.R.CFrame.yaw;v=0;t=0;hits=touch=0;ys=[];offroad=0
from collections import Counter,defaultdict
# how fast the rider takes the road, every 6 studs: at most 4 m/s2 sideways, as the motorbike turns wider the faster it goes
_h=lambda s_:(lambda a,b:math.atan2(b.y-a.y,b.x-a.x))(rl.interpolate(s_),rl.interpolate(s_+4))
BEND=[math.sqrt(4/.28*24/max(abs((_h(k_*6+12)-_h(k_*6-12)+math.pi)%(2*math.pi)-math.pi),.02)) if k_>2 else 1e3 for k_ in range(int(rl.length/6))]
snaps=0;where=[];inwhere=Counter();kinds=Counter();sp=defaultdict(list);inb=over=0;maxstuck=0;prev={};red=Counter();cars=[];waited=0
LG=[(i,st.s,st) for i,p in G.ROUTE.Paths.items() for st in p.stops.values()];STEP=1/20;n=0;over_={};shown=lambda q:(G.NOW-q.start)%q.cycle
import time;T0=time.time()
# speed bumps by path, and how fast everyone goes over them
BP=defaultdict(list);over_bump=defaultdict(list)
for i,s_,k in [tuple(q.values()) for q in L.execute('local o={} for i,p in ipairs(require({Name="Roads"}).paths) do for _,b in ipairs(p.bumps or {}) do o[#o+1]={i,b.s,b.kind} end end return o').values()]: BP[i].append((s_,k))
RIDE_B=[(b.x,b.z,b.kind) for b in (G.ROUTE.Bumps.values() if G.ROUTE.Bumps else ())];mine={}  # the rider over each bump: fastest before it, slowest on it, the most the nose goes up
# white marks: every bump needs blocks right before it, and bars further ahead where the road is 6.5 m wide or more
wide=[b for b in (G.ROUTE.Bumps.values() if G.ROUTE.Bumps else ()) if b.kind!='rumble'];near=lambda b,n,d:sum(math.hypot(x-b.x,z-b.z)<d/.28 for x,z in BARS[n])
bare=[b for b in wide if not near(b,'Bump block',5)];counts=[(near(b,'Bump bar',53),b) for b in wide if b.half*2*.28>=6.5]
print('bumps',len(wide),'without white blocks',len(bare),'| on wide roads',len(counts),'bars within 53 m: how many bumps have that many',sorted(Counter(n for n,_ in counts).items()),'fewer than 3 at (x, z):',[(round(b.x),round(b.z),n) for n,b in counts if n<3][:12])
assert not bare,'speed bumps without white marks'
SIDE=float(os.environ.get('SIDE',1.96))/.28
# On a narrowed road the 1.96 m left offset can fall past the edge. Keep the rider inside the half-width of the
# carriageway it is on, with 1.0 m to the kerb, so the rider stays on the road even where it drifts wide of the line it aims for, through the stretch and its tapers.
NARROW_SEGS=[]
for path in G.ROUTE.Paths.values():
    pts=list(path.points.values())
    for a_,b_ in zip(pts,pts[1:]):
        if min(a_.hw,b_.hw) < SIDE*.28+0.45:
            NARROW_SEGS.append((a_.x,a_.z,b_.x,b_.z,a_.hw,b_.hw))
def lane_side(px,pz):
    best=None
    for x1,z1,x2,z2,h1,h2 in NARROW_SEGS:
        dx,dz=x2-x1,z2-z1; L2=dx*dx+dz*dz or 1.0
        u=max(0.0,min(1.0,((px-x1)*dx+(pz-z1)*dz)/L2))
        d=math.hypot(px-(x1+dx*u), pz-(z1+dz*u))
        hw=h1+(h2-h1)*u
        if d <= (hw+3.0)/.28 and (best is None or d<best[0]): best=(d,hw)
    if best is None: return SIDE
    return min(SIDE, max(0.0, best[1]-1.0)/.28)
WALK_AT=L.eval('function(x,z,y) return require({Name="Sidewalks"}).at(x,z,y) end');on_walk=defaultdict(list)
while t<1500 and time.time()-T0<240:
    # rides 1.9 m left of the middle (SIDE=metres in the environment: somewhere else, such as on the sidewalk) and only brakes for what is in front
    s=rl.project(Point(x,z));a=rl.interpolate(s+8+v*.35);b0=rl.interpolate(s+12+v*.35);h=math.hypot(b0.x-a.x,b0.y-a.y) or 1
    ahead_=rl.interpolate(s+30+v*.6);side_=min(lane_side(x,z),lane_side(ahead_.x,ahead_.y));ax_,az_=a.x+(b0.y-a.y)/h*side_,a.y-(b0.x-a.x)/h*side_
    want=math.atan2(-(ax_-x),-(az_-z));e=(want-yaw+math.pi)%(2*math.pi)-math.pi
    lx,lz=-math.sin(yaw),-math.cos(yaw);gap=1e9
    for i,k,m,cx,cz,*_ in cars:
        f_=(cx-x)*lx+(cz-z)*lz;q=abs((cz-z)*lx-(cx-x)*lz)
        if 0<f_<200 and q<(5 if k=='Car' else 3):gap=min(gap,f_-(12 if k=='Car' else 8))
    st=max(-1,min(1,-e*3));lim=math.sqrt(2*30*max(gap,0)) if gap<1e8 else 1e9
    # slows down in time for the bends ahead
    for k_ in range(int(s/6),min(int((s+v*v/40+30)/6),len(BEND))): lim=min(lim,math.sqrt(BEND[k_]**2+40*max(k_*6-s-6,0)))
    th=-1 if v>lim else (1 if (abs(e)<.5 or v<15) and v<lim-3 else 0)
    if v<2 and th<=0:th=0;waited+=STEP
    vx,vz,yaw=G.step(STEP,th,st);v=math.hypot(vx,vz);nx,nz=x+vx*STEP,z+vz*STEP
    if len(T.query(Point(nx,nz).buffer(1.1),predicate='intersects')):hits+=1;where.append((BN[T.query(Point(nx,nz).buffer(1.1),predicate='intersects')[0]],round(rl.project(Point(nx,nz))*.28/1000,2),round(rl.distance(Point(nx,nz))*.28,1)))
    x,z=nx,nz;G.moved(x,z,vx,vz,yaw);ys.append(G.R.Position.Y-1.7)
    for bx,bz,bk in RIDE_B:
        d=math.hypot(bx-x,bz-z)
        if d<40: q=mine.setdefault((bk,round(bx),round(bz)),[0,1e9]);q[0]=max(q[0],v);q[1]=min(q[1],v) if d<9 else q[1]
    track.append((x,z));t+=STEP;n+=1;on_walk[WALK_AT(x,z,G.R.Position.Y) or 'road'].append(v*3.6*.28)
    cars=[tuple(c.values()) for c in G.snap().values()]
    touch+=any(math.hypot(c[3]-x,c[4]-z)<2.5 for c in cars)
    for c in cars:
        i,k,m,cx,cz,spd,cs,d_,idx,side,stuck,rr=c
        if i in prev and prev[i][1]==idx and abs(cs-prev[i][0])<30:
            for bs,bk in BP.get(idx,()):
                if min(cs,prev[i][0])<=bs<max(cs,prev[i][0]): over_bump[bk,k].append(spd*3.6*.28)
        if i in prev and prev[i][1]==idx and 0<abs(cs-prev[i][0])<30 and d_==1:
            for pi,ss,ph in LG:
                if pi==idx and prev[i][0]+(7.5 if k=='Car' else 3.4)<=ss<cs+(7.5 if k=='Car' else 3.4):
                    over_[i]=(pi,ss,shown(ph)>ph.green+3.2,ph)
        # many wait up to 5 m past the line, which is meant to be so: only who is really on the crossing has gone through
        if i in over_ and (over_[i][0]!=idx or cs>over_[i][1]+25):
            if over_[i][0]==idx: red['red-runner' if rr else 'normal','red' if over_[i][2] and shown(over_[i][3])>over_[i][3].green+3.2 else 'go']+=1
            del over_[i]
        prev[i]=(cs,idx)
    if n%20==0:
        snaps+=1
        for c in cars:
            kinds[c[1],c[2]]+=1;sp[c[1]].append(c[5]*3.6*.28);maxstuck=max(maxstuck,c[10])
            for b in T.query(Point(c[3],c[4]).buffer(1),predicate='intersects')[:1]: inb+=1;inwhere[BN[b],c[1],c[2],round(rl.project(Point(c[3],c[4]))*.28/1000,1)]+=1
        for i in range(len(cars)):
            for j in range(i):
                p,q=cars[i],cars[j]
                if p[8]==q[8] and p[7]==q[7] and abs(p[9]-q[9])<.6 and abs(p[6]-q[6])<(13 if 'Car' in(p[1],q[1]) else 6):over+=1
    if 'reached' in G.status() or rl.project(Point(x,z))>TO:break
if waited>300 or any(c[10]>60 for c in cars): print('jam near the rider (kind, manner, m ahead, m right, dir, path, side, stuck s):',sorted([(c[1],c[2],round(((c[3]-x)*lx+(c[4]-z)*lz)*.28,1),round(((c[4]-z)*lx-(c[3]-x)*lz)*.28,1),c[7],c[8],round(c[9],1),round(c[10])) for c in cars],key=lambda c:abs(c[2]))[:4])
if mine: print('the rider at bumps, km/h (kind, fastest near it, slowest on it):',[(k[0],round(a*.28*3.6),round(b*.28*3.6)) for k,(a,b) in mine.items() if b<1e8])
print('the rider on the road and on hard and easy sidewalks: seconds, average and fastest km/h',{k:(round(len(q)*STEP),round(sum(q)/len(q)),round(max(q))) for k,q in on_walk.items()})
if BP: print('speed bumps on',len(BP),'paths; km/h over them:',{q:(len(w),round(sum(w)/len(w)),round(max(w))) for q,w in over_bump.items()})
assert all(max(w)<(18 if q[1]=='Car' else 24) for q,w in over_bump.items() if q[0]=='bump'),'too fast over a speed bump'
reachedkm=rl.project(Point(x,z))*.28/1000
print(f'at {reachedkm:.2f} km, ride {t:.0f}s (standing {waited:.0f}s), building/gate hits {hits} {where[:3] or ""}, frames touching traffic {touch}, HUD:',G.status().replace(chr(10),' '))
d_=np.diff(ys);st_=np.hypot(*np.diff(np.array(track),axis=0).T)[-len(d_):];m_=st_>1;gr=d_[m_]/st_[m_]
print('bike height',round(min(ys)),'to',round(max(ys)),'studs, steepest',round(float(abs(gr).max()*100),1),'%, biggest step',round(float(abs(d_).max()),2),'jumps at (x, z, studs):',[(round(track[k+1][0]),round(track[k+1][1]),round(float(d_[k]),1)) for k in np.flatnonzero(abs(d_)>.6)[:8]])
print('per second on the road:',{' '.join(k):round(v/snaps,1) for k,v in kinds.items()},'avg km/h',{k:round(sum(v)/len(v)) for k,v in sp.items()})
print('crossing a stop line:',dict(red),'| vehicles inside solids',inb,dict(inwhere.most_common(5)),'at km | same-lane overlaps',over,'| longest stuck',round(maxstuck),'s | came back from the wrong side',L.eval('(function() local n=0 for _,v in ipairs(vehicles) do n=n+(v.returns or 0) end return n end)()'))
ax.scatter([c[3] for c in cars],[c[4] for c in cars],s=3,color='yellow',zorder=9)
if ride>1: sys.exit()
# speed is dropped on a crash, R puts the bike back on the road
G.moved(x,z,0,0,yaw);vx,vz,_=G.step(1/30,0,0);print('after dead stop speed',round(math.hypot(vx,vz),1))
G.moved(x+60,z+60,0,0,yaw);L.execute('S.UserInputService.InputBegan:fire({KeyCode=Enum.KeyCode.R},false)');p=G.R.CFrame.p;print("reset lands on the nearest road, from the ride",round(rl.distance(Point(p.X,p.Z)),2))
L.execute('''local p=R.CFrame.p;R.AssemblyMass=20;local gy=RAY(p.X,p.Z,p.Y+7);R.Position=Vector3.new(p.X,gy-0.4,p.Z);R.CFrame=CFrame.new(p.X,gy-0.4,p.Z);S.RunService.Heartbeat:fire(1/60);lifted=R.CFrame.p.Y-gy
local old=B;B:Destroy();hum.SeatPart=nil;hum.Seated:fire(false,nil);HRP.Position=p;S.RunService.Heartbeat:fire(1/60);owner=nil;NOW=NOW+5
S.UserInputService.InputBegan:fire({KeyCode=Enum.KeyCode.R},false);assert(not hum.SeatPart,"getting the bike moved the player");S.UserInputService.InputBegan:fire({KeyCode=Enum.KeyCode.R},false);grab();assert(B~=old);R.Position=R.CFrame.p;R.AssemblyMass=20;R.AssemblyLinearVelocity=Vector3.new();step(1/20,1,0);newspeed=R.Velocity.VectorVelocity''')
p=G.R.CFrame.p;print('sunk bike lifted to height',round(G.lifted,1),'| R after losing the bike gives a new one',round(rl.distance(Point(p.X,p.Z)),2),'studs from the road, moves on W:',math.hypot(G.newspeed.X,G.newspeed.Z)>0)
# on foot anywhere: R brings the bike to a road near the player, who stays there, and R next to it gets on
L.execute('''function summon(x,y,z) if B then B:Destroy() end hum.SeatPart=nil;hum.Seated:fire(false,nil);HRP.CFrame=CFrame.new(x,y+3,z);HRP.Position=Vector3.new(x,y+3,z);S.RunService.Heartbeat:fire(1/60);owner=nil;NOW=NOW+5
S.UserInputService.InputBegan:fire({KeyCode=Enum.KeyCode.R},false);B=workspace["ran_Motor"];local p=B.Root.CFrame.p;local stayed=not hum.SeatPart;if stayed then HRP.Position=p;S.UserInputService.InputBegan:fire({KeyCode=Enum.KeyCode.R},false) end;grab();return stayed,p.X,p.Y,p.Z end''')
spots=[('ride end',*[(q.x,q.y,q.z) for q in list(r.values())][-1]) for r in [G.ROUTE.Points]]
spots+=[(n,float(x),float(y),float(z)) for n,x,y,z in re.findall(r'name = "([^"]*)", x = ([-\d.]+), y = ([-\d.]+), z = ([-\d.]+)',src.get('BusData',''))]
spots+=[(n,float(x),float(y),float(z)) for n,x,y,z in re.findall(r'name = "([^"]*)".*?px = ([-\d.]+), py = ([-\d.]+), pz = ([-\d.]+)',src.get('RailData',''))]
got=[(n,bool(o[0]),round(math.dist((o[1],o[3]),(x,z))*.28),round((o[2]-y)*.28,1)) for n,x,y,z in spots for o in [G.summon(x,y,z)]]
if spots: # a road that only Scenery draws, 40 studs from where the player stands
    x,y,z=spots[-1][1:];L.execute('SF=Obj("Scenery");SF.Parent=workspace;local p=Obj("B");p.Size=Vector3.new(200,.18,24);p.Color={R=62/255,G=62/255,B=68/255};p.CFrame=CFrame.new(%f,%f,%f);p.CanCollide=false;p.Parent=SF'%(x,y,z+52))
    o=G.summon(x,y,z);L.execute('SF:Destroy()');print('with a drawn road 40 studs away the bike stands',round(o[3]-z),'studs away');assert o[0] and (len(spots)==1 or 40<=o[3]-z<=64)
print('motorbike fetched on foot at',len(got),'places (place, player stayed, bike m away, m higher):',got);assert all(o[1] and o[2]<=125 for o in got),'fetching the motorbike moves the player or leaves it far away'
# a new body after a reset or a fall comes back where the last one was, riding and on foot; the skip places; the map
L.execute('''function reborn(x,y,z,walk) summon(x,y,z);if walk then hum.SeatPart=nil;hum.Seated:fire(false,nil);HRP.CFrame=CFrame.new(x,y+3,z);HRP.Position=Vector3.new(x,y+3,z) end
R.Position=R.CFrame.p;R.AssemblyMass=20;R.AssemblyLinearVelocity=Vector3.new();NOW=NOW+5;if walk then S.RunService.Heartbeat:fire(1/60) else step(1/60,0,0) end
hum.SeatPart=nil;owner=nil;NOW=NOW+5;player.CharacterAdded:fire(char);grab();R.Position=R.CFrame.p;R.AssemblyMass=20;R.AssemblyLinearVelocity=Vector3.new();step(1/60,0,0);HRP.Position=R.Position;return R.CFrame.p.X,R.CFrame.p.Z end
function skips() local o={} for _,s in ipairs(require({Name="Places"}).sections(ROUTE.Points,ROUTE.Sections or {})) do o[#o+1]={s.name,s.point} end return o end
function mapped() local gui=player.PlayerGui;local s=gui.ScreenSize.Screen;local m=require({Name="RoadMap"}).views;local o={}
for _,z in ipairs({{705,338},{390,786},{1180,820},{1900,980}}) do s.AbsoluteSize={X=z[1],Y=z[2]};s:GetPropertyChangedSignal("AbsoluteSize"):fire()
 for _=1,2 do NOW=NOW+1;S.RunService.Heartbeat:fire(0.2);local c=gui.LargeMap.Large;o[#o+1]={c.Visible and c.Size[2] or gui.RoadMap.Small.Size[2],c.Visible and c.Size[4] or gui.RoadMap.Small.Size[4],c.Visible and m.large.lines or m.small.lines,z[1],z[2]};S.UserInputService.InputBegan:fire({KeyCode=Enum.KeyCode.N},false) end end return o end
function shot(large) local gui=player.PlayerGui;local o={} for _,f in ipairs((large and gui.LargeMap.Large.Area or gui.RoadMap.Small)._c) do if f.Visible~=false and f.Position then
 local c=f.BackgroundColor3;local t=f.TextColor3;o[#o+1]={f.ClassName,f.Position[2],f.Position[4],f.Size[2],f.Size[4],f.Rotation or 0,f.Text or "",f.ClassName=="Frame" and c or t,f.ZIndex or 1} end end return o end''')
q=list(G.ROUTE.Points.values());spot=q[len(q)*2//3]
for walk in(False,True):
    x_,z_=G.reborn(spot.x,spot.y,spot.z,walk);d_=math.dist((x_,z_),(spot.x,spot.z));print('a new body',"after walking" if walk else 'after riding','comes back',round(d_*.28),'m from the last one');assert d_<150
L.execute('''BLINKS="";local E,Q={KeyCode=Enum.KeyCode.X},{KeyCode=Enum.KeyCode.Z};local gui=player.PlayerGui.TurnSignals
local function lamps() local n,sum=0,0 for _,p in ipairs(B.Looks._c) do for _,g in ipairs(p._c) do if g.Name=="Turn signal" then n=n+1;sum=sum+R.CFrame:PointToObjectSpace(p.Position).X;ON=g.Enabled end end end return n,sum end
for _,k in ipairs({{Q,-1,"Left"},{E,1,"Right"}}) do S.UserInputService.InputBegan:fire(k[1],false);step(0.1,0,0);local n,sum=lamps();assert(player:GetAttribute("Signal")==k[2] and n>=2 and sum*k[2]>0 and ON and gui[k[3]].Visible,"no turn signal")
 step(0.4,0,0);lamps();assert(not ON,"does not blink");BLINKS=BLINKS..k[3].." "..n.." lamps " end
S.UserInputService.InputBegan:fire(E,false);step(0.1,0,0);assert(player:GetAttribute("Signal")==0 and lamps()==0 and not gui.Right.Visible,"stays on")
S.UserInputService.InputBegan:fire(Q,false);hum.Seated:fire(false,nil);S.RunService.Heartbeat:fire(0.1);assert(player:GetAttribute("Signal")==0,"stays on after getting off")
S.UserInputService.InputBegan:fire(E,false);assert(player:GetAttribute("Signal")==0,"signals on foot");SEAT:Sit(hum);step(1/60,0,0)''');print('turn signals:',G.BLINKS)
L.execute('''local other=require({Name="Hud"}).status("Test",2,320);summon(R.Position.X,R.Position.Y,R.Position.Z);hum.SeatPart=nil;hum.Seated:fire(false,nil);HRP.Position=R.Position+Vector3.new(90,3,0)
other.show("Next train");S.RunService.Heartbeat:fire(1/60);PARKED=status();assert(PARKED:find("parked %d+ m away") and CHIP.Visible and not CHIP.Frame.Visible,"a station hides where the motorbike is");other.show(nil);S.RunService.Heartbeat:fire(1/60);assert(CHIP.Frame.Visible)
SEAT:Sit(hum);step(1/60,0,0)''');print('at a station:',repr(G.PARKED))
print('skip places:',[(o[1],o[2],round(al[o[2]-1]*.28)) for o in G.skips().values()])
if ride==1:
    sizes=[tuple(o.values()) for o in G.mapped().values()];print('map (width, height, lines, screen):',sizes);assert all(o[2]>0 and o[0]<o[3] and o[1]<o[4] for o in sizes)
# ground that loads late: a hidden floor carries the bike and it slows down, and the floor goes once the ground is back
q=rl.interpolate(rl.length*.4);b_=rl.interpolate(rl.length*.4+5);y_=surface(q.x,q.y,road_y(FULL.project(q))+15)[0];G.moved(q.x,q.y,0,0,math.atan2(-(b_.x-q.x),-(b_.y-q.y)),y_)
L.execute('NOW=NOW+5;for i=1,400 do step(1/20,1,0);local v=R.Velocity.VectorVelocity;R.AssemblyLinearVelocity=v end;FAST=R.Velocity.VectorVelocity.Magnitude;local g=GROUND;GROUND=nil;for i=1,60 do step(1/20,1,0);R.AssemblyLinearVelocity=R.Velocity.VectorVelocity end;FLOORY=workspace["Safety floor"].CFrame.p.Y+1;SLOW=R.Velocity.VectorVelocity.Magnitude;GROUND=g;step(1/20,1,0);AWAYY=workspace["Safety floor"].CFrame.p.Y')
q=Point(G.R.Position.X,G.R.Position.Z);y_=surface(q.x,q.y,road_y(FULL.project(q))+15)[0]  # a hit from a vehicle can have put the bike back a little
print('late ground: floor',round(G.FLOORY-y_,2),'studs above the road, speed',round(G.FAST),'to',round(G.SLOW),', floor gone after:',G.AWAYY<-1000);assert abs(G.FLOORY-y_)<1 and G.SLOW<22 and G.AWAYY<-1000
# riding into traffic at full speed: a wreck that the others queue behind, the player gets a bike back, and it all clears up
L.execute("""local Crash,Mine=require({Name="CrashServer"}),require({Name="Crash"});CRASH="" -- the server's side of a crash and the player's
-- can a motorbike, 1 m wide, get past everything within 20 m of the crash without leaving the road? A flood fill over half metres.
function ROOM(c) local w,p=c.wreck.v,c.path;local T;for i=1,#p.points-1 do if p.along[i+1]>=c.s then T=p.points[i] break end end if not T then return end
 local hw,x0,z0,dx,dz=T.hw,c.x,c.z,w.dx,w.dz;local off=(w.s0side or w.side);local boxes={} -- places as seen from the crash: f ahead, a to the right, in metres
 local function add(x,z,wide,long,fx,fz) local mx,mz=(x-x0)*.28,(z-z0)*.28;boxes[#boxes+1]={mx*dx+mz*dz,mz*dx-mx*dz,wide/2+.45,long/2+.3,math.abs(fx*dx+fz*dz)>.7} end
 for _,o in ipairs(vehicles) do if o.active and o.x then add(o.x,o.z,o.width,o.long,o.dx,o.dz) end end
 if c.ambulance and c.ambulance.x then add(c.ambulance.x,c.ambulance.z,1.75,4.7,dx,dz) end
 local mid=c.side0 or 0;local from,to=-hw+.4-mid,hw-.4-mid;local function free(f,a) for _,b in ipairs(boxes) do local hf,ha=b[4],b[3] if not b[5] then hf,ha=ha,hf end if math.abs(b[1]-f)<hf and math.abs(b[2]-a)<ha then return false end end return true end
 local reach={} local a=from while a<=to do reach[#reach+1]=free(-20,a) a=a+.25 end
 for f=-19.5,20,.5 do local new={} for i=1,#reach do new[i]=free(f,from+(i-1)*.25) and (reach[i] or reach[i-1] or reach[i+1]) or false end for i=2,#new do if new[i-1] and not new[i] and free(f,from+(i-1)*.25) then new[i]=true end end for i=#new-1,1,-1 do if new[i+1] and not new[i] and free(f,from+(i-1)*.25) then new[i]=true end end reach=new end
 local ok=false for _,q in ipairs(reach) do ok=ok or q end;ROOMS=(ROOMS or 0)+1;if ok then ROOMY=(ROOMY or 0)+1;NARROW=0 else NARROW=(NARROW or 0)+1;TIGHT=math.max(TIGHT or 0,NARROW) end end
-- does anyone who drives stand in a thing on the road, 10 cm or more? Counts each vehicle once for each crash
function OVER(seen) for _,q in ipairs(Crash.obstacles) do for _,o in ipairs(vehicles) do if o.active and not o.crash and o.x and o.speed>1/.28 and not seen[o] and math.abs(o.y-q.y)<9 then
 local x,z=q.x-o.x,q.z-o.z;local f,a=math.abs(x*o.dx+z*o.dz)*.28,math.abs(z*o.dx-x*o.dz)*.28;local c=math.abs(q.dx*o.dx+q.dz*o.dz);local n=math.sqrt(math.max(1-c*c,0))
 if f<(o.long+q.long*c+q.width*n)/2-.1 and a<(o.width+q.width*c+q.long*n)/2-.1 then seen[o]=q.what..string.format(" %.1fx%.1f",q.width,q.long).." at "..math.floor(o.speed*.28*3.6).." by "..o.kind.." "..tostring(o.manner)..string.format(" f%.1f a%.1f",f,a) end end end end end
-- pushes cars sideways until one loses control, then watches who crashes into it
local rides,GO=Mine.ride,nil;Mine.ride=function(dt,root,going) return rides(dt,root,GO or going) end -- GO: the way the bike goes, whatever way the client steers
if REACH then JUMP=REACH.jump;REACH.jump=math.huge end -- the crash tests put the player right beside cars, which would be taken away
do local tries,slid=0,nil;local yaw=R.CFrame.yaw
 local home=R.Position
 while tries<150 and not slid do tries=tries+1;Crash.pileups=0
  if Mine.isDown() then for i=1,100 do step(1/20,0,0);if not Mine.isDown() then break end end end
  grab();R.Position=R.Position or R.CFrame.p;R.AssemblyMass=20
  for i=1,tries==1 and 100 or 30 do local vx,vz=step(1/20,1,0);moved(home.X+70*math.cos(yaw),home.Z-70*math.sin(yaw),vx,vz,yaw,home.Y+20) end -- gets up to speed out of reach
  local v,best=nil,0 for _,o in ipairs(vehicles) do if o.active and not o.crash and o.x and o.yaw and o.kind=="Car" and o.speed>best then v,best=o,o.speed end end
  local way=tries%2==0 and 1 or -1;local dx,dz=v.dx*v.dir,v.dz*v.dir;local sx,sz=-dz*way,dx*way;local push,off=20/3.6/.28,v.width/2/.28+5
  local dice=math.random;math.random=function(a,...) if a then return dice(a,...) end return dice()*.3 end -- careful drivers seldom lose control: three times the chance, only during the push
  for i=1,14 do local fast=math.max(R.AssemblyLinearVelocity.Magnitude,push*1.2);local turn=v.yaw-way*math.asin(push/fast);off=off-push/20
   moved(v.x-sx*off,v.z-sz*off,-math.sin(turn)*fast,-math.cos(turn)*fast,turn,v.y+.4);GO=Vector3.new(-math.sin(turn)*fast,0,-math.cos(turn)*fast);step(1/20,1,0);GO=nil;if v.crash or (v.hitAt or 0)>0 and off<v.width/2/.28 then break end end;math.random=dice
  if v.crash and v.crash.slipped then slid=v end;moved(home.X+70*math.cos(yaw),home.Z-70*math.sin(yaw),0,0,yaw,home.Y+20) end
 if not slid then error("nobody loses control") end;WAY=slid.crash.slipped
local seen,most,t0,slow={},0,NOW,0
 while NOW-t0<200 and (#Crash.wrecks>0 or require({Name="CrashScene"}).current()) do step(1/20,0,0);OVER(seen);most=math.max(most,#Crash.wrecks) end;local n,ex=0,"" for _,e in pairs(seen) do n=n+1;ex=e end
 CRASH=CRASH..string.format("lost control after %d pushes, slid %s, %d others hit something, %d wrecks, clear after %.0f s, %d drove over something %s; ",tries,WAY,Crash.pileups,most,NOW-t0,n,ex);assert(most<=4 and #Crash.wrecks==0) end
for _,kind in ipairs({"Car","Motorbike"}) do
 local seen={};S.UserInputService.InputBegan:fire({KeyCode=Enum.KeyCode.R},false);local start,yaw=R.CFrame.p,R.CFrame.yaw;local lx,lz=-math.sin(yaw),-math.cos(yaw)
 for i=1,160 do local vx,vz=step(1/20,1,0);moved(start.X+70*lz,start.Z-70*lx,vx,vz,yaw,start.Y+20) end -- gets up to speed beside the road, out of reach
 local v,tried=nil,{} for try=1,8 do local best=-2 v=nil for _,o in ipairs(vehicles) do if o.active and not o.crash and not tried[o] and o.x and o.yaw and o.kind==kind and math.cos(o.yaw-yaw)>best then v,best=o,math.cos(o.yaw-yaw) end end assert(v,"nobody to hit");tried[v]=true
 local fast=math.min(math.max(R.AssemblyLinearVelocity.Magnitude,v.speed+90),140/3.6/.28);moved(v.x-lx*16,v.z-lz*16,lx*fast,lz*fast,yaw,v.y+.4)
 for i=1,30 do GO=Vector3.new(lx*fast,0,lz*fast);step(1/20,1,0);GO=nil;if #Crash.wrecks>0 then break end local ax,az=v.x-R.Position.X,v.z-R.Position.Z;local n=math.sqrt(ax*ax+az*az);if n>3 then lx,lz=ax/n,az/n;yaw=math.atan2(-lx,-lz) end moved(R.Position.X+lx*fast/20,R.Position.Z+lz*fast/20,lx*fast,lz*fast,yaw,v.y+.4) end -- keeps aiming, they may swerve
 if #Crash.wrecks>0 then break end end -- a slight touch is only a dent: then the next one
 assert(#Crash.wrecks>0,"no crash with the "..v.type);v=Crash.wrecks[#Crash.wrecks].v;CRASH=CRASH..kind..string.format(" hit at %.0f km/h; ",v.crash.force)
 local body,Scene=v.crash.model,require({Name="CrashScene"});local cx,cz,w,t0=v.x,v.z,v.crash,NOW;local busy,most,came,off=Scene.current()~=nil,0,nil,nil
 -- waits 15 m before the crash and watches: with people and an ambulance the jam has to build up and go away again
 while (v.crash==w or Scene.current()) and NOW-t0<240 do HRP.Position=R.Position;step(1/20,0,0);local n=0
  for _,o in ipairs(vehicles) do if o.active and not o.crash and o.x and (o.x-cx)^2+(o.z-cz)^2<(60/.28)^2 and o.speed<15/3.6/.28 then n=n+1 end end;OVER(seen);most=math.max(most,n);crowd=math.max(crowd or 0,Scene.current() and #Scene.current().people or 0);if NOW-t0>15 and NOW-t0-(asked or 0)>2 and Scene.current() then asked=NOW-t0;ROOM(Scene.current()) end
  local c=Scene.current();if c then if c.medics and not came then came=c.age end if c.loaded and not off then off=NOW-t0 end end end
 assert(v.crash~=w and not Scene.current() and body.Parent==nil,"never cleared")
 CRASH=CRASH..(busy and string.format("ambulance there %.0f s after its crash, off at %.0f s, ",came or -1,off or -1) or "no scene, ")..string.format("all over at %.0f s, at most %d slow or waiting, %d people, room to squeeze past %d of %d times, longest wait for it %d s; ",NOW-t0,most,crowd,ROOMY or 0,ROOMS or 0,(TIGHT or 0)*2);crowd,asked,ROOMY,ROOMS,TIGHT,NARROW=nil,nil,nil,nil,nil,nil
 for i=1,30*20 do HRP.Position=R.Position;step(1/20,0,0) end;for _,o in ipairs(Crash.wrecks) do if o.v.crash and o.scene then error("scene stays") end end
 local worst=0 for _,o in ipairs(vehicles) do if o.active then worst=math.max(worst,o.stuck) end end;local over,ex=0,"" for _,e in pairs(seen) do over=over+1;ex=ex..e.."/" end;CRASH=CRASH..string.format("%d drove over something %s, ",over,ex)..string.format("longest wait after it cleared %.0f s; ",worst)
end
if REACH then REACH.jump=JUMP end""");print('crashes:',G.CRASH)
# is any road buried in the land, or floating above it?
gap=[]
for c,r,z in RD:
    for a in(-.9,-.3,.3,.9):
        for b in(-.9,0,.9):
            p=c+r@np.array([a*z[0],z[1],b*z[2]]);q=surface(p[0],p[2],p[1]+8);gap.append((p[1]-q[0],p[0],p[2]) if q else (99,p[0],p[2]))
gp=np.array(gap);print('road above land, studs: 1%% %.2f, half %.2f, 99%% %.2f | buried %d, floating over 1.5 %d of %d spots'%(*np.percentile(gp[:,0],[1,50,99]),(gp[:,0]<0).sum(),(gp[:,0]>1.5).sum(),len(gp)));w_=np.argsort(gp[:,0]);print('worst (gap, x, z):',gp[w_[:5]].round(1).tolist(),gp[w_[-5:]].round(1).tolist())
py=[(p.y-(surface(p.x,p.z,p.y+3) or (-99,))[0],round(p.x),round(p.z)) for q in G.ROUTE.Paths.values() for p in q.points.values()];print('traffic paths against the land',round(min(py)[0],2),'to',round(max(py)[0],2),min(py)[1:],max(py)[1:],'labels',len(list(G.ROUTE.Labels.values())))
bl=[b for b in B if b.buffer(-.2).intersects(rl.buffer(10))];print('solids inside route road',len(bl),Counter(BN[i] for i,b in enumerate(B) if b.buffer(-.2).intersects(rl.buffer(6))))
cuts=[LineString([(p.x,p.z) for p in c.values()]) for c in (G.ROUTE.Shortcuts.values() if G.ROUTE.Shortcuts else [])]
for c in cuts:
    print('shortcut',round(c.length*.28),'m, solids in the way',sum(b.intersects(c.buffer(3)) for b in B))
    q=c.interpolate(c.length*.4);G.moved(q.x+6,q.y,0,0,0);L.execute('S.UserInputService.InputBegan:fire({KeyCode=Enum.KeyCode.R},false)');p=G.R.CFrame.p;print('reset on the shortcut lands',round(c.distance(Point(p.X,p.Z)),1),'studs from it')
# falling out of the map puts the rider back on the road at the same place
q=rl.interpolate(rl.length*.3);y_=surface(q.x,q.y,road_y(FULL.project(q))+15)[0];G.moved(q.x,q.y,0,0,0,y_-120);L.execute('NOW=NOW+5');G.step(1/60,0,0);p=G.R.CFrame.p;print('rescued from a fall:',round(math.dist((p.X,p.Z),(q.x,q.y)),1),'studs away,',round(p.Y-y_,1),'above the road');assert abs(p.Y-y_)<8
if DV:
    # every lane the traffic uses, crossing streets included, must get through the dividers
    D=shapely.unary_union(DV);blocked=[i for i,p in G.ROUTE.Paths.items() if LineString([(q.x,q.z) for q in p.points.values()]).intersects(D)]
    print('dividers',len(DV),round(sum(max(math.dist(*q) for q in zip(b.exterior.coords,b.exterior.coords[1:])) for b in DV)*.28),'m, closest to the middle of the route',round(D.distance(rl)*.28,1),'m, paths blocked',blocked)
if G.ROUTE.Sections:
    for k,sc in G.ROUTE.Sections.items(): print('section',sc.name,'starts at km',round(rl.project(Point(*pt[sc.point-1]))*.28/1000,2))
rep=[i for i in range(len(pt)) if pt[i] in pt[:i]];print('route points visited twice',len(rep))
ax.add_collection(PatchCollection([a for a,_ in PIC],facecolors=[b for _,b in PIC],edgecolors='none',zorder=1));ax.set_facecolor('#768c62');ax.plot(*zip(*track),color='red',lw=1);mx,mz,Mx,Mz=rl.bounds;ax.set_xlim(mx-250,Mx+250);ax.set_ylim(Mz+250,mz-250);ax.set_aspect('equal');fig.tight_layout();fig.savefig(png,dpi=110)
assert not hits,f'the rider hit something {hits} times: {where[:3]}'
