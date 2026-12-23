"""Rides the player's motorbike into traffic at many speeds and angles and prints what Crash.lua makes of it.
usage: check_crash.py [hits | swerves [Xenia12|Xenia50|Xenia70|Vario12560]]     Needs no map. The physics of the wrecks itself only runs in Studio; this checks what goes into it."""
import os,sys,glob,lupa.lua54 as lupa
SRC=os.path.dirname(os.path.abspath(__file__))+'/../../src/shared/'
L=lupa.LuaRuntime(unpack_returned_tuples=True)
L.globals().SRC=L.table_from({os.path.basename(f)[:-4]:open(f,encoding='utf-8').read() for f in glob.glob(SRC+'*.lua')})
L.execute(r'''
math.clamp=function(x,a,b) assert(a<=b) return math.max(a,math.min(b,x)) end;math.atan2=math.atan
local V={};V.__index=function(v,k) if k=="Magnitude" then return math.sqrt(v.X^2+v.Y^2+v.Z^2) elseif k=="Unit" then return v/v.Magnitude end return V[k] end
Vector3={new=function(x,y,z) x,y,z=x or 0,y or 0,z or 0 assert(x==x and y==y and z==z and math.abs(x)+math.abs(y)+math.abs(z)<1e6,"bad vector") return setmetatable({X=x,Y=y,Z=z},V) end}
function V:Dot(b) return self.X*b.X+self.Y*b.Y+self.Z*b.Z end
V.__add=function(a,b)return Vector3.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end;V.__sub=function(a,b)return Vector3.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
V.__mul=function(a,s) if type(a)=="number" then a,s=s,a end return Vector3.new(a.X*s,a.Y*s,a.Z*s)end;V.__div=function(a,s)return a*(1/s)end
-- frames with a full rotation: r is the matrix, row by row
local C={};local function frame(p,r) return setmetatable({Position=p,p=p,r=r},C) end
local function rot(r,v) return Vector3.new(r[1]*v.X+r[2]*v.Y+r[3]*v.Z,r[4]*v.X+r[5]*v.Y+r[6]*v.Z,r[7]*v.X+r[8]*v.Y+r[9]*v.Z) end
local function mul(a,b) local o={} for i=0,2 do for j=1,3 do o[i*3+j]=a[i*3+1]*b[j]+a[i*3+2]*b[3+j]+a[i*3+3]*b[6+j] end end return o end
C.__index=function(c,k) if k=="LookVector" then return Vector3.new(-c.r[3],-c.r[6],-c.r[9]) end return C[k] end
C.__mul=function(a,b) return frame(a.p+rot(a.r,b.p),mul(a.r,b.r)) end
function C:Lerp(b,t) return t<.999 and frame(self.p+(b.p-self.p)*t,self.r) or b end;function C:Inverse() local r=self.r local t={r[1],r[4],r[7],r[2],r[5],r[8],r[3],r[6],r[9]} return frame(rot(t,self.p)*-1,t) end
function C:PointToWorldSpace(v) return self.p+rot(self.r,v) end;function C:PointToObjectSpace(v) return self:Inverse():PointToWorldSpace(v) end
CFrame={new=function(x,y,z) return frame(Vector3.new(x,y,z),{1,0,0,0,1,0,0,0,1}) end,Angles=function(x,y,z) local c,s=math.cos,math.sin
 return frame(Vector3.new(),mul(mul({1,0,0,0,c(x),-s(x),0,s(x),c(x)},{c(y),0,s(y),0,1,0,-s(y),0,c(y)}),{c(z),-s(z),0,s(z),c(z),0,0,0,1})) end}
local function bag(...) return {...} end
Color3={new=function(r,g,b) return {R=r,G=g,B=b} end,fromRGB=function(r,g,b) return {R=r/255,G=g/255,B=b/255} end}
PhysicalProperties={new=bag};NumberRange={new=bag};NumberSequence={new=bag};ColorSequence={new=bag};Vector2={new=bag}
Enum=setmetatable({},{__index=function(_,k) return setmetatable({},{__index=function(_,j) return k.."."..j end}) end})
local I,M={},{};alive=0
I.__index=function(o,k) if k=="Velocity" and o._p.ClassName=="Part" then return Vector3.new() end if M[k] then return M[k] end if o._p[k]~=nil then return o._p[k] end
 if k=="Position" and o._p.CFrame then return o._p.CFrame.Position end for _,c in ipairs(o._c) do if c._p.Name==k then return c end end end
I.__newindex=function(o,k,v) if k=="Parent" then local was=o._p.Parent if was then for i,c in ipairs(was._c) do if c==o then table.remove(was._c,i) break end end end if v then table.insert(v._c,o) end end o._p[k]=v end
function Obj(name,class,parent) alive=alive+1 local o=setmetatable({_p={Name=name,ClassName=class or name,AssemblyLinearVelocity=Vector3.new(),AssemblyAngularVelocity=Vector3.new(),Transparency=0,CollisionGroup="Default"},_c={}},I) if parent then o.Parent=parent end return o end
Instance={new=function(c) return Obj(c,c) end}
function M:WaitForChild(n) return assert(self[n],n) end function M:FindFirstChild(n) for _,c in ipairs(self._c) do if c._p.Name==n then return c end end end function M:IsA(c) return self.ClassName==c end function M:GetChildren() return {table.unpack(self._c)} end
function M:GetDescendants() local o={} local function go(x) for _,c in ipairs(x._c) do o[#o+1]=c go(c) end end go(self) return o end
function M:Destroy() if self._p.gone then return end self._p.gone=true alive=alive-1 for _,c in ipairs({table.unpack(self._c)}) do c:Destroy() end self.Parent=nil end
function M:Play() self._p.played=(self._p.played or 0)+1 end function M:Emit() end function M:SetStateEnabled(s,on) self._p[s]=on end function M:ChangeState(s) self._p.State=s end
function M:BulkMoveTo(ps,cs) for i,p in ipairs(ps) do assert(not p.gone) p.CFrame=cs[i] end end;UDim2={new=bag};beats={};S={RunService={Heartbeat={Connect=function(_,f) beats[#beats+1]=f end}},ReplicatedStorage=Obj("RS")}
workspace=Obj("workspace");S.Players=Obj("Players");player=Obj("ran","Player",S.Players);S.Players.LocalPlayer=player
game={GetService=function(_,n) return S[n] end}
for n in pairs(SRC) do Obj(n,"ModuleScript",S.ReplicatedStorage) end;Obj("RouteData","ModuleScript",S.ReplicatedStorage)
local got={RouteData={StudsPerMetre=1/0.28}};require=function(m) got[m.Name]=got[m.Name] or assert(load(SRC[m.Name],m.Name))() return got[m.Name] end
-- waiting threads go on when the clock gets there
now=0;local asleep={};task={spawn=function(f,...) local c=coroutine.create(f) local ok,t=coroutine.resume(c,...) assert(ok,t) if coroutine.status(c)~="dead" then asleep[#asleep+1]={c,now+(t or 0)} end end,wait=function(t) coroutine.yield(t or 0.01) end}
function beat(dt) now=now+dt for _,f in ipairs(beats) do f(dt) end local was=asleep asleep={} for _,a in ipairs(was) do if a[2]<=now then local ok,t=coroutine.resume(a[1]) assert(ok,t) if coroutine.status(a[1])~="dead" then asleep[#asleep+1]={a[1],now+(t or 0)} end else asleep[#asleep+1]=a end end end
Crash=require({Name="Crash"});Models=require({Name="VehicleModels"});KMH=1/0.28/3.6;MET=1/0.28
folder=Obj("Traffic","Folder",workspace)
local function dress(v,model) local paint=model.Paints[1] for _,d in ipairs(model.Parts) do if not d.Fine then local p=Obj(d.Name,"Part",folder) p.Size=Vector3.new(d.sx,d.sy,d.sz) p.Color=Color3.fromRGB(d.r,d.g,d.b) p.Anchored,p.CanCollide,p.Massless,p.Transparency=true,false,false,d.Transparency or 0
 table.insert(d.Core and v.big or v.small,p) table.insert(d.Core and v.bigAt or v.smallAt,CFrame.new(d.x,d.y,d.z)*CFrame.Angles(math.rad(d.rx),math.rad(d.ry),math.rad(d.rz))) end end end
function vehicle(kind,typ,kmh,yaw) -- at the origin, driving north (-z) unless turned
 local v={kind=kind,type=typ,big={},bigAt={},small={},smallAt={},active=true,x=0,y=0,z=0,dx=-math.sin(yaw),dz=-math.cos(yaw),dir=1,yaw=yaw,speed=kmh*KMH,s=100,side=0,goal=0,lean=0,path={}}
 local model=Models[typ];v.width,v.long=model.Width/MET,model.Length/MET;dress(v,model)
 if kind=="Motorbike" then v.people={big=#v.big,small=#v.small};dress(v,Models.Riders.Normal) if typ=="NMAX" then dress(v,Models.Riders.Passenger) end end
 local tall=(kind=="Motorbike" and 1.6 or model.Height/MET)-0.1;local p=Obj("Solid","Part",folder);p.Size=Vector3.new(kind=="Motorbike" and .6 or v.width,tall,v.long*(kind=="Motorbike" and .85 or 1))*MET;p.Anchored,p.CanCollide=true,true;v.solid=p
 v.parked=CFrame.new(0,2000,0);pose(v) return v end
function pose(v) local cf=CFrame.new(v.x,v.y+.35,v.z)*CFrame.Angles(0,v.yaw,0) for i,p in ipairs(v.big) do p.CFrame=cf*v.bigAt[i] end for i,p in ipairs(v.small) do p.CFrame=cf*v.smallAt[i] end end
function print_state(v) local o={} for _,l in ipairs({{v.big,v.bigAt},{v.small,v.smallAt}}) do for i,p in ipairs(l[1]) do local c=l[2][i] o[#o+1]=string.format("%s %.3f %.3f %.3f %.3f %.3f %s %s %s %.2f %s",p.Name,c.p.X,c.p.Y,c.p.Z,c.r[1],p.Color and p.Color.R or 0,tostring(p.Anchored),tostring(p.CanCollide),tostring(p.Massless),p.Transparency,p.CollisionGroup) end end return table.concat(o,"\n") end
function bike(x,z,yaw) -- a fresh bike with its rider on it
 local m=Obj("Bike","Model",workspace);local r=Obj("Root","Part",m);r.CFrame=CFrame.new(x,2,z)*CFrame.Angles(0,yaw,0);r.CanCollide=false
 for _=1,2 do Obj("Contact","Part",m) end Obj("Velocity","LinearVelocity",r).Enabled=true Obj("Upright","AlignOrientation",r).Enabled=true return r end
function person() local ch=Obj("ran","Model",workspace);local h=Obj("Humanoid","Humanoid",ch);h.Health=100;h.SeatPart=true;local hr=Obj("HumanoidRootPart","Part",ch);hr.CFrame=CFrame.new(0,3,0)
 local t=Obj("UpperTorso","Part",ch);t.CFrame=CFrame.new(0,3,0);for _,n in ipairs({"LeftShoulder","RightHip","Neck"}) do local limb=Obj(n.."Part","Part",ch) limb.CanCollide=false local j=Obj(n,"Motor6D",limb) j.Part0,j.Part1,j.C0,j.C1,j.Enabled=t,limb,CFrame.new(1,0,0),CFrame.new(0,1,0),true end player.Character=ch return h,hr end
''')
L.execute(r'''
math.randomseed(4);honks=0;backs=0;Crash.back=function() backs=backs+1 end
-- One crash: the bike rides from far enough away into the vehicle. aim: sideways offset, angle: direction of the bike against north, in degrees
function run(kind,typ,theirs,mine,angle,aim,turned)
 for _=1,200 do beat(1/10) end
 local h,hr=person();local all={};honks=0;Crash.traffic(all,function() honks=honks+1 end)
 local yaw=math.rad(angle);local lx,lz=-math.sin(yaw),-math.cos(yaw);local r=bike(-lx*60+aim,-lz*60,yaw)
 for _=1,130 do Crash.ride(1/60,r,Vector3.new()) beat(1/60) end -- the quiet first seconds on a new bike
 local v=vehicle(kind,typ,theirs,math.rad(turned or 0));all[1]=v;local tidy=print_state(v)
 local before=alive;local sp,out=mine*KMH,{};local hit
 -- starts far enough apart, on course to meet at the origin
 local vx,vz=v.dx*v.speed,v.dz*v.speed;local lead=.5+18/math.max(math.sqrt((lx*sp-vx)^2+(lz*sp-vz)^2),1);v.x,v.z=-vx*lead,-vz*lead;local bx,bz=aim-lx*sp*lead,-lz*sp*lead
 for f=1,math.floor(lead*60)+60 do
  if not v.crash and v.active then v.x,v.z=v.x+v.dx*v.speed/60,v.z+v.dz*v.speed/60 if v.halt then v.speed=math.max(v.speed-25/60,0) end pose(v) end
  if not Crash.isDown() then bx,bz=bx+lx*sp/60,bz+lz*sp/60;r.CFrame=CFrame.new(bx,2,bz)*CFrame.Angles(0,yaw,0)
   local q=Crash.ride(1/60,r,Vector3.new(lx,0,lz)*sp)
   if q then if q.speed then sp=math.min(sp,q.speed);out.after=sp/KMH;hit=hit or f end out.lean=math.max(out.lean or 0,math.abs(math.deg(q.lean))) assert(q.push.Magnitude<=14.01) end end
  if Crash.isDown() and not out.thrown then out.thrown=true;hit=f;h.SeatPart=nil end
  if v.crash and not out.wreck then local b=v.crash.body;out.wreck=true;out.v=b.AssemblyLinearVelocity.Magnitude/KMH;out.spin=b.AssemblyAngularVelocity.Y;out.made=alive-before
   out.loose=0 for _,l in ipairs({v.big,v.small}) do for _,p in ipairs(l) do if not p.Anchored and not p.Massless then out.loose=out.loose+1 end end end end
  beat(1/60)
  if out.thrown and not out.flight and hr.AssemblyLinearVelocity.Magnitude>1 then out.flight=hr.AssemblyLinearVelocity end
 end
 out.dented=v.hurt~=nil;out.halt=v.halt~=nil;out.honks=honks;out.hit=hit~=nil
 -- the wreck clears, the player is up again, and everything is as it was
 for _=1,170 do beat(1/10) end
 if out.thrown then assert(r:FindFirstChild("Velocity").Enabled==false and r.Upright.Enabled==false and r.CanCollide) end
 assert(not v.crash and #Crash.wrecks==0,"wreck stays") assert(not Crash.isDown(),"player stays down") if out.wreck then assert(not v.active) end
 Crash.mend(v);v.solid.CFrame=CFrame.new(0,0,0);assert(print_state(v)==tidy,"vehicle not whole again");assert(math.abs(v.width-Models[typ].Width/MET)<1e-9)
 if out.thrown then assert(h.PlatformStand==false and h["HumanoidStateType.Seated"]==true) for _,m in ipairs(player.Character:GetDescendants()) do if m.ClassName=="Motor6D" then assert(m.Enabled) end assert(m.ClassName~="BallSocketConstraint") end end
 return out end
''')
PART=sys.argv[1] if len(sys.argv)>1 else 'all'
run=L.globals().run;n=lambda x:'' if x is None else f'{x:.0f}' if isinstance(x,float) else str(x)
print(f'{"hit":44}{"result":26}{"bike after":>11}{"other km/h":>11}{"spin":>6}{"loose":>6}{"new":>5}{"honks":>6}')
def show(name,*a,want=None):
    o=run(*a);res='thrown off' if o['thrown'] else 'stays on' if o['hit'] else 'nothing';res+=', wreck' if o['wreck'] else ', dent' if o['dented'] else ', bumped' if o['halt'] else ''
    print(f'{name:44}{res:26}{n(o["after"]):>11}{n(o["v"]):>11}{(f"{o["spin"]:.1f}" if o["spin"] is not None else ""):>6}{n(o["loose"]):>6}{n(o["made"]):>5}{o["honks"]:>6}')
    if o['flight']: assert o['flight'].Magnitude*.28*3.6<130
    if want is not None: assert res==want,(name,res,want)
