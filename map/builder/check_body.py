"""Checks that every player gets the same body (src/shared/RiderSize.lua) without Roblox: other shapes and sizes, a look that comes late or
fails, and that the riding pose goes on when the body is changed on the seat.
usage: check_body.py"""
import sys,os
HERE=os.path.dirname(os.path.abspath(__file__));__file__=HERE+'/check_pose.py'
exec(open(__file__,encoding='utf-8').read().split("\nfor id in R:")[0])
L.execute(r'''
Enum.HumanoidRigType={R6="R6",R15="R15"};WARN={};warn=function(t) WARN[#WARN+1]=t end;task.wait=function() end
SIZE=require("RiderSize")
-- A character as Roblox keeps it: part sizes follow the scales. shape: how the player's own body differs from the standard one
function avatar(shape,scales,look,fails)
 local c=person(1,1,1,"AnimationConstraint");c.Parent=workspace;local h=c.Humanoid;h.RigType="R15";h.HipHeight=2
 local base={};local V={}
 local values={BodyHeightScale=scales[1],BodyWidthScale=scales[2],BodyDepthScale=scales[3],HeadScale=scales[4]}
 for _,b in ipairs(BODY) do base[b[1]]=b end
 local function att(p,n) local a=p:FindFirstChild(n);if not a then a=Obj(n,"Attachment");a.Parent=p end return a end
 local function build()
  local t,w,d=V.BodyHeightScale.Value,V.BodyWidthScale.Value,V.BodyDepthScale.Value
  c.HumanoidRootPart.Size=Vector3.new(2*w,2*t,d);h.HipHeight=2*t*shape.leg
  for n,b in pairs(base) do local limb=n~="Head" and n~="LowerTorso" and n~="UpperTorso";local s=b[4];local thick=limb and shape.limb or 1
   if n=="Head" then c[n].Size=Vector3.new(s[1],s[2],s[3])*V.HeadScale.Value*shape.head else c[n].Size=Vector3.new(s[1]*w*thick,s[2]*t*(n:find("Leg") and shape.leg or n=="UpperTorso" and shape.chest or 1),s[3]*d*thick*shape.deep) end end
  att(c.HumanoidRootPart,"RootRigAttachment").Position=Vector3.new(0,-1*t,0);att(c.LowerTorso,"RootRigAttachment").Position=Vector3.new(0,-.2*t,0);att(c.LowerTorso,"WaistRigAttachment").Position=Vector3.new(0,.2*t,0)
  att(c.UpperTorso,"WaistRigAttachment").Position=Vector3.new(0,-.8*t*shape.chest,0);att(c.UpperTorso,"NeckRigAttachment").Position=Vector3.new(0,.8*t*shape.chest,0) end
 for n,v in pairs(values) do V[n]=Obj(n,"NumberValue",{Value=v});V[n].Parent=h end
 build();REBUILD=build
 local d={Torso=look,LeftArm=look,RightArm=look,LeftLeg=look,RightLeg=look,Head=77,Face=5,Shirt=9,HatAccessory="1,2",BodyTypeScale=look>0 and .6 or 0,ProportionScale=0,HeightScale=scales[1]}
 local tries=0;APPLIED=nil
 rawset(h,"GetAppliedDescription",function() tries=tries+1;if tries<=fails then error("not yet") end local o={} for k,v in pairs(d) do o[k]=v end return o end)
 rawset(h,"ApplyDescriptionAsync",function(_,n) APPLIED=n;if n.Torso==0 then shape={leg=1,limb=1,chest=1,deep=1,head=shape.head} end
  V.BodyHeightScale.Value,V.BodyWidthScale.Value,V.BodyDepthScale.Value,V.HeadScale.Value=n.HeightScale,n.WidthScale,n.DepthScale,n.HeadScale;build() end)
 return c end
function dress(c) task.wait=function() REBUILD() end;local a=SIZE.shape(c);SIZE.fit(c);return a end
function sizes(c) local o={};for _,b in ipairs(BODY) do local s=c[b[1]].Size;o[b[1]]={s.X,s.Y,s.Z} end;return o end''')
KINDS={'standard':('{leg=1,limb=1,chest=1,deep=1,head=1}','{1,1,1,1}',0),'tall and slim':('{leg=1.3,limb=.7,chest=1.1,deep=.8,head=1}','{1.05,.7,.7,1}',101),'tiny':('{leg=.6,limb=1.2,chest=.6,deep=1,head=1}','{.9,.8,.8,.95}',102),'bulky':('{leg=.8,limb=1.5,chest=1.3,deep=1.6,head=.8}','{1,1,1,1}',103)}
first=None
for name,(shape,scales,look) in KINDS.items():
    for fails in(0,2):
        L.execute(f'C=avatar({shape},{scales},{look},{fails})');done=G.dress(G.C);s={k:list(v.values()) for k,v in G.sizes(G.C).items()};first=first or s
        off=max(abs(a-b)*28 for k in s if k!='Head' for a,b in zip(s[k],first[k]))
        neck=G.SIZE.neck(G.C)*.28;d=G.APPLIED
        say(done and off<1.5 and abs(neck-1.314)<.02 and (look==0 or (d.Head,d.Face,d.Shirt,d.HatAccessory)==(77,5,9,'1,2')),f'{name}{", look comes late" if fails else ""}: neck at {neck:.2f} m, {(s["UpperTorso"][0]+2*s["LeftUpperArm"][0])*.28:.2f} m wide, chest {s["UpperTorso"][2]*.28:.2f} m deep, parts at most {off:.1f} cm from the first one, own head and clothes kept')
