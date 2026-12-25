"""Street detail that the player's own computer draws near the rider: trees, palms, lamp posts, poles with cables,
kerbs, shop fronts, windows, roofs and signs. This file only decides what stands where; the shapes are in
src/client/Street.client.lua. The look of each stretch follows public street photos (KartaView, mostly 2020);
the exact spot of a single tree or pole is not real. Shop names and their places come from Overture Maps."""
import json,math,os,random,re
import numpy as np,shapely
from shapely.geometry import LineString,Point
from shapely.strtree import STRtree
SPM=1/.28;CELL=250
# per stretch: up to which km, tree at the side and its spacing in metres, tree on the median, lamp posts, power poles, striped kerb, stalls, share of shops, upright banners, size of the trees, size of those on the median, a second row further back (tree, spacing, size), other side of the road (tree, spacing, size) if it differs
S_=lambda to,tree=None,every=0,mid=None,mevery=0,lamp=0,pole=0,kerb=False,stall=0,shop=.45,flag=0,big=1,mbig=1,back=None,other=None:dict(big=big,mbig=mbig,back=back,other=other,flag=flag,to=to,tree=tree,every=every,mid=mid,mevery=mevery,lamp=lamp,pole=pole,kerb=kerb,stall=stall,shop=shop)
MOVED=0  # metres the start of the commute moved forward since the km below were noted; set by build_section.py
CLUSTER=Point(0,0).buffer(0)  # housing sectors, where hardly any house has a shop; set by build_section.py
LOOK={'main':[S_(.4,'T',30,None,0,0,34,shop=.03,big=.5),S_(1.03,'T',12,'T',12,40),S_(1.12,'P',12,'P',12,36,flag=22),S_(1.72,'T',22,'T',14,40,flag=30),S_(2.1,None,0,None,0,30),S_(2.9,'T',14,'P',10,40,shop=.8,big=1.2),S_(3.55,'C',7,'T',22,40),
  S_(4.2,'P',12,'T',26,40,shop=.3),S_(5.7,'T',34,'T',30,40,40,True,90,.75),
  # Alam Sutera, from the tree notes: mostly wide rain trees in single rows
  S_(5.97,'T',75,'T',20,40,40,True,90,.75,big=.8,mbig=.65,other=(None,0,1)),S_(6.03,None,0,None,0,36),S_(6.3,'T',12,'P',10,36,big=1.55,back=('T',10,.95),other=('T',12,1.45)),S_(6.4,'T',14,'T',14,36,big=1.4,mbig=.7,other=('T',13,1.5)),
  S_(6.8,'C',6.5,'T',12,36,big=.9,mbig=1.3,other=('C',7,.9)),S_(7.1,'T',13,'T',12,36,big=1.5,mbig=1.35,back=('T',14,1.2),other=('T',7,.85)),S_(7.2,'T',16,'T',16,36,big=1.1),S_(7.35,'T',8,'T',12,36,big=1,mbig=1.35,other=('T',12,1.5)),
  S_(7.6,'T',45,'T',12,36,big=.6,mbig=1.35,other=('T',40,.8)),S_(8.0,'T',16,'T',12,36,big=1.35,mbig=1.35),S_(8.6,'T',30,'T',16,36,shop=.8,big=1.3,mbig=1.3),S_(8.75,'T',14,'T',14,36,big=1.65,mbig=1.6),S_(8.9,'T',10,None,0,30,big=1.55,other=('T',10,1.55)),
  S_(9.43,'T',60,None,0,0,30,stall=45,shop=.8),S_(10.4,'T',18,'T',14,38),S_(11.6,'T',14,'T',12,40,shop=.8),S_(12.8,'T',16,'T',12,40,shop=.95),S_(13.0,'T',9,'T',14,40,shop=0),S_(13.8,'T',16,'T',12,40,shop=.9),S_(14.4,'T',18,'T',12,40,shop=.5,big=1.15),S_(14.93,'C',6,None,0,34,shop=.4),
  S_(16.25,'T',80,None,0,0,26,stall=45,shop=.9),S_(17.35,'T',55,None,0,0,28,True,35,.95),S_(18.4,'T',50,None,0,0,28,False,60,.9),S_(18.8,'T',50,None,0,0,26,stall=45,shop=.85),S_(21.1,'T',50,None,0,0,30,True,55,.85),S_(22.05,'T',12,'T',11,36,shop=.8,big=1.15),
  S_(22.48,'T',22,None,0,0,34,shop=.7),S_(23.75,'T',34,None,0,34,32,True,80,.85),S_(25.7,'T',22,None,0,0,34,True,80,.8),S_(27.2,'T',34,None,0,0,28,True,60,.85),S_(27.55,'T',18,None,0,0,34,True,25,.8),S_(99,'T',14,None,0,30,shop=.3)],
 'cisauk':[S_(1.2,'T',15,'T',15,36),S_(2,'T',24,None,0,30),S_(2.78,'T',16,'P',12,36),S_(3.35,'T',14,'T',15,36,flag=18),S_(4.55,'T',14,'T',14,36),S_(5.2,'T',12,'P',14,36,flag=30),S_(10.6,'T',16,'T',16,36),S_(99,'T',35,None,0,0,32,stall=60,shop=.8)],
 'syahdan':[S_(99,None,0,None,0,0,22,stall=20,shop=.95)],'syahdan2':[S_(99,'T',70,None,0,0,24,stall=45,shop=.85)],
 'palmerah':[S_(.2,'T',40,None,0,0,30,True,18,.95),S_(1.0,'T',16,None,0,0,34,True,55,.85,big=1.2),S_(99,'T',11,None,0,0,34,True,60,.7,big=1.3)],'alsut':[S_(99,'T',13,'T',14,40)],'alsut2':[S_(99,'T',16,'T',18,40)],'cluster':[S_(1e9,'T',26,None,0,0,42,shop=.03,big=.6)],'kampung':[S_(1e9,'T',38,None,0,0,36,shop=.12,big=.65)],'shortcut':[S_(.62,'T',11,None,0,0,34,shop=.2,big=1.1),S_(1,'T',16,None,0,0,34,stall=60,shop=.5),S_(99,'T',55,None,0,0,34,shop=.5,big=.7)]}
