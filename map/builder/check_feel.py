"""Checks changing gear (src/shared/ShiftFeel.lua) and speed bumps (src/shared/SpeedBumps.lua) without Roblox: what each speed does to
the motorbike, a car and the bus, who falls and who never does.
usage: check_feel.py"""
import sys,re,os,glob,math,lupa.lua54 as lupa
HERE=os.path.dirname(os.path.abspath(__file__));ok=True
def say(good,*a):
    global ok
    ok&=bool(good);print('OK  ' if good else 'FAIL',*a,flush=True)
src={re.sub(r'(\.client|\.server)?\.lua$','',os.path.basename(f)):open(f,encoding='utf-8').read() for f in glob.glob(HERE+'/../../src/*/*.lua')}
L=lupa.LuaRuntime(unpack_returned_tuples=True);G=L.globals()
block=lambda f:re.findall(r"L\.execute\(r'''(.*?)'''\)",open(f'{HERE}/{f}',encoding='utf-8').read(),re.S)
L.execute(block('check.py')[0]);G.SRC=L.table_from(src);L.execute(block('check_view.py')[0])  # the same stand-in for Roblox as check_view.py
L.execute(r'''
Route=require("RouteData");M=Route.StudsPerMetre
Route.Bumps={{x=0,y=0,z=0,ux=0,uz=-1,half=20,kind="bump"},{x=500,y=0,z=0,ux=0,uz=-1,half=20,kind="tall"},{x=1000,y=0,z=0,ux=0,uz=-1,half=20,kind="rumble"}}
Feel=require("RideFeel");SpeedBumps=require("SpeedBumps");Crash=require("Crash");Shift=require("ShiftFeel");Gearbox=require("Gearbox");Engines=require("Engines");Specs=require("VehicleSpecs")
HEARD={};Crash.sound=function(k,_,loud) HEARD[#HEARD+1]=k end;FELL=nil;Crash.fall=function(_,going,force) FELL=force end
SpeedBumps.hopped=function(h) HOPPED=h end
-- Rides over the bump at x on a flat road, upright unless risk. dice: what math.random gives
function over(sort,x,kmh,risk,dice,fps)
 local real=math.random;math.random=function(...) return select("#",...)==0 and dice or real(...) end
 HEARD,FELL,HOPPED={},nil,nil;local dt=1/(fps or 60);local root=Instance.new("Part");root.CFrame=CFrame.new(x,2.4,30*M);root.Position=root.CFrame.Position;root.AssemblyLinearVelocity=Vector3.new(0,0,0)
 local v=kmh/3.6*M;local o={high=0,hop=0,nose=0,head=0,sway=0,air=0,knock=0,least=9};local y,z=2.4,30*M
 for i=1,math.ceil(25/dt) do NOW=NOW+dt;if z<-60*M or FELL then break end
  root.Position=Vector3.new(x,y,z);root.CFrame=CFrame.new(x,y,z);local up,knock
  v,up,knock=SpeedBumps.ride(sort,root,v,0,risk or 0,dt);Feel.step(dt);if up then y=y+up*dt;o.air=o.air+dt else y=2.4 end;z=z-v*dt
  o.high=math.max(o.high,(y-2.4)/M);o.hop=math.max(o.hop,Feel.hop);o.nose=math.max(o.nose,math.abs(SpeedBumps.nose()));o.head=math.max(o.head,Feel.head().Magnitude/M);o.sway=math.max(o.sway,math.abs((SpeedBumps.sway())));o.knock=math.max(o.knock,knock or 0);o.least=math.min(o.least,y)
 end
 o.kmh,o.fell,o.sounds,o.hopped,o.rest=v/M*3.6,FELL,table.concat(HEARD," "),HOPPED,Feel.hop+Feel.head().Magnitude;math.random=real return o end''')
deg=math.degrees
def line(k): return f'{k.kmh:.0f} km/h after, {k.high*100:.0f} cm up for {k.air:.2f} s, rider {k.hop*100:.0f} cm off the seat, nose {deg(k.nose):.1f}, sways {deg(k.sway):.0f} degrees, head moves {k.head*100:.0f} cm, sounds: {k.sounds}'
for kind,x,slow,mid,fast,mad in(('bump',0,18,36,62,110),('tall',500,7,18,38,80)):
    a,b,c,d=(G.over('bike',x,v,0,0) for v in(slow,mid,fast,mad))
    say(abs(a.kmh-slow)<.1 and a.high==0 and a.hop==0 and deg(a.nose)<2 and 'thump' in a.sounds,f'{kind} at {slow}: a gentle rock;',line(a))
    say(b.high==0 and .05<b.hop<.3 and 'seat' in b.sounds and not b.fell and b.kmh<mid,f'{kind} at {mid}: off the seat;',line(b))
    say(c.high>.1 and not c.fell and 'landing' in c.sounds and deg(c.sway)>3,f'{kind} at {fast}: it jumps, nobody falls even with bad luck;',line(c))
    say(d.fell and d.high>.3 and d.high<1.2,f'{kind} at {mad}: thrown off;',line(d))
    lucky=G.over('bike',x,mad,0,.99);say(not lucky.fell and abs(lucky.rest)<1e-2,f'{kind} at {mad} with luck: stays on, and everything comes to rest;',line(lucky))
    worst=[v for v in range(4,140,2) if G.over('bike',x,v,1,0).fell];say(min(worst)>{'bump':60,'tall':36}[kind],f'{kind}: nobody falls below {min(worst)} km/h, even leaning and braking')
    for sort in('car','bus'):
        rs=[(v,G.over(sort,x,v,1,0)) for v in(slow,mid,fast,mad)]
        say(all(not r.fell and r.hop==0 and 'thump' in r.sounds for _,r in rs) and (rs[3][1].high>0)==(sort=='car') and rs[3][1].high<d.high*.6 and rs[3][1].nose<d.nose,f'{kind}, {sort}: nobody falls;',[(v,f'{r.kmh:.0f} km/h after, {r.high*100:.0f} cm up, nose {deg(r.nose):.1f}') for v,r in rs])
    say(all(G.over('bike',x,v,0,.99,fps).sounds.startswith('thump') for v in(20,60,120) for fps in(15,30,144)),f'{kind}: never missed, at 15 to 144 frames per second')
