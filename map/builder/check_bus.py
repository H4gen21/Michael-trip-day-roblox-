"""Tests a map with the Transjakarta buses, without Roblox: clearance, stops, timetable, and a trip to Stasiun Palmerah and back.
usage: check_bus.py FILE [fit|ground|time|bring|ride ...]   (the parts can run side by side)"""
import sys,os,re,math,collections,lxml.etree as ET,numpy as np
import shapely,shapely.ops;from shapely.geometry import Polygon,Point,LineString,box;from shapely.strtree import STRtree
import lupa.lua54 as lupa
f=sys.argv[1];what=set(sys.argv[2:]) or {'fit','ground','time','bring','ride'};M=1/.28;ok=True
def say(good,*a):
    global ok
    ok&=bool(good);print('OK  ' if good else 'FAIL',*a,flush=True)
P=[];TAR=[];long=[];src={};refs=set();n=0
for _,i in ET.iterparse(f,tag='Item',huge_tree=True):
    n+=1;refs.add(i.get('referent'));p={c.get('name'):c for c in i.find('Properties')};k=i.get('class')
    if 'size' in p and max(float(c.text) for c in p['size'])>2048: long.append(p['Name'].text)
    if k.endswith('Script'): src[p['Name'].text]=p['Source'].text or ''
    if k=='Part' and ('road' in p['Name'].text.lower() or p['Name'].text=='Joint'): cf=[float(c.text) for c in p['CFrame']];TAR.append((p['Name'].text,np.array(cf[:3]),np.array(cf[3:]).reshape(3,3),np.minimum([float(c.text) for c in p['size']],2048),False))
    if k in('Part','SpawnLocation','WedgePart') and ('CanCollide' not in p or p['CanCollide'].text=='true'):
        cf=[float(c.text) for c in p['CFrame']];P.append((p['Name'].text,np.array(cf[:3]),np.array(cf[3:]).reshape(3,3),np.minimum([float(c.text) for c in p['size']],2048),k=='WedgePart'))
say(n==len(refs),n,'items, no repeated ids')
say(not long,'no part is over 2,048 studs, where Studio would cut it',long[:4])
odd=[(q[0],q[3]) for q in P if abs(np.linalg.det(q[2])-1)>2e-3 or max(q[3])>2048 or not np.isfinite(q[1]).all()];say(not odd,len(P),'solid parts have valid shapes',odd[:4])
SH=[];LO=[];HI=[]
for nm,c,r,s,wedge in P:
    k=np.array([[a,b,d] for a in(-.5,.5) for b in(-.5,.5) for d in(-.5,.5) if not wedge or b<0 or d>0])*s@r.T+c;SH.append(shapely.convex_hull(shapely.MultiPoint(k[:,[0,2]])));LO.append(k[:,1].min());HI.append(k[:,1].max())
tree=STRtree(SH)
def levels(j,x,z):
    # lowest and highest height of a part at one spot
    _,c,r,s,wedge=P[j]
    k=0 if wedge else int(np.argmax(abs(r[1])));up=r[:,k]  # the land is made of wedges lying on their side
    if abs(up[1])<.5: return LO[j],HI[j]
    y=c[1]+((c[0]-x)*up[0]+(c[2]-z)*up[2])/up[1];return max(LO[j],y-s[k]/2/abs(up[1])),min(HI[j],y+s[k]/2/abs(up[1]))