BRAND=[('indomaret',(0,84,166),(255,221,0)),('alfamart',(206,17,38),(255,240,240)),('alfamidi',(206,17,38),(255,221,0)),('kfc',(196,18,48),(255,255,255)),("mcdonald",(190,20,25),(255,199,44)),
 ('bca',(0,94,170),(255,255,255)),('mandiri',(0,48,107),(255,184,28)),('bri',(0,82,156),(255,255,255)),('bni',(0,106,113),(255,130,60)),('honda',(200,16,46),(255,255,255)),('ahass',(200,16,46),(255,255,255)),
 ('yamaha',(20,40,140),(255,255,255)),('starbucks',(0,98,65),(255,255,255)),('pizza hut',(200,16,46),(255,255,255)),('burger king',(34,74,66),(250,236,200)),('kimia farma',(0,70,140),(255,150,40)),('apotek',(0,120,80),(255,255,255)),
 ('janji jiwa',(30,30,30),(255,255,255)),('kopi kenangan',(170,30,40),(255,255,255)),('hokben',(200,16,46),(255,215,0)),('solaria',(200,90,20),(255,255,255)),('jne',(20,40,110),(255,255,255)),('j&t',(210,20,30),(255,255,255))]
RENAMED={'Lucky Futsal':'Lucky Tennis Indoor'}  # as ran's own map names it
MISPLACED={'Kodaigiri'}  # the open data puts this shop inside the BINUS Anggrek campus; it stands on its own by the road
KIND={'food':[(176,42,34),(224,150,30),(36,96,60),(60,44,36)],'shop':[(26,86,156),(196,40,48),(240,190,40),(40,120,90)],'motor':[(30,34,44),(190,30,36),(24,70,150)],'money':[(20,70,140),(0,100,90)],'service':[(60,70,90),(110,50,110),(20,110,130)],'public':[(30,90,70),(60,70,80)]}
def colours(name,kind,rnd):
    n=name.lower()
    for k,b,t in BRAND:
        if n==k or n.startswith(k+' ') or (' '+k+' ') in ' '+n+' ' or (len(k)>5 and k in n): return b,t
    b=rnd.choice(KIND.get(kind,KIND['service']));return b,((30,30,30) if sum(b)>430 else (255,255,255))
