"""Checks what belongs to the player's car and the controls, without Roblox: the brakes of every motorbike, the manual gearbox, the keys a
player can change, a car that drives through motorbikes, and the view from the driver's seat (src/shared/CarView.lua).
usage: check_car.py [--dump FOLDER]   (the dump holds the parts and screens of the cabin of every car, for a preview)"""
import sys,re,os,glob,json,math,lupa.lua54 as lupa
HERE=os.path.dirname(os.path.abspath(__file__));ok=True
def say(good,*a):
    global ok
    ok&=bool(good);print('OK  ' if good else 'FAIL',*a,flush=True)
src={re.sub(r'(\.client|\.server)?\.lua$','',os.path.basename(f)):open(f,encoding='utf-8').read() for f in glob.glob(HERE+'/../../src/*/*.lua')}
L=lupa.LuaRuntime(unpack_returned_tuples=True);G=L.globals()
block=lambda f:re.findall(r"L\.execute\(r'''(.*?)'''\)",open(f'{HERE}/{f}',encoding='utf-8').read(),re.S)
L.execute(block('check.py')[0]);G.SRC=L.table_from(src);L.execute(block('check_view.py')[0])  # the same stand-in for Roblox as check_view.py
S=G.S;M=1/.28;KMH=M/3.6
L.execute(r'''
Keys=require("Keys");Hud=require("Hud");Specs=require("VehicleSpecs");Gearbox=require("Gearbox");Engines=require("Engines");CV=require("CarView");Riding=require("Riding");Driving=require("Driving");Parts=require("CrashParts")
SENT={};do local e=Obj("BikeEvent","RemoteEvent");e.Parent=S.ReplicatedStorage;rawset(e,"FireServer",function(_,...) SENT[#SENT+1]={...} end) end
-- From one speed to another: seconds and metres. box: a gearbox, pick(kmh) changes gear
function go(id,from,to,gas,box,pick,slope) local car=Bikes.kind(id)=="car";local m=(car and Driving or Riding).new();local v,t,s=from/3.6,0,0
 while t<60 and (gas>0 and v<to/3.6 or gas<=0 and v>to/3.6) do if pick then pick(v*3.6) end v=m:drive(1/120,id,v,gas,slope or 0,box) t=t+1/120 s=s+v/120 end return t,s,v*3.6 end''')
# The brakes: those of the real one and a fifth more
print('motorbike    real m/s2   60-0 km/h in the game   before')
before=dict(Scoopy2017=6.8,Beat=6.6,Vario125=7.2,NMAX=7.6,XSR155=7.6,ZX25R=8.2)
for id in [i for i in G.Bikes.Order.values() if G.Bikes.kind(i)=='bike']:
    t,s,_=G.go(id,60,0,-1);real=G.Specs.of(id).brakes;v=60/3.6;print(f'     {id:12}{real:5.1f}{s:14.1f} m in {t:.2f} s{v*v/2/before[id]+v/12:12.1f} m')
    say(abs(G.Specs.stop(id)/real-1.2)<1e-6 and s<v*v/2/real+v*.05,id,'brakes a fifth harder than the real one')
t,s,_=G.go('ZX25R',100,0,-1);print(f'     ZX25R from 100 km/h: {s:.1f} m in {t:.2f} s');say(s<36,'ZX-25R stops from 100 km/h within 36 m')
r=L.eval('function() local m=Riding.new();m.brake=1;local w=0 for i=1,240 do w=m:steer(1/60,"ZX25R",20,1) end return math.abs(w) end')();say(r>.1,f'under full braking it can still turn: {math.degrees(r):.0f} degrees a second at 72 km/h')
# The gearbox
for id,to in(('Brio',100),('Xpander',100),('Pajero',100),('XSR155',100),('ZX25R',100)):
    auto,_,_=G.go(id,0,to,1);box=G.Gearbox.new();say(box.toggle(box,id,0) and box.manual and box.gear==1,id,'goes to manual in first')
    def pick(kmh,box=box,id=id):
        if box.hint(box,id,kmh)==1: box.shift(box,id,kmh,1)
    good,_,_=G.go(id,0,to,1,box,pick);used=box.gear;stay=G.Gearbox.new();stay.toggle(stay,id,0);_,_,most=G.go(id,0,400,1,stay)
    high=G.Gearbox.new();high.toggle(high,id,0);high.gear=4;slow,_,_=G.go(id,0,to,1,high)
    print(f'     0 to {to} km/h: automatic {auto:.1f} s, manual {good:.1f} s up to gear {used}, all in gear 4 {slow:.1f} s; first gear ends at {most:.0f} km/h')
    say(auto-.05<=good<auto*1.12 and slow>good*1.35 and abs(most-G.Gearbox.most(id,1))<2,id,'manual is as quick when changed in time, slow in too high a gear, and stops at the red line in first')
    say(not stay.shift(stay,id,0,-1) and stay.gear==1,'no gear below first');box.gear=3;say(not box.shift(box,id,G.Gearbox.most(id,2)*1.2,-1) and box.gear==3 and box.shift(box,id,G.Gearbox.most(id,2)*.7,-1),'refuses to change down when the engine would turn too fast')
    lo=G.Gearbox.new();lo.toggle(lo,id,0);lo.gear=2;f=G.Gearbox.most(id,2)*.9;_,a,_=G.go(id,f,f*.6,0,lo);lo.gear=4;_,b,_=G.go(id,f,f*.6,0,lo);say(a<b*.9,f'the engine brakes more in a low gear: {a:.0f} m in second, {b:.0f} m in fourth')