if PART!='swerves':
    for k,typ in(('Motorbike','Vario125'),('Car','Xenia')):
        soft='stays on, bumped' if k=='Motorbike' else 'stays on, dent'
        for mine,want in((3,'nothing'),(15,soft),(35,'stays on, wreck'),(50,'thrown off, wreck'),(75,'thrown off, wreck'),(100,'thrown off, wreck')): show(f'{typ} standing still, at {mine}',k,typ,0,mine,0,.3,want=want)
    show('Xenia at 60, from behind at 70','Car','Xenia',60,70,0,.3,want='stays on, dent')
    show('Xenia at 40, from behind at 100, one corner','Car','Xenia',40,100,0,2.4,want='thrown off, wreck')
    show('NMAX with passenger at 40, head-on at 60','Motorbike','NMAX',40,60,0,.2,180,want='thrown off, wreck')
    show('Pajero crossing at 40, rides into its side at 60','Car','Pajero',40,60,0,0,90)
    show('Xenia at 50 drives into a standing bike','Car','Xenia',50,0,90,0,want='stays on, dent')
    show('Riding past a standing car, 0.4 m away, at 100','Car','Xenia',0,100,0,3.0+1.1+1.4,want='nothing')
    show('Brushing along a car at 86, 4 degrees','Car','Xenia',0,86,4,4.6)