# the stand-in for the Roblox API is the one that check_rail.py uses
import mock_net
mock=re.search(r"L\.execute\(r'''(.*?)'''\)",open(os.path.dirname(os.path.abspath(__file__))+'/check_rail.py',encoding='utf-8').read(),re.S)[1]
L=lupa.LuaRuntime();L.execute(mock);L.execute(mock_net.TASKS);G=L.globals();G.SRC=L.table_from(src)
L.execute(r'''
do local I=getmetatable(player);local old=I.__index;I.__index=function(o,k) if k=="OnClientEvent" or k=="PreRender" or k=="Triggered" or k=="PlayerAdded" or k=="CharacterAdded" then o._s[k]=o._s[k] or signal() return o._s[k] end if k=="GetPlayers" then return function() return {player} end end if k=="GetAttributeChangedSignal" then return function(self,n) self._s["attr_"..n]=self._s["attr_"..n] or signal() return self._s["attr_"..n] end end if k=="GetAttribute" then return function(self,n) return self._p["attr_"..n] end end return old(o,k) end end
math.atan2=math.atan2 or math.atan
table.clone=function(t) local c={} for k,v in pairs(t) do c[k]=v end return c end
typeof=function(v) return type(v)=='table' and rawget(v,'X') and 'Vector3' or type(v) end
script={WaitForChild=function(_,k) return k end}
local loaded={};require=function(m) if type(m)~="string" then m=m.Name end if not loaded[m] then loaded[m]=assert(load(assert(SRC[m],"no module "..tostring(m)),m))() end return loaded[m] end
Obj("BusData").Parent=game:GetService("ReplicatedStorage");Obj("BusModel").Parent=S.ReplicatedStorage;for _,n in ipairs({"BusSeats","BusRuns","RunControl","Riders",SRC.RouteData and "RouteData" or nil}) do Obj(n).Parent=S.ReplicatedStorage end;Obj("Hud").Parent=S.ReplicatedStorage;game:GetService("TextService").GetTextSize=function(_,t,size,_,room) local n=0 for l in (t.."\n"):gmatch("(.-)\n") do n=n+math.max(1,math.ceil(#l*7/room.X)) end return {Y=n*size} end;BUS=require("BusData")
assert(load(SRC.BusServer,"server"))()
assert(load(SRC.Bus.."\nAPI={state=state,buses=buses,busFrame=busFrame,lines=lines,nextArrival=nextArrival,clock=clock,riding=function() return riding end,status=function() return chip.label.Text end,press=function(i) chip.buttons[i].Activated:fire() end,button=function(i) return chip.buttons[i].Visible and chip.buttons[i].Text end,at=at,places=calls,pools={detailPool,simplePool,carPool},shape=shape}","bus"))()
function frame(dt) NOW=NOW+dt;TICK();workspace.CurrentCamera.CFrame=HRP.CFrame*CFrame.new(0,3,0);S.RunService.PreSimulation:fire(dt) end
function mul(a,b) return a*b end''')
A=G.API;B=G.BUS;F=B.Floor;lines=list(A.lines.values())[:4];xyz=lambda v:np.array([v.X,v.Y,v.Z])
pose=lambda l,s:A.busFrame(L.table_from({'line':l,'s':s}))
def put(cf,x,y,z): return G.mul(cf,G.CFrame.new(x*M,y*M,z*M))
if 'fit' in what:
    for l in lines:
        t=l.track;hits=collections.Counter();where=[];low=[];gap=[];s=6*M
        while s<t.length-6*M:
            cf=pose(l,s);c=[xyz(G.mul(cf,G.CFrame.new(x*M,0,z*M)).Position) for x,z in((-1.27,-6),(1.27,-6),(1.27,6),(-1.27,6))];o=Polygon([(p[0],p[2]) for p in c]);y=xyz(cf.Position)[1];up=xyz(cf.LookVector)
            for j in tree.query(o,predicate='intersects'):
                if LO[j]>y+7*M or HI[j]<y-3*M: continue
                a=SH[j].intersection(o);q=a.representative_point();d=q.x-xyz(cf.Position)[0];dz=q.y-xyz(cf.Position)[2];road=y+(d*up[0]+dz*up[2])*up[1]/max(1e-6,up[0]**2+up[2]**2);lo,hi=levels(j,q.x,q.y)
                if hi>road+.28*M and lo<road+3.75*M: hits[P[j][0]]+=1;where.append((P[j][0],round(s/M),round((lo-road)/M,2),round((hi-road)/M,2),round(a.area/M/M,2)))
            s+=6*M
        say(not hits,l.id,f'{t.length/M/1000:.1f} km, solid things in the way of the bus:',dict(hits),[next(w for w in where if w[0]==k) for k in hits])
        # the ground must stay below the road
        bad=[]
        for s in np.arange(10*M,t.length-10*M,11*M):
            p=xyz(A.at(t,float(s)))
            for j in tree.query(Point(p[0],p[2]),predicate='intersects'):
                if P[j][0]=='Ground' and HI[j]>p[1]-.02*M and LO[j]<p[1]:
                    h=levels(j,p[0],p[2])[1]
                    if h>p[1]-.02*M and h<p[1]+3*M: bad.append((round(float(s)/M),round((h-p[1])/M,2)))
        say(len(bad)<3,l.id,'spots where the ground pokes through the road:',len(bad),bad[:6])
        for st in l.stops.values():
            cf=pose(l,st.s);y=xyz(cf.Position)[1];miss=[]
            for x,z in(((1.75,4.62),(1.75,.4)) if st.right else ((-1.95,-4.2),)):
                q=xyz(put(cf,x,0,z).Position);top=[levels(j,q[0],q[2])[1]-y for j in tree.query(Point(q[0],q[2]),predicate='intersects')];want=F*M if st.right else .07*M;top=[h for h in top if h<want+1.5*M];h=max(top,default=-99)
                if abs(h-want)>.2*M: miss.append((z,round(h/M,2)))
                gate=[P[j][0] for j in tree.query(Point(q[0],q[2]).buffer(.35*M),predicate='intersects') if HI[j]>y+want+.3*M and LO[j]<y+want+1.8*M]
                if gate: miss.append(gate)
            say(not miss,l.id,st.name,'doors open onto the '+('platform' if st.right else 'pavement'),miss or '')