b=G.Gearbox.new();say(not b.toggle(b,'Scoopy2017',0) and not b.toggle(b,'Bus',0) and not b.manual,'a scooter and the bus have no gears to change')
say(abs(G.go('Scoopy2017',0,60,1,b)[0]-G.go('Scoopy2017',0,60,1)[0])<1e-6,'and ride as before')
# A car and motorbikes
L.execute(r'''function plow(big,kind,kmh,theirs) local v={kind=kind,type=kind=="Car" and "Xenia" or "Vario125"};local going=Vector3.new(0,0,-kmh*KMH_);local f,px,pz,_,standing=Parts.blow(v,going,0,-(theirs or 0)*KMH_,0,-1,(kmh-(theirs or 0))*KMH_,big)
 local x,z=Parts.busThrow(going,0,-1,0,-1,1,big.car and Parts.CAR_THROW);return f,Parts.plows(big,v,going.Magnitude),standing,math.sqrt(x*x+z*z)/KMH_,pz and kmh+pz/big.mass*-1/KMH_ end;CAR={long=8,wide=3.2,mass=950,car=true}''');G.KMH_=KMH
for kmh in(3,6,15,40,80,140):
    f,pl,st,th,_=G.plow(G.CAR,'Motorbike',kmh,0);print(f'     Brio at {kmh} km/h into a motorbike: force {f or 0:.0f}, ploughs {pl}, thrown at {th:.0f} km/h')
    if kmh>4: say(pl and not st and f>=G.Parts.FALL and th>kmh,'it goes over and flies off ahead of the car, which keeps its speed')
f,pl,*_=G.plow(G.CAR,'Motorbike',60,55);say(pl and f>=G.Parts.FALL,'also one that rides the same way, 5 km/h slower')
f,pl,*_=G.plow(G.CAR,'Car',60,0);say(not pl,'another car still costs speed')
# The keys
L.execute(r'''function press(k) local key=setmetatable({Name=k},{__eq=function(a,b) return a.Name==b.Name end});S.UserInputService.InputBegan:fire({KeyCode=key,UserInputType=Enum.UserInputType.Keyboard},false) end
function is(k,id) return Keys.is({KeyCode=Enum.KeyCode[k]},id) end
function lines() local o={} for _,r in ipairs(Hud.rows) do local key=r.button.Key.Text o[#o+1]=r.button.Text..(key~="" and ":  "..key or "") end return table.concat(o,"|") end''')
say(all(G['is'](k,i) for k,i in(('Z','SignalLeft'),('X','SignalRight'),('E','GearUp'),('Q','GearDown'),('M','Manual'),('P','Menu'),('H','Horn'))),'Z and X signal, Q and E change gear, M switches automatic and manual, P is the menu')
names=[k.key for k in G.Keys.List.values()];say(len(set(names))==len(names) and all(G.Keys.valid(k.id,k.key) for k in G.Keys.List.values()),len(names),'keys, none twice, all allowed')
say(G.Keys.set('Horn','J') and G['is']('J','Horn') and not G['is']('H','Horn') and 'Horn:  J' in G.lines(),'horn on J, and the menu says so')
say(G.Keys.set('Horn','Z') and G['is']('Z','Horn') and G['is']('J','SignalLeft'),'a key that is in use swaps')
say(not G.Keys.set('Horn','Escape') and not G.Keys.set('Horn','Space') and not G.Keys.set('Nonsense','K') and not G.Keys.valid('Horn','a b') and not G.Keys.valid('Horn',5),'Esc, Space and nonsense are refused')
L.execute('DEFERRED={};task.defer=function(f) DEFERRED[#DEFERRED+1]=f end;DONE=0;Keys.ask("Map",function() DONE=DONE+1 end);HELD=is("N","Map");press("Escape");press("K");STILL=Keys.asking();for _,f in ipairs(DEFERRED) do f() end')
say(not G.HELD and G.STILL=='Map' and G.DONE==1 and G['is']('K','Map') and G.Keys.asking() is None,'asks for a key: nothing else listens meanwhile, Esc does not count, K becomes the map')
L.execute('S.UserInputService._p.GetFocusedTextBox=function() end;S.UserInputService._p.GetLastInputType=function() return {Name="Keyboard"} end;DOWN={};S.UserInputService._p.IsKeyDown=function(_,k) return DOWN[tostring(k)]==true end')
say(tuple(G.Keys.drive(.5,-1))==(.5,-1),'gas and steering come from Roblox as long as those keys are the usual ones')
L.execute('Keys.set("Gas","I");DOWN[tostring(Enum.KeyCode.I)]=true;DOWN[tostring(Enum.KeyCode.D)]=true');say(tuple(G.Keys.drive(0,0))==(1,1) and G.Keys.drive(1,0)[1]==1,'gas on I: it works, and the old key no longer does')
L.execute('S.UserInputService._p.GetLastInputType=function() return {Name="Gamepad1"} end');say(tuple(G.Keys.drive(.3,.2))==(.3,.2),'a gamepad goes on as before')
L.execute('Keys.reset()');say(all(G.Keys.of(k.id)==k.key for k in G.Keys.List.values()) and all(s[1]=='key' for s in G.SENT.values()),'reset puts all of them back; the server was told',len(list(G.SENT.values())),'times')
# The driver's seat
L.execute(r'''function drive(id) ride(id);local looks=BIKE.Looks;BIKE:SetAttribute("x",1);player:SetAttribute("Bike",id);local sh=Instance.new("Part");sh.Name="Shell";sh.Size=Vector3.new(6,4,15);sh.Parent=BIKE end
ROOTED=true;workspace.CurrentCamera.CFrame=CFrame.new(0,5,5);CV.start(function() return ROOTED and ROOT or nil end,function() return false end)''')
def tolist(t):
    if lupa.lua_type(t)!='table': return t
    k=list(t.keys());return [tolist(t[i]) for i in range(1,len(k)+1)] if all(isinstance(q,int) for q in k) else {str(q):tolist(t[q]) for q in k}