# Pushed sideways by a swerve, many times: how often do they lose control, where do they go, and who crashes into them?
# Two lanes at the same speed and one oncoming; the drivers brake as Traffic lets them, and the wrecks slide with friction.
L.execute(r"""
function swerve(typ,kmh,push,way,times)
 local n={slips=0,across=0,piles=0,pileMax=0,wrecks=0,honks=0,far=0,near=0}
 for try=1,times do
  for _=1,30 do beat(1/2) end
  local h,hr=person();local all={};local heard=0;Crash.traffic(all,function() heard=heard+1 end)
  local kind=Models[typ].Seat and "Motorbike" or "Car";if typ:find("Vario") then kind="Motorbike" end
  local v=vehicle(kind,typ,kmh,0);all[1]=v
  for lane=-1,1 do for i=(lane==0 and 1 or 0),6 do local bike=math.random()<.5;local dir=lane==1 and -1 or 1;local o=vehicle(bike and "Motorbike" or "Car",bike and "Vario125" or "Xenia",kmh*(.9+.2*math.random()),dir>0 and 0 or math.pi)
    o.side=lane*3.2;o.x=o.side*MET;o.z=(lane==1 and -i*22-10 or i*(kmh*.28)+4+math.random()*5)*MET;o.lane0=o.side;all[#all+1]=o end end
  for _,o in ipairs(all) do o.path={length=4000};o.dz=-1;o.dx=0;o.dir=(o.yaw>1) and -1 or 1;o.s=2000-o.z;o.z0=o.z;pose(o) end;local function pose(o) o.big[1].CFrame=CFrame.new(o.x,o.y+.35,o.z)*CFrame.Angles(0,o.yaw,0)*o.bigAt[1] end -- the rest of a vehicle follows once it is a wreck
  local r=bike(way*-7,0,0);for _=1,130 do Crash.ride(1/60,r,Vector3.new()) beat(1/60) end
  local bx=-way*7;Crash.pileups=0;local sp=kmh*KMH;local most,slid=0,nil;local x0
  for f=1,60*4+20*14 do local dt=f<=240 and 1/60 or 1/20
   if f<60 and not Crash.isDown() then bx=bx+way*push*KMH*dt;r.CFrame=CFrame.new(v.x+bx,2,v.z);if not v.crash then Crash.ride(dt,r,Vector3.new(way*push*KMH,0,-sp)) end end
   for _,o in ipairs(all) do if o.active and not o.crash then
     local ahead,lead=1e9,0 for _,q in ipairs(all) do if q~=o and q.active then local g=(o.z-q.z)*o.dir;if g>0 and math.abs(q.x-o.x)<(q.width+o.width)/2*MET and g<ahead then ahead=g-(q.long+o.long)/2*MET;lead=q.crash and 0 or q.dir==o.dir and q.speed or 0 end end end
     local want=kmh*KMH;if ahead<1e8 then want=math.min(want,math.sqrt(2*9.8*MET*math.max(ahead-MET,0))+lead) end;if o.halt then want=0 o.halt=o.halt>dt and o.halt-dt or nil end
     o.speed=o.speed>want and math.max(want,o.speed-11*MET*dt) or math.min(want,o.speed+2*MET*dt);o.s=o.s+o.speed*dt*o.dir;o.z=2000-o.s;pose(o) end end
   beat(dt)
   for _,w in ipairs(Crash.wrecks) do local b=w.body;local u=b.AssemblyLinearVelocity;local flat=Vector3.new(u.X,0,u.Z);local m=flat.Magnitude;b.CFrame=CFrame.new(b.CFrame.p.X+u.X*dt,b.CFrame.p.Y,b.CFrame.p.Z+u.Z*dt)*CFrame.Angles(0,w.v.yaw+b.AssemblyAngularVelocity.Y*dt*.6,0)
     b.AssemblyLinearVelocity=m>1 and flat*math.max(1-21.6*dt/m,0) or Vector3.new() end
   most=math.max(most,#Crash.wrecks);if v.crash and v.crash.slipped then slid=v.crash.slipped;x0=v.x end
  end
  assert(most<=4,"too many wrecks")
  if slid then n.slips=n.slips+1;if slid=="across" then n.across=n.across+1;n.far=n.far+x0/MET else n.near=n.near+x0/MET end
   if Crash.pileups>0 then n.piles=n.piles+1 end;n.hits=(n.hits or 0)+Crash.pileups;n.pileMax=math.max(n.pileMax,Crash.pileups);n.wrecks=math.max(n.wrecks,most);n.honks=n.honks+heard elseif most==0 then assert(Crash.pileups==0,"a crash out of nothing") end
  for _=1,2200 do if #Crash.wrecks==0 then break end beat(1/10) end;assert(#Crash.wrecks==0,"a wreck stays")
  for _,o in ipairs(all) do Crash.mend(o);o.solid:Destroy() for _,l in ipairs({o.big,o.small}) do for _,p in ipairs(l) do p:Destroy() end end end
 end
 return n end""")
