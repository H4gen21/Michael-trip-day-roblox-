"""Checks the revs of the six motorbikes (src/shared/Engines.lua) against the real ones, without Roblox. usage: check_revs.py"""
import os
HERE=os.path.dirname(os.path.abspath(__file__));__file__=HERE+'/check_feel.py'
exec(open(__file__,encoding='utf-8').read().split("for id in('Scoopy2017','Brio'):")[0].split("for id in('XSR155','ZX25R'")[0])
L.execute('''
-- Held at one speed for 4 seconds: the revs, and the lowest and highest of the last one. gear: by hand
function at(id,kmh,gas,gear) local own=Engines.own();local r,low,high=0,1e9,0 for i=1,240 do r=own(1/60,id,kmh,gas,true,false,gear) if i>180 then low,high=math.min(low,r),math.max(high,r) end end return {r,low,high} end
-- From standing, full gas to the top, then no gas: by speed
function ride(id) local own=Engines.own();local v,o=0,{up={},down={},most=0} for i=1,60*60 do v=v+Specs.pull(id,v)/60*3.6;local r=own(1/60,id,v,1,true,false);o.up[math.floor(v)]=r;o.most=math.max(o.most,r) end
 o.top=v while v>0 do v=v-2.5/60*3.6;o.down[math.floor(v)]=own(1/60,id,math.max(v,0),0,true,false) end for i=1,60 do o.stop=own(1/60,id,0,0,true,false) end return o end
-- Seconds from idling to 90% of the way up with a turn of the throttle while standing, and back down
function blip(id) local own=Engines.own();local r for i=1,60 do r=own(1/60,id,0,0,true,false) end local idle=r;local top=at(id,0,1)[1];local a,b=0,0
 while r<idle+.9*(top-idle) and a<5 do r=own(1/60,id,0,1,true,false);a=a+1/60 end while r>idle+.1*(top-idle) and b<5 do r=own(1/60,id,0,0,true,false);b=b+1/60 end return a,b,top end''')
def near(a,b,part): return abs(a/b-1)<part
# What was measured or printed for the real one: speed, gear, revs
REAL=[('ZX25R',67,1,18000,'a test ride'),('ZX25R',100,3,15000,'a test ride'),('ZX25R',100,6,9500,'between the catalogue (9300) and a measurement (9700)')]
for id,kmh,gear,revs,who in REAL:
    r=G.at(id,kmh,.3,gear)[1];say(near(r,revs,.03),f'{id}, {kmh} km/h in gear {gear}: {r:.0f} revs, the real one {revs} ({who})')
for id,drive,turn,list_ in(('XSR155',73/24*48/14,3.14159*(.4318+2*.14*.7),(34/12,30/16,30/22,24/21,22/23,21/25)),('ZX25R',2.9*50/14,3.14159*(.4318+2*.15*.6),(2.928,2.055,1.619,1.333,1.153,1.037))):
    for gear,ratio in enumerate(list_,1):
        kmh=40 if gear>1 else 25;want=kmh/3.6*60/turn*drive*ratio;r=G.at(id,kmh,0,gear)[1];say(near(r,want,.025),f'{id}, gear {gear} at {kmh} km/h: {r:.0f} revs, by its gear ratios {want:.0f}')
for id,idle,limit in(('Scoopy2017',1700,9300),('Beat',1700,10000),('Vario125',1700,9800),('NMAX',1700,9800),('XSR155',1400,10500),('ZX25R',2000,18200)):
    q=G.ride(id);up=q.up;top=int(q.top)
    say(near(G.at(id,0,0)[1],idle,.01) and near(q.stop,idle,.02) and q.most<=limit+1,f'{id}: idles at {G.at(id,0,0)[1]:.0f}, back there after stopping, at most {q.most:.0f} of {limit} revs at {q.top:.0f} km/h')
    if id not in('XSR155','ZX25R'):
        say(max(up[v] for v in(40,50,60))-min(up[v] for v in(40,50,60))<100 and up[top-1]>up[60]*1.15,f'{id}: the belt holds {up[50]:.0f} revs from 40 to 60 km/h on full gas, then they rise to {up[top-1]:.0f}')
        say(G.at(id,50,.2)[1]<up[50]*.75 and q.down[8]<idle*1.6,f'{id}: {G.at(id,50,.2)[1]:.0f} revs at 50 km/h on a little gas; the clutch lets go before it stops')
    else:
        r=G.at(id,300,1,2);say(r[3]<=limit+1 and r[2]<limit-100 and r[2]>limit*.9,f'{id}: at the limiter by hand the revs flutter between {r[2]:.0f} and {r[3]:.0f}')
    a,b,t=G.blip(id);say(.08<a<.6 and .15<b<1.2,f'{id}: revs up to {t:.0f} in {a:.2f} s and back in {b:.2f} s while standing')
# How loud your own engine is at one speed, in the unit of Sound.Volume; of one in traffic too
L.execute('''
function loud(id,kmh,gas,traffic) local put=traffic and Instance.new("Part") or game:GetService("SoundService");for _,s in ipairs(put:GetChildren()) do if s.Name=="Engine" then s.Volume=0 end end
 local run=traffic and Engines.new(put).run or nil;local own=Engines.own()
 for i=1,240 do if run then run(1/60,id,kmh,gas,true,.35) else own(1/60,id,kmh,gas,true,false) end end
 local sum=0 for _,s in ipairs(put:GetChildren()) do if s.Name=="Engine" and s.IsPlaying then sum=sum+s.Volume^2 end end return math.sqrt(sum) end''')
db=lambda a,b:20*math.log10(a/b)
for id in('Scoopy2017','Beat','Vario125','NMAX','XSR155','ZX25R'):
    for gas,name in((1,'full gas'),(.25,'a little gas')):
        v={k:G.loud(id,k,gas) for k in(20,30,40,50,60,70,80,95)};r={k:round(db(x,v[30]),1) for k,x in v.items()}
        say(v[30]>0 and r[40]<1.5 and r[50]>1.8 and r[60]>4 and r[80]>6 and r[95]<9 and sorted(v.values())==list(v.values()),f'{id}, {name}: dB louder than at 30 km/h: {r}')
    a,b=G.loud(id,30,1,True),G.loud(id,80,1,True);say(0<db(b,a)<3,f'{id} in traffic: as before, {db(b,a):.1f} dB louder at 80')
print('ALL OK' if ok else 'SOMETHING FAILED');sys.exit(not ok)