if 'ground' in what:
    # solid ground and a drawn road under the whole width of the bus, all the way, and ground around every stop
    n=len(P);P+=TAR
    for nm,c,r,s,_ in TAR: k=np.array([[a,b,d] for a in(-.5,.5) for b in(-.5,.5) for d in(-.5,.5)])*s@r.T+c;SH.append(shapely.convex_hull(shapely.MultiPoint(k[:,[0,2]])));LO.append(k[:,1].min());HI.append(k[:,1].max())
    all_=STRtree(SH);STEP=3  # studs; seams under a tenth of a stud do not count
    def runs(b):  # neighbouring spots as stretches: from metre, length
        o=[]
        for s in sorted(set(b)):
            if o and s-o[-1][1]<=STEP*1.5: o[-1][1]=s
            else: o.append([s,s])
        return [(round(a/M),round((e-a+STEP)/M,1)) for a,e in o]
    for l in lines:
        t=l.track;S=np.arange(STEP,t.length-STEP,STEP);hole=[];bare=[];Q=[];W=[]
        for s in S:
            p,q=xyz(A.at(t,float(s))),xyz(A.at(t,float(s)+2));d=(q-p)/np.linalg.norm((q-p)[[0,2]])
            for x in(-1.2,0,1.2): Q.append((p[0]-d[2]*x*M,p[2]+d[0]*x*M));W.append((float(s),p[1]))
        near=collections.defaultdict(list)
        for i,j in zip(*all_.query(shapely.points(Q),predicate='dwithin',distance=.1)): near[i].append(int(j))
        for i,(s,y) in enumerate(W):
            h=[(levels(j,*Q[i])[1]-y,j>=n) for j in near[i] if LO[j]<y+M and HI[j]>y-3*M]
            if not any(not tar and -.6*M<v<.3*M for v,tar in h): hole.append(s)
            if not any(-.25*M<v<.3*M for v,tar in h if tar): bare.append(s)
        say(not hole,l.id,len(S),'spots along the way; stretches without solid ground (metre, length):',runs(hole)[:12]);say(not bare,l.id,'stretches without a drawn road:',len(runs(bare)),runs(bare)[:12])
        # and the land beside the road, out to 60 m, closer together near the bus. The far ground lies 3 m down and would hide a hole
        q=[];e=[]
        for s in np.arange(10*M,t.length-10*M,2*M):
            a,b=xyz(A.at(t,float(s))),xyz(A.at(t,float(s)+2));d=(b-a)/np.linalg.norm((b-a)[[0,2]])
            for x in(*range(-60,-20,6),*range(-20,21,2),*range(24,61,6)): q.append((a[0]-d[2]*x*M,a[2]+d[0]*x*M));e.append((round(float(s)/M),x))
        I,J=tree.query(shapely.points(q),predicate='dwithin',distance=.1);full={int(i) for i,j in zip(I,J) if P[j][0]!='Far ground'};bad=[e[i] for i in range(len(q)) if i not in full];say(not bad,l.id,len(q),'spots beside the road, without anything solid:',len(bad),bad[:8])
    for i,p in B.Places.items():
        miss=0;X=np.arange(-10*M,10*M+1,3);q=[(p.x+a,p.z+b) for a in X for b in X];got=collections.defaultdict(list)
        for a,j in zip(*tree.query(shapely.points(q),predicate='dwithin',distance=.1)): got[a].append(levels(int(j),*q[a])[1]-p.y)
        miss=sum(not any(-8*M<h<1.5*M for h in got[a]) for a in range(len(q)))
        feet=any(abs(h)<.15*M for h in (levels(int(j),p.x,p.z)[1]-p.y for j in tree.query(Point(p.x,p.z),predicate='intersects')));say(not miss and feet,p.name,'ground around the stop',len(q),'spots, holes:',miss,'' if feet else 'nothing where the player arrives')