if PART!='hits': print('\npushed sideways, 40 times each (some of the others are plain wrecks: hit too hard for this):')
swerve=L.globals().swerve
for typ,kmh,push,way,low,high in(('Xenia',12,20,1,0,0),('Xenia',50,6,1,4,36),('Xenia',50,20,1,8,40),('Xenia',70,22,1,16,40),('Xenia',70,22,-1,16,40),('Vario125',60,20,1,20,40)):
    if PART=='hits' or len(sys.argv)>2 and sys.argv[2]!=f'{typ}{kmh}': continue
    o=swerve(typ,kmh,push,way,40);k=max(o['slips'],1);a=max(o['across'],1)
    print(f"{typ} at {kmh}, pushed {'right' if way>0 else 'left'} at {push}: loses control {o['slips']}, {o['across']} across the road (to {o['far']/a:+.1f} m), {o['slips']-o['across']} to the roadside ({o['near']/max(o['slips']-o['across'],1):+.1f} m); others crash into it {o['piles']}, {(o['hits'] or 0)/k:.1f} hits on average, at most {o['pileMax']}, and {o['wrecks']} wrecks; {o['honks']/k:.0f} honks each")
    assert low<=o['slips']<=high,'more or fewer than meant'
# The scene after a serious crash, on a straight road 7 m wide with cars standing in the way of the ambulance
L.execute(r"""
function scene(kind,typ,jam,more)
 for _=1,200 do beat(1/10) end
 local h,hr=person();hr.CFrame=CFrame.new(3,3,60);local path={length=4000};local all={}
 Crash.traffic(all,nil,function(_,s,side) return side,-(s-1000),0,-1,0,0 end,function() return 0,0,3.5,true end)
 local r=bike(0,60,0);for _=1,130 do Crash.ride(1/60,r,Vector3.new()) beat(1/60) end
 local v=vehicle(kind,typ,0,0);v.path,v.s,v.side,v.x,v.phase=path,1000,-1.7,-1.7*MET,0;pose(v);all[1]=v;local tidy=print_state(v)
 for i=1,jam do local o=vehicle("Car","Xenia",0,0);o.path,o.s,o.x,o.z,o.side=path,1000-i*35-60,-1.7*MET,i*35+60,-1.7;all[#all+1]=o end
 local passer=vehicle("Motorbike","Vario125",20,math.pi);passer.path,passer.s,passer.x,passer.z,passer.dx,passer.dz={length=4000},0,1.5*MET,-20*MET,0,1;all[#all+1]=passer
 local x=-1.7*MET;for f=1,60 do local z=20-f*1.4;if Crash.isDown() or v.crash then break end r.CFrame=CFrame.new(x,2,z);Crash.ride(1/60,r,Vector3.new(0,0,-100)) end
 assert(v.crash and v.crash.scene,"no scene");local w=v.crash;h.SeatPart=nil
 local log,Scene={},require({Name="CrashScene"});local t0=now;local seen={};local top=0
 local function note(k) if not seen[k] then seen[k]=true;log[#log+1]=string.format("%s %.0f s",k,now-t0) end end
 while Scene.current() and now-t0<200 do beat(1/20);local c=Scene.current();if c then
   if more and c.loads and now-t0>13 then more=nil;Scene.alsoHurt(Vector3.new(1*MET,1,(v.z/MET+14)*MET),0,Color3.fromRGB(200,60,50));assert(c.loads[#c.loads].who,"not taken up") end
   if c.loads then seen.victims=#c.loads;local on,done=0,0 for _,l in ipairs(c.loads) do if l.loaded then done=done+1 elseif l.stretcher and l.done>.05 then on=on+1;for i,w in ipairs(l.carriers) do local q=w.torso.CFrame.p-l.stretcher[1][1].CFrame.p;assert(math.sqrt(q.X^2+q.Z^2)<1.6*MET,"a carrier is not at the stretcher") end
     assert(l.carriers[2].homeS or #c.loads==0,"no bystander helps") end end;seen.done=done end
   for _,q in ipairs(c.people) do if q.flashes then seen.phones=seen.phones or {};seen.phones[q]=q.flashes end end
   if c.stage=="dragging" then note("dragging") end if c.stage=="aside" then note("aside at "..string.format("%.1f m",v.side)) end if c.called then note("called") end
   if c.ambulance then note("ambulance leaves its post") assert(c.ambulance.side<3.6 and c.ambulance.side>-3.6) end if c.medics then note("medics out") end if c.carried then note("carried") end if c.loaded then note("driven off") end
   if v.crash and now-t0>1 and now-t0<20 then local most=Crash.look(passer,1/20) assert(most<12*MET and most>=0) top=math.max(top,math.abs(passer.headTurn or 0)) end
   local up=0 for _,q in ipairs(c.people) do if q.arms[1][2].CFrame.p.Y>q.torso.CFrame.p.Y+.25*MET and q.arms[2][2].CFrame.p.Y>q.torso.CFrame.p.Y+.25*MET then up=up+1 end end;if c.age>30 and not c.loaded then seen.up=math.min(seen.up or 99,up) end;seen.upmost=math.max(seen.upmost or 0,up)
   local n=0 for _,p in ipairs(c.folder._c) do n=n+1 end seen.parts=math.max(seen.parts or 0,n);if c.age>20 and not c.loaded then for _,q in ipairs(c.people) do assert(q.side<-3.8 or not q.watches or q.busy or q.leaving,"the crowd stands on the road") end end;seen.crowd=math.max(seen.crowd or 0,#c.people) end end
 note("over");log[#log+1]=string.format("head turned %.0f degrees, %d parts, %d people, %d to %d with both hands on the head, %d of %d victims carried off, %d phones took %d pictures",math.deg(top),seen.parts,seen.crowd,seen.up,seen.upmost,seen.done,seen.victims,(function() local n=0 for _ in pairs(seen.phones or {}) do n=n+1 end return n end)(),(function() local n=0 for _,k in pairs(seen.phones or {}) do n=n+k end return n end)());assert(seen.done==seen.victims,"a victim stays behind");assert(seen.up>0,"nobody holds their head")
 assert(now-t0<200,"too long: "..table.concat(log,", "));assert(Crash.look(passer,5)==math.huge)
 for _=1,200 do beat(1/10) end assert(not v.crash and #Crash.wrecks==0 and not workspace["Crash scene"]);Crash.mend(v);v.solid.CFrame=CFrame.new(0,0,0)
 assert(print_state(v):gsub("%-0%.000","0.000")==tidy:gsub("%-0%.000","0.000"),"not whole again")
 return table.concat(log,", ") end""")
if PART!='swerves':
    for a in(('Motorbike','NMAX',0),('Car','Xenia',0),('Motorbike','Vario125',4),('Motorbike','NMAX',2,True)): print('scene',a[1],'and a rider from another wreck,' if len(a)>3 else '','with',a[2],'cars in the way:',L.globals().scene(*a))
    print('back on the bike after a fall:',L.eval('backs'),'times | objects left over at the end:',L.eval('alive-(function() local n=0 local function go(x) for _,c in ipairs(x._c) do n=n+1 go(c) end end go(workspace) return n end)()'),'outside the world')