def node(e):
    p=e._p;d={'c':p.ClassName}
    for k in('Text','TextSize','Rotation','BackgroundTransparency'):
        if p[k] is not None: d[k]=p[k]
    for k in('Position','Size'):
        if p[k] is not None and p.ClassName!='SurfaceGui': d[k]=tolist(p[k])
    for k in('BackgroundColor3','TextColor3'):
        if p[k] is not None: d[k]=[p[k].R,p[k].G,p[k].B]
    r=next((q for q in e._c.values() if q._p.ClassName=='UICorner'),None)
    if r: d['round']=tolist(r.CornerRadius)
    d['kids']=[node(q) for q in e._c.values() if q._p.ClassName!='UICorner'];return d
dump=sys.argv[sys.argv.index('--dump')+1] if '--dump' in sys.argv else None
gui=lambda n:next((g for g in G.player.PlayerGui._c.values() if g._p.Name==n),None)
for id in [i for i in G.Bikes.Order.values() if G.Bikes.kind(i)=='car']:
    G.drive(id)
    if not G.CV.inside(): G.CV.toggle()
    G.player.SetAttribute(G.player,'Signal',-1);G.CV.road('Jalan Boulevard Gading Serpong')
    for kmh,revs,gear,manual,hands in((0,800,1,False,0),(57,2600,3,True,.06)):
        G.CV.ride(kmh*KMH,.05,hands,.5,0);G.CV.engine(revs,gear,manual);G.NOW=G.NOW+1;G.frames(120)
        g=gui('Car speedometer');texts=[e.Text for e in g._c.values() if e._p.ClassName=='TextLabel'];needles=[e.Rotation for e in g._c.values() if e._p.Name=='Needle']
        top=dict(Xpander=220,Pajero=220,Calya=180,Ayla=180).get(id,200);want=[-125+250*revs/1000/(6 if id=='Pajero' else 8),-125+250*kmh/top]
        say(f'{kmh} km/h' in texts and ('3' if manual else 'N') in texts and ('MANUAL' if manual else 'AUTOMATIC') in texts and all(abs(a-b)<1 for a,b in zip(needles,want)),id,f'at {kmh} km/h and {revs} revs: needles at {needles[0]:.0f} and {needles[1]:.0f} degrees')
    f=next(f for f in G.workspace._c.values() if f._p.Name=='Driver view');n=len(list(f._c.values()));say(n<230,n,'parts in the cabin');say('Jalan Boulevard Gading Serpong' in [e.Text for e in gui('Car screen')._c.values() if e._p.ClassName=='TextLabel'],'the screen names the street')
    if dump:
        os.makedirs(dump,exist_ok=True);cam=G.workspace.CurrentCamera
        every=[*f._c.values()]+[p for p in G.BIKE.Looks._c.values() if (p._p.LocalTransparencyModifier or 0)<1]+[p for q in('Scenery','Ground') for p in G.workspace[q]._c.values()]
        json.dump(dict(camera=tolist(cam.CFrame),fov=cam.FieldOfView,parts=tolist(G.rows(L.table_from(every))),guis=[dict(at=tolist(g.Adornee.CFrame),size=[g.Adornee.Size.X,g.Adornee.Size.Y,g.Adornee.Size.Z],canvas=[g.CanvasSize.X,g.CanvasSize.Y],tree=node(g)) for g in(gui('Car speedometer'),gui('Car screen'))]),open(f'{dump}/{id}.json','w'))
L.execute('ROOTED=false;frames(3)');say(gui('Car speedometer') is None and gui('Car screen') is None and not any(f._p.Name=='Driver view' for f in G.workspace._c.values()),'out of the car: everything is taken away')
print('ALL OK' if ok else 'SOMETHING FAILED');sys.exit(not ok)