L.execute("WARN={};C=avatar({leg=1,limb=1,chest=1,deep=1,head=1},{1,1,1,1},50,9)");done=G.dress(G.C)
say(not done and len(G.WARN)==1 and abs(G.SIZE.neck(G.C)*.28-1.314)<.02,'the look never comes: says so once, and still gets the height')
# The body is changed while they ride: the pose takes the new parts
id=R[0];G.RV.ride(0,0,0,0,0);G.ride(id);G.PERSON=G.person(H,.75*H,.9*H,'AnimationConstraint');G.ID=id;G.TALL=H
L.execute('''player.Character=PERSON;local r=PERSON.HumanoidRootPart;local s=Obj("Seat","VehicleSeat");s.Parent=BIKE;s.Size=Vector3.new(1,0,2);s.CFrame=ROOT.CFrame*GROUND_*Bikes.seat(ID)
r.CFrame=s.CFrame*CFrame.new(0,(0.88-0.745)/.28+TALL,0);PERSON.Humanoid.SeatPart=s;workspace.CurrentCamera.CFrame=r.CFrame;for _,p in ipairs(BIKE.Looks._c) do p.CFrame=ROOT.CFrame*p.Hold.C0 end
for i=1,3 do S.RunService.PreSimulation:fire(1/60) end
local new=person(TALL,.75*TALL,.9*TALL,"AnimationConstraint");OLD=PERSON.LeftLowerArm
for _,b in ipairs(BODY) do PERSON[b[1]]:Destroy();end
for _,b in ipairs(BODY) do local p=new[b[1]];p.Parent=PERSON end
for _,b in ipairs(BODY) do local j=PERSON[b[1]][b[2]];if b[3]=="HumanoidRootPart" then local x=Obj("a","Attachment");x.CFrame=j.Attachment0.CFrame;x.Parent=PERSON.HumanoidRootPart;j.Attachment0=x end end
for i=1,4 do S.RunService.PreSimulation:fire(1/60) end''')
m=G.measure();say(max(m.hand[1],m.hand[2])*28<1.5 and m.open*28<.1,f'a new body on the seat: hands {m.hand[1]*28:.1f} and {m.hand[2]*28:.1f} cm from the grips')
print('ALL OK' if ok else 'SOMETHING FAILED');sys.exit(not ok)