if 'time' in what:
    for l in lines:
        n=len(l.stops);due=l.first;t=l.enter+.01;last=None;jump=0;acc=0;seen=[]
        while t<=l.exit:
            o=A.state(l,due,due+t)
            if not o: break
            if last is not None: jump=max(jump,abs(o.s-last[0])/M);acc=max(acc,abs(o.speed-last[1])/M/.25)
            if o.doors>0 and o.speed>0: jump=99
            if o.doors==1 and (not seen or seen[-1]!=o.at): seen.append(o.at)
            last=(o.s,o.speed);t+=.25
        say(jump<23*.25+.1 and acc<2 and seen==list(range(1,n+1)),l.id,f'{n} stops, {l.enter:.0f} to {l.exit:.0f} s, largest step in a quarter second {jump:.1f} m, strongest braking {acc:.2f} m/s2');print('     first bus:',', '.join(f'{l.stops[i].name} {int((due+l.arrive[i])//3600):02d}:{int((due+l.arrive[i])//60)%60:02d}' for i in range(1,n+1)))
    # two buses never overlap, over a whole day
    clash=collections.Counter();most=0
    for k in range(0,86400,20):
        o=[(q.line.id,q.s,q) for q in A.buses(86400+k).values()];most=max(most,len(o));c=[(i,xyz(A.busFrame(q).Position)) for i,_,q in o]
        for a in range(len(c)):
            for b in range(a):
                if np.linalg.norm(c[a][1]-c[b][1])<12*M: clash[c[a][0],c[b][0],tuple((c[a][1]/M//50*50).astype(int))]+=1
    say(sum(clash.values())<30,'at most',most,'buses out at once; moments in a day when two overlap:',sum(clash.values()),dict(clash.most_common(4)))
    say(not len(A.buses(86400+3*3600)),'no buses at 03:00')
if 'bring' in what:
    # calls to one stop after another, as fast as a player can: each one has to work, and buses of a line never end up inside each other
    import random;rnd=random.Random(4);L.execute(r'''TOLD={};local I=getmetatable(player);local old=I.__index;I.__index=function(o,k) if k=="FireClient" then return function(_,p,...) TOLD[#TOLD+1]=table.concat({...}," ") end end return old(o,k) end
function call(line,i) TOLD={};local p=BUS.Places[line.stops[i].place];HRP.CFrame=CFrame.new(p.x,p.y+3,p.z);S.ReplicatedStorage.BusEvent.OnServerEvent:fire(player,"bring",line.id,i) end''')
    def apart(): o=[(q.line.id,q.s/M) for q in A.buses(A.clock()).values()];return min((abs(a[1]-b[1]) for i,a in enumerate(o) for b in o[:i] if a[0]==b[0]),default=1e9)
    waits=[];said=collections.Counter();near=1e9;n0=len(A.buses(A.clock()))
    for n in range(200):
        l=lines[rnd.randrange(4)] if n>=80 else lines[n//20];i=rnd.randint(1,len(l.stops)-1) if n>=80 else 2
        w0=A.nextArrival(l,i,A.clock())[0]
        if w0 is None: continue
        G.call(l,i);w=A.nextArrival(l,i,A.clock())[0];said.update(G.TOLD.values())
        if w0>15: waits.append((round(w),l.id,i,round(w0)))
        for _ in range(rnd.choice([1,8,30,45])): G.NOW+=2;G.TICK();near=min(near,apart())
    say(max(waits)[0]<=130,len(waits),'calls, the bus is there after',round(sum(w[0] for w in waits)/len(waits)),'s on average; the longest:',sorted(waits)[-3:],'messages:',dict(said),'buses out:',n0,'then',len(A.buses(A.clock())))
    say(near>12,f'the closest two buses of a line came to each other: {near:.0f} m')
if 'ride' in what:
    place=lambda line,name:next(z.place for z in A.lines[line].stops.values() if z.name==name)
    def go(line,name): G.NOW+=3;G.S.ReplicatedStorage.BusEvent.OnServerEvent.fire(G.S.ReplicatedStorage.BusEvent.OnServerEvent,G.player,'go',place(line,name));[G.frame(1/30) for _ in range(12)]
    def leg(line,start,end,route):
        go(line,start);first=A.status();l=A.lines[line];bs=[i for i in(1,2) if A.button(i)==f'Bring the {route}'];
        if bs: A.press(bs[0])
        b=None
        for _ in range(60*20*20):
            G.frame(1/20);b=next((o for o in A.buses(A.clock()).values() if o.line.id==line and o.at and o.doors==1 and o.line.stops[o.at].name==start),None)
            if b: break
        cf=A.busFrame(b);q=xyz(put(cf,.05,F/M+.85,2).Position);G.HRP.CFrame=G.CFrame.new(*map(float,q));due=b.due;off=0;tip=0;seen=[];texts=[]
        for i in range(90000):
            G.frame(1/20);r=A.riding()
            if not r: break
            o=A.state(l,due,A.clock())
            if not o: break
            p=A.busFrame(o);q=xyz(p.PointToObjectSpace(p,G.HRP.CFrame.Position))/M;off=max(off,abs(q[0]-.05),abs(q[2]-2),abs(q[1]-F/M-.85))
            tip=max(tip,abs(1-G.HRP.CFrame[8]))
            if o.at and (not seen or seen[-1]!=l.stops[o.at].name): seen.append(l.stops[o.at].name)
            if i%6==0 and (not texts or texts[-1]!=A.status()): texts.append(A.status())
            if o.at and seen[-1]==end and o.doors==1: break
            if (o.at and o.doors==1 or not o.at and o.speed>9*M) and i%10==9 and A.button(1): A.press(1)
        [G.frame(1/20) for _ in range(8)];say(seen and seen[0]==start and seen[-1]==end and off<.15 and tip<1e-3,f'{route}: rode {len(seen)} stops from {start} to {seen and seen[-1]}, drifted {off:.2f} m inside the bus; at the stop it said',first.replace('\n',' | '));print('     then:',A.status().replace('\n',' | '),'  on the way:',texts[len(texts)//2].replace('\n',' | '))
    leg('s61e','Flavor Bliss','Petamburan','S61');say(G.player._p['attr_OnBus'],'other scripts can tell that the player is on a bus')
    for _ in range(200*20):
        G.frame(1/20)
        if not A.riding(): break
    p=B.Places[place('s61e','Petamburan')];say(np.linalg.norm(xyz(G.HRP.CFrame.Position)-np.array([p.x,p.y,p.z]))<8*M,'who stays on past the last stop is put back at Petamburan')
    leg('9ep','Petamburan','St. Palmerah 1','9E');leg('9ek','Ps. Palmerah','Kemanggisan Arah Utara','9E');leg('s61w','Kemanggisan Arah Utara','Flavor Bliss','S61')
    say(True,'buses and cars made (detailed, plain, cars):',[p.made for p in A.pools.values()])
sys.exit(not ok)