rgb=lambda c:'%02x%02x%02x'%c
def turn(dx,dy): return math.atan2(-dx,dy)  # yaw that makes a part look along (dx,dy) on the map; Z runs south
class Street:
    def __init__(s): s.c={};s.n={};s.land=s.bank=None;s.tiled=set();s.finished=set()  # tiled: campus blocks with a tiled roof; finished: landmarks whose walls landmarks.py drew
    def put(s,far,code,x,y,h,*rest,text=None):
        # x and y in metres on the map, h in metres above sea level
        if s.land and code in'TPCVW' and not s.land(x,y): return  # past the edge of the ground
        if s.bank and code in'TPCG' and s.bank(x,y,h): return
        X,Z=x*SPM,-y*SPM;k=(math.floor(X/CELL),math.floor(Z/CELL));f=lambda v:v if isinstance(v,str) else (f'{v:.2f}'.rstrip('0').rstrip('.') or '0')
        t=' '.join([code,f(round(X,1)),f(round(h*SPM,2)),f(round(Z,1)),*map(f,rest)])
        if text: t+=' |'+text.replace('\n',' ').replace(']]','')
        s.c.setdefault(k,([],[]))[0 if far else 1].append(t);s.n[code]=s.n.get(code,0)+1
    def modules(s):
        # Studio cannot edit scripts over 200,000 characters
        o,cur,n={},'',0
        for (i,j),(a,b) in sorted(s.c.items()):
            t=f'["{i},{j}"] = {{ [[\n'+'\n'.join(a)+'\n]], [[\n'+'\n'.join(b)+'\n]] },\n'
            if len(cur)+len(t)>180000: n+=1;o[f'Street{n}']='return {\n'+cur+'}\n';cur=''
            cur+=t
        if cur: n+=1;o[f'Street{n}']='return {\n'+cur+'}\n'
        return o
