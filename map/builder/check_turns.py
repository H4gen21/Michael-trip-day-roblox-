"""How the cars of the traffic move on a player's screen, without Roblox: do they roll round bends and into other lanes like a
car, or slide sideways, jump, or go round faster than they could?
usage: check_turns.py FILE [KM ...]   (a map with the commute; takes the scripts from src/; under a minute)"""
import sys,os,math,time
HERE=os.path.dirname(os.path.abspath(__file__));places=[float(a) for a in sys.argv[2:]] or [2.5,3.15,9.5,20.3,25.4]
t=open(HERE+'/check_two.py',encoding='utf-8').read()  # the world with a server and players of check_two.py
exec(t[t.index('import sys,re'):t.index('def bytes_of')].replace('local function post()','function post()'))
G.CLOCK=time.perf_counter;G.ACROSS=lambda *a:False
L.execute(r'''
-- The cars near w: number, life, place in metres, angle, speed in m/s, metres from the middle to the back axle
function cars(w) local o={} local at=w.root.Position
 for id,v in pairs(w.seen) do if v.active and v.x and v.yaw and v.kind=="Car" and not v.crash and not v.knock and (v.x-at.X)^2+(v.z-at.Z)^2<(140*M)^2 then
  o[#o+1]=string.format("%d %d %.4f %.4f %.5f %.3f %.3f",id,v.life,v.x*.28,v.z*.28,v.yaw,v.speed*.28,v.axles*.14) end end return table.concat(o,";") end
-- 60 frames a second, now and then a late one
function watch(seconds,each) local t=0 while t<seconds do local dt=1/60+(math.random()<.06 and .03 or 0);t=t+dt;NOW=NOW+dt;post();server.beat:fire(dt);people.ana.beat:fire(dt);each(dt) end end''')
wrap=lambda a:(a+math.pi)%(2*math.pi)-math.pi
n=slides=pulls=jumps=0;most=0;secs=0;last={};ana=None
def each(dt):
    global n,slides,pulls,jumps,most,secs,last
    now={}
    for q in filter(None,G.cars(ana).split(';')):
        i,life,x,z,yaw,speed,b=map(float,q.split());now[i,life]=x,z,yaw;p=last.get((i,life))
        if not p: continue
        # how the back axle moved: along the car, and sideways
        rx=x+math.sin(yaw)*b-p[0]-math.sin(p[2])*b;rz=z+math.cos(yaw)*b-p[1]-math.cos(p[2])*b;turn=wrap(yaw-p[2]);mid=p[2]+turn/2;mx,mz=-math.sin(mid),-math.cos(mid)
        pull=abs(turn*(rx*mx+rz*mz))/dt/dt;n+=1;secs+=dt;slides+=abs(rx*mz-rz*mx)/dt>.3;pulls+=pull>6;most=max(most,pull);jumps+=math.hypot(x-p[0],z-p[1])>speed*dt*1.6+.35
    last=now
for km in places:
    if ana is None: ana=G.join('ana',km*1000/.28,-1.5);G.people.budi=L.table_from({'gone':True})
    ana.s=km*1000/.28;ana.stands=True;ana.careful=True;ana.put();G.run(12);last={};G.watch(25,each)
say(secs>600,f'{secs/60:.0f} minutes of cars, near km '+', '.join(f'{k:g}' for k in places))
say(slides<.015*n,f'sliding sideways {100*slides/n:.2f}% of the time')
say(pulls<.005*n,f'round a bend with more than 6 m/s2 sideways {100*pulls/n:.2f}% of the time, at most {most:.1f}')
say(jumps<=secs/60*.3,f'{jumps} jumps')
print('ALL OK' if ok else 'SOMETHING FAILED');sys.exit(not ok)
