"""Checks how a player sits on the motorbike (src/shared/RiderPose.lua) without Roblox: hands on the grips and feet on the floorboard,
every joint closed, elbows and knees bending the right way, also with the handlebar turned, and that it stops when getting off.
usage: check_pose.py [--dump FILE]   (the dump holds the body parts of every bike, for a preview)"""
import sys,os,re,json,math
HERE=os.path.dirname(os.path.abspath(__file__))
exec(re.match(r'(.*?)\ndef gui\(',open(HERE+'/check_view.py',encoding='utf-8').read().replace('sys.exit','_'),re.S)[1])  # its stand-in for the Roblox API
L.execute(r'''
getmetatable(Vector3.new()).Lerp=getmetatable(Vector3.new()).Lerp or function(a,b,t) return a+(b-a)*t end
local C=getmetatable(CFrame.new());local get=C.__index
C.__add=function(c,v) return CFrame.new(c[1]+v.X,c[2]+v.Y,c[3]+v.Z,table.unpack(c,4,12)) end;C.__sub=function(c,v) return c+v*-1 end
C.__index=function(c,k) if k=="ToObjectSpace" then return function(a,b) return a:Inverse()*b end elseif k=="Lerp" then return function(a,b,t) return b end end return get(c,k) end
S.RunService.PreSimulation=signal()
-- The standard R15 body. name, its joint, before it, size, joint in the part before, joint in this part
local BODY={{"LowerTorso","Root","HumanoidRootPart",{2,.4,1},{0,-1,0},{0,-.2,0}},{"UpperTorso","Waist","LowerTorso",{2,1.6,1},{0,.2,0},{0,-.8,0}},{"Head","Neck","UpperTorso",{1.2,1.2,1.2},{0,.8,0},{0,-.6,0}}}
for s,n in pairs({[-1]="Left",[1]="Right"}) do for _,b in ipairs({
 {"UpperArm","Shoulder","UpperTorso",{1,1.169,1},{s,.563,0},{-.5*s,.394,0}},{"LowerArm","Elbow",n.."UpperArm",{1,1.052,1},{0,-.334,0},{0,.259,0}},{"Hand","Wrist",n.."LowerArm",{1,.3,1},{0,-.501,0},{0,.125,0}},
 {"UpperLeg","Hip","LowerTorso",{1,1.217,1},{.5*s,-.2,0},{0,.421,0}},{"LowerLeg","Knee",n.."UpperLeg",{1,1.193,1},{0,-.401,0},{0,.379,0}},{"Foot","Ankle",n.."LowerLeg",{1,.3,1},{0,-.547,0},{0,.102,0}}}) do
  BODY[#BODY+1]={n..b[1],n..b[2],b[3],b[4],b[5],b[6]} end end
-- tall, wide, deep: how much smaller than the standard body
function person(tall,wide,deep,class)
 local c=Obj("ran","Model");local function V(t) return Vector3.new(t[1]*wide,t[2]*tall,t[3]*deep) end
 local r=Instance.new("Part");r.Name="HumanoidRootPart";r.Size=V{2,2,1};r.Parent=c;local h=Obj("Humanoid","Humanoid",{Health=100});h.Parent=c
 for _,b in ipairs(BODY) do local p=Instance.new("Part");p.Name=b[1];p.Size=V(b[4]);p.Parent=c end
 for _,b in ipairs(BODY) do local j=Obj(b[2],class);local at,to=CFrame.new(V(b[5])),CFrame.new(V(b[6]))
  if class=="Motor6D" then j.C0,j.C1=at,to else local x,y=Obj("a","Attachment"),Obj("b","Attachment");x.CFrame,y.CFrame=at,to;x.Parent=c[b[3]];y.Parent=c[b[1]];j.Attachment0,j.Attachment1=x,y end
  j.Transform=CFrame.new();j.Parent=c[b[1]] end
 return c end
function bodyOf(c) local at={HumanoidRootPart=c.HumanoidRootPart.CFrame} for _,b in ipairs(BODY) do local j=c[b[1]][b[2]] local a,t=j.C0,j.C1 if not a then a,t=j.Attachment0.CFrame,j.Attachment1.CFrame end at[b[1]]=at[b[3]]*a*j.Transform*t:Inverse() end return at end
-- Everything measured from where the rider sits. open: how far a joint comes apart
function measure()
 local at=bodyOf(PERSON);local r=PERSON.HumanoidRootPart.CFrame;local floor=BIKE.Looks.Floor;local m={hand={},sole={},bend={},open=0,out=9,knees=-9}
 local function here(v) return r:PointToObjectSpace(v) end
 local function bent(a,b) return math.deg(math.acos(math.clamp(at[a].UpVector:Dot(at[b].UpVector),-1,1))) end
 for i,n in ipairs({"Left","Right"}) do local side=i*2-3
  for _,p in ipairs(BIKE.Looks._c) do if p.Name=="Grip" and here(p.CFrame.Position).X*side>0 then m.hand[i]=(p.CFrame.Position-at[n.."Hand"].Position).Magnitude end end
  m.sole[i]=here(at[n.."Foot"]*Vector3.new(0,-PERSON[n.."Foot"].Size.Y/2,0)).Y-here(floor.CFrame.Position).Y-floor.Size.Y/2
  m.out=math.min(m.out,here(at[n.."LowerArm"].Position).X*side);m.knees=math.max(m.knees,here(at[n.."LowerLeg"]*Vector3.new(0,PERSON[n.."LowerLeg"].Size.Y/2,0)).Z)
  m.bend[i]=bent(n.."UpperArm",n.."LowerArm") end
 m.bend[3],m.bend[4]=bent("RightLowerArm","RightHand"),bent("RightUpperLeg","RightLowerLeg")
 for n,j in pairs(POSE.joints(PERSON)) do if n~="LowerTorso" then m.open=math.max(m.open,j[1].Transform.Position.Magnitude) end end
 m.foot=here(at.RightFoot.Position)-here(floor.CFrame.Position);m.lean=-math.deg(math.asin(at.UpperTorso.LookVector.Y)) return m end
POSE=require("RiderPose");POSE.start();CLOCK=0;os.clock=function() CLOCK=CLOCK+1 return CLOCK end
''')
R=[id for id in G.Bikes.Order.values() if G.Bikes.kind(id)=="bike"];dump=sys.argv[sys.argv.index('--dump')+1] if '--dump' in sys.argv else None;out={}
STUD=.28;H=1.6/(5.2*STUD)
for id in R:
    for label,(tall,wide,deep,cls) in {'standard':(H,.75*H*1.0,.9*H,'Motor6D'),'slim, new joints':(H,.6*H,.7*H,'AnimationConstraint'),'bulky, short legs':(.9,.59,.95,'AnimationConstraint')}.items():
        G.RV.ride(0,0,0,0,0);G.ride(id);c=G.person(tall,wide,deep,cls);G.PERSON=c;G.ID=id;G.TALL=tall
        # How high Roblox seats someone: measured in Studio, soles 17 cm above the floorboard of the Scoopy in the usual pose
        L.execute('''player.Character=PERSON;local r=PERSON.HumanoidRootPart;local s=Obj("Seat","VehicleSeat");s.Parent=BIKE;s.Size=Vector3.new(1,0,2);SEAT_=s;s.CFrame=ROOT.CFrame*GROUND_*Bikes.seat(ID)
r.CFrame=s.CFrame*CFrame.new(0,(0.88-0.745)/.28+TALL,0);PERSON.Humanoid.SeatPart=s;workspace.CurrentCamera.CFrame=r.CFrame;for _,p in ipairs(BIKE.Looks._c) do p.CFrame=ROOT.CFrame*p.Hold.C0 end''')
        for turn in (0,.5,-.5):
            L.execute('''local t=... local pivot=CFrame.new(0,0,0) for _,p in ipairs(BIKE.Looks._c) do if p.Name=="Grip" then local at=ROOT.CFrame*p.Hold.C0;local mid=CFrame.new(ROOT.Position.X,at.Position.Y,at.Position.Z);p.CFrame=mid*CFrame.Angles(0,t,0)*mid:Inverse()*at end end''',turn)
            L.execute('S.RunService.PreSimulation:fire(1/60) S.RunService.PreSimulation:fire(1/60)')
            m=G.measure();hand=[m.hand[1],m.hand[2]];sole=[m.sole[1],m.sole[2]];bend=m.bend
            good=max(hand)*28<1.5 and min(sole)*28>-1 and max(sole)*28<(9 if 'bulky' in label else 1) and abs(m.foot.Z)*28<14 and m.lean<(36 if turn else 31) and m.open*28<.1 and m.out>.5 and m.knees<-.3
            cm=lambda v:round(v*28,1)
            say(good,f"{id}, {label}, bar {turn:+.1f}: hands {[cm(v) for v in hand]} cm off, soles {[cm(v) for v in sole]} cm above the floor, joints open {cm(m.open)} cm, leans {m.lean:.0f} degrees, elbows bent {bend[1]:.0f} and {bend[2]:.0f}, wrists {bend[3]:.0f}, knees {bend[4]:.0f}, foot {cm(m.foot.X)}, {cm(m.foot.Z)} from the middle")
            if turn>=0:
                L.execute('OUT={} local at=bodyOf(PERSON) for n,cf in pairs(at) do if n~="HumanoidRootPart" then local s=PERSON[n].Size;local l=(ROOT.CFrame*GROUND_):Inverse()*cf OUT[#OUT+1]={n,{table.unpack(l)},{s.X,s.Y,s.Z}} end end')
                out[f'{id}|{label}|{turn}']=tolist(G.OUT)
    L.execute('J=PERSON.LeftHand.LeftWrist;J.Transform="free";PERSON.Humanoid.SeatPart=nil;for i=1,3 do S.RunService.PreSimulation:fire(1/60) end')
    say(G.J.Transform=='free','off the bike: the arms are left alone')
if dump: json.dump(out,open(dump,'w'))
print('ALL OK' if ok else 'SOMETHING FAILED');sys.exit(not ok)