def build(S,here,high,rides,cuts,fr,br,walks,med,divider,paved,placed,allr,avoid,open_,keepout,dressed={},views=None,boards=Point(0,0).buffer(0),islands=(),paint=Point(0,0).buffer(0),whole=Point(0,0).buffer(0),local=(),plant=()):
    """rides: [(id,line)], the commute is called main; fr, br: (width, two_way, line); placed: buildings; avoid: water, bridges and
    underpasses; open_: things overhead; keepout: petrol stations and landmarks"""
    rnd=random.Random(11);H=lambda x,y:float(high(x,y)[0]) if np.ndim(high(x,y)) else float(high(x,y))
    shapely.prepare(whole);lines=rides+[('shortcut',l) for l in cuts]
    def look(p,own=None):
        for id_,l in lines:
            d=l.distance(p)
            if d<30: 
                km=(l.project(p)+(MOVED if id_=='main' else 0))/1000;return next(q for q in LOOK.get(id_,LOOK['main']) if km<=q['to'])
        return LOOK['cluster' if CLUSTER.contains(p) else 'kampung'][0] if whole.contains(p) else None
    bp=[shapely.affinity.translate(shapely.affinity.rotate(shapely.box(-l1/2,-l2/2,l1/2,l2/2),an,origin=(0,0),use_radians=True),x,y) for x,y,l1,l2,an,h,nm in placed];bt=STRtree(bp)
    lt=STRtree([g for _,g,_ in allr]);shapely.prepare(avoid);shapely.prepare(open_);shapely.prepare(keepout)
    free=lambda x,y,r=.6:not paved.intersects(Point(x,y)) and not avoid.intersects(Point(x,y)) and not keepout.intersects(Point(x,y)) and not len(bt.query(Point(x,y).buffer(r),predicate='intersects'))
    seen=views if views is not None else Point(0,0).buffer(0);shapely.prepare(seen);hidden=lambda x,y,code:code in'TPC' and seen.intersects(Point(x,y))  # trees keep out of the line of sight to the names of landmarks
    def clash(x,y,r):
        k=(int(x//20),int(y//20));return any(math.dist((x,y),q)<r for i in(-1,0,1) for j in(-1,0,1) for q in grid.get((k[0]+i,k[1]+j),[]))
    def stand(x,y): grid.setdefault((int(x//20),int(y//20)),[]).append((x,y))
    grid={}
    mids=STRtree(list(getattr(divider,'geoms',[divider]))) if not divider.is_empty else None
    # at the side of the road, outside the sidewalk
    fr_=[t for t in fr if t[2].length>2];br_=[t for t in br if t[2].length>2]
    for back_,group in enumerate((fr_,br_,list(local))):
        last={};pole=None
        for w,two,g in group:
            n=int(g.length)
            for i in range(n):
                p=g.interpolate(i);q=g.interpolate(min(i+1,g.length));L=p.distance(q) or 1;ux,uy=(q.x-p.x)/L,(q.y-p.y)/L
                if i%10==0 or i==0:
                    st=look(p)
                    if st and st['other'] and back_==1: st={**st,'tree':st['other'][0],'every':st['other'][1],'big':st['other'][2],'back':None}
                if not st: continue
                for k in('every','lamp','pole','stall','flag','back'): last[k]=last.get(k,0)+1
                for sd in((1,-1) if two else (1,)):
                    at=lambda o:(p.x-uy*sd*(w/2+o),p.y+ux*sd*(w/2+o));face=turn(uy*sd,-ux*sd)
                    if st['every'] and last['every']>=st['every']*rnd.uniform(.8,1.2):
                        x,y=at(rnd.uniform(2.9,3.6))
                        if free(x,y,1.2) and not hidden(x,y,'T') and not open_.intersects(Point(x,y).buffer(4)) and not clash(x,y,5):
                            stand(x,y);S.put(True,st['tree'],x,y,H(x,y),rnd.uniform(.8,1.25)*st['big'],rnd.randint(1,99))
                            if sd==(-1 if two else 1): last['every']=0
                            if st['tree']=='P':  # broad trees stand behind the palms
                                x,y=at(9)
                                if rnd.random()<.6 and free(x,y,2) and not hidden(x,y,'T') and not open_.intersects(Point(x,y).buffer(5)) and not clash(x,y,8): stand(x,y);S.put(True,'T',x,y,H(x,y),rnd.uniform(.9,1.2),rnd.randint(1,99))
                        elif last['every']>st['every']*1.6 and sd==(-1 if two else 1): last['every']=0
                    if st['back'] and sd==1 and last['back']>=st['back'][1]*rnd.uniform(.85,1.2):
                        x,y=at(rnd.uniform(11,14));last['back']=0
                        if free(x,y,2) and not hidden(x,y,'T') and not open_.intersects(Point(x,y).buffer(5)) and not clash(x,y,7): stand(x,y);S.put(True,st['back'][0],x,y,H(x,y),rnd.uniform(.85,1.15)*st['back'][2],rnd.randint(1,99))
                    if st['lamp'] and last['lamp']>=st['lamp'] and sd==1:
                        x,y=at(2.5)
                        if mids is not None and len(mids.query(Point(x-uy*-14,y+ux*-14).buffer(12),predicate='intersects')): last['lamp']=0
                        elif free(x,y,.3) and not open_.intersects(Point(x,y).buffer(3)): S.put(True,'L',x,y,H(x,y),face,1);stand(x,y);last['lamp']=0
                    if st['pole'] and last['pole']>=st['pole'] and sd==1:
                        x,y=at(2.45)
                        if free(x,y,.2) and not boards.intersects(Point(x,y)) and not open_.intersects(Point(x,y).buffer(2)):
                            h=H(x,y);stand(x,y);last['pole']=0
                            if pole and math.dist(pole[:2],(x,y))<st['pole']*2.2 and not open_.intersects(LineString([pole[:2],(x,y)])): S.put(True,'U',x,y,h,pole[0]*SPM,pole[2]*SPM,-pole[1]*SPM,face)
                            else: S.put(True,'U',x,y,h,0,0,0,face)
                            pole=(x,y,h)
                    if st['flag'] and last['flag']>=st['flag'] and sd==1:
                        x,y=at(1.9)
                        if free(x,y,.5) and not open_.intersects(Point(x,y).buffer(2)) and not clash(x,y,2): stand(x,y);S.put(False,'F',x,y,H(x,y),turn(-ux,-uy),rnd.randint(1,3));last['flag']=0
                    if st['stall'] and last['stall']>=st['stall']*rnd.uniform(.7,1.3):
                        x,y=at(3.3)
                        if free(x,y,1) and not paved.intersects(Point(x,y).buffer(1)) and not clash(x,y,3) and not hidden(x,y,'T'): stand(x,y);S.put(False,'G',x,y,H(x,y),face,rnd.randint(1,99));last['stall']=0
    for p,room_ in plant:  # trees in parks and on open land, one for every so many square metres
        if p.is_empty: continue
        u0,v0,u1,v1=p.bounds;shapely.prepare(p)
        for _ in range(int((u1-u0)*(v1-v0)/room_)):
            x,y=rnd.uniform(u0,u1),rnd.uniform(v0,v1)
            if p.contains(Point(x,y)) and free(x,y,2) and not clash(x,y,5): stand(x,y);S.put(True,'T',x,y,H(x,y),rnd.uniform(.7,1.2),rnd.randint(1,99))
    # on the median; a broad planted island gets its trees in two rows and no hedge
    it=STRtree([l for l,_ in islands]);isle=lambda p:max((islands[k][1] for k in it.query(p.buffer(.5),predicate='intersects')),default=0) if len(islands) else 0
    for m in getattr(divider,'geoms',[divider]) if not divider.is_empty else []:
        st=look(m.interpolate(.5,normalized=True));t=l_=0
        if not st: continue
        n=int(m.length);f_=0;row=1
        for i in range(2,n-1):
            p=m.interpolate(i);t+=1;l_+=1;f_+=1
            if i%20==2: st=look(p) or st
            if avoid.intersects(p) or keepout.intersects(p) or open_.intersects(p.buffer(4)): continue
            q=m.interpolate(i+1)
            if st['mid'] and t>=st['mevery']*(.6 if isle(p)>7 else 1) and n>12 and not clash(p.x,p.y,4) and not hidden(p.x,p.y,'T'):
                t=0;row=-row;o_=row*isle(p)*.27 if isle(p)>7 else 0;p=Point(p.x-(q.y-p.y)*o_,p.y+(q.x-p.x)*o_)
                stand(p.x,p.y);S.put(True,st['mid'],p.x,p.y,H(p.x,p.y),rnd.uniform(.75,1.05)*st['mbig'],rnd.randint(1,99))
            elif st['flag'] and f_>=st['flag'] and not clash(p.x,p.y,2): f_=0;S.put(False,'F',p.x,p.y,H(p.x,p.y),turn(p.x-q.x,p.y-q.y),rnd.randint(1,3))
            elif st['lamp'] and l_>=st['lamp'] and not clash(p.x,p.y,2): l_=0;S.put(True,'L',p.x,p.y,H(p.x,p.y),turn(-(q.y-p.y),q.x-p.x),2)
        if st['mid'] and n>8:  # a low hedge along the middle
            for i in range(1,n-6,6):
                a,b=m.interpolate(i),m.interpolate(i+6)
                if a.distance(b)<5.7 or avoid.intersects(LineString([a,b])) or isle(m.interpolate(i+3))>5: continue
                S.put(False,'H',(a.x+b.x)/2,(a.y+b.y)/2,(H(a.x,a.y)+H(b.x,b.y))/2,turn(b.x-a.x,b.y-a.y),a.distance(b),H(b.x,b.y)-H(a.x,a.y))
        for i in range(1,n-4,4):  # dividers painted black and white
            a,b=m.interpolate(i),m.interpolate(i+4)
            if a.distance(b)>3.8 and paint.intersects(a) and not avoid.intersects(LineString([a,b])): S.put(False,'D',(a.x+b.x)/2,(a.y+b.y)/2,(H(a.x,a.y)+H(b.x,b.y))/2,turn(b.x-a.x,b.y-a.y),4,H(b.x,b.y)-H(a.x,a.y))
    # black and white kerbs
    for g in walks:
        st=look(g.interpolate(.5,normalized=True))
        if not st or not st['kerb'] or avoid.intersects(g): continue
        e=g.offset_curve(-.8)
        for q in getattr(e,'geoms',[e]):
            if q.geom_type!='LineString': continue
            for i in range(0,max(int(q.length)-3,0),4):
                a,b=q.interpolate(i),q.interpolate(i+4)
                if a.distance(b)>3.8: S.put(False,'K',(a.x+b.x)/2,(a.y+b.y)/2,(H(a.x,a.y)+H(b.x,b.y))/2,turn(b.x-a.x,b.y-a.y),4,H(b.x,b.y)-H(a.x,a.y))
    # buildings: which side faces the street, what kind of building, and which real businesses are in it
    walled=lambda i,x,y:any(int(j)!=i for j in bt.query(Point(x,y).buffer(.35),predicate='intersects'))  # another building stands against this spot: a sign there would be hidden
    names={}  # a business without a building in the map data gets no sign
    for nm,x,y,kind,cat in json.load(open(os.path.join(here,'data/places.json'),encoding='utf-8')):
        if nm in('J.Co Reserve Joglo','Mako Bakery & Cake'): continue  # on their own building, drawn by sights.py
        if nm in MISPLACED: continue
        nm=RENAMED.get(nm,nm)
        p=Point(x-S.origin[0],y-S.origin[1])
        if kind=='fuel' or not (whole.contains(p) or any(l.distance(p)<70 for _,l in lines)): continue
        i=bt.nearest(p)
        if len(nm)<40 and bp[i].distance(p)<9: names.setdefault(int(i),[]).append((nm,kind))
    for i,(x,y,l1,l2,an,h,nm) in enumerate(placed):
        j=lt.nearest(Point(x,y));g=allr[j][1];q=g.interpolate(g.project(Point(x,y)));vx,vy=q.x-x,q.y-y
        best=max(range(4),key=lambda k:math.cos(an+k*math.pi/2)*vx+math.sin(an+k*math.pi/2)*vy);t=an+best*math.pi/2;fx,fy=math.cos(t),math.sin(t)
        row=30<=max(l1,l2)>=2.2*min(l1,l2) and 8<=min(l1,l2)<=21 and 6<=h<13 and (x,y) not in dressed  # a long narrow building at a street: a row of shophouses, not a hall
        if row:  # beside a ride it looks at the riders, even where a lane runs behind it
            l_=min((l for _,l in lines),key=lambda l:l.distance(bp[i]));q_=l_.interpolate(l_.project(Point(x,y)))
            if l_.distance(bp[i])<45: vx,vy=q_.x-x,q_.y-y
            best=max((k for k in range(4) if (l1 if k%2 else l2)==max(l1,l2)),key=lambda k:math.cos(an+k*math.pi/2)*vx+math.sin(an+k*math.pi/2)*vy);t=an+best*math.pi/2;fx,fy=math.cos(t),math.sin(t)
        w,d=(l2,l1) if best%2==0 else (l1,l2);gap=q.distance(Point(x+fx*d/2,y+fy*d/2))-allr[j][0]/2;near=0 if whole.contains(Point(x,y)) else min(l.distance(bp[i]) for _,l in lines)
        st=look(Point(x,y).buffer(0) if 0 else Point(q.x,q.y));area=l1*l2;mine=names.get(i,[])
        if (x,y) in dressed: mine=[q for q in mine if q[1]!='public' and not any(t in q[0].lower() for t in('mall','living world','hospital','summarecon',"mcdonald",'tentrem'))]
        if keepout.contains(Point(x,y)): continue
        big=area>800 or (x,y) in dressed;hall=area>5000 and h<30 or (x,y) in dressed and not dressed[(x,y)][2]  # malls and halls have few windows
        kind='m' if hall else 'o' if h>=13 else 'm' if big else 's' if (mine or (gap<12 and near<45 and h>=4 and rnd.random()<(st or LOOK['main'][0])['shop'])) and w>2.5 else 'h'
        if (x,y) in S.tiled: kind='h';mine=[]
        flag=0
        if near<60:  # 2: a road runs so close to the front that a porch or an awning would hang over it
            deep=1.8 if kind in'sh' else 2.7;f0,f1=d/2,d/2+deep;front=shapely.Polygon([(x+fx*a-fy*c,y+fy*a+fx*c) for a,c in((f0,-w/2),(f1,-w/2),(f1,w/2),(f0,w/2))]);flag=2 if any(allr[k][1].distance(front)<allr[k][0]/2+.2 for k in lt.query(front.buffer(9))) else 1
        row=row and kind=='m' and near<70;n=round(w/18) if row else 1  # each part of a row gets its own front
        if row: kind='s'
        for c in range(n) if row else (): o=(c+.5)/n*w-w/2;S.put(True,'B',x-fy*o,y+fx*o,H(x,y),turn(fx,fy),w/n,d,h,kind,rnd.randint(1,999),flag)
        if not row: S.put(True,'B',x,y,H(x,y),turn(fx,fy),w,d,h,kind,rnd.randint(1,999),flag,*([rgb(dressed[(x,y)][2])] if dressed.get((x,y),(0,0,None))[2] else ['-'] if (x,y) in S.finished else []))
        # signs, side by side on the front
        room=max(1,int(w//4.5));mine=sorted({n:k for n,k in mine if n!=nm}.items(),key=lambda q:q[1]=='public')[:min(room,max(6,2*n))];top=3.35 if kind!='m' else max(2.2,min(h-2.4,6));out=.22 if kind!='m' else .4
        if gap>40 or near>80: continue
        for c,(n_,k_) in enumerate(mine):
            ww=min(w/len(mine)-.3,8);o=(c+.5)/len(mine)*w-w/2;b,tc=colours(n_,k_,rnd);sx,sy=x+fx*(d/2+out)-fy*o,y+fy*(d/2+out)+fx*o
            if ww>1.2 and not walled(i,sx,sy): S.put(False,'S',sx,sy,H(x,y)+top+.5,turn(fx,fy),ww,1.05,rgb(b),rgb(tc),text=n_)
        if nm and (h>=13 or big and not row) and (x,y) not in dressed and not walled(i,x+fx*(d/2+.3),y+fy*(d/2+.3)): S.put(True,'S',x+fx*(d/2+.3),y+fy*(d/2+.3),H(x,y)+max(h-2.4,4.5),turn(fx,fy),min(w*.8,26),min(3.2,max(1.6,h/10)),'none','ffffff',text=nm)
    return S