say(G.over('bike',700,120,1,0).sounds=='','no bump: nothing')
L.execute('R_=Instance.new("Part");R_.Position=Vector3.new(1000,2.4,0);R_.AssemblyLinearVelocity=Vector3.new(0,0,0);HEARD={};MOST=0;for i=1,60 do NOW=NOW+1/60;MOST=math.max(MOST,math.abs(SpeedBumps.rumble("bike",R_,40/3.6*M,1/60))) end')
say(0<deg(G.MOST)<1.4 and 8<len(list(G.HEARD.values()))<16,f'rumble strip: {deg(G.MOST):.1f} degrees, {len(list(G.HEARD.values()))} rattles a second')
# Changing gear
L.execute(r'''
function shift(id,from,to,manual,kmh,gas,strength)
 player:SetAttribute("Kick",strength);local box=Gearbox.new();box.manual,box.gear=manual,to;local own=Engines.own();local o={clutch=0,foot=0,lost=0,nose=0,head=0,long=0,revs={}}
 Feel.rest();for i=1,90 do own(1/60,id,kmh,gas,true,false,from) end;Shift.run(1/60,id,from,manual,kmh,gas,box)
 for i=1,60 do local r=own(1/60,id,kmh,gas,true,false,to);Shift.run(1/60,id,to,manual,kmh,gas,box);Feel.step(1/60);o.revs[i]=r
  o.clutch=math.max(o.clutch,Feel.clutch);if math.abs(Feel.foot)>math.abs(o.foot) then o.foot=Feel.foot end;o.lost=o.lost+(box.cut or 0)/60;o.nose=math.max(o.nose,math.abs(Feel.nose));o.head=math.max(o.head,Feel.head().Magnitude/M);if Feel.clutch>0 then o.long=i/60 end end
 o.rest=Feel.clutch+math.abs(Feel.foot)+math.abs(Feel.nose)+(box.cut or 0);return o end''')
for id in('XSR155','ZX25R'):
    u,d,a,n=G.shift(id,2,3,True,45,1,2),G.shift(id,3,2,True,45,0,2),G.shift(id,2,3,False,45,1,2),G.shift(id,2,3,True,45,1,0)
    r=list(u.revs.values());q=list(d.revs.values())
    say(u.clutch>.95 and u.foot>.95 and .05<u.lost<.16 and deg(u.nose)<1 and .004<u.head<.03 and u.rest==0 and u.long<.42,f'{id}, up by hand: {u.lost*1000:.0f} ms of drive lost, clutch for {u.long:.2f} s, nose {deg(u.nose):.2f} degrees, head {u.head*100:.1f} cm')
    say(r[0]>r[17]*1.1 and abs(r[17]/r[-1]-1)<.08,f'{id}: revs {r[0]:.0f} fall to {r[17]:.0f} in 0.3 s')
    say(d.foot<-.95 and max(q)>q[-1]*1.03 and d.lost==0,f'{id}, down by hand: revs {q[0]:.0f} blip to {max(q):.0f} and settle at {q[-1]:.0f}')
    say(a.lost==0 and a.clutch>.5 and a.head<u.head*.6 and a.nose<u.nose*.6,f'{id}, automatic: softer, no drive lost, head {a.head*100:.1f} cm')
    say(n.head==0 and n.nose==0 and n.clutch>.95,f'{id}, camera kick off: the hand still moves, the view does not')
# An automatic: full gas to a speed, let go, roll out. How often it changes, and the shortest time between two
L.execute(r"""
function auto(id,brake)
 local own=Engines.own();local v,t,last,o=0,0,nil,{n=0,least=9,up=0,top=0,best=0};local was
 while t<60 and (t<14 or v>0.5) do local gas=t<14 and 1 or 0;v=gas==1 and v+Specs.pull(id,v)/60*3.6 or math.max(v-(brake and Specs.stop(id) or 1.2)/60*3.6,0);t=t+1/60
  local r,g=own(1/60,id,v,gas,true,false);o.best=math.max(o.best,r)
  if was and g~=was then o.n=o.n+1;if last then o.least=math.min(o.least,t-last) end last=t;if gas==0 and g>was then o.up=o.up+1 end end;was=g;o.top=math.max(o.top,g) end
 for i=1,45 do local _,g=own(1/60,id,0,0,true,false);was=g end o.gear=was return o end""")
for id in('XSR155','ZX25R','Brio'):
    for brake in(False,True):
        q=G.auto(id,brake);say(q.least>.45 and q.gear==1 and q.top>=4 and q.up<=3 and q.best<=G.Gearbox.redline(id)*1.02,f'{id}, automatic, full gas and then {"brakes" if brake else "rolls out"}: {q.n} changes up to gear {q.top}, {q.up} of them up after letting go, at least {q.least:.2f} s apart, at most {q.best:.0f} revs')
for id in('Scoopy2017','Brio'):
    s=G.shift(id,2 if id=='Brio' else 1,3 if id=='Brio' else 1,id=='Brio',45,1,2);say(s.clutch==0 and s.head==0 and s.lost==0,f'{id}: none of it')
print('ALL OK' if ok else 'SOMETHING FAILED');sys.exit(not ok)
