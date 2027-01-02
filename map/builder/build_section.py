"""Turns one section of the commute, or the whole route, into a Roblox place file (.rbxlx).
usage: build_section.py --section 5 --out FILE   or   build_section.py --section all --out FILE
The whole route keeps side streets and buildings to a narrower strip, so it stays light.
The scripts come from src/. The data folder holds segment.parquet and building.parquet from Overture Maps, with heights measured from
Google Open Buildings 2.5D Temporal (2023, CC BY 4.0). Road and vehicle widths stay
life-size; --length-scale only shortens distances between places (1 = real length)."""
import argparse,json,math,os,random,sys
import pyarrow.parquet as pq,pyarrow.compute as pc,shapely
from shapely.geometry import LineString,Point
from shapely.strtree import STRtree
from shapely.affinity import translate
import shapely.ops,shapely.affinity
import rows as hind,sights
import numpy as np
from xml.sax.saxutils import escape
A=argparse.ArgumentParser();A.add_argument('--section',default='5',help='1 to 5, all, or the id of an extra ride that gets its own map, such as cisauk');A.add_argument('--length-scale',type=float,default=1)
A.add_argument('--world',action='store_true',help='with --section all: also Stasiun Cisauk, the commuter line and the buses, see world.py');A.add_argument('--all-parts',action='store_true',help='with --world: small things as real parts too, for the checks')
HERE=os.path.dirname(os.path.abspath(__file__));A.add_argument('--data',default=HERE+'/data');A.add_argument('--out',required=True);a=A.parse_args()
LS=a.length_scale;WHOLE=a.section=='all';ALL=not a.section.isdigit();APART=set() if a.world else {'cisauk'};WD=None  # APART: rides with a map of their own
sys.path.insert(0,HERE);import terrain,hills,street,landmarks,refresh_scripts,gading_serpong,brandnames,finish
LOW=3.2  # metres: no building is lower, or its door and windows stick out at the top
SPM=1/0.28;ROAD_REACH=45 if ALL else 60;BUILD_REACH=38 if ALL else 55
random.seed(7)
R=json.load(open(HERE+'/../route.json',encoding='utf-8'))
R['areas']=[q for q in R.get('areas',[]) if a.world or q.get('only')!='world']  # Gading Serpong as a whole is too much for the smaller map
ORG=R['origin_lonlat'];CX=math.cos(math.radians(6.22));K=111320
def nudge(x,y,by=-2.5):
    # ran, who rides there: Jalan Joglo Raya comes in a bit further south at Jalan Haji Muchtar than the map data says. The middle of the
    # road moves by up to 2.5 m, smoothly over the last 160 m before the junction and back to nothing just past it
    if not(12000<x<12200 and abs(y-2219)<5): return x,y
    ease=lambda t:(lambda t:t*t*(3-2*t))(min(1,max(0,t)));return x,y+by*ease((x-12005)/105)*ease((12200-x)/35)
def named(ds):
    # the short links in a junction often have no name in the map data: they get the name of the road they lead to
    o=[d['name'] for d in ds];i=0
    while i<len(ds):
        k=i
        while k<len(ds) and not ds[k]['name']: k+=1
        if k>i:
            before,after=ds[i-1]['name'] if i else None,ds[k]['name'] if k<len(ds) else None
            if before==after or sum(math.dist(a,b) for d in ds[i:k] for a,b in zip(d['points'],d['points'][1:]))<120: o[i:k]=[after or before]*(k-i)
        i=k+1
    return [n or 'Unnamed road' for n in o]
unpack=lambda ds:[(*nudge(p[0],p[1]),n,d['road_class'],d['two_way']) for d,n in zip(ds,named(ds)) for p in d['points']]
def join(parts):
    # chain sections; where one ended on the wrong side of a divided road, drop the U-turns at the joint
    o=[]
    for q in parts:
        J=len(o);o=o+q
        if not J: continue
        i=J;run=0;first={}
        while i>0 and run<2000: i-=1;run+=math.dist(o[i][:2],o[i+1][:2]);first[tuple(o[i][:2])]=i
        j=J;run=0;best=None
        while j<len(o)-1 and run<2000:
            j+=1;run+=math.dist(o[j][:2],o[j-1][:2]);i=first.get(tuple(o[j][:2]))
            if i is not None and (best is None or j-i>best[1]-best[0]): best=(i,j)
        if best: o=o[:best[0]]+o[best[1]:]
    return o
if ALL and not WHOLE:
    sec=next(r for r in R['rides'] if r['id']==a.section);SS=[sec];raw=unpack(sec['roads']);back=unpack(sec['oncoming'])
elif ALL:
    SS=R['sections'];raw=join([unpack(s['roads']) for s in SS]);back=join([unpack(s['oncoming']) for s in SS[::-1]]);sec=dict(start=SS[0]['start'],end=SS[-1]['end'])
else:
    sec=next(s for s in R['sections'] if s['id']==int(a.section));SS=[sec];raw=unpack(sec['roads']);back=unpack(sec['oncoming'])
# a section can begin on the wrong side of a divided road and loop back past its start: skip that loop
run=0;cut=0
for i in range(1,len(raw)):
    run+=math.dist(raw[i][:2],raw[i-1][:2])
    if run>500: break
    if run>60 and math.dist(raw[i][:2],raw[0][:2])<25: cut=i
raw=raw[cut:];EXACT=bool(SS[0].get('exact')) and LS==1  # the start was picked by ran: no moving it
# a short stub before a sharp bend would send the rider straight off the road at the start: begin after it
run=0
for i in range(1,len(raw)-1):
    run+=math.dist(raw[i][:2],raw[i-1][:2])
    if run>40: break
    t=abs((math.atan2(raw[i+1][1]-raw[i][1],raw[i+1][0]-raw[i][0])-math.atan2(raw[i][1]-raw[i-1][1],raw[i][0]-raw[i-1][0])+math.pi)%(2*math.pi)-math.pi)
    if t>1 and not EXACT: raw=raw[i:];break
MOVED=SS[0].get('moved',0) if WHOLE else 0  # metres along the commute in this file date from before the start moved: this much further
xs=[p[0] for p in raw];ys=[p[1] for p in raw];cx,cy=(min(xs)+max(xs))/2,(min(ys)+max(ys))/2
if WHOLE: more=[p for k in R.get('rides',[]) if k['id'] not in APART for d in k['roads'] for p in d['points']];more+=[SS[0]['origin']] if MOVED else [];xs+=[p[0] for p in more];ys+=[p[1] for p in more]  # the middle of the map stays where it was
if a.world: import world;cx,cy=world.CENTRE
def loc(lo,la): x,y=nudge((lo-ORG[0])*K*CX,(la-ORG[1])*K);return ((x-cx)*LS,(y-cy)*LS)
rl=LineString([((p[0]-cx)*LS,(p[1]-cy)*LS) for p in raw]);bl=LineString([((p[0]-cx)*LS,(p[1]-cy)*LS) for p in back])
rl0=rl
def now(s):
    # the ride gets smoother and shorter below; this finds the place that lay s metres along it in the map data
    p=rl0.interpolate(s);k=s*rl.length/rl0.length;g=shapely.ops.substring(rl,max(0,k-150),min(rl.length,k+150));return max(0,k-150)+g.project(p)
stretch=lambda u,v:shapely.ops.substring(rl,now(max(0,u-MOVED)),rl.length if v>=rl0.length else now(max(0,v-MOVED)))
# shortcuts (jalan tikus) that lie fully inside this map
cuts=[]
for k in R.get('shortcuts',[]):
    if WHOLE: cuts.append((unpack(k['roads']),LineString([((x-cx)*LS,(y-cy)*LS) for d in k['roads'] for p in d['points'] for x,y in [nudge(*p)]])))
# the other rides a player can pick; only what the commute does not already cover is drawn for them
def trim(ps,l,near_):
    # the longest stretch of a way back that stays beside its ride
    best=(0,0,0);i=0;on=[near_.distance(Point(c))<45 for c in l.coords]
    while i<len(on):
        j=i
        while j+1<len(on) and on[j+1]: j+=1
        if on[i] and j>i: best=max(best,(LineString(l.coords[i:j+1]).length,i,j))
        i=j+1
    n,i,j=best;return (ps[i:j+1],LineString(l.coords[i:j+1])) if n>150 else None
rides=[]
for k in R.get('rides',[]) if WHOLE else []:
    if k['id'] in APART: continue
    ln=lambda ps:LineString([((p[0]-cx)*LS,(p[1]-cy)*LS) for p in ps])
    once=lambda ps:[p for i,p in enumerate(ps) if i==0 or p[:2]!=ps[i-1][:2]];p_,b_=once(unpack(k['roads'])),once(unpack(k['oncoming']))
    rides.append(dict(k,raw=p_,rl=ln(p_),back=trim(b_,ln(b_),ln(p_))))
all_rl=shapely.union_all([rl]+[r['rl'] for r in rides]);lines_=[rl,bl]+[r['rl'] for r in rides]+[r['back'][1] for r in rides if r['back']]
near_route=shapely.union_all([rl]+[l for _,l in cuts]+[r['rl'] for r in rides])
X_=json.load(open(HERE+'/data/extras.json',encoding='utf-8'));mv=lambda p:((p[0]-cx)*LS,(p[1]-cy)*LS)
# underpasses on the ride: (from, to) in metres along it, the covered part; the ramps are RAMP long on both sides
GS=gading_serpong.Area(R['areas'] if WHOLE and LS==1 else [],cx,cy);GS.water(X_)
RAMP=115;DEEP=6;under=[]
for up_ in X_.get('underpasses',[]):
    g=LineString([mv(p) for p in up_['points']])
    if g.distance(rl)>1: continue
    e=sorted(rl.project(Point(c)) for c in (g.coords[0],g.coords[-1]))
    if under and abs(under[-1][0]-e[0])<80: under[-1]=(min(under[-1][0],e[0]),max(under[-1][1],e[1]))
    else: under.append(tuple(e))
def depth(x,y):
    # how far below the land the ride runs here
    o=np.zeros(len(x))
    for s0,s1 in under:
        s=shapely.line_locate_point(rl,shapely.points(x,y));d=np.clip(np.maximum(s0-s,s-s1)/RAMP,0,1);o=np.maximum(o,DEEP*(1-d*d*(3-2*d)))
    return o
trench=[];TR=[]
for s0,s1 in under:
    n_=int((s1-s0+2*RAMP)//10)
    row=[]
    for k in range(n_+1):
        s=s0-RAMP+(s1-s0+2*RAMP)*k/n_;p=rl.interpolate(s);p1,p2=rl.interpolate(s-2),rl.interpolate(s+2);L=p1.distance(p2);tx,ty=(p2.x-p1.x)/L,(p2.y-p1.y)/L
        ray=LineString([(p.x+ty*2,p.y-tx*2),(p.x+ty*30,p.y-tx*30)]).intersection(bl);gap=p.distance(ray) if not ray.is_empty else 0
        row.append((s,p.x,p.y,tx,ty,4.6,gap+4.6))
    trench.append(row);TR.append(shapely.union_all([shapely.convex_hull(shapely.MultiPoint([(r[1]-r[4]*e,r[2]+r[3]*e) for r in rr for e in(r[5]+.2,-r[6]-.2)])) for rr in zip(row,row[1:])]))
TRZ=shapely.union_all(TR) if TR else Point(0,0).buffer(0);shapely.prepare(TRZ)
COVER=[[r for r in row if s0-6<=r[0]<=s1+6] for row,(s0,s1) in zip(trench,under)]
CV=shapely.union_all([shapely.convex_hull(shapely.MultiPoint([(r[1]-r[4]*e,r[2]+r[3]*e) for r in rr for e in(r[5],-r[6])])) for row in COVER for rr in zip(row,row[1:])]) if under else TRZ
# real traffic lights near the route, grouped into junctions
sig=[]
for lo,la in json.load(open(HERE+'/data/signals.json')):
    q=Point(*loc(lo,la))
    if min(l.distance(q) for l in lines_)<30*max(LS,.4): sig.append(q)
# lights that the map data leaves out, both real: Jalan MH Thamrin at Jalan Gading Utara (right into Gading Serpong, straight on to the
# clock tower) and the end of Bulevar Graha Raya at Jalan KH. Hasyim Ashari
MORE=[(1528,1087),(7153,1931)]
if WHOLE and LS==1: sig+=[Point(x-cx,y-cy) for x,y in MORE]
junc=[]
for q in sorted(sig,key=lambda q:rl.project(q)):
    j=next((j for j in junc if any(q.distance(o)<60*LS for o in j)),None)
    if j: j.append(q)
    else: junc.append([q])
pad=(ROAD_REACH+80)/LS;W,S,E,N=ORG[0]+(min(xs)-pad)/(K*CX),ORG[1]+(min(ys)-pad)/K,ORG[0]+(max(xs)+pad)/(K*CX),ORG[1]+(max(ys)+pad)/K
if not GS.all.is_empty: w_,s_,e_,n_=GS.all.bounds;W,S,E,N=min(W,ORG[0]+(w_+cx-90)/(K*CX)),min(S,ORG[1]+(s_+cy-90)/K),max(E,ORG[0]+(e_+cx+90)/(K*CX)),max(N,ORG[1]+(n_+cy+90)/K)
def load(n,cols):
    t=pq.read_table(f'{a.data}/{n}.parquet',columns=cols+['bbox','geometry']);b=t['bbox'].combine_chunks();g=lambda k:pc.struct_field(b,k)
    return t.filter(pc.and_(pc.and_(pc.less(g('xmin'),E),pc.greater(g('xmax'),W)),pc.and_(pc.less(g('ymin'),N),pc.greater(g('ymax'),S)))).to_pylist()
WIDTH={'trunk':12,'primary':10,'secondary':8,'tertiary':6.5,'unclassified':5,'residential':4.5,'living_street':2.8,'service':3.5}
RANK=list(WIDTH);WIDTH.update(footway=1.8,path=1.8,track=2.8,unknown=2.8);RANK+=['track','unknown','footway','path']  # the last four only in a neighbourhood that is built whole
AREA=shapely.union_all([shapely.Polygon([((x-cx)*LS,(y-cy)*LS) for x,y in q['outline']]) for q in R.get('areas',[])]+[Point(0,0).buffer(0)]) if WHOLE and LS==1 else Point(0,0).buffer(0);AREA_=AREA.buffer(25) if not AREA.is_empty else AREA;shapely.prepare(AREA);shapely.prepare(AREA_)
# real widths where the map data has them, otherwise a usual width for the kind of road
REALW=json.load(open(HERE+'/data/widths.json'));wkey=lambda c:'%.6f,%.6f,%.6f,%.6f'%(*c[0][:2],*c[-1][:2])
SEG=load('segment',['class','names','access_restrictions']);wl=[];wv=[]
SPELL=(('MaJalan s','Majlis'),('Reshmi','Resmi'),('Al Mubarak','Al Mubarok'),('Jalan Mubarak','Jalan Al Mubarok'),('Jl. ','Jalan '))  # mistakes and second spellings in the map data
for s in SEG:
    for a_,b_ in SPELL:
        if (s['names'] or {}).get('primary'): s['names']['primary']=s['names']['primary'].replace(a_,b_)
    s['coords']=list(shapely.from_wkb(s['geometry']).coords);s['key']=wkey(s['coords']);s['width']=REALW.get(s['key'])
# roundabouts: the map data draws them with corners; here each one becomes a true circle of one width, with a kerbed island inside
rings=[]
for p in shapely.ops.polygonize(shapely.unary_union([l for s in SEG if s['class'] in RANK[:7] for l in [LineString([loc(*p) for p in s['coords']])] if near_route.distance(l)<140 or GS.town.intersects(l)])):
    c=p.centroid;d=[math.dist(v,(c.x,c.y)) for v in p.exterior.coords]
    if len(d)>8 and 7<max(d)<60 and max(d)-min(d)<.13*max(d) and (near_route.distance(p.exterior)<45 or max(d)<34 and max(d)-min(d)<.08*max(d) and GS.town.contains(p)): rings.append((c.x,c.y,sum(d[1:])/len(d[1:])))
RINGW=lambda q:11 if q[2]>25 else 7 if q[2]>12 else 5.5
def round_(c):
    # the points of a line with its stretches along a roundabout laid on the circle: (x, y, index of the old point it belongs to)
    c=[tuple(p[:2]) for p in c]
    on=lambda p:next((q for q in rings if abs(math.dist(p,q[:2])-q[2])<max(1,.14*q[2])),None)
    def snap(p,q): d=math.dist(p,q[:2]);return q[0]+(p[0]-q[0])*q[2]/d,q[1]+(p[1]-q[1])*q[2]/d
    R_=[on(p) for p in c];o=[]
    for i,p in enumerate(c):
        q=R_[i]
        if i and q and R_[i-1] is q and math.dist(p,c[i-1])<1.2*q[2]:
            a0,a1=(math.atan2(u[1]-q[1],u[0]-q[0]) for u in(c[i-1],p));t=(a1-a0+math.pi)%(2*math.pi)-math.pi;st_=2*math.pi/max(12,round(2*math.pi/(2*math.acos(1-.12/q[2]))))
            ks=range(math.floor(a0/st_)+1,math.ceil((a0+t)/st_)) if t>0 else range(math.ceil(a0/st_)-1,math.floor((a0+t)/st_),-1)
            o+=[(q[0]+q[2]*math.cos(k*st_),q[1]+q[2]*math.sin(k*st_),i) for k in ks if min(abs(k*st_-a0),abs(a0+t-k*st_))*q[2]>.7]
        o.append((*(snap(p,q) if q else p),i))
    return o
if rings and LS==1:
    for s in SEG:
        c=[loc(*p) for p in s['coords']];n_=round_(c)
        if any(math.dist(u[:2],v)>1e-6 for u,v in zip(n_,c)) or len(n_)!=len(c): s['coords']=[(x/(K*CX)+ORG[0],y/K+ORG[1]) for p in n_ for x,y in [nudge(p[0]+cx,p[1]+cy,2.5)]]
        q=next((q for q in rings if all(abs(math.dist(p[:2],q[:2])-q[2])<.3 for p in n_)),None)
        if q: s['width']=RINGW(q);s['ring']=True
    def rounded(ps,l): n_=round_(l.coords);on=[next((q for q in rings if abs(math.dist(p[:2],q[:2])-q[2])<.2),None) for p in n_];return [(p[0]+cx,p[1]+cy,*ps[p[2]][2:4],ps[p[2]][4] and not (k and on[k] and on[k] is on[k-1])) for k,p in enumerate(n_)],LineString([p[:2] for p in n_])
    raw,rl=rounded(raw,rl);back,bl=rounded(back,bl);cuts=[rounded(*c) for c in cuts]
    for r in rides: r['raw'],r['rl']=rounded(r['raw'],r['rl']);r['back']=r['back'] and rounded(*r['back'])
    all_rl=shapely.union_all([rl]+[r['rl'] for r in rides]);lines_=[rl,bl]+[r['rl'] for r in rides]+[r['back'][1] for r in rides if r['back']]
    near_route=shapely.union_all([rl]+[l for _,l in cuts]+[r['rl'] for r in rides])
for s in SEG:
    if s['width'] and s['class'] in WIDTH: wl.append(LineString([loc(*p) for p in s['coords']]));wv.append(s['width'])
wtree=STRtree(wl)
facing=[LineString([u,v]) for l in lines_ for u,v in zip(l.coords,l.coords[1:]) if u!=v]
for s in SEG:
    if s['class'] in RANK[:4] and any(r['access_type']=='denied' and (r['when'] or {}).get('heading') and not (r['when'] or {}).get('mode') for r in s['access_restrictions'] or []):
        l=LineString([loc(*p) for p in s['coords']])
        if near_route.distance(l)<40: facing+=[LineString([u,v]) for u,v in zip(l.coords,l.coords[1:]) if u!=v]
ftree=STRtree(facing)
def room(l):
    # distance to the other direction of a divided road, so neither side is drawn over the divider
    (ax,ay),(bx,by)=l.coords;n=l.length;tx,ty=(bx-ax)/n,(by-ay)/n;best=99
    for k in range(int(n//15)+2):
        p=l.interpolate(min(n,k*15));ray=LineString([(p.x+ty*3,p.y-tx*3),(p.x+ty*20,p.y-tx*20)])
        for i in ftree.query(ray,predicate='intersects'):
            (ux,uy),(vx,vy)=facing[i].coords
            if ((vx-ux)*tx+(vy-uy)*ty)/facing[i].length<-.85: best=min(best,p.distance(ray.intersection(facing[i])))
    return best
# widths seen on street photos where the map data has none: three lanes each way
SEEN={'Jalan Boulevard Graha Raya':9,'Jalan Bulevar Graha Raya':9}
NARROW={'Jalan KH. Syahdan':6}  # a busy street between stalls, about 5 m wide
OUT=2.5  # metres a road may move outwards
def roomy(w,two,big=True):
    # the wide end of what the sources give: full lanes plus the paved edge that motorbikes use (ran: most roads felt too narrow)
    if two: return w if w>=9 else max(7.5 if big else 5,min(9.5,w*1.2))
    n=1 if w<5 else 2 if w<8.5 else 3 if w<13 else 4;return max(5.5 if n==1 else n*3.5+1,min(w,15.5))
def ease(ps,line):
    # where two one-way roads run together into one two-way road the map data has a short kink: the road goes over gradually instead
    c=[tuple(p) for p in line.coords];at=[0]
    for u,v in zip(c,c[1:]): at.append(at[-1]+math.dist(u,v))
    k=1
    marks=[i for i in range(1,len(ps)-1) if ps[i][4]!=ps[i+1][4] and not any(abs(math.dist(c[i],q[:2])-q[2])<25 for q in rings)]
    groups=[]
    for i in marks:  # changes close together count as one
        if groups and at[i]-at[groups[-1][-1]]<45: groups[-1].append(i)
        else: groups.append([i])
    new=list(zip(ps,c,at))
    for g_ in groups:
        a_,b_=at[g_[0]]-32,at[g_[-1]]+32
        if a_<5 or b_>at[-1]-5: continue
        d=lambda s_:(lambda p,q:(q.x-p.x,q.y-p.y))(line.interpolate(s_-3),line.interpolate(s_+3));t0,t1=d(a_),d(b_);n0,n1=math.hypot(*t0) or 1,math.hypot(*t1) or 1
        p0,p1=line.interpolate(a_),line.interpolate(b_);L=p0.distance(p1);way=((p1.x-p0.x)/L,(p1.y-p0.y)/L) if L else (0,0)
        if min((t0[0]*way[0]+t0[1]*way[1])/n0,(t1[0]*way[0]+t1[1]*way[1])/n1,(t0[0]*t1[0]+t0[1]*t1[1])/n0/n1)<.8: continue  # a real turn
        h=L/3;P=[(p0.x,p0.y),(p0.x+t0[0]/n0*h,p0.y+t0[1]/n0*h),(p1.x-t1[0]/n1*h,p1.y-t1[1]/n1*h),(p1.x,p1.y)];in_=[]
        for j in range(0,11):
            t=j/10;w_=((1-t)**3,3*t*(1-t)**2,3*t*t*(1-t),t**3);x,y=(sum(u*q[m] for u,q in zip(w_,P)) for m in(0,1));s_=a_+(b_-a_)*t
            own_p=next(ps[i] for i in range(1,len(ps)) if at[i]>=s_-1e-6);in_.append(((x/LS+cx,y/LS+cy,*own_p[2:]),(x,y),s_))
        new=[t for t in new if t[2]<a_-1] + in_ + [t for t in new if t[2]>b_+1]
    return bend([t[0] for t in new],LineString([t[1] for t in new]))
def bend(ps,line):
    # corners become curves; U-turns and underpasses stay as they are
    c=np.array(line.coords);at=np.r_[0,np.cumsum(np.hypot(*np.diff(c,axis=0).T))];n=int(at[-1]);S_=np.linspace(0,at[-1],n+1);h=at[-1]/n
    P=np.c_[np.interp(S_,at,c[:,0]),np.interp(S_,at,c[:,1])];k=np.exp(-.5*(np.arange(-15,16)*h/5)**2);k/=k.sum()
    Q=np.c_[tuple(np.convolve(np.pad(P[:,j],15,'reflect',reflect_type='odd'),k,'valid') for j in(0,1))]
    a_=np.unwrap(np.arctan2(*np.diff(P,axis=0).T[::-1]));t=np.r_[0,np.diff(a_),0];t30=np.abs(np.convolve(t,np.ones(41),'same'));mix=np.clip((2.1-t30)/.4,0,1)  # none where the road turns back on itself
    if TR: d=shapely.distance(TRZ,shapely.points(P));mix*=np.clip((d-45)/30,0,1)
    mix=np.convolve(np.pad(mix,8,'edge'),np.ones(17)/17,'valid')[:,None];Q=P+(Q-P)*mix
    own=np.clip(np.searchsorted(at,S_-1e-6),1,len(ps)-1);o=[];new=[]
    lim=[0]+[i for i in range(1,n) if own[i]!=own[i+1] and (ps[own[i]][2:]!=ps[own[i+1]][2:])]+[n]
    for u,v in zip(lim,lim[1:]):  # each stretch with one name and kind keeps its ends
        g=np.array(LineString(Q[u:v+1]).simplify(.1).coords);new+=[(x,y,own[v]) for x,y in g[1 if u else 0:]]
    return [(x/LS+cx,y/LS+cy,*(ps[i][2:] if j else ps[0][2:])) for j,(x,y,i) in enumerate(new)],LineString([t[:2] for t in new])
# Narrow stretches drawn by ran on the feedback map: ((x0, y0), (x1, y1), target_w, taper_m)
# Jalan Gading Utara km 2.3-2.5 (-25545,-10979 to -26030,-10790): 3.5 m each way fits 1 car (1.66-1.82 m) and barely 1 motorbike (0.68-0.74 m)
NARROW_STRETCHES=[((1246.6,975.2),(1382.4,1028.1),3.5,25.0)]
def narrow_stretch(res,line):
    # Subdivide and smoothly taper road width over any NARROW_STRETCHES zone (both directions).
    if not NARROW_STRETCHES: return res,line
    out=[res[0]]
    for p,q in zip(res,res[1:]):
        seg_l=math.hypot(q[0]-p[0],q[1]-p[1])
        hit=None
        for (ax,ay),(bx,by),tw,tap in NARROW_STRETCHES:
            dx,dy=bx-ax,by-ay;L=math.hypot(dx,dy);ux,uy=dx/L,dy/L
            mx,my=(p[0]+q[0])/2,(p[1]+q[1])/2
            t=(mx-ax)*ux+(my-ay)*uy;d=abs((mx-ax)*(-uy)+(my-ay)*ux)
            if d<15 and -tap-seg_l/2<=t<=L+tap+seg_l/2:
                hit=((ax,ay),(ux,uy),L,tw,tap);break
        if not hit or seg_l<1e-6:
            out.append(q);continue
        (ax,ay),(ux,uy),L,tw,tap=hit
        n=max(1,math.ceil(seg_l/5.0))
        for k in range(1,n+1):
            f=k/n;x=p[0]+(q[0]-p[0])*f;y=p[1]+(q[1]-p[1])*f
            fm=(k-0.5)/n;xm=p[0]+(q[0]-p[0])*fm;ym=p[1]+(q[1]-p[1])*fm
            tm=(xm-ax)*ux+(ym-ay)*uy
            if tm<=-tap or tm>=L+tap: blend=0.0
            elif tm<0: blend=0.5*(1-math.cos(math.pi*(tm+tap)/tap))
            elif tm>L: blend=0.5*(1-math.cos(math.pi*(L+tap-tm)/tap))
            else: blend=1.0
            w0=q[-1];w=w0+(tw-w0)*blend;w=math.floor(2*w+0.5)/2
            out.append((x,y,*q[2:-1],w))
    return out,LineString([((p[0]-cx)*LS,(p[1]-cy)*LS) for p in out])
def with_width(ps,line,cut=False):
    # adds the width of each piece of the ride to its points; half-metre steps keep the roads in long parts.
    # Where the two directions of a road are drawn too close together for its real width, the road moves to the outer side.
    if not cut: ps,line=ease(ps,line)
    o=[];out_e=[]
    for p,q,a_,b_ in zip(ps,ps[1:],line.coords,line.coords[1:]):
        lone=LineString([a_,b_]) if a_!=b_ else None;w=None
        if lone:
            m=lone.interpolate(.5,normalized=True);near_=[(lone.buffer(.6).intersection(wl[i]).length,wv[i]) for i in wtree.query(m.buffer(.5),predicate='intersects')]
            if near_ and max(near_)[0]>.5*lone.length: w=max(near_)[1]
        usual=WIDTH[q[3]] if cut else max(8,WIDTH[q[3]]) if q[4] else 7
        w=min(14,max(3 if cut else 6 if q[4] else 5.5,w)) if w else SEEN.get(q[2],usual) if not q[4] else usual
        if not cut and not (lone and TR and TRZ.distance(lone)<45): w=roomy(w,q[4],RANK.index(q[3])<3)  # an underpass has fixed walls
        if not cut and q[4]: w=NARROW.get(q[2],w)
        if lone and not cut and q[4] and RANK.index(q[3])>3 and GS.sector.contains(lone.centroid): w=gading_serpong.SECTOR_GATE if q[3]=='unclassified' else gading_serpong.SECTOR_STREET
        want=w
        if lone and not cut and not q[4]: w=max(4.5,min(w,room(lone)-.5))
        o.append((q,w,want));out_e.append(min(OUT,(want-w)/2))
    if not any(out_e):
        res=[ps[0]+(math.floor(2*o[0][1])/2,)]+[q+(math.floor(2*w)/2,) for q,w,_ in o]
        return (res,line) if cut else narrow_stretch(res,line)
    c=np.array(line.coords);at=np.r_[0,np.cumsum(np.hypot(*np.diff(c,axis=0).T))];e_=np.array(out_e)
    pt=[];src=[]
    for i,(u,v) in enumerate(zip(at,at[1:])):  # a point every 15 m where the road moves, so that it does so gradually
        n=max(1,math.ceil((v-u)/15)) if e_[max(0,i-3):i+4].any() else 1
        for k in range(n): pt.append(u+(v-u)*(k+1)/n);src.append(i)
    pt=np.r_[0,pt];xs_=np.arange(0,at[-1]+5,5);seg=np.clip(np.searchsorted(at,xs_,'right')-1,0,len(e_)-1);ke=np.convolve(np.pad(e_[seg],6,'edge'),np.ones(13)/13,'valid')
    e=np.interp(pt,xs_,ke);x,y=np.interp(pt,at,c[:,0]),np.interp(pt,at,c[:,1]);tx,ty=np.interp(np.minimum(pt+4,at[-1]),at,c[:,0])-np.interp(np.maximum(pt-4,0),at,c[:,0]),np.interp(np.minimum(pt+4,at[-1]),at,c[:,1])-np.interp(np.maximum(pt-4,0),at,c[:,1])
    L=np.hypot(tx,ty);L[L==0]=1;nx_,ny_=-ty/L*e,tx/L*e;new=[]
    for k in range(len(pt)):
        q,w,want=o[src[k-1]] if k else (ps[0],*o[0][1:]);w=min(want,w+e[k]+e[max(k-1,0)])
        new.append((q[0]+nx_[k]/LS,q[1]+ny_[k]/LS,*(q[2:] if k else ps[0][2:]),math.floor(2*w)/2) if k==0 or src[k-1]!=(src[k] if k<len(src) else -1) else ((x[k]/LS+cx+nx_[k]/LS),(y[k]/LS+cy+ny_[k]/LS),*q[2:],math.floor(2*w)/2))
    res_line=LineString([((p[0]-cx)*LS,(p[1]-cy)*LS) for p in new])
    return (new,res_line) if cut else narrow_stretch(new,res_line)
# a road tagged far narrower than its kind is a mistake in the map data: use the width of the rest of that road
byname={}
for s in SEG:
    s['nm']=(s['names'] or {}).get('primary');low_=WIDTH.get(s['class'],0)*.6
    if s['width'] and s['class'] in RANK[:4] and s['width']>=low_ and s['nm']: byname.setdefault(s['nm'],[]).append(s['width'])
FIX={}
for s in SEG:
    if s['width'] and s['class'] in RANK[:3] and s['width']<3.2: FIX[s['key']]=s['width']=sorted(byname.get(s['nm'],[WIDTH[s['class']]]))[len(byname.get(s['nm'],[0]))//2]
wl=[];wv=[]
for s in SEG:
    if s['width'] and s['class'] in WIDTH: wl.append(LineString([loc(*p) for p in s['coords']]));wv.append(s['width'])
wtree=STRtree(wl)
first_=[near_route]+lines_  # as drawn in the map data, which the side streets join
raw,rl=with_width(raw,rl);back,bl=with_width(back,bl)
for r in rides: r['raw'],r['rl']=with_width(r['raw'],r['rl']);r['back']=r['back'] and with_width(*r['back'])
cuts=[with_width(ps,l,True) for ps,l in cuts]
under=[(now(u),now(v)) for u,v in under]
all_rl=shapely.union_all([rl]+[r['rl'] for r in rides]);lines_=[rl,bl]+[r['rl'] for r in rides]+[r['back'][1] for r in rides if r['back']]
near_route=shapely.union_all([rl]+[l for _,l in cuts]+[r['rl'] for r in rides])
corr=shapely.union_all([near_route.buffer(ROAD_REACH)]+[l.buffer(15) for l in lines_]+[q.buffer(170) for j in junc for q in j[:1]]+[AREA_],grid_size=.001);shapely.prepare(corr);cand=[];big1=[];big2=[]
# follow every road that meets the ride for a good distance, so a junction looks like one and the road carries on
FOLLOW={'trunk':330,'primary':330,'secondary':330,'tertiary':330,'unclassified':170,'residential':120,'living_street':80,'service':40}
knot=lambda p:(round(p[0]*10),round(p[1]*10));adj={};onride=shapely.union_all([l.buffer(.4) for l in first_]);shapely.prepare(onride)
for k,s in enumerate(SEG):
    if s['class'] not in RANK[:8]: continue
    c=[loc(*p) for p in s['coords']]
    for j,(p,q) in enumerate(zip(c,c[1:])):
        a_,b_=knot(p),knot(q)
        if a_!=b_: adj.setdefault(a_,[]).append((b_,p,q,k,j));adj.setdefault(b_,[]).append((a_,q,p,k,j))
seen=set();traced={}
starts_=[n for n,e in adj.items() if len(e)>2 and onride.intersects(Point(e[0][1]))]
for n in starts_ if ALL else []:
    for nxt,p,q,k,j in adj[n]:
        if onride.contains(LineString([p,q])) or (k,j) in seen: continue
        run=0;limit=FOLLOW[SEG[k]['class']];kind=RANK.index(SEG[k]['class'])
        while True:
            if (k,j) in seen: break
            seen.add((k,j));L=math.dist(p,q)
            if L>limit-run: q_=(p[0]+(q[0]-p[0])*(limit-run)/L,p[1]+(q[1]-p[1])*(limit-run)/L)
            else: q_=q
            traced.setdefault(k,[]).append(LineString([p,q_]));run+=L
            if run>=limit or onride.intersects(Point(q)): break
            best=None
            for m2,p2,q2,k2,j2 in adj[knot(q)]:
                if (k2,j2)==(k,j) or RANK.index(SEG[k2]['class'])>max(kind+1,5): continue
                L2=math.dist(p2,q2)
                if not L or not L2: continue
                cs=((q[0]-p[0])*(q2[0]-p2[0])+(q[1]-p[1])*(q2[1]-p2[1]))/L/L2
                if cs>.3 and (best is None or cs>best[0]): best=(cs,p2,q2,k2,j2)
            if not best: break
            _,p,q,k,j=best
branch=[shapely.union_all([l for k,v in traced.items() if (RANK.index(SEG[k]['class'])<4)==big_ for l in v]) for big_ in(True,False)] if traced else []
for b in branch: shapely.prepare(b)
for k,s in enumerate(SEG):
    if s['class'] not in WIDTH: continue
    bb=s['bbox'];p0,p1=loc(bb['xmin'],bb['ymin']),loc(bb['xmax'],bb['ymax'])
    if k not in traced and not corr.intersects(shapely.box(*p0,*p1)): continue
    if RANK.index(s['class'])>7 and not AREA.intersects(shapely.box(*p0,*p1)): continue
    one='ring' in s or any(r['access_type']=='denied' and (r['when'] or {}).get('heading') and not (r['when'] or {}).get('mode') for r in s['access_restrictions'] or [])
    g=LineString([loc(*p) for p in s['coords']]);g=g.intersection(corr.union(shapely.union_all(traced[k]).buffer(.3,cap_style='flat')) if k in traced and not corr.contains(g) else corr)
    if g.geom_type=='GeometryCollection': g=shapely.union_all([q for q in g.geoms if q.geom_type=='LineString'])
    w=WIDTH[s['class']];w=max(7,w*.7) if one and w>=8 else w;w=min(14,max(2.5,s['width'])) if s['width'] else w
    if RANK.index(s['class'])<6 and not (RANK.index(s['class'])>3 and GS.all.intersects(g)): w=roomy(w,not one,RANK.index(s['class'])<3)
    if one and s['class']=='tertiary' and TR and g.distance(TRZ)<15: w=7  # beside the ramps of an underpass: two lanes on the street photos
    if one and 'ring' not in s and RANK.index(s['class'])<4:  # as wide as fits beside the other direction
        c=[loc(*p) for p in s['coords']];sp=[room(LineString(t)) for t in zip(c,c[1:]) if math.dist(*t)>8]
        if sp: w=max(4.5,min(w,min(sp)-.5))
    if RANK.index(s['class'])<4:
        for q in getattr(g,'geoms',[g]):
            if q.geom_type=='LineString' and q.length>.5: (big1 if one else big2).append(q)
    if g.geom_type=='MultiLineString': g=shapely.line_merge(g)
    for q in getattr(g,'geoms',[g]):
        if q.geom_type=='LineString' and q.length>.5: cand.append((RANK.index(s['class']),-q.length,w,q,one))
# route first, split by road name/class so widths can follow; life-size widths
def runs(pts_,line):
    out=[]
    for p,q,a_,b_ in zip(pts_,pts_[1:],line.coords,line.coords[1:]):
        if a_==b_: continue
        k=(q[5],q[4])
        if out and out[-1][0]==k: out[-1][1].append(b_)
        else: out.append((k,[a_,b_]))
    return [(w,two,LineString(ps)) for (w,two),ps in out]
fr_,br_=runs(raw,rl),runs(back,bl);fr0,br0=list(fr_),list(br_);drawn=shapely.union_all([rl.buffer(1.5),bl.buffer(1.5)]);xpaths=[]
def fresh(rs):
    # what is not drawn yet, as unbroken stretches
    o=[[]]
    for w,two,g in rs:
        q=g.difference(drawn)
        for h in sorted((h for h in getattr(q,'geoms',[q]) if h.geom_type=='LineString' and h.length>.3),key=lambda h:g.project(Point(h.coords[0]))):
            if o[-1] and math.dist(o[-1][-1][2].coords[-1],h.coords[0])>.5: o.append([])
            o[-1].append((w,two,h))
    return [c for c in o if sum(g.length for *_,g in c)>12]
for r in rides:
    new=fresh(runs(r['raw'],r['rl']));r['new']=new;drawn=drawn.union(shapely.union_all([g for c in new for *_,g in c]).buffer(1.5))
    for c in new: fr_+=c
    xpaths+=[c for c in new if sum(g.length for *_,g in c)>200]
    if r['back']:
        rs=runs(*r['back']);one_=[[t for t in c if not t[1]] for c in fresh(rs)]
        for c in one_: br_+=c;drawn=drawn.union(shapely.union_all([g for *_,g in c]).buffer(1.5)) if c else drawn
        # traffic the other way also uses the two-way stretches
        keep_=shapely.union_all([g for c in new for *_,g in c]+[g for c in one_ for *_,g in c]).buffer(2);cur_=[]
        for t in rs+[(0,0,LineString([(9e9,0),(9e9,1)]))]:
            if t[2].length>0 and t[2].intersection(keep_).length>.6*t[2].length: cur_.append(t)
            else:
                if sum(g.length for *_,g in cur_)>200: xpaths.append(cur_)
                cur_=[]
fw_one=[t for t in fr_[len(fr0):]]
roads=[(w,g,True) for w,_,g in fr_];fwd=shapely.union_all([g for *_,g in fr_]).buffer(1)
for w,two,g in br_:
    g=g.difference(fwd) if two else g
    roads+=[(w,q,True) for q in getattr(g,'geoms',[g]) if q.length>1]
side=[];cutroads=set()
for ps,l in cuts:
    for p,q,a_,b_ in zip(ps,ps[1:],l.coords,l.coords[1:]):
        if a_!=b_: side.append((q[5],LineString([a_,b_]),False));cutroads.add(id(side[-1][1]))
class Grid:
    # finds the shapes near another one without searching the whole map
    def __init__(s): s.c={}
    def cells(s,g):
        x,y,u,v=g.bounds;return [(i,j) for i in range(int(x//80),int(u//80)+1) for j in range(int(y//80),int(v//80)+1)]
    def add(s,g):
        for k in s.cells(g): s.c.setdefault(k,{})[id(g)]=g
    def near(s,g):
        o={}
        for k in s.cells(g): o.update(s.c.get(k,{}))
        return shapely.union_all(list(o.values()))
solid=Grid();keepg=[];oneway=set();bigside=set()
def cover(g):
    for q in getattr(g,'geoms',[g]): keepg.append(q);solid.add(q)
for w,g,_ in roads+side:
    for k in range(0,max(1,int(g.length//60))+1):
        q=shapely.ops.substring(g,k*60,min(g.length,k*60+60))
        if q.length>0: cover(q.buffer(w/2+(3 if LS<1 else 0)))
gs_safe=near_route.buffer(15);shapely.prepare(gs_safe)
for _c,_,w,g,one in sorted(cand,key=lambda t:t[:2]):
    near_s=solid.near(g)
    if near_s is not None and g.intersection(near_s).length>.5*g.length and (g.length>w or LS<1):
        if WHOLE and LS==1 and _c<=7 and GS.all.intersects(g) and not gs_safe.intersects(g):
            rem_g=g.difference(near_s)
            for q in getattr(rem_g,'geoms',[rem_g]):
                if q.geom_type=='LineString' and q.length>8:
                    cs=list(q.coords)
                    def _ext(p0,p1,d=1.5): L=math.dist(p0,p1) or 1;return (p0[0]+(p0[0]-p1[0])*d/L,p0[1]+(p0[1]-p1[1])*d/L)
                    q2=LineString([_ext(cs[0],cs[1]),*cs[1:-1],_ext(cs[-1],cs[-2])])
                    if _c<4: bigside.add(id(q2))
                    if one and _c<4: oneway.add(id(q2))
                    side.append((w,q2,False));cover(q2.buffer(w/2+.5,cap_style='flat'))
        continue
    if _c<4: bigside.add(id(g))
    if one and _c<4: oneway.add(id(g))
    side.append((w,g,False));cover(g.buffer(w/2+(4 if LS<1 else .5),cap_style='flat'))
# keep only side streets that connect back to the route
shapes_=[g.buffer(w/2+.3) for w,g,_ in side];touch=STRtree(shapes_);new_=[g.buffer(w/2+.3) for w,g,_ in roads];left=set(range(len(side)));sideok=[]
while new_:
    hit=sorted({int(i) for i in touch.query(new_,predicate='intersects')[1]}&left);left-=set(hit);sideok+=[side[i] for i in hit];new_=[shapes_[i] for i in hit]
if WHOLE and LS==1 and not GS.all.is_empty and left:
    # reconnect Gading Serpong clusters cut off by small mapping/gate gaps (<=20 m), without crossing water or main routes
    wblock_=shapely.union_all(([shapely.make_valid(shapely.Polygon(GS.mv(l['outline']))) for l in GS.D['lakes']] if GS.D else [])+[LineString([mv((p[0],p[1])),mv((p[2],p[3]))]).buffer(p[4]/2+1) for r_ in X_['rivers'] for p in r_['pieces'] if p[4]>=5]+[Point(0,0).buffer(0)]);shapely.prepare(wblock_)
    gs_left={i for i in left if GS.all.intersects(side[i][1])}
    bridged=0;reconn=0
    while gs_left:
        ok_g=[r_[1] for r_ in sideok];ok_t=STRtree(ok_g);best=None
        for i in gs_left:
            g_=side[i][1];idx_=int(ok_t.nearest(g_));tgt_=ok_g[idx_];d_=g_.distance(tgt_)
            if d_<=20 and (best is None or d_<best[0]):
                p1,p2=shapely.ops.nearest_points(g_,tgt_);L_=p1.distance(p2) or 1;dx_,dy_=(p2.x-p1.x)/L_,(p2.y-p1.y)/L_
                gs_br=LineString([(p1.x-dx_*1.2,p1.y-dy_*1.2),(p2.x+dx_*1.2,p2.y+dy_*1.2)])
                if not wblock_.intersects(gs_br) and not gs_safe.intersects(gs_br): best=(d_,i,gs_br)
        if not best: break
        _,i,gs_br=best;sideok.append((min(side[i][0],4.5),gs_br,False));keepg.append(gs_br);bridged+=1
        left.discard(i);gs_left.discard(i);sideok.append(side[i]);reconn+=1;new_=[shapes_[i]]
        while new_:
            hit=sorted({int(j) for j in touch.query(new_,predicate='intersects')[1]}&left);left-=set(hit);gs_left-=set(hit);sideok+=[side[j] for j in hit];reconn+=len(hit);new_=[shapes_[j] for j in hit]
    print(f'Gading Serpong gap bridges: {bridged}, reconnected segments: {reconn}')
if under:  # streets beside an underpass stop at its walls, only the covered part can be crossed
    ramp_=TRZ.difference(CV);o=[]
    for w,g,m_ in sideok:
        if not g.intersects(ramp_): o.append((w,g,m_));continue
        h=g.difference(ramp_.buffer(w/2))
        for q in getattr(h,'geoms',[h]):
            if q.geom_type=='LineString' and q.length>6:
                o.append((w,q,m_))
                for S_ in(bigside,oneway,cutroads):
                    if id(g) in S_: S_.add(id(q))
    keepg+=[g for _,g,_ in sideok];sideok=o
BLISS=WHOLE and LS==1  # The Flavor Bliss has a builder of its own, which also draws its lanes and car park
if BLISS: import flavor_bliss;own_,plot_=translate(flavor_bliss.SITE,-cx,-cy),translate(flavor_bliss.AREA,-cx,-cy);sideok=[r for r in sideok if not own_.contains(r[1])]
def off_court(area):  # lanes of a car park or a petrol station end where a court of our own begins
    o=[]
    for w,g,m_ in sideok:
        if w>3.6 or not g.intersects(area): o.append((w,g,m_));continue
        h=g.difference(area)
        for q in getattr(h,'geoms',[h]):
            if q.geom_type=='LineString' and q.length>6:
                o.append((w,q,m_));keepg.append(q)  # keepg: the ids in the sets below stay valid only while the line lives
                for S_ in(bigside,oneway,cutroads):
                    if id(g) in S_: S_.add(id(q))
        keepg.append(g)
    return o
if BLISS: sideok=off_court(own_)
if BLISS and GS.D: sideok=off_court(GS.site())
allr=roads+sideok
# sidewalks on the outer (left) side of each direction, open where a street joins
SW=1.6;tar=shapely.unary_union([g.buffer(w/2) for w,g,_ in allr]).buffer(SW/2-.15).union(TRZ);walks=[]
tar_t=STRtree([g.buffer(w/2).buffer(SW/2-.15) for w,g,_ in allr]+[TRZ]);off_tar=lambda o:o.difference(shapely.union_all(tar_t.geometries[tar_t.query(o)]))  # the same as difference(tar), but only looks nearby
for w,_,g in fr_+br_:
    o=off_tar(g.offset_curve(w/2-.05+SW/2)) if g.length>3 else LineString()
    walks+=[q for q in getattr(o,'geoms',[o]) if q.geom_type=='LineString' and q.length>1.5]
NOWALK=shapely.union_all([stretch(u,v).buffer(14) for u,v in((8790,9420),(14940,16250),(18370,18790))]+[r['rl'].buffer(14).intersection(AREA.buffer(40)) for r in rides if r['id'] in('syahdan','syahdan2')]+[l.buffer(14).intersection(GS.sector) for l in lines_]) if WHOLE and LS==1 else Point(0,0).buffer(0)  # packed earth right up to the road
walks=[q for g in walks for q in getattr(g.difference(NOWALK),'geoms',[g.difference(NOWALK)]) if q.length>1.5] if not NOWALK.is_empty else walks
# roads that lead away from a junction: sidewalks on the big ones
for w,g,_ in sideok if ALL else []:
    if id(g) not in bigside or g.length<12: continue
    for sd in((1,) if id(g) in oneway else (1,-1)):
        o=off_tar(g.offset_curve(sd*(w/2-.05+SW/2)))
        walks+=[q for q in getattr(o,'geoms',[o]) if q.geom_type=='LineString' and q.length>4]
# median of a divided road: the gap between the two directions is paved over, with a concrete divider
# down the middle that opens at the lights, at crossing streets and at U-turn gaps. The other direction is
# the way back, the route itself where it doubles back after a U-turn, or a one-way street beside it.
opp=[];oppw=[];used=set();own_=[]
for w,g in [(w,g) for w,two,g in fr_+br_ if not two]+[(w,g) for w,g,_ in sideok if id(g) in oneway]:
    for u,v in zip(g.coords,g.coords[1:]):
        if u!=v: opp.append(LineString([u,v]));oppw.append(w);own_.append(id(g))
otree=STRtree(opp);med=[];cur=[];done=[];end_=None
def close_run():
    global cur
    if len(cur)>1: med.append(cur);done.append(LineString([q[:2] for q in cur]))
    cur=[]
for fw,two,line in fr_:
    if end_ and math.dist(end_,line.coords[0])>1: close_run()
    end_=line.coords[-1];s=0
    while not two and s<=line.length:
        p=line.interpolate(s);p1,p2=line.interpolate(max(s-1,0)),line.interpolate(min(s+1,line.length));tx,ty=p2.x-p1.x,p2.y-p1.y;tn=math.hypot(tx,ty) or 1;tx/=tn;ty/=tn
        rx,ry=ty,-tx  # to the right of travel, where the other direction runs in Indonesia
        ray=LineString([(p.x+rx*3,p.y+ry*3),(p.x+rx*45,p.y+ry*45)]);best=None
        for i in otree.query(ray,predicate='intersects'):
            (ux,uy),(vx,vy)=opp[i].coords;c_=((vx-ux)*tx+(vy-uy)*ty)/opp[i].length
            if abs(c_)>.85:
                d=p.distance(ray.intersection(opp[i]))
                if best is None or d<best[0]: best=(d,c_,oppw[i],own_[i])
        ok=False
        if best and best[1]<0:
            gap=best[0]-(fw+best[2])/2;o=fw/2+gap/2;q=(p.x+rx*o,p.y+ry*o,gap+2)  # middle of the gap; 1 m under each road edge
            # carriageways drawn a little too wide can touch or overlap: the divider still stands between them
            ok=best[0]>=4.5 and gap<22 and not any(l.distance(Point(q[:2]))<3 for l in done)
        if ok: cur.append(q);used.add(best[3])
        else: close_run()
        s+=4
    if two: close_run()
close_run()
mline=shapely.unary_union([LineString([q[:2] for q in m]) for m in med])
# openings: anything that crosses the median, such as a side street or a U-turn link, and every junction with lights
holes=[q.buffer(6) for j in junc for q in j]  # the divider ends about where traffic stops for the light
for sg in SEG if med else []:
    g=LineString([loc(*p) for p in sg['coords']])
    if not g.intersects(mline): continue
    for x_ in getattr(g.intersection(mline),'geoms',[g.intersection(mline)]):
        if x_.geom_type!='Point': continue
        sm,sg_=mline.project(x_),g.project(x_)
        a1,a2=mline.interpolate(sm-1),mline.interpolate(sm+1);c1,c2=g.interpolate(max(sg_-1,0)),g.interpolate(min(sg_+1,g.length))
        cosang=abs((a2.x-a1.x)*(c2.x-c1.x)+(a2.y-a1.y)*(c2.y-c1.y))/((a1.distance(a2) or 1)*(c1.distance(c2) or 1))
        if cosang<.87: holes.append(x_.buffer((sg['width'] or WIDTH.get(sg['class'],4))/2+3))  # crosses at more than 30 degrees
for l in lines_+[l for _,l in cuts]:  # the ride itself, its way back and the shortcuts always get through
    x_=l.intersection(mline);holes+=[q.buffer(11) for q in getattr(x_,'geoms',[x_]) if q.geom_type=='Point']
if med: holes+=[g.buffer(w/2+.5,cap_style='flat') for w,g,_ in sideok if id(g) not in used and g.distance(mline)<w]  # nor on a U-turn link that bends round the end of a divider
for l in lines_ if med else []:  # room to turn round, also where the divider stops short of the turn
    g=l.segmentize(3);c=np.array(g.coords);d=np.diff(c,axis=0);at_=np.r_[0,np.cumsum(np.hypot(*d.T))]
    for s in np.arange(15,at_[-1]-15,3):
        p,q,u,v=(np.array([np.interp(s+o,at_,c[:,k]) for k in(0,1)]) for o in(-15,-9,9,15));a_,b_=q-p,v-u
        if a_@b_<-.6*np.hypot(*a_)*np.hypot(*b_): holes.append(Point(np.interp(s,at_,c[:,0]),np.interp(s,at_,c[:,1])).buffer(9))
if WHOLE and LS==1: shut=stretch(25205,25330).buffer(12);holes=[h.difference(shut) for h in holes]  # after the last U-turn before the lights at Jalan Panjang the kerb runs on
if med: holes+=[l.buffer(2.2) for l in lines_]  # nothing stands in a rider's lane where the two directions squeeze together
if WHOLE and LS==1: holes.append(stretch(22080,22480).buffer(8))  # Jalan Joglo Raya has no divider here
if WHOLE and LS==1: holes+=[Point(16337-cx,2647-cy).buffer(16),Point(16300-cx,2640-cy).buffer(21)]  # the junction with Jalan Panjang: no divider on its east side, and on the west side it ends before the zebra
if WHOLE and LS==1: holes+=[Point(x-cx,y-cy).buffer(r) for x,y,r in((2359.6,1985.1,9),(2306,2016.7,6),(3695.9,50.4,5))]  # slip roads that a divider would block
holes=shapely.unary_union(holes) if holes else Point(0,0).buffer(0)
# over a wide river the two directions have a bridge each when they lie well apart, with the water showing between them
rz=[LineString([mv(p[:2]),mv(p[2:4])]).buffer(p[4]/2+11,quad_segs=3) for rv in X_['rivers'] for p in rv['pieces'] if p[4]>=16 and near_route.distance(Point(mv(p[:2])))<120]
OPEN_=shapely.union_all([LineString([p[:2],q[:2]]).buffer(min(p[2],q[2])/2-1,cap_style='flat') for m in med for p,q in zip(m,m[1:]) if min(p[2],q[2])>=7 and p[:2]!=q[:2]]+[Point(0,0).buffer(0)]).intersection(shapely.union_all(rz)) if rz else Point(0,0).buffer(0);shapely.prepare(OPEN_)
divider=mline.difference(shapely.unary_union([holes,OPEN_.buffer(1)])) if med else LineString()
mfill=shapely.unary_union([LineString([p[:2],q[:2]]).buffer(max(p[2],q[2],1)/2,cap_style='flat') for m in med for p,q in zip(m,m[1:])]) if med else Point(0,0).buffer(0)
paved=shapely.unary_union([g.buffer(w/2+.8) for w,g,_ in allr]+[g.buffer(w/2+2.2) for w,g,_ in roads]+[l.buffer(3.6) for _,l in cuts]+[mfill]);shapely.prepare(paved)
# no sidewalk across the paved gap between two directions (such as on a U-turn link) or on a small island between roads
alltar=shapely.unary_union([g.buffer(w/2,quad_segs=4) for w,g,_ in allr]+[mfill]);DISC=[Point(q[:2]).buffer(q[2]-RINGW(q)/2+1.5) for q in rings]
nowalk=shapely.union_all([mfill.buffer(.3)]+DISC+[shapely.Polygon(h) for p in getattr(alltar,'geoms',[alltar]) for h in p.interiors if shapely.Polygon(h).area<1200]);shapely.prepare(nowalk)
walks=[q for g in walks for h in [g.difference(nowalk) if nowalk.intersects(g) else g] for q in getattr(h,'geoms',[h]) if q.geom_type=='LineString' and q.length>(4 if h is not g else 1.5)]
# buildings: life-size footprints at the scaled position, nearest to the route first
def pieces(m,depth=0):
    # one block per simple outline; L and U shapes are cut in half until blocks fit them
    q=m.minimum_rotated_rectangle
    if q.geom_type!='Polygon': return []
    c=list(q.exterior.coords);a_,b_=math.dist(c[0],c[1]),math.dist(c[1],c[2])
    if LS<1 or depth>3 or max(a_,b_)<8 or m.area>.82*q.area: return [q]
    if a_<b_: c=c[1:]+c[1:2]
    m1=((c[0][0]+c[1][0])/2,(c[0][1]+c[1][1])/2);m2=((c[2][0]+c[3][0])/2,(c[2][1]+c[3][1])/2)
    o=[]
    for h in shapely.ops.split(m,shapely.affinity.scale(LineString([m1,m2]),1.2,1.2)).geoms: o+=pieces(h,depth+1)
    return o
def along_branch(g,area):  # buildings also line the roads that lead away from the ride
    return any(area>least and not b.is_empty and b.distance(g)<far_ for b,far_,least in zip(branch,(24,13),(50,50)))
monuments=[((l['at'][0]-cx)*LS,(l['at'][1]-cy)*LS) for l in R.get('landmarks',[]) if l['kind']=='rotunda']
behind=[];bs=[];bigs=[];named=[];roofs=[];roofid=set();mosques=[]
for b in load('building',['height','num_floors','names','measured_height','class']):
    g=shapely.from_wkb(b['geometry']);c=g.centroid;gx,gy=loc(c.x,c.y)
    home_=AREA.contains(Point(gx,gy))
    if near_route.distance(Point(gx,gy))>BUILD_REACH+350 and not home_ and not along_branch(Point(gx,gy).buffer(20),99): continue
    real=shapely.make_valid(shapely.transform(g,lambda q:(q-[c.x,c.y])*[K*CX,K]))
    # measured from the wall, so a mall counts as near even though its middle is far; big ones show from further away
    d=near_route.distance(translate(real,gx,gy))
    if d>(BUILD_REACH+120 if real.area>800 else (8 if real.area>120 else -12 if ALL else 0)+BUILD_REACH if real.area>60 else BUILD_REACH-(20 if ALL else 8)) and not home_ and not along_branch(translate(real,gx,gy),real.area):
        if real.area>18 and b['class']!='roof': behind.append((translate(real,gx,gy),b))  # drawn as whole rows, see rows.py
        continue
    if any(math.dist((gx,gy),m)<20 for m in monuments): continue
    if b['class']=='mosque': mosques.append(id(b))
    if real.area>400: bigs.append((translate(real,gx,gy),id(b)))
    if b['names'] and b['names']['primary'] and b['class'] not in('roof','mosque','train_station') and (real.area>1000 or landmarks.known(b['names']['primary']) and real.area>150):
        named.append((b['names']['primary'],translate(real,gx,gy),id(b),b['class'] or ''))
    if b['class']=='roof' and real.area>90:  # an open roof on columns, such as at a petrol station
        c_=list(real.minimum_rotated_rectangle.exterior.coords);u_,v_=(c_[0],c_[1]),(c_[1],c_[2]);u_,v_=(u_,v_) if math.dist(*u_)>math.dist(*v_) else (v_,u_)
        roofid.add(id(b));roofs.append((gx,gy,math.dist(*u_),math.dist(*v_),math.atan2(u_[1][1]-u_[0][1],u_[1][0]-u_[0][0])))
    ps=sorted((q for o in getattr(real,'geoms',[real]) if o.geom_type=='Polygon' for q in pieces(o)),key=lambda q:-q.area)
    hh=b['height'] or (b['num_floors'] and b['num_floors']*3.5) or b['measured_height'] or random.choice([4,4,7,7,10])
    if GS.sector.contains(Point(gx,gy)) and real.area<260: hh=min(hh,gading_serpong.SECTOR_HOUSE)
    hh=max(hh,LOW)
    for i,m in enumerate(ps):
        q=list(m.exterior.coords);l1,l2=math.dist(q[0],q[1]),math.dist(q[1],q[2])
        if min(l1,l2)<2 or max(l1,l2)>(35 if LS<1 else 500): continue
        o=m.centroid;bs.append((d,gx+o.x,gy+o.y,translate(m,-o.x,-o.y),l1,l2,math.atan2(q[1][1]-q[0][1],q[1][0]-q[0][0]),b if i==0 else {**b,'names':None},hh,id(b)))
bs.sort(key=lambda t:t[0]);placed=[];grid={};owner={}  # owner: which real building a block belongs to
for d,gx,gy,m,l1,l2,an,b,h,bid in bs:
    for shrink in (1,.8,.6):
        mm=translate(shapely.affinity.scale(m,shrink,shrink,origin=(0,0)),gx,gy)
        if min(l1,l2)*shrink<2 or paved.intersects(mm): continue
        k=(int(gx//40),int(gy//40));near=[o for i in range(-4,5) for j in range(-4,5) for o in grid.get((k[0]+i,k[1]+j),[])]
        if any(o[1]!=bid and mm.intersection(o[0]).area>.03*mm.area for o in near): continue
        grid.setdefault(k,[]).append((mm,bid))
        placed.append((gx,gy,l1*shrink,l2*shrink,an,h,(b['names'] or {}).get('primary')));owner[placed[-1][:2]]=bid;break
    else:
        if l1*l2<1500: continue
        # a road runs through this large block: keep the parts of it that are clear, as smaller blocks
        n1,n2=max(1,round(l1/30)),max(1,round(l2/30));w1,w2=l1/n1,l2/n2;first=True
        for i in range(n1):
            for j in range(n2):
                u,v=(i+.5)*w1-l1/2,(j+.5)*w2-l2/2;x,y=gx+u*math.cos(an)-v*math.sin(an),gy+u*math.sin(an)+v*math.cos(an)
                mm=translate(shapely.affinity.rotate(shapely.box(-w1/2,-w2/2,w1/2,w2/2),an,origin=(0,0),use_radians=True),x,y);k=(int(x//40),int(y//40))
                if paved.intersects(mm) or any(o[1]!=bid and mm.intersects(o[0]) for di in range(-4,5) for dj in range(-4,5) for o in grid.get((k[0]+di,k[1]+dj),[])): continue
                if mm.intersection(translate(m,gx,gy)).area<.35*mm.area: continue
                grid.setdefault(k,[]).append((mm,bid));placed.append((x,y,w1,w2,an,h,(b['names'] or {}).get('primary') if first else None));owner[(x,y)]=bid;first=False
# ---- XML
out=[];ref=0
def item(cls,props,kids=''):
    global ref;ref+=1
    return f'<Item class="{cls}" referent="R{ref}"><Properties>{props}</Properties>{kids}</Item>'
st=lambda k,v,t='string':f'<{t} name="{k}">{escape(str(v))}</{t}>'
AT=None  # set while drawing something made of several parts, so that all of it is lifted by the same height
def part(*t): return (*t,*(1,'Part','')[len(t)-11:],AT)
SHADE={'Bridge','Toll road','Platform','Footbridge','Canopy','Station canopy'}  # flat things high up that still give shade
# shadows cost memory and drawing time, so the land and small things cast none
def shades(name,sx,sy,sz): return name in SHADE or name not in('Ground','Divider') and min(sx,sz)>=9 and sy>=9
def part_xml(name,X,Y,Z,sx,sy,sz,r,col,mat,collide,shape=1,cls='Part',extra=''):
    assert max(sx,sy,sz)<=2048,('Studio cuts parts to 2048 studs',name,sx,sy,sz)
    m=''.join(f'<R{i}{j}>{r[i][j]:.5g}</R{i}{j}>' for i in range(3) for j in range(3))
    c=0xFF000000|col[0]<<16|col[1]<<8|col[2];b=lambda v:'true' if v else 'false'
    return item(cls,st('Name',name)+f'<CoordinateFrame name="CFrame"><X>{X:.3f}</X><Y>{Y:.3f}</Y><Z>{Z:.3f}</Z>{m}</CoordinateFrame><Vector3 name="size"><X>{sx:.3f}</X><Y>{sy:.3f}</Y><Z>{sz:.3f}</Z></Vector3><Color3uint8 name="Color3uint8">{c}</Color3uint8>'
     +st('Anchored','true','bool')+st('CanCollide',b(collide),'bool')+st('CanQuery',b(collide),'bool')+st('CastShadow',b(collide and shades(name,sx,sy,sz)),'bool')+st('Material',mat,'token')+(st('shape',shape,'token') if cls!='WedgePart' else '')+st('TopSurface',0,'token')+st('BottomSurface',0,'token')+extra)
def yaw(dx,dz):  # rotation whose +X axis points along (dx,dz)
    n=math.hypot(dx,dz);c,s=dx/n,dz/n
    return ((c,0,-s),(0,1,0),(s,0,c))
FLAT=((0,1,0),(-1,0,0),(0,0,1)) # cylinder axis (X) turned vertical
def pts(g,tol): return [(x*SPM,-y*SPM) for x,y in g.simplify(tol).coords]
# surfaces seen on street photos: pale concrete roads and red paved footpaths, in metres along the commute
some=lambda *t:shapely.union_all([stretch(u,v).buffer(b_) for u,v,b_ in t]) if WHOLE and LS==1 else Point(0,0).buffer(0)
PALE=some((7200,8770,45),(9470,10400,30));REDPATH=some((6010,6330,40),(9470,10400,30));
if WHOLE and LS==1: REDPATH=shapely.union_all([REDPATH,shapely.ops.substring(rl,10480-MOVED,10930-MOVED).buffer(30)])  # along the sheds that sell stone
shapely.prepare(PALE);shapely.prepare(REDPATH)
tone=lambda x,z:(136,136,132) if PALE.intersects(Point(x/SPM,-z/SPM)) else (62,63,68)
folders={'Roads':[],'Side streets':[],'Sidewalks':[],'Markings':[],'Buildings':[],'Ground':[]}
def road(w,g,main):
    P=[(x*SPM,-y*SPM) for x,y in g.simplify(.25 if main or id(g) in bigside else .7).segmentize(400).coords];f=folders['Roads' if main else 'Side streets'];ws=w*SPM;top=.12 if main else .06
    col=0 if main or id(g) in cutroads or id(g) in bigside else (68,69,74)
    for (x,z),(u,v) in zip(P,P[1:]):
        L=math.dist((x,z),(u,v))
        if L<.05: continue
        f.append(part('Road',(x+u)/2,top/2,(z+v)/2,L,top,ws,yaw(u-x,v-z),col or tone((x+u)/2,(z+v)/2),272,False))
    for i,(x,z) in enumerate(P):
        # round off real bends and the ends of the main road; a nearly straight joint needs nothing
        if 0<i<len(P)-1:
            t=abs((math.atan2(P[i+1][1]-z,P[i+1][0]-x)-math.atan2(z-P[i-1][1],x-P[i-1][0])+math.pi)%(2*math.pi)-math.pi)
            if t*ws<(1.2 if main else 2.5): continue
        elif not main and ALL and w>3: continue
        elif EXACT and math.dist((x/SPM,-z/SPM),rl.coords[0])<1: continue  # the street runs on behind the start
        f.append(part('Joint',x,top/2,z,top,ws,ws,FLAT,col or tone(x,z),272,False,2))
for r in allr: road(*r)
if WHOLE and LS==1:  # the court of the petrol station in Gading Serpong lies a little lower than the drives through it
    def strip_(p,q,w): u,v=(q[0]-p[0])*SPM,-(q[1]-p[1])*SPM;folders['Side streets'].append(part('Road',(p[0]+q[0])/2*SPM,.02,-(p[1]+q[1])/2*SPM,math.hypot(u,v),.04,w*SPM,yaw(u,v),(74,75,80),272,False))
    GS.yard(strip_)
# corners: junctions get rounded corners, and thin strips and small triangles between roads are paved instead of left as grass
tarmac=shapely.unary_union([g.buffer(w/2,quad_segs=4) for w,g,_ in allr]+[mfill]);R_=4.5
closeby=shapely.union_all([l.buffer(25) for l in lines_+[l for _,l in cuts]]);tar_near=tarmac.intersection(closeby.buffer(90)) if not GS.town.is_empty else tarmac
def between(R=R_):
    # everything that lies between roads: corners, wedges, small islands and the odd sliver
    inside=shapely.unary_union([shapely.Polygon(h) for p in getattr(tar_near,'geoms',[tar_near]) for h in p.interiors if shapely.Polygon(h).area<1200]);shapely.prepare(inside)
    g=shapely.unary_union([tar_near.buffer(R,quad_segs=2).buffer(-R-.02,quad_segs=2),inside]).difference(tarmac)
    return [q for q in getattr(g,'geoms',[g]) if q.geom_type=='Polygon' and closeby.intersects(q) and q.area>(.7 if inside.intersects(q) else 1.5 if lanes_near.intersects(q) else 5) and not q.buffer(-.15).is_empty]
fills=[];exact=[];kerbs=[];cores=[];closeby,lanes_near=(shapely.union_all([l.buffer(d_) for l in lines_+[l for _,l in cuts]]) for d_ in(25,11));shapely.prepare(closeby);shapely.prepare(lanes_near);slabs=[]
homes=[shapely.affinity.translate(shapely.affinity.rotate(shapely.box(-p[2]/2,-p[3]/2,p[2]/2,p[3]/2),p[4],origin=(0,0),use_radians=True),p[0],p[1]) for p in placed];htree=STRtree(homes)
# Grass only lies beyond the road or on an island with a kerb: whatever is between roads and too small or too narrow for an island is paved
loose=[]
for q in between():
    if len(htree.query(q,predicate='intersects')): continue  # a block with a building on it
    core=[c for h in [q.buffer(-1.2).buffer(1.25,quad_segs=1).intersection(q)] for c in getattr(h,'geoms',[h]) if c.geom_type=='Polygon' and c.area>14]
    cores+=core;loose.append(q.difference(shapely.union_all(core)) if core else q);kerbs+=[LineString(e.exterior.simplify(.2).coords) for c in core for h in [c.buffer(-.25,join_style='mitre')] for e in getattr(h,'geoms',[h]) if e.geom_type=='Polygon' and not e.is_empty]
verges=GS.verges(sideok,bigside,oneway,tarmac);kerbs+=[LineString(e.exterior.simplify(.2).coords) for c in verges for h in [c.buffer(-.25,join_style='mitre')] for e in getattr(h,'geoms',[h]) if e.geom_type=='Polygon' and not e.is_empty]
def pave(q,deep=0):
    # one slab just under the road top where it stays hidden below the roads around it, otherwise in halves, at last in triangles
    q=q.simplify(.15);m=q.minimum_rotated_rectangle
    if q.area<.7 or q.buffer(-.15).is_empty or m.geom_type!='Polygon': return
    if not deep and lanes_near.intersects(q) and m.difference(shapely.union_all([tarmac_near(m),q.buffer(.1)])).area>.05:
        # beside a ride the ends of slabs would show as steps in the edge of the road: triangles follow it exactly
        n_=len(fills);fills.extend(t for h in getattr(q.buffer(.05,join_style='mitre'),'geoms',[q.buffer(.05,join_style='mitre')]) for t in shapely.constrained_delaunay_triangles(h).geoms if t.area>.03);exact.append(len(fills)-n_);return
    if m.difference(shapely.union_all([tarmac_near(m),q.buffer(.4)])).area<.5: slabs.append(m);return
    if deep<2:
        c=list(m.exterior.coords);c=c[1:]+c[1:2] if math.dist(c[0],c[1])<math.dist(c[1],c[2]) else c
        cut_=shapely.affinity.scale(LineString([((c[0][k]+c[1][k])/2 for k in(0,1)),((c[2][k]+c[3][k])/2 for k in(0,1))]),1.3,1.3)
        for h in shapely.ops.split(q,cut_).geoms: pave(h,deep+1)
    elif q.geom_type=='Polygon' and q.is_valid: fills.extend(t for t in shapely.constrained_delaunay_triangles(q).geoms if t.area>.3)
tartree=STRtree([g.buffer(w/2-.05) for w,g,_ in allr]+[p for p in getattr(mfill,'geoms',[mfill])]);tarmac_near=lambda m:shapely.union_all(tartree.geometries[tartree.query(m)])
ctree=STRtree(cores)
for h in loose:
    if cores: h=h.difference(shapely.union_all(ctree.geometries[ctree.query(h,predicate='dwithin',distance=1)]))
    for q in getattr(h,'geoms',[h]):
        if q.geom_type=='Polygon': pave(q)
def unpaved():
    done_=STRtree([g.buffer(w/2+.05,quad_segs=4) for w,g,_ in allr]+[p.buffer(.05) for p in getattr(mfill,'geoms',[mfill])]+[t.buffer(.02) for t in fills+slabs]);o=[]
    for q in between():
        if len(htree.query(q,predicate='intersects')): continue
        g=q.difference(shapely.union_all(done_.geometries[done_.query(q)])).difference(shapely.union_all([c.buffer(.3) for c in cores if c.intersects(q)])).buffer(-.2).buffer(.2)
        o+=[h for h in getattr(g,'geoms',[g]) if h.area>.7]
    return o
for q in unpaved(): fills+=[t for t in shapely.constrained_delaunay_triangles(q.simplify(.1).buffer(.1,join_style='mitre')).geoms if t.area>.1]  # what the slabs missed
left_=[(round(h.centroid.x+cx),round(h.centroid.y+cy),round(h.area,1)) for h in unpaved()]
for m in slabs:
    if TR and TRZ.intersects(m): continue  # the underpass lies below
    c=list(m.exterior.coords);x,y=m.centroid.coords[0];folders['Roads'].append(part('Corner',x*SPM,.085,-y*SPM,math.dist(c[0],c[1])*SPM+.5,.09,math.dist(c[1],c[2])*SPM+.5,yaw(c[1][0]-c[0][0],-(c[1][1]-c[0][1])),tone(x*SPM,-y*SPM),272,False))
# median: long pieces of tarmac just under the road top, right up to the divider on both sides, cut where the median bends or widens.
# A wide one lies in two halves, so that each follows the slope of its own side.
dry=[]
for m in med:
    c_=[]
    for q in m:
        if OPEN_.intersects(Point(q[:2]).buffer(2)):
            if len(c_)>1: dry.append(c_)
            c_=[]
        else: c_.append(q)
    if len(c_)>1: dry.append(c_)
for m in dry:
    i=0;runs=[]
    while i<len(m)-1:
        k=i+1
        while k+1<len(m):
            ch=LineString([m[i][:2],m[k+1][:2]])
            if any(ch.distance(Point(q[:2]))>.3 for q in m[i+1:k+1]) or max(q[2] for q in m[i:k+2])-min(q[2] for q in m[i:k+2])>1: break
            k+=1
        runs.append((m[i][0]*SPM,-m[i][1]*SPM,m[k][0]*SPM,-m[k][1]*SPM,max(q[2] for q in m[i:k+1])*SPM));i=k
    way=[math.atan2(v-z,u-x) for x,z,u,v,_ in runs];turn_=[abs((b-a+math.pi)%(2*math.pi)-math.pi) for a,b in zip(way,way[1:])]
    for n,(x,z,u,v,wide) in enumerate(runs):
        L=math.dist((x,z),(u,v))
        if L<=.1 or wide<=2*SPM: continue
        ux,uz=(u-x)/L,(v-z)/L;half=2 if wide>9*SPM else 1
        # in a bend the pieces reach past each other, so no grass shows in the outer corner
        e0,e1=(.3+min(wide/2*math.tan(min(t,1.2)/2),3*SPM) for t in((turn_[n-1] if n else 0),(turn_[n] if n<len(turn_) else 0)))
        for h_ in range(half):
            o=(h_-(half-1)/2)*wide/half;folders['Roads'].append(part('Median',(x+u+(e1-e0)*ux)/2-uz*o,.05,(z+v+(e1-e0)*uz)/2+ux*o,L+e0+e1,.1,wide/half,yaw(u-x,v-z),tone((x+u)/2,(z+v)/2),272,False))
DH,DW=.8*SPM,.5*SPM;GRASS=(88,122,66)
# Where the real gap is wide the divider is a planted island with a kerb; elsewhere it is a concrete barrier.
# The island keeps clear of every lane beside it, U-turn links included.
rtree=STRtree([g for _,g,_ in allr]);islands=[]
# the right-hand edge: a sidewalk along two-way roads, a kerb where a one-way road has no divider beside it, so no grass touches a lane
wt_=STRtree(walks);new_=[];solid_=shapely.union_all([tarmac.buffer(-.1),mfill.buffer(.3)])
for w,two,g in fr_+br_:
    if g.length<6: continue
    o=g.offset_curve(-(w/2-.05+SW/2) if two else -(w/2+.15));near_=o.buffer(3)
    if o.is_empty: continue
    o=o.difference(shapely.union_all([walks[k].buffer(1.2) for k in wt_.query(near_)]+[q.buffer(1.2) for q in new_ if q.intersects(near_)]+[shapely.clip_by_rect(tar if two else solid_,*near_.bounds)]))
    for q in getattr(o,'geoms',[o]):
        if q.geom_type!='LineString' or q.length<4: continue
        if two: new_+=[] if NOWALK.intersects(q.centroid) else [q]
        else: kerbs.append(q)
walks+=[q for g in new_ for h in [g.difference(nowalk)] for q in getattr(h,'geoms',[h]) if q.geom_type=='LineString' and q.length>4]
# here the real divider is only a thin concrete kerb without plants, painted black and white from the end of Joglo on
bare=lambda *t:shapely.union_all([stretch(u,v).buffer(25) for u,v in t]+[r['rl'].buffer(25) for r in rides if r['id']=='palmerah']) if WHOLE and LS==1 else Point(0,0).buffer(0)
THIN=bare((8780,9430),(14400,14800),(17000,18400),(22480,27300));PAINT=bare((22480,27300));shapely.prepare(THIN);shapely.prepare(PAINT)
def island(p):
    if THIN.intersects(p): return 0
    c=min((allr[k][1].distance(p)-allr[k][0]/2 for k in rtree.query(p.buffer(20),predicate='intersects')),default=20);return max(0,2*c-1)
for q in getattr(divider,'geoms',[divider]):
    if q.geom_type!='LineString' or q.length<5: continue
    n=max(2,math.ceil(q.length/3));P=[q.interpolate(k/n,normalized=True) for k in range(n+1)];W_=[island(p) for p in P]
    W_=[min(W_[max(0,k-1):k+2]) for k in range(n+1)];W_=[sum(W_[max(0,k-2):k+3])/len(W_[max(0,k-2):k+3]) if min(W_[max(0,k-2):k+3])>1.8 else W_[k] for k in range(n+1)]
    i=0
    while i<n:
        wide=W_[i]>=1.8 and W_[i+1]>=1.8;k=i+1;ok=lambda k:(W_[k]>=1.8)==wide and (not wide or max(W_[i:k+1])-min(W_[i:k+1])<.7)
        while k<n and ok(k+1 if wide or k+1==n else k) and all(LineString([P[i],P[k+1]]).distance(p)<(.25 if wide else .15) for p in P[i+1:k+1]): k+=1
        (x,z),(u,v)=(P[i].x*SPM,-P[i].y*SPM),(P[k].x*SPM,-P[k].y*SPM);L=math.dist((x,z),(u,v));w=min(W_[i:k+1]);i0,i=i,k
        if L<=.1: continue
        put=lambda *t:folders['Roads'].append(part(t[0],(x+u)/2,t[1],(z+v)/2,L+t[2],t[3],t[4],yaw(u-x,v-z),*t[5:]))
        if not wide: put('Divider',DH/2,DW*.5,DH,DW,(196,196,190),816,True);continue
        islands.append((LineString([P[i0],P[k]]),w))
        if TR and TRZ.contains(islands[-1][0].centroid) and any(abs(mv(p)[0]-P[i0].x)+abs(mv(p)[1]-P[i0].y)<160 for t in X_['underpasses'] for p in t['points']):
            # down in the underpass: a row of concrete planters, yellow and blue in turn, filled with bushes
            n_=max(1,round(L/SPM/2.4));wp=min(w,1.3)
            for j in range(n_):
                at=lambda k_:(x+(u-x)*k_/n_,z+(v-z)*k_/n_);(xa,za),(xb,zb)=at(j+.04),at(j+.96);l_=math.dist((xa,za),(xb,zb))
                folders['Roads'].append(part('Divider',(xa+xb)/2,.4*SPM,(za+zb)/2,l_,.8*SPM,wp*SPM,yaw(xb-xa,zb-za),((226,186,52),(48,96,168))[j%2],816,True))
                folders['Roads'].append(part('Island',(xa+xb)/2,1.05*SPM,(za+zb)/2,l_*.86,.55*SPM,wp*.8*SPM,yaw(xb-xa,zb-za),(62,96,46),1280,False))
            continue
        if w<6: put('Divider',.2*SPM,DW*.5,.4*SPM,w*SPM,(196,196,190),816,True);put('Island',.41*SPM,-.1*SPM,.04*SPM,(w-.5)*SPM,GRASS,1280,False);continue
        put('Divider',.185*SPM,.1,.37*SPM,w*SPM,GRASS,1280,True)  # the kerb of a broad island follows its edge where it widens
        dx_,dz_=(u-x)/L,(v-z)/L
        for sd in(1,-1):
            a_,b_=((X_0-dz_*sd*(W_[m]/2-.2)*SPM,Z_0+dx_*sd*(W_[m]/2-.2)*SPM) for X_0,Z_0,m in((x,z,i0),(u,v,k)));folders['Roads'].append(part('Kerb',(a_[0]+b_[0])/2,.21*SPM,(a_[1]+b_[1])/2,math.dist(a_,b_)+.6,.42*SPM,.6*SPM,yaw(b_[0]-a_[0],b_[1]-a_[1]),(196,196,190),816,False))
print('loose grass: paved',len(loose),'islands with a kerb',len(cores),'left',len(left_),left_[:20],'slabs',len(slabs),'corner pieces',len(fills),'of them beside a ride',sum(exact))
lane_=shapely.union_all([g.buffer(w/2-.5,cap_style='flat') for w,g,_ in allr]+[mfill.buffer(-.5)]+[Point(q[:2]).buffer(q[2]+RINGW(q)/2-.6).difference(Point(q[:2]).buffer(q[2]-RINGW(q)/2+.6)) for q in rings]);shapely.prepare(lane_)
clear_=lambda L_:[k for g in L_ for h in [g.difference(lane_) if lane_.intersects(g) else g] for k in getattr(h,'geoms',[h]) if k.geom_type=='LineString' and k.length>(3 if h is not g else .5)]
kerbs,walks=clear_(kerbs),clear_(walks)
# The road gets narrower in steps, so the sidewalk beside it came out in loose pieces: one short piece closes each gap
for (x0_,y0_),(x1_,y1_),_,tap_ in NARROW_STRETCHES:
    near_=LineString([((x0_-cx)*LS,(y0_-cy)*LS),((x1_-cx)*LS,(y1_-cy)*LS)]).buffer((tap_+10)*LS);ends_=[(Point(c),i) for i,g in enumerate(walks) if g.intersects(near_) for c in(g.coords[0],g.coords[-1]) if near_.contains(Point(c))];used_=set()
    for d_,i,j in sorted((a.distance(b),i,j) for i,(a,m) in enumerate(ends_) for j,(b,n) in enumerate(ends_) if i<j and m!=n):
        # up to 1.7 m; more only where the road bulges out between its steps, and not at a side street
        if i in used_ or j in used_ or d_>1.7*LS and not(d_<11*LS and all(min(math.dist((ends_[q][0].x/LS+cx,ends_[q][0].y/LS+cy),b) for b in((1256.7,984.3),(1264.1,990.7)))<1.5 for q in(i,j))): continue
        used_|={i,j}
        if d_>.1: walks.append(LineString([ends_[i][0],ends_[j][0]]))
if WHOLE and LS==1:  # Jalan Pos Pengumben at Jalan Panjang: no loose strips of sidewalk inside the crossing
    strips=shapely.union_all([Point(16303-cx,2650-cy).buffer(6.5),Point(16324-cx,2635.5-cy).buffer(8)]);walks=[q for g in walks for q in getattr(g.difference(strips),'geoms',[g.difference(strips)]) if q.length>1.5]
if WHOLE and LS==1: kerbs=[k for g in kerbs for h in [g.difference(GS.court)] for k in getattr(h,'geoms',[h]) if k.geom_type=='LineString' and k.length>.5]
kerbs=[k for g in kerbs for h in [g.difference(shapely.union_all(DISC))] for k in getattr(h,'geoms',[h]) if k.geom_type=='LineString' and k.length>1] if DISC else kerbs
for q in rings:  # the island in a roundabout: its grass and kerb lie over the ends of the roads that join the ring
    W_=roomy(RINGW(q),False);r_=q[2]-W_/2;m=max(14,round(2*math.pi/(2*math.acos(1-.08/q[2]))))
    for k in range(m):  # the ring itself, whole and round, under the roads that join it
        t=2*math.pi*(k+.5)/m;ux,uy=math.cos(t),math.sin(t);folders['Side streets'].append(part('Road',(q[0]+ux*q[2])*SPM,.045,-(q[1]+uy*q[2])*SPM,2*(q[2]+W_/2)*math.tan(math.pi/m)*SPM+.1,.09,W_*SPM,yaw(-uy,-ux),tone((q[0]+ux*q[2])*SPM,-(q[1]+uy*q[2])*SPM),272,False))
    n=max(16,round(2*math.pi/(2*math.acos(1-.06/max(r_,1)))));b_=min(6,r_-.3)
    for k in range(n):
        t=2*math.pi*(k+.5)/n;ux,uy=math.cos(t),math.sin(t);R0=yaw(-uy,-ux)
        for rad,wd,h_,nm,col_,mt in((r_-.13,.26,.6,'Kerb',(196,196,190),816),(r_-.26-b_/2,b_,.4,'Island',GRASS,1280)): folders['Roads'].append(part(nm,(q[0]+ux*rad)*SPM,h_/2,-(q[1]+uy*rad)*SPM,2*(rad+wd/2)*math.tan(math.pi/n)*SPM+.1,h_,wd*SPM,R0,col_,mt,False))
for g in kerbs:
    Q=pts(g,.1)
    for (x,z),(u,v) in zip(Q,Q[1:]):
        L=math.dist((x,z),(u,v))
        if L>1 and not TRZ.intersects(Point((x+u)/2/SPM,-(z+v)/2/SPM)): folders['Roads'].append(part('Kerb',(x+u)/2,.3,(z+v)/2,L+.8,.6,.9,yaw(u-x,v-z),(196,196,190),816,False))
# sidewalks that are easy to ride on: Jalan Joglo Raya where the queues are, see Sidewalks.lua. Old km, a guess from how busy it is
EASY=shapely.union_all([stretch(u,v).buffer(22) for u,v in((19800,20200),(20600,20930),(23250,23700))]) if WHOLE and LS==1 else Point(0,0).buffer(0);shapely.prepare(EASY);easy_len=0
WALKS=[]  # x z of both ends in studs, easy
for g in walks:
    P=pts(g,.2)
    for (x,z),(u,v) in zip(P,P[1:]):
        L=math.dist((x,z),(u,v))
        if L<=.1: continue
        m_=Point((x+u)/2/SPM,-(z+v)/2/SPM);ez=EASY.contains(m_);easy_len+=L/SPM*ez;WALKS.append((x,z,u,v,ez))
        folders['Sidewalks'].append(part('Sidewalk',(x+u)/2,.125,(z+v)/2,L+.6,.25,SW*SPM,yaw(u-x,v-z),(128,124,116) if ez else (158,92,78) if REDPATH.intersects(m_) else (172,168,160),816,False))
# the bare ground behind each piece is slow to ride on as well: how far it goes, up to 12 m, until the next road. Above 0 to the left
VERGE=[]
for x,z,u,v,ez in WALKS:
    L=math.dist((x,z),(u,v));nx_,ny_=(v-z)/L,(u-x)/L;at_=[((x+(u-x)*k)/SPM,-(z+(v-z)*k)/SPM) for k in(0,.25,.5,.75,1)];box_w=shapely.box(min(q[0] for q in at_)-14,min(q[1] for q in at_)-14,max(q[0] for q in at_)+14,max(q[1] for q in at_)+14)
    T_=tar_t.geometries[tar_t.query(box_w,predicate='intersects')];road_=lambda d:any(shapely.intersects_xy(T_,a+nx_*d,b+ny_*d).any() for a,b in at_)
    l_,r_=[sum(shapely.intersects_xy(T_,a+nx_*d,b+ny_*d).any() for a,b in at_[1:4]) for d in(.5,-.5)];sg=1 if r_>l_ else -1 if l_>r_ else 0
    VERGE.append(sg*(next((d-1 for d in range(1,14) if road_(sg*d)),13)) if sg else 0)
print('sidewalks',len(WALKS),'pieces, easy to ride on',round(easy_len),'m, with slow ground behind',sum(abs(q)>2 for q in VERGE))
# dashed centre line plus a blue guide line on the left, where Indonesia rides
P=pts(rl,.25);RP=LineString(P)
def strip(line,start,length,w,y,col,name,mat):
    p,q=line.interpolate(start),line.interpolate(min(start+length,line.length))
    if p.distance(q)>.1: folders['Markings'].append(part(name,(p.x+q.x)/2,y,(p.y+q.y)/2,p.distance(q),.04,w,yaw(q.x-p.x,q.y-p.y),col,mat,False))
DL,DS=(16,64) if ALL else (9,26)
def lanes(w,two): return (4 if w>=12.5 else 2) if two else 1 if w<6.5 else 2 if w<9.5 else 3 if w<13.5 else 4
# no lines at the guard post of Sektor 1D, inside a junction with lights, on a crossing big road, or where a divided road runs together into one
ends_=[Point(p) for rs in(fr0,br0) for (w0,t0,g0),(w1,t1,g1) in zip(rs,rs[1:]) if t0!=t1 for p in(g1.coords[0],)]
bare_=shapely.union_all([q.buffer(13) for j in junc for q in j]+[p.buffer(16) for p in ends_]+[Point(-48.5-cx,1061.5-cy).buffer(8)]+[g.buffer(w/2+1.5,cap_style='flat') for w,g,_ in sideok if id(g) in bigside and g.distance(near_route)<30]);shapely.prepare(bare_)
def lane_marks(w,two,g,phase=0):
    # one unbroken line down the middle of a two-way road, dashes between lanes in one direction; phase keeps the rhythm of the dashes
    n=lanes(w,two)
    for k in range(1,n):
        o=(k/n-.5)*w
        q=g.offset_curve(-o) if o else g
        for h in getattr(q,'geoms',[q]):
            if h.length<1: continue
            if two and not o:
                h=h.difference(bare_)
                for m in getattr(h,'geoms',[h]):
                    if m.geom_type!='LineString' or m.length<4: continue
                    c=[(x*SPM,-y*SPM) for x,y in m.simplify(.12).coords]
                    for a_,b_ in zip(c,c[1:]): strip(LineString([a_,b_]),0,1e9,.5,.15,(235,235,235),'Dash',272)
                continue
            l_=LineString([(x*SPM,-y*SPM) for x,y in h.coords]);s=-phase%DS
            while s<l_.length-DL/2:
                p=l_.interpolate(s+DL/2)
                if not bare_.contains(Point(p.x/SPM,-p.y/SPM)): strip(l_,s,DL,.5,.15,(235,235,235),'Dash',272)
                s+=DS
s=0
for w,two,g in fr0: lane_marks(w,two,g,s);s+=g.length*SPM
for w,two,g in [t for t in br_ if not t[1]]+fw_one: lane_marks(w,two,g)
for w,g,_ in sideok if ALL else []:
    if id(g) in bigside and g.length>25:
        q=LineString([(x*SPM,-y*SPM) for x,y in g.coords]);s=20
        while s<q.length-15: strip(q,s,DL,.5,.09,(225,225,225),'Side dash',272);s+=DS
if WHOLE and LS==1:  # the green lane for cycles and motorbikes on Jalan Alam Sutera Boulevard
    o=0
    for w,two,g in fr0:
        q=shapely.ops.substring(g,max(0,6600-o),max(0,min(g.length,6900-o)));o+=g.length
        if q.length<5: continue
        for off,wd,col,y_ in((w/2-1.15,2,(58,120,84),.14),(w/2-2.3,.15,(235,235,235),.15)):
            c=[(x*SPM,-y*SPM) for x,y in q.offset_curve(off).simplify(.1).coords]
            for p,r in zip(c,c[1:]): strip(LineString([p,r]),0,1e9,wd*SPM,y_,col,'Bike lane',272)
def guide(runs_):
    # the guide line keeps to the middle of the left lane and moves over gradually where the number of lanes changes
    c=[p for _,_,g in runs_ for p in g.coords];g=LineString([p for i,p in enumerate(c) if i==0 or p!=c[i-1]]);at=np.cumsum([0]+[t[2].length for t in runs_]);n=max(2,int(g.length/2.5));S_=np.linspace(0,g.length,n+1)
    side=np.array([w/lanes(w,two)/2-w/2 for w,two,_ in runs_])[np.clip(np.searchsorted(at,S_,'right')-1,0,len(runs_)-1)]
    k=min(8,n//2);side=np.convolve(np.pad(side,k,'edge'),np.ones(2*k+1)/(2*k+1),'valid')
    p,a_,b_=(shapely.get_coordinates(shapely.line_interpolate_point(g,np.clip(S_+e,0,g.length))) for e in(0,-4,4));t=b_-a_;L=np.hypot(*t.T);L[L==0]=1;t/=L[:,None]
    q=np.c_[p[:,0]+t[:,1]*side,p[:,1]-t[:,0]*side];keep=[0]+[i for i in range(1,n) if (q[i+1]-q[i-1])@t[i]>0]+[n]
    return LineString([(x*SPM,-y*SPM) for x,y in q[keep]])
gl=guide(fr0)
for q in getattr(gl,'geoms',[gl]):
    c=list(q.simplify(.3).coords)
    for p,r in zip(c,c[1:]): strip(LineString([p,r]),0,1e9,.7,.3,(66,133,244),'Guide',288)
TINT={'cisauk':(150,90,220),'palmerah':(240,200,40),'alsut':(40,190,110),'alsut2':(30,200,210),'syahdan':(235,130,40),'syahdan2':(225,90,150)}  # each ride has its own guide line
for r in rides:
    for c in r['new']:
        g=guide(c)
        for q in getattr(g,'geoms',[g]):
            k_=list(q.simplify(.3).coords)
            for p,o_ in zip(k_,k_[1:]): strip(LineString([p,o_]),0,1e9,.7,.3,TINT.get(r['id'],(66,133,244)),'Guide',288)
# shortcuts (jalan tikus) get their own orange line, so they are easy to find and follow
for _,l in cuts:
    g=LineString([(x*SPM,-y*SPM) for x,y in l.coords]).simplify(.25*SPM).offset_curve(-1.2*SPM)
    for q in getattr(g,'geoms',[g]):
        c=list(q.simplify(.3).coords)
        for p,r in zip(c,c[1:]): strip(LineString([p,r]),0,1e9,.7,.17,(255,150,30),'Shortcut guide',288)
PAL=[(222,214,200),(205,196,180),(236,230,218),(190,198,200),(214,184,160),(180,160,145),(200,210,190),(226,200,150)]
labels=[]
# ---- the land: a net of triangles through the roads, with river beds and underpasses cut into a copy of it
far=lambda x,y:terrain.ground(np.asarray(x)/LS+cx,np.asarray(y)/LS+cy)
zone=shapely.union_all([near_route.buffer(ROAD_REACH+85,quad_segs=4)]+[b.buffer(45,quad_segs=2) for b in branch]+[AREA.buffer(70)]);C0=hills.Corners();rows=[]
# the station at the end or the start of a ride: hall, platforms, footbridge and tracks, from the commuter line
STOP=None;where_='Palmerah' if WHOLE else 'Cisauk' if a.section=='cisauk' else None
if a.world: WD=world.World(cx,cy);STOP=WD.stop;own_zone=zone;shapely.prepare(own_zone);zone=zone.union(WD.zone);C0=WD.corners()
if where_ and LS==1 and not WD:
    import rail_single;STOP=rail_single.station(where_,cx,cy);STOP['ground']=translate(STOP['ground'],-cx,-cy);zone=zone.union(STOP['ground'].buffer(60))
    for x,y,h in STOP['corners']: C0.add(float(x)-cx,float(y)-cy,float(h))
    # small parts that a rider on the street hardly sees, left out to save memory
    STOP['folders']={k:[i for i in v if not any(f'>{n}</string>' in i for n in('Step edge','Ticket gate','Handrail','Platform fence','Yellow line'))] for k,v in STOP['folders'].items()}
    yard_=STOP['ground'];shapely.prepare(yard_)
    placed=[p for p in placed if not yard_.intersects(shapely.affinity.translate(shapely.affinity.rotate(shapely.box(-p[2]/2,-p[3]/2,p[2]/2,p[3]/2),p[4],origin=(0,0),use_radians=True),p[0],p[1]))]
for l,o_ in [(l,14) for l in lines_]+[(l,8) for _,l in cuts]:
    n=int(l.length//65)+1
    for k in range(n+1):
        s=l.length*k/n;p1,p2=l.interpolate(max(s-6,0)),l.interpolate(min(s+6,l.length));L=p1.distance(p2)
        if L<6: continue
        p=l.interpolate(s);rows.append((p.x,p.y,(p2.x-p1.x)/L,(p2.y-p1.y)/L,o_))
hh_=far([r[0] for r in rows],[r[1] for r in rows])
for (x,y,tx,ty,o_),h in zip(rows,hh_):
    for e in(o_,-o_): C0.add(x-ty*e,y+tx*e,h,16)
if WD: WD.more(C0)
x0,y0,x1,y1=zone.bounds;STEP=150;hull=zone.buffer(170,quad_segs=2);shapely.prepare(hull);gx_,gy_=np.meshgrid(np.arange(x0-170,x1+170,STEP),np.arange(y0-170,y1+170,STEP));gx_,gy_=gx_.ravel(),gy_.ravel();m_=shapely.contains_xy(hull,gx_,gy_);gx_,gy_=gx_[m_],gy_[m_]
for x,y,h in zip(gx_,gy_,far(gx_,gy_)): C0.add(x,y,h,45)
if not AREA.is_empty:  # finer where every street can be ridden
    for where_a,apart_ in((AREA_.difference(GS.town),75),):  # Gading Serpong keeps the wide grid, to save memory
        if where_a.is_empty: continue
        shapely.prepare(where_a);u0,v0,u1,v1=where_a.bounds;gx_,gy_=(q.ravel() for q in np.meshgrid(np.arange(u0,u1,apart_),np.arange(v0,v1,apart_)));m_=shapely.contains_xy(where_a,gx_,gy_)
        for x,y,h in zip(gx_[m_],gy_[m_],far(gx_[m_],gy_[m_])): C0.add(x,y,h,apart_*.55)
C0.p=hills.settle(C0.p)
if WD: C0.p=WD.level(C0.p)
land=hills.Net(C0.p);high=lambda x,y:land.height(x,y,far)
Hlow=lambda x,y:high(x,y)-depth(np.atleast_1d(x),np.atleast_1d(y))
WIDE=7;beds=[];cut_=[];C1=hills.Corners()
for row in trench:
    for s,x,y,tx,ty,lo_,ro_ in row:
        d=float(depth([x],[y])[0])
        for e,sg in((lo_,1),(-ro_,-1)):
            hx,hy=x-ty*e,y+tx*e;top=float(high(hx,hy)[0]);C1.add(hx+ty*sg*.2,hy-tx*sg*.2,float(high(x,y)[0])-d if d>.05 else top,.05);C1.add(hx-ty*sg*.2,hy+tx*sg*.2,top,.05)
for rv in X_['rivers']:
    ch=[];last=None
    for x0,y0,x1,y1,w in rv['pieces']+[(0,0,0,0,0)]:
        p,q=mv((x0,y0)),mv((x1,y1));mid=((p[0]+q[0])/2,(p[1]+q[1])/2)
        if w<WIDE or corr.distance(Point(mid))>250 or WD and WD.wet.contains(Point(mid)):
            if len(ch)>1: beds.append(ch)
            ch=[];continue
        if not ch: ch.append((*p,w))
        if math.dist(ch[-1][:2],mid)>24: ch.append((*mid,w))
    if len(ch)>1: beds.append(ch)
for i,ch in enumerate(beds):
    a_=np.array(ch);k_=np.arange(len(a_));ker=lambda v,n:np.array([np.mean(v[max(0,j-n):j+n+1]) for j in k_])
    w=np.maximum(ker(a_[:,2],1),WIDE);x,y=ker(a_[:,0],1),ker(a_[:,1],1);wl_=terrain.water_level(x/LS+cx,y/LS+cy);top=high(x,y)
    lv=ker(np.array([np.min(wl_[max(0,j-2):j+3]) for j in k_]),2);lv=np.minimum(lv,top-np.where(w>=16,3.2,1.8));lv=np.maximum(lv,top-9)
    beds[i]=[(float(x[j]),float(y[j]),float(w[j]),float(lv[j])) for j in k_]
    for j in k_:
        j0,j1=max(j-1,0),min(j+1,len(k_)-1);tx,ty=x[j1]-x[j0],y[j1]-y[j0];L=math.hypot(tx,ty) or 1;tx/=L;ty/=L;b_=10 if w[j]>=16 else 2
        for e in(1,-1):
            for off,hh in((w[j]/2+b_,None),(w[j]/2,lv[j]-.7)):
                X,Y=x[j]-ty*e*off,y[j]+tx*e*off;C1.add(X,Y,float(high(X,Y)[0]) if hh is None else float(hh),1.2)
    cut_+=[LineString([(x[j],y[j]),(x[j+1],y[j+1])]).buffer(max(w[j],w[j+1])/2+(10 if w[j]>=16 else 2),quad_segs=2) for j in k_[:-1]]
wetz=shapely.union_all(cut_) if cut_ else Point(0,0).buffer(0);LAKE=GS.dig(C1,high,allr);nogo=shapely.union_all([wetz.buffer(2),TRZ.buffer(1),LAKE.buffer(2)]);shapely.prepare(nogo);shapely.prepare(wetz)
for i,(x,y,h) in enumerate(C0.p):
    if not nogo.intersects(Point(x,y)): C1.add(x,y,h,.3 if WD and i<len(WD.fixed) else 3)
# close to a cut the net follows the uncut land and its roads more finely, so no road ends up buried there
if not nogo.is_empty:
    ex=[];rim=nogo.buffer(10);near_=nogo.buffer(70);shapely.prepare(near_)
    for l in [g for q in getattr(rim,'geoms',[rim]) for g in [q.exterior,*q.interiors]]+[g for _,g,_ in allr if near_.intersects(g)]:
        ex+=[l.interpolate(k) for k in np.arange(0,l.length+20,20)]
    ex=[p for p in ex if near_.intersects(p) and not nogo.intersects(p)]
    if not GS.town.is_empty:  # away from the rides only where the coarse net is off by more than a hand, in a few rounds
        core=GS.town.difference(shapely.union_all([l.buffer(90,quad_segs=3) for l in lines_]));shapely.prepare(core);late=[p for p in ex if core.contains(p)];ex=[p for p in ex if not core.contains(p)];n_=len(C1.p),len(late)
        for p,h in zip(ex,high([p.x for p in ex],[p.y for p in ex])): C1.add(p.x,p.y,h,14)
        ex=[];xs,ys=np.array([(p.x,p.y) for p in late] or [(0,0)]).T;hs=high(xs,ys)
        for limit in(.5,.2,.08,.05,.04):
            off_=np.abs(hills.Net(C1.p).height(xs,ys,high)-hs)
            for k in np.nonzero(off_>limit)[0]: C1.add(xs[k],ys[k],hs[k],14)
        print('land by the lakes',n_,len(C1.p),'still off by',round(float(np.abs(hills.Net(C1.p).height(xs,ys,high)-hs).max()),2))
    for p,h in zip(ex,high([p.x for p in ex],[p.y for p in ex])): C1.add(p.x,p.y,h,14)
if not LAKE.is_empty:  # no shore may cut into a road beside it: the edges of the road go in wherever the net is off there
    by_=LAKE.buffer(30);shapely.prepare(by_);side_=[(q,w) for w,g,_ in allr if by_.intersects(g) for q in getattr(g.intersection(by_),'geoms',[g.intersection(by_)]) if q.geom_type=='LineString' and q.length>1]
    e_=[p.interpolate(k) for g,w in side_ for o in(0,w/2+.6,-w/2-.6) for p in getattr(g.offset_curve(o) if o else g,'geoms',[g.offset_curve(o) if o else g]) if p.length>1 for k in np.arange(0,p.length+3,3)];e_=[p for p in e_ if not LAKE.intersects(p) and not wetz.intersects(p)]
    xs,ys=np.array([(p.x,p.y) for p in e_]).T;hs=high(xs,ys);n_=len(C1.p);seen=[]
    for limit,apart_ in((.6,6),(.25,5),(.1,4),(.07,3),(.05,2),(.05,2)):
        off_=np.abs(hills.Net(C1.p).height(xs,ys,high)-hs);seen.append((round(float(off_.max()),2),int((off_>.08).sum())))
        for k in np.argsort(-off_)[:int((off_>limit).sum())]: C1.add(xs[k],ys[k],hs[k],apart_)
    off_=np.abs(hills.Net(C1.p).height(xs,ys,high)-hs);print('roads by the lakes: spots',len(xs),'most off, spots off, by round',seen,'at last',round(float(off_.max()),2),int((off_>.08).sum()),'corners added',len(C1.p)-n_)
soil=hills.Net(C1.p,zone);dirt=lambda x,y:soil.height(x,y,high)
r3=lambda p:(p[0]*SPM,p[2]*SPM,-p[1]*SPM)
TOWN=[*[stretch(u*LS,min(v*LS,rl0.length)) for u,v in((3500,5800),(8760,9430),(11400,13750),(14900,1e6)) if WHOLE],shapely.ops.substring(rl,10880,rl.length) if a.section=='cisauk' else None,*[r['rl'] for r in rides if r['id'] in('palmerah','syahdan2')]]  # packed older streets: hardly any grass there
GS.ground(allr,homes)
TOWN=shapely.union_all([l.buffer(75) for l in TOWN if l]+[l.buffer(60) for _,l in cuts]+[AREA.buffer(40)]).difference(wetz);shapely.prepare(TOWN)
# beyond the sidewalk most of Joglo is rocky dirt (ran, who rides there)
DIRT=shapely.union_all([stretch(u,v).buffer(75) for u,v in((8790,9420),(14940,16250),(18370,23750))]+[l.buffer(60) for _,l in cuts]+[shapely.Polygon([mv(p) for p in q['outline']]).buffer(40) for q in R.get('areas',[]) if q['id']=='joglo']).difference(wetz) if WHOLE and LS==1 else Point(0,0).buffer(0);shapely.prepare(DIRT)
if WD: WD.settle(land,allr,soil);box_=lambda p:translate(shapely.affinity.rotate(shapely.box(-p[2]/2,-p[3]/2,p[2]/2,p[3]/2),p[4],origin=(0,0),use_radians=True),p[0],p[1]);placed=WD.free(placed,box_);STOP['ground']=WD.keep
if BLISS and not WD: placed=[p for p in placed if not plot_.contains(Point(p[:2]))]
# between houses the ground is paved or bare earth too, also far behind the road; grass stays where nothing is built
YARDS=shapely.union_all([g.buffer(16,quad_segs=1) for g,_ in behind]+[Point(p[:2]).buffer(max(p[2:4])/2+14,quad_segs=2) for p in placed if not GS.town.contains(Point(p[:2]))],grid_size=.01).buffer(8,quad_segs=1).buffer(-8,quad_segs=1).difference(wetz) if ALL else Point(0,0).buffer(0);shapely.prepare(YARDS)
DIRT=DIRT.union(shapely.union_all([stretch(u,v).buffer(190) for u,v in((8790,9420),(14940,16250),(18370,23750))]).intersection(YARDS)) if WHOLE and LS==1 else DIRT;shapely.prepare(DIRT);TOWN=TOWN.union(YARDS)
if WHOLE and LS==1: TOWN=TOWN.union(shapely.ops.substring(rl,10460-MOVED,10940-MOVED).buffer(45,single_sided=True))  # the paved forecourt of the stone sheds, left of the road
shapely.prepare(TOWN)
for t,h in zip(soil.co,soil.h):
    if WD and WD.cover(t,h): continue
    skin=((150,150,146),816) if TR and TRZ.contains(Point(t.mean(axis=0))) else ((134,112,86),1360) if DIRT.contains(Point(t.mean(axis=0))) else ((158,151,138),816) if TOWN.contains(Point(t.mean(axis=0))) else ((104,132,78),1280)  # underpass walls are concrete
    skin=GS.skin(t) or skin
    if WD: m_=t.mean(axis=0);skin=WD.skin(*m_,own_zone.contains(Point(m_))) or skin
    for c_,r,sz in hills.wedges(*[r3((x,y,z)) for (x,y),z in zip(t,h)],6): folders['Ground'].append(part('Ground',*c_,*sz,r,*skin,True,1,'WedgePart')+('fixed',))
def slab(name,p,q,wide_,thick,col,mat,solid_,over=0,roll=0):  # roll: rise per metre to the right
    # a sloping box whose top runs from p to q (east, north, height in metres)
    a_,b_=np.array(r3(p)),np.array(r3(q));X=(b_-a_);L=np.linalg.norm(X);X/=L;Z=np.array([-X[2],0,X[0]]);Z/=np.linalg.norm(Z);Z[1]=roll;Z-=X*(Z@X);Z/=np.linalg.norm(Z);Y=np.cross(Z,X);c_=(a_+b_)/2-Y*thick*SPM/2
    return part(name,*c_,L+over,thick*SPM,wide_*SPM,np.array([X,Y,Z]).T,col,mat,solid_)+('fixed',)
for t in fills:
    c=list(t.exterior.coords)[:3];h=np.maximum(high([p[0] for p in c],[p[1] for p in c]),dirt([p[0] for p in c],[p[1] for p in c]))
    if TR and TRZ.intersects(t): continue
    for c_,r_,sz in hills.wedges(*[(p[0]*SPM,float(k)*SPM+.2+.13,-p[1]*SPM) for p,k in zip(c,h)],.5): folders['Roads'].append(part('Corner',*c_,*sz,r_,tone(c_[0],c_[2]),272,False,1,'WedgePart')+('fixed',))
# parks, sports fields and open land in a neighbourhood that is built whole: a thin cover that follows the land, and trees
GREEN={'park':((98,132,72),1280),'pitch':((104,146,84),1280),'court':((84,126,112),816),'bare':((142,112,78),1360),'campus':((158,158,154),816),'field':((112,134,76),1280),'wood':((84,112,62),1280),**gading_serpong.GREENS};plant=[];used_=LAKE
for g_ in sorted(json.load(open(HERE+'/data/parks.json',encoding='utf-8'))['greens']+[dict(kind='verge',outline=[(x+cx,y+cy) for x,y in q.exterior.coords]) for q in verges] if not AREA.is_empty else [],key=lambda g:gading_serpong.FIRST.index(g['kind']) if g['kind'] in gading_serpong.FIRST else 9):
    p_=shapely.make_valid(shapely.Polygon([((x-cx)*LS,(y-cy)*LS) for x,y in g_['outline']]))
    if not AREA.buffer(90).intersects(p_): continue
    k_='court' if g_['kind']=='pitch' and p_.area<1200 and not g_.get('size') else 'bare' if g_['kind']=='pitch' and p_.distance(Point(*mv((12264,1913))))<5 else g_['kind']  # Lapangan Putra Harapan is brown earth
    near_=[homes[i] for i in htree.query(p_)];p_=p_.difference(shapely.union_all([used_]+[h.buffer(.5) for h in near_]+[shapely.union_all([g.buffer(w/2+.3) for w,g,_ in allr if g.distance(p_)<12])]));used_=used_.union(p_)
    u0,v0,u1,v1=p_.bounds if not p_.is_empty else (0,0,0,0)
    for i in range(int(u0//40),int(u1//40)+1):
        for j in range(int(v0//40),int(v1//40)+1):
            q_=p_.intersection(shapely.box(i*40,j*40,i*40+40,j*40+40)).simplify(1.6 if g_['kind'] in gading_serpong.GREENS and g_['kind']!='verge' else .5)
            for h in getattr(q_,'geoms',[q_]):
                if h.geom_type!='Polygon' or h.area<8 or not h.is_valid: continue
                for t in shapely.constrained_delaunay_triangles(h).geoms:
                    c=list(t.exterior.coords)[:3];h_=np.maximum(high([p[0] for p in c],[p[1] for p in c]),dirt([p[0] for p in c],[p[1] for p in c]))
                    if t.area>1: folders['Side streets']+=[part('Green',*c_,*sz,r_,*GREEN[k_],False,1,'WedgePart')+('fixed',) for c_,r_,sz in hills.wedges(*[(p[0]*SPM,float(k)*SPM+.15,-p[1]*SPM) for p,k in zip(c,h_)],.4)]
    if g_.get('trees'): plant.append((p_.difference(p_.buffer(-3.5)),55))  # trees round the field
    if g_['kind'] in(n_:={'park':110,'field':420,'wood':60,**gading_serpong.TREES}): plant.append((p_,n_[g_['kind']]))
def profile(x0,y0,x1,y1,hf,gap=4,tol=.03):
    L=math.dist((x0,y0),(x1,y1));n=max(1,math.ceil(L/gap));t=np.linspace(0,1,n+1);h=hf(x0+(x1-x0)*t,y0+(y1-y0)*t);return [(float(t[k]),float(h[k])) for k in hills.simplify(t*L,h,tol)]
def profile2(x0,y0,x1,y1,hf,side,gap=4,tol=.03,lean=.04):
    # for wide roads: a bend also where the land starts to fall another way across the road, or grass comes through on one side
    L=math.dist((x0,y0),(x1,y1))
    if L<gap: return profile(x0,y0,x1,y1,hf)
    n=max(1,math.ceil(L/gap));t=np.linspace(0,1,n+1);x,y=x0+(x1-x0)*t,y0+(y1-y0)*t;nx,ny=-(y1-y0)/L*side,(x1-x0)/L*side;h=hf(x,y);a,b=hf(x+nx,y+ny),hf(x-nx,y-ny);k=sorted({*hills.simplify(t*L,h,tol),*hills.simplify(t*L,(a-b)/2,lean),*hills.simplify(t*L,(a+b)/2-h,lean)});return [(float(t[i]),float(h[i])) for i in k]
# bridge decks: solid road over a river bed or over an underpass
CON=(120,120,118);decked=0
over_=shapely.union_all([wetz.buffer(18)]);shapely.prepare(over_);deep_=wetz.buffer(14);shapely.prepare(deep_)
for w,g,main in allr:
    if not g.intersects(over_): continue
    q=g.intersection(over_)
    for h in getattr(q,'geoms',[q]):
        if h.geom_type!='LineString' or h.length<1: continue
        c=list(h.simplify(.2).coords);c[0]=(c[0][0]*2-c[1][0],c[0][1]*2-c[1][1]) if h.length<3 else c[0]
        for a_,b_ in zip(c,c[1:]):
            if math.dist(a_,b_)<.05: continue
            pr=profile(*a_,*b_,high)
            # the first and last bit of a deck comes down to the ground, so there is no edge to hit
            for e_,p_ in((0,c[0]),(-1,c[-1])):
                if math.dist(p_,(a_,b_)[e_])<.01 and not deep_.intersects(Point(p_)): d_=float(dirt(*p_)[0]);pr[e_]=(pr[e_][0],d_) if abs(d_-pr[e_][1])<.6 else pr[e_]
            low_=0 if main else .04  # side streets lie a little lower, so their edge does not stick out of the road they cross
            for (t0,h0),(t1,h1) in zip(pr,pr[1:]):
                h0-=low_;h1-=low_;f_=lambda t:(a_[0]+(b_[0]-a_[0])*t,a_[1]+(b_[1]-a_[1])*t);folders['Ground'].append(slab('Bridge',(*f_(t0),h0),(*f_(t1),h1),w+(4.4 if main else .8),.9,CON,816,True,4));decked+=1
for m in med:  # the strip between two carriageways has to carry a bike as well, unless each has its own bridge
    for q,q2 in zip(m,m[1:]):
        if not over_.intersects(LineString([q[:2],q2[:2]])) or OPEN_.intersects(LineString([q[:2],q2[:2]])): continue
        L=math.dist(q[:2],q2[:2]);wide=max(q[2],q2[2],1)
        if L<.05: continue
        # a wide deck leans with the land, so its sides meet the two roads
        nx_,ny_=(q2[1]-q[1])/L*wide/2,-(q2[0]-q[0])/L*wide/2;mx_,my_=(q[0]+q2[0])/2,(q[1]+q2[1])/2;l_,r_=high([mx_-nx_,mx_+nx_],[my_-ny_,my_+ny_])
        folders['Ground'].append(slab('Bridge',(*q[:2],float(high(*q[:2])[0])-.04),(*q2[:2],float(high(*q2[:2])[0])-.04),wide,.9,CON,816,True,1,float(r_-l_)/wide))
for row in COVER:
    for r,r2 in zip(row,row[1:]):
        mid=lambda r:(r[1]-r[4]*(r[5]-r[6])/2,r[2]+r[3]*(r[5]-r[6])/2);p,q=mid(r),mid(r2)
        folders['Ground'].append(slab('Bridge',(*p,float(high(*p)[0])),(*q,float(high(*q)[0])),r[5]+r[6]+.8,.7,CON,816,True,.4))
# along the ramps of an underpass, as on the street photos: a striped kerb where the road beside it splits off, then a pale wall with a green railing
def ramp_walls(row,s0,s1):
    box_=TRZ.buffer(60);ride_=shapely.union_all([g.buffer(w/2,cap_style='flat') for w,g,m_ in allr if m_ and g.intersects(box_)]).union(TRZ);by=[(w,g) for w,g,m_ in allr if not m_ and g.intersects(box_)];beside=shapely.union_all([g.buffer(w/2) for w,g in by]);lanes=shapely.union_all([g.buffer(w/2-1.2) for w,g in by])
    top=lambda p,h:(*p,float(high(*p)[0])+h);STRIPE=((236,236,232),(40,40,42));n=0
    def edges(s,sd):  # where the ramp or the ride ends and where the road beside it begins, in metres to the side (sd 1: left)
        i=min(range(len(row)),key=lambda i:abs(row[i][0]-s));_,_,_,tx,ty,l_,r_=row[i];p=rl.interpolate(s);at=lambda e:(p.x-sd*ty*e,p.y+sd*tx*e);deep=float(depth(np.array([p.x]),np.array([p.y]))[0])>.25
        e0=(l_ if sd>0 else r_)+.2
        if not deep:
            hits=ride_.intersection(LineString([at(0 if sd>0 else max(0,r_-4)),at(e0+9)]));e0=max([math.dist((p.x,p.y),c) for g in getattr(hits,'geoms',[hits]) for c in g.coords],default=e0)
        way=beside.intersection(LineString([at(e0),at(e0+6)]));e1=min([math.dist((p.x,p.y),c) for g in getattr(way,'geoms',[way]) for c in g.coords],default=None)
        return at,deep,e0,e1
    for sd in(1,-1):
        S_=[s for s in np.arange(s0-RAMP-60,s1+RAMP+60,2.5)];E_=[edges(s,sd) for s in S_]
        for j,((a,da,a0,a1),(b,db,b0,b1)) in enumerate(zip(E_,E_[1:])):
            if S_[j]+2.5>s0-6 and S_[j]<s1+6: continue  # the covered part: streets cross here
            if a1 is not None and b1 is not None and min(a1-a0,b1-b0)>.35 and max(a1-a0,b1-b0)<5.5:
                wide=min(a1-a0,b1-b0)-.1;p,q=a(a0+.05+wide/2),b(b0+.05+wide/2)
                if math.dist(p,q)<5: folders['Roads'].append(slab('Ramp kerb',top(p,.3),top(q,.3),wide,.45,STRIPE[j%2],816,True));n+=1
            if da and db and j%2==0 and j+2<len(E_) and E_[j+2][1] and not(S_[j]+5>s0-6 and S_[j]<s1+6):  # pieces of 5 m
                c,_,c0,_=E_[j+2];p,q=a(a0+.1),c(c0+.1);line=LineString([p,q])
                if line.intersects(lanes): continue
                folders['Roads'].append(slab('Ramp wall',top(p,.85),top(q,.85),.3,1.1,(222,220,212),816,True,.05))
                folders['Roads'].append(slab('Ramp rail',top(p,1.35),top(q,1.35),.09,.09,(38,122,84),1088,False,.05));folders['Roads'].append(slab('Ramp rail',top(p,1.1),top(q,1.1),.06,.06,(38,122,84),1088,False,.05))
                for t in(.05,.5): m=[p[i]+(q[i]-p[i])*t for i in(0,1)];u=[(q[i]-p[i])/math.dist(p,q)*.05 for i in(0,1)];folders['Roads'].append(slab('Ramp rail',top([m[0]-u[0],m[1]-u[1]],1.35),top([m[0]+u[0],m[1]+u[1]],1.35),.1,.52,(38,122,84),1088,False))
                n+=5
    return n
for row,(s0,s1) in zip(trench,under): print('walls beside the ramps of an underpass, parts:',ramp_walls(row,s0,s1))
print('land corners',len(C1.p),'triangles',len(soil.tri),'bridge decks',decked,'underpasses',[(round(a_),round(b_)) for a_,b_ in under])
# small streams lie flat on the ground, wider rivers in their own bed; bridges get a railing where the ride crosses
I3=((1,0,0),(0,1,0),(0,0,1));folders['Water']=[]
folders['Water'],folders['Overhead']=[],[]
def box(f,name,p,q,wide_,y,high,col,mat,solid_,extend=0):
    (x,z),(u,v)=(p[0]*SPM,-p[1]*SPM),(q[0]*SPM,-q[1]*SPM);L=math.dist((x,z),(u,v))
    if L>.1: folders[f].append(part(name,(x+u)/2,y*SPM,(z+v)/2,L+extend*SPM,high*SPM,wide_*SPM,yaw(u-x,v-z),col,mat,solid_))
BLUE=(74,104,98)
for rv in X_['rivers']:
    last=None
    for x0,y0,x1,y1,w in rv['pieces']:
        p,q=mv((x0,y0)),mv((x1,y1));l=LineString([p,q])
        if corr.distance(l)>250 or WD and WD.wet.intersects(l): continue
        if rv['name'] and all_rl.distance(l)<1 and last!=rv['name']: m=l.centroid;labels.append((m.x*SPM,16,-m.y*SPM,rv['name'],True));last=rv['name']
        if w>=WIDE: continue
        box('Water','River',p,q,w,.007,.014,BLUE,272,False)
        folders['Water'].append(part('River bend',q[0]*SPM,.007*SPM,-q[1]*SPM,.014*SPM,w*SPM,w*SPM,FLAT,BLUE,272,False,2))
for ch in beds:
    for (x,y,w,lv),(u,v,w2,lv2) in zip(ch,ch[1:]):
        if math.dist((x,y),(u,v))>.5: folders['Water'].append(slab('River',(x,y,lv),(u,v,lv2),max(w,w2)+1.5,.3,BLUE,272,False,3))
folders['Water']+=GS.surface(hills.wedges,part,SPM,BLUE);plant+=GS.banks(beds)
wet=[(w,LineString([(x,y),(u,v)])) for ch in beds for (x,y,w,_),(u,v,_,_) in zip(ch,ch[1:])]
for pd in X_['ponds']:
    g=shapely.Polygon([mv(p) for p in pd])
    if near_route.distance(g)>90: continue
    x0,y0,x1,y1=g.bounds;y=y0
    while y<y1:
        for q in getattr(g.intersection(LineString([(x0-1,y+2),(x1+1,y+2)])),'geoms',[g.intersection(LineString([(x0-1,y+2),(x1+1,y+2)]))]):
            if q.geom_type=='LineString' and q.length>1: c=q.coords;box('Water','Pond',c[0],c[-1],4,.007,.014,BLUE,272,False)
        y+=4
bigwet=shapely.union_all([g.buffer(w/2+3,cap_style='flat') for w,g in wet if w>=8]) if wet else Point(0,0).buffer(0)
fancy=[];FANCY=Point(15151-cx,2570-cy).buffer(48) if WHOLE and LS==1 else Point(0,0).buffer(0)  # the river bridge with the white and yellow railing, drawn by sights.py
open_=shapely.union_all([g.buffer(w/2+1) for w,g,_ in sideok if g.distance(bigwet)<5]+[l.buffer(3) for l in lines_]) if not bigwet.is_empty else bigwet
for w,_,g in fr_+br_:
    if g.length<3 or g.distance(bigwet)>20: continue
    q=g.offset_curve(w/2+2.1).intersection(bigwet).difference(open_)
    for h in getattr(q,'geoms',[q]):
        if h.geom_type!='LineString' or h.length<4: continue
        c=list(h.simplify(.3).coords)
        if FANCY.intersects(h) and rl.distance(h)<18: fancy.append(h);continue
        for a_,b_ in zip(c,c[1:]): box('Roads','Railing',a_,b_,.25,.5,1,(150,152,156),816,True,.2)
for w,_,g in fr_+br_ if not OPEN_.is_empty else []:  # and on the inner side of a bridge that stands on its own
    q=g.offset_curve(-w/2-.8).intersection(OPEN_.buffer(2.5)) if g.length>3 else LineString()
    for h in getattr(q,'geoms',[q]):
        if h.geom_type!='LineString' or h.length<2: continue
        c=list(h.simplify(.3).coords)
        for a_,b_ in zip(c,c[1:]): box('Roads','Railing',a_,b_,.25,.5,1,(150,152,156),816,True,.2)
print('open between bridges',round(OPEN_.area),'m2')
# footbridges and toll roads that pass over the route
mid_=lambda l:(lambda q:list(getattr(q,'geoms',[q]))[0].centroid)(all_rl.intersection(l))
folders['Overhead']=[];overs=0;clear=shapely.union_all([g.buffer(w/2+.4) for w,g,_ in allr if g.distance(near_route)<60]);shapely.prepare(clear)
for fb in X_['footbridges']:
    l=LineString([mv(p) for p in fb])
    if all_rl.distance(l)>1: continue
    c=[l.coords[0],l.coords[-1]];n=l.length;ux,uy=(c[1][0]-c[0][0])/n,(c[1][1]-c[0][1])/n
    AT=(mid_(l).x,mid_(l).y)
    c=[(c[0][0]-ux*3.5,c[0][1]-uy*3.5),(c[1][0]+ux*3.5,c[1][1]+uy*3.5)];overs+=1
    box('Overhead','Footbridge',*c,2.4,5.6,.4,(176,178,180),816,True)
    for sd in(-1.15,1.15): box('Overhead','Footbridge rail',(c[0][0]-uy*sd,c[0][1]+ux*sd),(c[1][0]-uy*sd,c[1][1]+ux*sd),.1,6.4,1.2,landmarks.rail_colour(fb),272,False)
    for e in c:
        if not clear.intersects(Point(e).buffer(.4)): folders['Overhead'].append(part('Footbridge post',e[0]*SPM,2.7*SPM,-e[1]*SPM,.6*SPM,5.4*SPM,.6*SPM,I3,(150,152,156),816,True))
# the toll road over Silk Town runs on until it is out of sight, 7.6 m above the land, smoothed over its dips
long_toll=[LineString([mv(p) for p in t]) for t in json.load(open(HERE+'/data/power.json'))['toll']] if WHOLE and LS==1 else []
for l in long_toll:
    at_=np.arange(0,l.length,40);c=[l.interpolate(s) for s in at_];g_=np.asarray(high([p.x for p in c],[p.y for p in c]),float);h_=[max(float(np.mean(g_[max(0,i-4):i+5])),float(np.max(g_[max(0,i-1):i+2])))+9 for i in range(len(c))]
    h_=[float(np.mean(h_[max(0,i-2):i+3])) for i in range(len(h_))]
    for i,(p,q) in enumerate(zip(c,c[1:])):
        folders['Overhead'].append(slab('Toll road',(p.x,p.y,h_[i]),(q.x,q.y,h_[i+1]),12,1.4,(158,158,154),816,True,1))
        if not clear.intersects(p.buffer(1.4)): AT=(p.x,p.y);folders['Overhead'].append(part('Toll road pillar',p.x*SPM,(h_[i]-1.4-g_[i])/2*SPM,-p.y*SPM,(h_[i]-1.4-g_[i])*SPM,2.2*SPM,2.2*SPM,FLAT,(158,158,154),816,True,2));AT=None
for ov in X_['overpasses']:
    l=LineString([mv(p) for p in ov['points']])
    if all_rl.distance(l)>1 or any(t.distance(mid_(l))<4 for t in long_toll): continue
    c=list(l.coords);overs+=1;AT=(mid_(l).x,mid_(l).y)
    for a_,b_ in zip(c,c[1:]):
        box('Overhead','Toll road',a_,b_,12,7.6,1.4,(158,158,154),816,True,.6)
    for k in range(int(l.length//30)+1):
        p=l.interpolate(k*30)
        if not clear.intersects(p.buffer(1.4)): folders['Overhead'].append(part('Toll road pillar',p.x*SPM,3.45*SPM,-p.y*SPM,6.9*SPM,2.2*SPM,2.2*SPM,FLAT,(158,158,154),816,True,2))
AT=None
ZEBRA=[(2950,-376),(2952,-388.7),(2615,-484)] if WHOLE and LS==1 else []  # at the two lights for people on foot on Jalan Alam Sutera Boulevard; the map data has the lights but not the stripes
for c_ in X_.get('crossings',[])+ZEBRA:  # zebra crossings: white bars side by side across each carriageway
    p=Point(mv(c_))
    for w,two,l in fr_+[t for t in br_ if not t[1]]:
        if l.distance(p)>2 or l.length<8: continue
        k_=min(max(l.project(p),3),l.length-3);m0,m1=l.interpolate(k_-1.5),l.interpolate(k_+1.5);ux,uy=(m1.x-m0.x)/3,(m1.y-m0.y)/3;n_=int(w//1.1)
        for j_ in range(n_):
            o_=(j_-(n_-1)/2)*1.1;box('Markings','Zebra',(m0.x-uy*o_,m0.y+ux*o_),(m1.x-uy*o_,m1.y+ux*o_),.55,.045,.012,(235,235,235),272,False)
# speed bumps and rumble strips where the map data has them. A bump is a low ramp up, a flat top and a ramp down: the shape that is ridden over
# lies on the land and cannot be seen, the one that is seen lies on the road. Rumble strips are only drawn, BikeClient shakes the bike on them.
BUMPS=[]
onew_={id(l) for w,two,l in fr_+br_ if not two};painted=0
ENDS_=shapely.STRtree([Point(c) for _,l,_ in allr for c in(l.coords[0],l.coords[-1])])
def back(w,l,k,way,d):
    # the spot d metres before place k of road l for whoever rides there in direction way, also when the road goes on as the next piece
    for _ in range(40):
        at=k-way*d
        if 0<=at<=l.length:
            a_,b_=l.interpolate(max(at-1,0)),l.interpolate(min(at+1,l.length));L=a_.distance(b_)
            return None if L<.1 else ((a_.x+b_.x)/2,(a_.y+b_.y)/2,(b_.x-a_.x)/L*way,(b_.y-a_.y)/L*way,w,id(l) in onew_)
        d-=k if way>0 else l.length-k;end=l.interpolate(0 if way>0 else l.length);n=l.interpolate(min(3,l.length) if way>0 else max(0,l.length-3));L=end.distance(n);u=((n.x-end.x)/L,(n.y-end.y)/L);best=None
        for i in ENDS_.query(end.buffer(1)):
            w2,l2,_=allr[i//2]
            if l2 is l or l2.length<.5 or i%2==0 and id(l2) in onew_ and way>0 or i%2 and id(l2) in onew_ and way<0: continue
            m=l2.interpolate(min(3,l2.length) if i%2==0 else max(0,l2.length-3));e=Point(l2.coords[0 if i%2==0 else -1]);L=m.distance(e)
            if L<.1: continue
            t=((e.x-m.x)*u[0]+(e.y-m.y)*u[1])/L
            if t>.7 and (best is None or (t-abs(w2-w)*.02)>best[0]): best=(t-abs(w2-w)*.02,w2,l2,i%2)
        if best is None: return None
        _,w,l,last=best;k,way=(l.length,1) if last else (0,-1)
for x_,y_,kind_,*_ in json.load(open(HERE+'/data/bumps.json')) if LS==1 else []:
    p=Point(mv((x_,y_)));w,l=min(((w,l) for w,l,_ in allr),key=lambda t:t[1].distance(p))
    if l.distance(p)>6 or l.length<4: continue
    k_=min(max(l.project(p),1),l.length-1);m0,m1=l.interpolate(k_-1),l.interpolate(k_+1);L_=m0.distance(m1);ux,uy=(m1.x-m0.x)/L_,(m1.y-m0.y)/L_;mx_,my_=(m0.x+m1.x)/2,(m0.y+m1.y)/2
    if any(math.dist((mx_,my_),b[:2])<6 and b[-1]==kind_ for b in BUMPS): continue
    if depth(np.array([mx_]),np.array([my_]))[0]>.3: continue  # it would hang above the ride in the underpass
    BUMPS.append((mx_,my_,ux,uy,w/2,kind_))
    if kind_=='rumble':
        for j_ in range(4):
            o_=(j_-1.5)*.8;box('Markings','Zebra',(mx_+ux*o_-uy*(w/2-.3),my_+uy*o_+ux*(w/2-.3)),(mx_+ux*o_+uy*(w/2-.3),my_+uy*o_-ux*(w/2-.3)),.3,.05,.02,(232,214,130),272,False)
        continue
    for seen in(False,True):
        # the tall ones of Graha Raya, where ran says everyone nearly stops, and the usual kind
        E_,T_,H_=(1.3,.4,.15) if kind_=='tall' else (1.05,.4,.08)
        for (d0,h0),(d1,h1) in(((-E_,0),(-T_,H_)),((-T_,H_),(T_,H_)),((T_,H_),(E_,0))):
            ends=[]
            for d,h in((d0,h0),(d1,h1)):
                q_=(mx_+ux*d,my_+uy*d);ends.append(np.array([q_[0]*SPM,(float(high(*q_)[0])+h)*SPM+(.34 if seen else 0),-q_[1]*SPM]))
            A_=ends[1]-ends[0];n_=np.linalg.norm(A_);A_=A_/n_;S_=np.array([uy,0,ux]);N_=np.cross(S_,A_);c_=(ends[0]+ends[1])/2-N_*.15
            folders['Markings' if seen else 'Ground'].append(part('Speed bump',*c_,n_+.03,.3,w*SPM,np.array([A_,N_,S_]).T,(84,84,88),816,not seen,1,'Part','' if seen else st('Transparency',1,'float'))+('fixed',))
            if seen and h0==h1: folders['Markings'].append(part('Bump stripe',*(c_+N_*.17),n_-.1,.05,(w-.4)*SPM,np.array([A_,N_,S_]).T,(244,244,240),272,False)+('fixed',))  # the whole top is white
            elif seen:  # white stripes on both slopes, for whoever comes from there
                n_s=min(6,max(3,round(w/1.5)));wide_=w/n_s*.5
                for j_ in range(n_s):
                    c2=c_+N_*.17+S_*((j_-(n_s-1)/2)*w/n_s*SPM);folders['Markings'].append(part('Bump stripe',*c2,n_-.1,.05,wide_*SPM,np.array([A_,N_,S_]).T,(244,244,240),272,False)+('fixed',))
    ways_=(1,) if id(l) in onew_ else (1,-1)
    for way in ways_:  # white blocks on the road right in front of the bump, on the side that is ridden towards it
        f_=np.array((ux,uy))*way;half_=len(ways_)==1;lo_=-(w/2-.3) if half_ else .3;n_s=max(2,round((w/2-.3-lo_)/1.5))
        for j_ in range(n_s):
            o_=lo_+(j_+.5)*(w/2-.3-lo_)/n_s;a_,b_=[(mx_-f_[0]*d-f_[1]*o_,my_-f_[1]*d+f_[0]*o_) for d in(E_+3.2,E_+.2)]
            box('Markings','Bump block',a_,b_,.8,.045,.012,(244,244,240),272,False)
    if w>=6.5:  # wider roads are ridden faster: white bars across the lane well before it
        for way in ways_:
            for d in(12,20,30,40,50):
                t_=back(w,l,k_,way,d)
                if t_ is None: break
                qx,qy,vx,vy,w_,one_=t_
                if bare_.contains(Point(qx,qy)): continue
                r_=-(w_/2-.4) if one_ else .3;painted+=1
                box('Markings','Bump bar',(qx-vy*r_,qy+vx*r_),(qx-vy*(w_/2-.4),qy+vx*(w_/2-.4)),.6,.045,.012,(244,244,240),272,False)
print('speed bumps and rumble strips',{k:sum(b[-1]==k for b in BUMPS) for k in('bump','tall','rumble')},'bars before them',painted)
print('overhead',overs,'river pieces',len(wet))
if WHOLE and LS==1: print('garden walls',GS.fences(allr,homes,box,tarmac))
# landmarks and petrol stations
street.MOVED=MOVED;STREET=street.Street();STREET.origin=(cx,cy);wanted=lambda x,y:((x-cx)*LS,(y-cy)*LS)
def footprint(x,y):  # the blocks of the real building around this spot
    g=min(((g,i) for g,i in bigs if g.distance(Point(x,y))<3),key=lambda t:(round(t[0].distance(Point(x,y))),-t[0].area),default=None)
    return g and [p for p in placed if owner.get(p[:2])==g[1]]
print('rows of trees',GS.rows(STREET,high,paved));street.CLUSTER=GS.all
MARK=landmarks.World(STREET,street.turn,high,paved,placed,allr,lines_[:1]+[r['rl'] for r in rides])
landmarks.build(MARK,json.load(open(HERE+'/data/places.json',encoding='utf-8')),roofs,[{**l,'x':wanted(*l['at'])[0],'y':wanted(*l['at'])[1]} for l in R.get('landmarks',[])],footprint,clear,wanted)
for fb in X_['footbridges']:
    l=LineString([mv(p) for p in fb])
    if all_rl.distance(l)<1: landmarks.footbridge(MARK,l,fb,(mid_(l).x,mid_(l).y),clear)
landmarks.name_buildings(MARK,[(nm,g,[p for p in placed if owner.get(p[:2])==i],c) for nm,g,i,c in named])
PARKS=json.load(open(HERE+'/data/parks.json',encoding='utf-8')) if not AREA.is_empty else {'greens':[],'masts':[]}
for x,y,h in PARKS['masts']: landmarks.mast(MARK,*wanted(x,y),h)
if WHOLE and LS==1: sights.build(MARK,json.load(open(HERE+'/data/power.json'))['lines'],wanted,fancy,MOVED)
for i in mosques: landmarks.mosque(MARK,[p for p in placed if owner.get(p[:2])==i])
folders['Landmarks']=MARK.parts;keepout=MARK.keepout+([STOP['ground'].buffer(1.5)] if STOP else [])+([plot_] if BLISS else []);print('landmarks',len(MARK.parts),'parts',MARK.notes)
for l in R.get('landmarks',[]):
    x,y=wanted(*l['at'])
    if near_route.distance(Point(x,y))<60: labels.append((x*SPM,25*SPM,-y*SPM,l['name'],False))
if STOP: labels+=[((x-cx)*SPM,16*SPM,-(y-cy)*SPM,t,False) for x,y,_,t in STOP['labels'][:1]]
covered=shapely.union_all(keepout) if keepout else Point(0,0).buffer(0);shapely.prepare(covered)
isroof=lambda p:owner.get(p[:2]) in roofid
placed=[p for p in placed if id(p) not in MARK.gone and not (isroof(p) and covered.contains(Point(p[:2])))]
# colours of the buildings beside some stretches: ride, metres along it, walls
TINTS=[('main',(0,1100),[(236,230,216),(244,242,236),(226,214,190),(238,226,200)]),('main',(1100,1600),[(242,240,234),(236,230,218),(206,196,180)]),('main',(2100,2900),[(126,132,84),(242,240,234),(214,120,52),(62,104,160),(60,60,64),(236,230,216)]),
 ('main',(4200,6000),[(160,164,166),(136,150,166),(186,184,176),(206,200,186)]),('main',(11600,12800),[(206,84,50),(56,100,164),(70,136,88),(232,186,66),(66,64,68),(240,236,226)]),('main',(13000,13800),[(240,238,232),(66,112,172),(222,126,54),(232,190,76),(192,62,50)]),
 ('main',(14900,18800),[(168,164,158),(150,132,112),(190,182,168),(140,140,140),(204,196,180)]),('main',(18800,23750),[(206,196,176),(178,170,158),(222,208,176),(160,152,144),(198,120,110),(190,198,196)]),('main',(25700,27240),[(206,204,198),(176,170,160),(150,150,148),(228,226,220),(206,130,70)]),
 ('cisauk',(4550,5650),[(240,226,186),(244,236,212),(236,214,160)]),('cisauk',(10880,11720),[(170,160,146),(206,196,176),(150,140,128)])]
ride_line=lambda id_:[rl] if id_==('main' if WHOLE else a.section) else [r['rl'] for r in rides if r['id']==id_]
tints=[(shapely.ops.substring(l,*[max(0,v-MOVED*(id_=='main')) for v in at_]).buffer(48,cap_style='flat'),c) for id_,at_,c in TINTS for l in ride_line(id_)] if LS==1 else []
def wall_colour(x,y): return random.choice(next((c for g,c in tints if g.contains(Point(x,y))),PAL))
for gx,gy,l1,l2,an,h,nm in placed:
    X,Z=gx*SPM,-gy*SPM;H=h*SPM
    wall_,mat_,_=MARK.colour.get((gx,gy),(wall_colour(gx,gy),816,None))
    if isroof((gx,gy)): folders['Buildings'].append(part('Open roof',X,4.6*SPM,Z,l1*SPM,.4*SPM,l2*SPM,yaw(math.cos(an),-math.sin(an)),(200,204,206),272,False));continue
    folders['Buildings'].append(part(nm or 'Building',X,H/2,Z,l1*SPM,H,l2*SPM,yaw(math.cos(an),-math.sin(an)),wall_,mat_,True))
    if nm and (gx,gy) not in MARK.colour: labels.append((X,H+4,Z,nm,False))
# walls and fences beside the road, as seen on street photos: ride, road or metres along it, side (1 is left), height, wall and pillar colour
WHITE_,GREY_,LEAF=(226,224,216),(172,172,166),(64,96,46)
WALLS=[('main',(9080,9400),1,2.6,(214,206,190),(112,58,46)),('main',(2130,2600),1,1.4,(232,232,228),(232,232,228)),('main',(2990,3480),1,2,(204,196,160),(150,152,148)),('main',(3560,4150),1,2,(206,210,206),(150,152,148)),
 ('main',(10290,10430),1,3.2,LEAF,LEAF),('main',(12800,13000),1,2.4,GREY_,(150,150,146)),('main',(13600,13950),1,2.4,GREY_,(150,150,146)),('main',(13850,14120),-1,2.4,(58,98,160),(120,124,128)),('main',(14120,14380),-1,2.4,(214,118,48),(120,124,128)),
 ('main',(16300,16740),1,2.4,WHITE_,(150,152,154)),('main',(18600,18780),-1,2.4,(140,144,146),(110,112,114)),('main',(18830,18960),1,1.8,(198,122,126),(74,66,72)),('main',(18830,18960),-1,1.8,(198,122,126),(74,66,72)),
 ('main',(22100,22480),-1,2.2,(84,78,82),(62,58,62)),('main',(24620,24780),1,1.8,(196,60,52),WHITE_),('main',(24900,25250),-1,2.6,(132,92,70),(90,86,84)),('palmerah',(1000,1620),1,2.4,WHITE_,(200,198,190)),
 ('cut',(40,620),1,1.9,(142,146,146),(96,84,66)),('cut',(60,600),-1,1.5,(104,102,100),(84,82,80)),('alsut2','Jalan Kyai Maja',-1,2.8,GREY_,(150,150,146)),
 ('cisauk',(2760,3960),1,2,(168,92,72),(206,200,190)),('cisauk',(7350,9300),1,2.2,(214,206,192),(168,160,148))]
taken=STRtree([shapely.affinity.translate(shapely.affinity.rotate(shapely.box(-p[2]/2,-p[3]/2,p[2]/2,p[3]/2),p[4],origin=(0,0),use_radians=True),p[0],p[1]) for p in placed]);wall_n=0
clear_=shapely.union_all([g.buffer(w/2+2) for w,g,_ in allr if g.distance(near_route)<30]+keepout);shapely.prepare(clear_)
for id_,at_,sd,hi,wc,pc in WALLS if LS==1 else []:
    if id_=='main': at_=tuple(v-MOVED for v in at_)
    for l,ps in [(l,ps) for ps,l in cuts] if id_=='cut' else [(rl,raw)] if id_==('main' if WHOLE else a.section) else [(r['rl'],r['raw']) for r in rides if r['id']==id_]:
        if isinstance(at_,str):
            c_=[p for p,q in zip(l.coords,ps) if q[2]==at_];g=LineString(c_) if len(c_)>1 else None;w=max([q[5] for q in ps if q[2]==at_],default=0)
        else: g=shapely.ops.substring(l,*at_);w=max(q[5] for p,q in zip(l.coords,ps) if at_[0]<=l.project(Point(p))<=at_[1])
        if g is None: continue
        # on the right-hand side the other direction comes first
        half_=g.interpolate(.5,normalized=True);gaps=[q[2]-2 for m in med for q in m if half_.distance(Point(q[:2]))<20]
        if sd<0 and gaps: w=3*w+2*sorted(gaps)[len(gaps)//2]
        e=g.offset_curve(sd*(w/2+(2.4 if id_=='cut' or at_[0]==18830 else 4.6))).simplify(.4)
        for h in getattr(e,'geoms',[e]):
            n=int(h.length//12)
            for k in range(n):
                a_,b_=h.interpolate(k*12),h.interpolate(k*12+12);t=LineString([a_,b_])
                if t.length<9 or clear_.intersects(t) or len(taken.query(t.buffer(.4),predicate='intersects')) or wetz.intersects(t): continue
                ha,hb=(float(high(p.x,p.y)[0]) for p in(a_,b_));wall_n+=1
                folders['Buildings'].append(slab('Wall',(a_.x,a_.y,ha+hi),(b_.x,b_.y,hb+hi),.25,hi+.8,wc,816,True,.3));folders['Buildings'].append(slab('Wall pillar',(a_.x-(b_.x-a_.x)*.02,a_.y-(b_.y-a_.y)*.02,ha+hi+.2),(a_.x+(b_.x-a_.x)*.02,a_.y+(b_.y-a_.y)*.02,ha+hi+.2),.5,hi+1,pc,816,True))
    if not isinstance(at_,str): print('wall',id_,at_,wall_n)
# finish gate across the end of the route
(e0,e1),(u,v)=P[-2],P[-1];fr=RP.interpolate(RP.length-20);n=math.hypot(u-e0,v-e1);dx,dz=(u-e0)/n,(v-e1)/n;hw=8*SPM;AT=(fr.x/SPM,-fr.y/SPM)
for sgn in(-1,1): folders['Markings'].append(part('Gate post',fr.x-dz*sgn*hw,11,fr.y+dx*sgn*hw,2,22,2,yaw(dx,dz),(0,96,170),272,True))
folders['Markings'].append(part('Gate beam',fr.x,23,fr.y,2,4,2*hw+2,yaw(dx,dz),(0,96,170),272,True))
AT=None;labels.append((fr.x,29,fr.y,sec['end']+' (finish)',True))
# route data for the scripts
names=[]
simp=list(rl.simplify(.25).coords);rc=list(rl.coords);j=0;last=None
for p in simp:
    while rc[j]!=p: j+=1
    # the last point of one road is the first of the next, so look one point ahead
    names.append(raw[min(j+1,len(raw)-1)][2])
q=lambda t:json.dumps(t,ensure_ascii=False)
for (x,z),nme in zip(P,names):
    if nme!=last and nme!='Unnamed road': labels.append((x,14,z,nme,True));last=nme
# lanes for the traffic: the route, the opposite direction, then the big roads that cross at each light
def lane(runs_):
    # each stretch is simplified on its own, so its width holds for all of it
    o=[(p[0]*SPM,-p[1]*SPM,w/2,two) for w,two,g in runs_ for p in g.simplify(.25).coords[:-1]]
    p=runs_[-1][2].coords[-1];return o+[(p[0]*SPM,-p[1]*SPM,*o[-1][2:])]
def stops(line,phase):
    o=[]
    for j in junc:
        c=shapely.union_all(j).centroid
        if line in(rl,bl) and TR and TRZ.buffer(5).contains(c): continue  # the ride passes below these lights
        near=[line.project(q) for q in j if line.distance(q)<30]
        if near and min(near)>20 and line.length-max(near)>5: o.append((min(near)-7,1-phase if line is bl and any(c.distance(Point(x-cx,y-cy))<20 for x,y in((2485,-559),(7153,1931))) else phase))  # at the clock tower the boulevard waits while Raya Serpong goes; Jalan KH. Hasyim Ashari waits while Graha Raya goes
    return o
near=lambda line,c:line.distance(c)
ARMS=[Point(x-cx,y-cy) for x,y in((2463,-550),(2506,-568),(2414.6,-607.6))]  # the clock tower: poles on the left kerb with an arm over the road
armed=lambda line,s:any(line.interpolate(s).distance(q)<16 for q in ARMS)
def lamp(line,s):
    if armed(line,s): return None
    # where the pole stands: on the divider if the road has one there (metres to the right of the path), otherwise at the left as before
    p,q=line.interpolate(max(s-4,0)),line.interpolate(s);L=p.distance(q) or 1;ux,uy=(q.x-p.x)/L,(q.y-p.y)/L
    o=[((x-q.x)*uy-(y-q.y)*ux,abs((x-q.x)*ux+(y-q.y)*uy)) for m in med for x,y,_ in m if math.dist((x,y),(q.x,q.y))<22]
    o=[a_ for a_,b_ in o if b_<4.5 and a_>1.5];return round(min(o),1) if o else None
# the left turn from Jalan Pos Pengumben onto Jalan Raya Kebayoran Lama has its own lane past the lights: the pole stands on the island
FORK=Point(16545-cx,2663.5-cy) if WHOLE and LS==1 else None
# Junctions whose lights were looked up: riding direction there, middle of the stop line, and the poles as (x, y, metres the arm
# reaches over the road, or 'low' for the small pole at the kerb, or None for a plain pole). All lights of one direction change together.
PLACED=[((.55,-.83),(1527.5,1093.5),[(1541.6,1060.9,None),(1549,1074.9,None)]),  # Jalan MH Thamrin at Jalan Gading Utara, to the clock tower: past the turn, on the divider and at the left kerb
 ((.25,.97),(7144,1915.5),[(7155.3,1923.6,None),(7171.6,1923,'low')]),  # the end of Bulevar Graha Raya: on the divider, and low at the corner across
 ((-1,0),(7179,1930),[(7171,1922.4,5)]),  # there from Ciledug, along Jalan KH. Hasyim Ashari
 ((1,0),(7133,1932),[(7135.5,1936.3,4.5)]),  # there from Cipondoh
 ((-.6,.8),(1536.5,1058.5),[(1540,1063.2,None)]),  # Jalan MH Thamrin at Jalan Gading Utara, the way back: on the end of the divider
 ((-.5,.85),(2417,-612),[(2408.8,-617.3,7)]),  # the clock tower, from Raya Serpong northbound: left kerb
 ((0,-1),(8598.5,1651),[(8604.3,1649.5,None)]),  # above the underpass at Ciledug, southbound: held before the crossing, not on the deck
 ((1,.1),(16278,2641),[(16286.5,2647.2,'low'),(16334,2653.4,4.5)]),  # Jalan Pos Pengumben at Jalan Panjang: from Joglo
 ((-1,-.1),(16347,2646),[(16343.6,2640,'low'),(16334,2653.4,'low'),(16290,2629.2,4.5)]),  # from Kebayoran Lama
 ((.72,-.69),(16298,2666.5),[(16305,2667.8,'low'),(16340.8,2637.6,5)]),  # Jalan Panjang from Kebon Jeruk
 ((-.77,.64),(16327,2622),[(16316.6,2626.6,'low'),(16282,2652.6,5)]),  # the arterial road from Permata Hijau
 ((1,0),(12166,2219.6),[(12170.3,2224.3,4.5),(12168.6,2224.3,'low'),(12190.5,2218,None)]),  # Jalan Joglo Raya at Jalan Haji Muchtar
 ((-1,0),(12194,2213.5),[(12192.6,2208.4,4.5),(12190.5,2218,None)]),
 ((.1,1),(12175.6,2205),[(12172.2,2208,3.5)])]
def looked_up(line,s):
    p,q=line.interpolate(s-3),line.interpolate(s+3)
    for (ux,uy),at_,poles in PLACED if WHOLE and LS==1 else []:
        P_=Point(at_[0]-cx,at_[1]-cy)
        if q.distance(P_)>45 or line.distance(P_)>6 or ((q.x-p.x)*ux+(q.y-p.y)*uy)/6/math.hypot(ux,uy)<.7: continue
        s_=line.project(P_);o=[]
        for x,y,arm_ in poles:
            x,y=x-cx,y-cy;k=s_+line_ahead(line,s_,Point(x,y));a_,b_=line.interpolate(k-1),line.interpolate(k+1);L=a_.distance(b_);c_=line.interpolate(k)
            o.append((round(((x-c_.x)*(b_.y-a_.y)-(y-c_.y)*(b_.x-a_.x))/L,1),round(k-s_,1),arm_))
        return s_,o
line_ahead=lambda line,s,p:shapely.ops.substring(line,max(s-15,0),min(s+90,line.length)).project(p)-min(s,15)
def past(line,st_):
    # stops as (distance, phase, pole position, whether traffic on this path may pass it freely, arm over the road, and the poles where they were looked up)
    o=[]
    for s_,ph in st_:
        t=looked_up(line,s_)
        if t: o.append((t[0],ph,None,False,False,t[1]));continue
        if FORK and line is rl and line.interpolate(s_).distance(FORK)<45:
            k=line.project(FORK);p,q=line.interpolate(k-2),line.interpolate(k+2);o.append((k,ph,round(line.distance(FORK)*(1 if (q.x-p.x)*(FORK.y-p.y)-(q.y-p.y)*(FORK.x-p.x)<0 else -1),1),True,False))
        else: o.append((s_,ph,lamp(line,s_),False,armed(line,s_)))
    return o
paths=[(lane(fr0),past(rl,stops(rl,0)),'ride'),(lane(br0),past(bl,stops(bl,0)),'ride')]
for c in xpaths: l_=LineString([p for *_,g in c for p in g.coords]);paths.append((lane(c),past(l_,stops(l_,0)),'ride'))
small=[]
for ps,l in cuts:
    sp=[(p[0]*SPM,-p[1]*SPM,k[5]/2,True,k[2]) for p,k in zip(l.coords,ps[1:]+ps[-1:])]
    sp=[p for i,p in enumerate(sp) if i==0 or p[:2]!=sp[i-1][:2]];small.append(sp)
    last=None;k_=R['shortcuts'][len(small)-1]
    labels.append((sp[0][0],20,sp[0][1],'Jalan tikus: '+k_['name'],False));labels.append((sp[-1][0],20,sp[-1][1],'Back to '+k_['joins']['road'],False))
    for x_,z_,_,_,nme in sp:
        if nme not in(last,'Unnamed road'): labels.append((x_,14,z_,nme,True));last=nme
own=shapely.unary_union([l.buffer(5) for l in lines_])
import networkx as nx
NG=nx.DiGraph();key=lambda p:(round(p[0],1),round(p[1],1))
for ls,two in((big1,False),(big2,True)):
    for g in ls:
        for p,p2 in zip(g.coords,g.coords[1:]):
            p,p2=key(p),key(p2)
            if p==p2: continue
            NG.add_edge(p,p2,w=math.dist(p,p2),two=two)
            if two: NG.add_edge(p2,p,w=math.dist(p,p2),two=two)
found=[]
for j in junc:
    c=shapely.union_all(j).centroid
    # the big crossing of Jalan Pos Pengumben and Jalan Panjang has its traffic from further away, so cars can queue on all four sides
    out_=355 if math.dist((c.x+cx,c.y+cy),(16316,2644))<40 else 230
    N=[n for n in NG if abs(n[0]-c.x)<out_ and 60<math.dist(n,(c.x,c.y))<out_]
    src=[n for n in N if not set(NG.predecessors(n))-set(NG.successors(n)) and NG.in_degree(n)<=1 and NG.out_degree(n)>=1]
    dst=[n for n in N if not set(NG.successors(n))-set(NG.predecessors(n)) and NG.out_degree(n)<=1 and NG.in_degree(n)>=1]
    for u in src:
        D,PP=nx.single_source_dijkstra(NG,u,weight="w",cutoff=600 if out_<300 else 900)
        for v in dst:
            if v not in PP or u==v: continue
            g=LineString(PP[v]);straight=math.dist(u,v)
            if straight<130 or g.length>1.2*straight or g.distance(c)>35 or g.intersection(own).length>.45*g.length or not g.intersects(all_rl): continue
            found.append((g.length,g,[NG[x][y]['two'] for x,y in zip(PP[v],PP[v][1:])]))
kept_=[]
for _,g,tw in sorted(found,key=lambda t:-t[0]):
    if any(g.intersection(o.buffer(2)).length>.6*g.length and g.project(Point(o.coords[0]))<g.project(Point(o.coords[-1])) for o in kept_): continue
    kept_.append(g);paths.append(([(x*SPM,-y*SPM,4 if t else 3.5,t) for (x,y),t in zip(g.coords,tw+tw[-1:])],past(g,stops(g,1)),True))
# Junctions where the crossing road shares its length with the ride, so the rule above leaves it out: here only the part
# that is its own is kept. Traffic.client.lua lets vehicles change over where such a path starts or ends on a ride.
BUSY=[(106.777148,-6.216124),(106.692058,-6.222646)]  # Jalan Raya Pos Pengumben meets Jalan Raya Kebayoran Lama; Bulevar Graha Raya meets Jalan KH. Hasyim Ashari
for c in [Point(*loc(lo,la)) for lo,la in BUSY]:
    if all_rl.distance(c)>40: continue
    N=[n for n in NG if 150<math.dist(n,(c.x,c.y))<230];best={}
    for u in N:
        D,PP=nx.single_source_dijkstra(NG,u,weight='w',cutoff=600)
        for v in N:
            if v not in PP or math.dist(u,v)<250 or D[v]>1.25*math.dist(u,v): continue
            g=LineString(PP[v])
            if g.distance(c)>15: continue
            # drops what lies on a ride at either end, but for 12 m to change over on; crossing one in between is fine
            own_=g.difference(shapely.union_all([l.buffer(1) for l in lines_ if l.distance(c)<40]));own_=[q_ for q_ in getattr(own_,'geoms',[own_]) if q_.length>15]
            if not own_: continue
            ends=[g.project(Point(p)) for q_ in own_ for p in(q_.coords[0],q_.coords[-1])];g=shapely.ops.substring(g,max(0,min(ends)-12),max(ends)+12)
            if g.length>100 and g.distance(c)<40:
                d_=(g.coords[-1][1]-g.coords[0][1])>0
                if d_ not in best or g.length>best[d_].length: best[d_]=g
    for g in best.values(): paths.append(([(x*SPM,-y*SPM,3.5,False) for x,y in g.coords],past(g,stops(g,1)),True))
# Junctions where ran asked for crossing traffic and the crossing road is too small for the rules above: from one named road,
# over the ride, into the other. The part of Jalan Meruya Selatan next to Jalan Joglo Raya is one way, away from it.
CROSS=[((106.737458,-6.220075),'Jalan Haji Muchtar','Jalan Meruya Selatan')]
for at_,from_,to_ in CROSS:
    c=Point(*loc(*at_))
    if all_rl.distance(c)>40: continue
    def leg(name):
        # the road by that name from the junction outwards, 230 m of it, with whether both directions share it
        L_=[(LineString([loc(*p) for p in s['coords']]),any(r['access_type']=='denied' and (r['when'] or {}).get('heading') and not (r['when'] or {}).get('mode') for r in s['access_restrictions'] or [])) for s in SEG if (s['names'] or {}).get('primary')==name]
        o=[];e=c;run=0
        while run<230:
            n=min(((min(e.distance(Point(g.coords[0])),e.distance(Point(g.coords[-1]))),i) for i,(g,_) in enumerate(L_)),default=(99,0))
            if n[0]>(12 if run==0 else 1): break
            g,one=L_.pop(n[1]);p=list(g.coords)
            if e.distance(Point(p[0]))>e.distance(Point(p[-1])): p=p[::-1]
            if g.length>230-run: p=list(shapely.ops.substring(LineString(p),0,230-run).coords)
            o+=[(*q_,not one) for q_ in p[bool(o):]];run+=g.length;e=Point(p[-1])
        return o
    a_,b_=leg(from_),leg(to_);p=a_[::-1]+b_[1:]
    if len(a_)<2 or len(b_)<2: print('no crossing at',from_);continue
    g=LineString([q_[:2] for q_ in p]);paths.append(([(x*SPM,-y*SPM,3.3 if i<len(a_) else 4 if t else 3.5,t) for i,(x,y,t) in enumerate(p)],past(g,stops(g,1)),True))
for sp in small:
    for q_ in(sp,sp[::-1]): paths.append(([p[:4] for p in q_],[],'small'))
tf=lambda b:str(bool(b)).lower()
def path_src(p,st_,c): return '{ cross = '+tf(c==True)+', small = '+tf(c=='small')+', ride = '+tf(c=='ride')+', stops = { '+' '.join(f'{{ s = {a_*SPM:.1f}, phase = {ph}'+(f', at = {at_}' if at_ is not None else '')+(', free = true' if fr_e else '')+(', arm = true' if ar_ else '')+(', poles = { '+' '.join(f'{{ at = {u}, ahead = {v}'+(', low = true' if w=='low' else f', reach = {w}' if w else '')+' },' for u,v,w in po_[0])+' }' if po_ else '')+' },' for a_,ph,at_,fr_e,ar_,*po_ in st_)+' }, points = {\n'+''.join(f'\t{{ x = {x:.1f}, y = {y:.2f}, z = {z:.1f}, hw = {h}, two = {tf(t)} }},\n' for x,z,y,h,t in p)+'} }'
stray=[(n_,round(p.x+cx),round(p.y+cy)) for n_,L_ in(('sidewalk',walks),('kerb',kerbs)) for g in L_ for h in [g.intersection(lane_)] if h.length>1.5 for p in [h.centroid]]
print('lying in a lane:',len(stray),stray[:40]);print('roundabouts',[tuple(round(v+o) for v,o in zip(q,(cx,cy,0))) for q in rings])
print('paths',[(round(LineString([q[:2] for q in p]).length/SPM),len(p),[(round(t[0]),*t[2:]) for t in st_],c or '') for p,st_,c in paths],'junctions',len(junc),'walks',len(walks))
# heights: extra points go in wherever the slope changes, so a straight line between points stays on the road
def rise(ps,hf,xz=2):
    o=[]
    for p,q_ in zip(ps,ps[1:]):
        pr=profile(p[0]/SPM,-p[1]/SPM,q_[0]/SPM,-q_[1]/SPM,hf) if p[:2]!=q_[:2] else [(0,float(hf([p[0]/SPM],[-p[1]/SPM])[0]))]*2
        o+=[(p[0]+(q_[0]-p[0])*t,p[1]+(q_[1]-p[1])*t,h*SPM,*p[2:]) for t,h in pr[:-1]]
    p=ps[-1];return o+[(p[0],p[1],float(hf([p[0]/SPM],[-p[1]/SPM])[0])*SPM,*p[2:])]
RD_=[]
for r in rides:
    c=[];l=None
    for p,q_ in zip(r['raw'],r['raw'][1:]+r['raw'][-1:]): c.append(((p[0]-cx)*LS*SPM,-(p[1]-cy)*LS*SPM,q_[2]))
    keep_=set(LineString([p[:2] for p in c]).simplify(.25*SPM).coords);c=[p for i,p in enumerate(c) if p[:2] in keep_ or i in(0,len(c)-1)]
    RD_.append((r,rise(c,high)))
    for x_,z_,nme in c:
        if nme not in(l,'Unnamed road') and not any(t==nme and math.dist((x_,z_),(a_,b_))<250 for a_,_,b_,t,_ in labels): labels.append((x_,14,z_,nme,True))
        l=nme
    # rides that end at the same place share one finish label
    x_,z_=c[-1][:2];r['id']!='palmerah' and not any(t.endswith(' (finish)') and r['end'].startswith(t[:-9]) and math.dist((x_,z_),(a_,b_))<400 for a_,_,b_,t,_ in labels) and labels.append((x_,29,z_,r['end']+' (finish)',True))
# the names of the streets in a neighbourhood that is built whole, once each
longest={}
for s in SEG if not AREA.is_empty else []:
    nm=(s['names'] or {}).get('primary');g=LineString([loc(*p) for p in s['coords']])
    if nm and AREA.contains(g.centroid) and not (GS.all.contains(g.centroid) and s['class'] not in RANK[:4]): longest.setdefault(nm,[]).append(g)
for nm,gs in longest.items():
    if sum(g.length for g in gs)<90: continue
    g=max(gs,key=lambda g:g.length);p=g.interpolate(.5,normalized=True);x_,z_=p.x*SPM,-p.y*SPM
    if not any(t==nm and math.dist((x_,z_),(a_,b_))<300 for a_,_,b_,t,_ in labels): labels.append((x_,14,z_,nm,True))
P3=rise([(*p,n) for p,n in zip(P,names)],Hlow);P=[p[:2] for p in P3]
paths=[(rise(p,Hlow if i<2 else high),st_,c) for i,(p,st_,c) in enumerate(paths)];small=[rise(sp,high) for sp in small]
lh=high([l[0]/SPM for l in labels],[-l[2]/SPM for l in labels]);labels=[(x,y+float(h)*SPM,z,t,b) for (x,y,z,t,b),h in zip(labels,lh)]
# where each section starts, as an index into Points
starts=[]
for s_ in SS:
    p=s_['roads'][0]['points'][0];d_=rl.project(Point((p[0]-cx)*LS,(p[1]-cy)*LS))*SPM
    i=max(1,min(range(1,len(P)),key=lambda i:abs(RP.project(Point(P[i-1]))-d_)));starts.append((s_['start'],1 if s_ is SS[0] else i))
# trees, poles, shop fronts and signs are drawn by the player's own computer, only near the rider
wetland=[g.buffer(w/2+6) for w,g in wet]+[TRZ.buffer(5),LAKE.buffer(1)];longer_=lambda c,d=4:LineString([(c[0][0]+(c[0][0]-c[1][0])*d/(math.dist(c[0],c[1]) or 1),c[0][1]+(c[0][1]-c[1][1])*d/(math.dist(c[0],c[1]) or 1)),*c[1:-1],(c[-1][0]+(c[-1][0]-c[-2][0])*d/(math.dist(c[-1],c[-2]) or 1),c[-1][1]+(c[-1][1]-c[-2][1])*d/(math.dist(c[-1],c[-2]) or 1))])
overhead_=[longer_([mv(p) for p in q]) for q in X_['footbridges']]+[LineString([mv(p) for p in q['points']]).buffer(6) for q in X_['overpasses']]
STREET.land=lambda x,y:len(soil.tree.query(Point(x,y),predicate='intersects'))>0  # trees and rows of houses need ground below them
STREET.bank=lambda x,y,h:h-float(dirt(x,y)[0])>.4  # on the bank of a river the land lies lower than a road there would
none_=Point(0,0).buffer(0);street.build(STREET,HERE,high,[('main' if WHOLE or a.section.isdigit() else a.section,rl)]+[(r['id'],r['rl']) for r in rides],[l for _,l in cuts],fr_,br_,walks,med,divider,paved,placed,allr,
 shapely.union_all(wetland),shapely.union_all([q.buffer(2) for q in overhead_]) if overhead_ else none_,covered,MARK.colour,shapely.union_all(MARK.views) if MARK.views else none_,shapely.union_all(MARK.clear) if MARK.clear else none_,islands,PAINT,AREA,[(w,True,g) for w,g,_ in sideok if AREA.contains(g) and w>=4 and g.length>12],plant)
# the houses behind the first row, as whole rows, and big trees on the open land between them and along the rivers
wet_=shapely.union_all(wetland);shapely.prepare(wet_);keep_=shapely.union_all([covered.buffer(4)]+[c_.buffer(1) for c_ in MARK.clear]);shapely.prepare(keep_)
def taken_(b):
    c_=b.buffer(-1);return paved.intersects(c_) or wet_.intersects(c_) or keep_.intersects(c_) or any(homes[i].intersection(b).area>.12*b.area for i in htree.query(b,predicate='intersects'))
height_=lambda b:max(LOW,b['height'] or (b['num_floors'] and b['num_floors']*3.5) or b['measured_height'] or 5)
back_rows=hind.rows([(g,height_(b)) for g,b in behind],taken_) if ALL else []
rowbox=lambda r:translate(shapely.affinity.rotate(shapely.box(-r[2]/2,-r[3]/2,r[2]/2,r[3]/2),r[4],origin=(0,0),use_radians=True),r[0],r[1])
back_rows=[r for r in back_rows if all(STREET.land(*c_) for c_ in rowbox(r).exterior.coords[:4])]
if WD: back_rows=[r for r in back_rows if not WD.hubs.intersects(Point(r[:2])) and not WD.keep.intersects(rowbox(r)) and not WD.side.intersects(rowbox(r).buffer(-1))]  # the line draws its own houses there
for x,y,l1,l2,t,h in back_rows: STREET.put(True,'V',x,y,float(high(x,y)[0]) if np.ndim(high(x,y)) else float(high(x,y)),street.turn(-math.sin(t),math.cos(t)),l1,l2,h,int(x*7+y*13)%997)
full_=STRtree(homes+[shapely.affinity.translate(shapely.affinity.rotate(shapely.box(-a_/2,-b_/2,a_/2,b_/2),t,origin=(0,0),use_radians=True),x,y) for x,y,a_,b_,t,_ in back_rows]);rough=random.Random(5);crowns=0
sides=shapely.union_all([l.simplify(3) for l in lines_]);belt=sides.buffer(190,quad_segs=3).difference(sides.buffer(38,quad_segs=3)).difference(AREA) if ALL else none_;shapely.prepare(belt)
if ALL:
    x0,y0,x1,y1=belt.bounds
    for i_ in range(int((x1-x0)/19)):
        for j_ in range(int((y1-y0)/19)):
            q_=Point(x0+19*(i_+rough.random()),y0+19*(j_+rough.random()))
            if not belt.contains(q_): continue
            river=wet_.distance(q_);r_=rough.uniform(6,10);r_=next((v for v in(r_,r_*.8,r_*.65) if not paved.intersects(q_.buffer(v)) and not(WD and WD.side.intersects(q_.buffer(v)))),0)  # the crown keeps off the road
            if not r_ or WD and WD.hubs.intersects(q_): continue
            if river<3 or rough.random()>(.85 if river<45 else .4) or keep_.distance(q_)<8 or len(full_.query(q_.buffer(r_*.75),predicate='intersects')): continue
            h_=high(q_.x,q_.y);STREET.put(True,'W',q_.x,q_.y,float(h_[0]) if np.ndim(h_) else float(h_),0,round(r_,1),rough.randint(1,999));crowns+=1
print('rows of houses behind the first',len(back_rows),'of',len(behind),'houses, big trees',crowns)
# the names of the small streets, for the line at the top of the screen
for s in SEG:
    g=LineString([loc(*p) for p in s['coords']]) if s['class'] in WIDTH else None
    if g is None or not corr.intersects(g) or RANK.index(s['class'])>7 and not AREA.intersects(g): continue
    c=list(g.simplify(.8).segmentize(60).coords)
    for a_,b_ in zip(c,c[1:]):
        if corr.intersects(LineString([a_,b_])): STREET.put(False,'Q',*a_,0,b_[0]*SPM,-b_[1]*SPM,(s['width'] or WIDTH[s['class']])/2*SPM,text=(s['names'] or {}).get('primary') or 'Small street')
print('street',STREET.n,'map centre',(round(cx,1),round(cy,1)))
# Studio cannot edit scripts over 200,000 characters, so the data is split over child modules
mods={'Points':'return {\n'+''.join(f'\t{{ x = {x:.2f}, y = {y:.2f}, z = {z:.2f}, name = {q(n)} }},\n' for x,z,y,n in P3)+'}\n',
 'Labels':'return {\n'+''.join(f'\t{{ x = {x:.1f}, y = {y:.1f}, z = {z:.1f}, text = {q(t)}, road = {tf(b)} }},\n' for x,y,z,t,b in labels)+'}\n',
 'Shortcuts':'return {\n'+''.join('{\n'+''.join(f'\t{{ x = {x:.1f}, y = {y:.2f}, z = {z:.1f}, name = {q(n)} }},\n' for x,z,y,_,_,n in sp)+'},\n' for sp in small)+'}\n'}
for r,p3 in RD_: mods['Ride_'+r['id']]='return {\n'+''.join(f'\t{{ x = {x:.1f}, y = {y:.2f}, z = {z:.1f}, name = {q(n)} }},\n' for x,z,y,n in p3)+'}\n'
for i,p in enumerate(paths): mods[f'Path{i+1}']='return '+path_src(*p)+'\n'
# speed bumps and rumble strips: the middle, the way across (ux, uz along the road) and half the width, in studs
hw_=high([(a+c)/2/SPM for a,b,c,d,_ in WALKS],[-(b+d)/2/SPM for a,b,c,d,_ in WALKS]) if WALKS else []
mods['Walks']='return [[\n'+''.join(f'{a:.0f} {b:.0f} {c:.0f} {d:.0f} {float(h_)*SPM:.0f} {g*SPM:.0f}{" e" if e else ""}\n' for (a,b,c,d,e),h_,g in zip(WALKS,hw_,VERGE))+']]\n'
mods['Bumps']='return {\n'+''.join(f'\t{{ x = {x*SPM:.1f}, y = {float(high(x,y)[0])*SPM:.2f}, z = {-y*SPM:.1f}, ux = {ux:.3f}, uz = {-uy:.3f}, half = {h*SPM:.1f}, kind = {q(k)} }},\n' for x,y,ux,uy,h,k in BUMPS)+'}\n'
mods.update(STREET.modules())
assert max(map(len,mods.values()))<190000,{k:len(v) for k,v in mods.items()}
# a ride that goes on where the commute ends: the points of the commute, then its own
def ride_points(r):
    own=f'require(script:WaitForChild("Ride_{r["id"]}"))'
    if r.get('after')!='commute': return own
    return f'(function() local all = {{}} for _, list in ipairs({{ require(script:WaitForChild("Points")), {own} }}) do for _, p in ipairs(list) do table.insert(all, p) end end return all end)(), sections = {{'+''.join(f' {{ name = {q(n)}, point = {i} }},' for n,i in starts+[(r['end'],len(P3))])+' }'
data=f'-- {R["attribution"]}\nreturn {{\n\tStudsPerMetre = {SPM:.4f},\n\tLengthScale = {LS},\n\tName = {q(sec["start"]+" to "+sec["end"])},\n\tFinish = {q(sec["end"])},\n\tPoints = require(script:WaitForChild("Points")),\n\tLabels = require(script:WaitForChild("Labels")),\n\tShortcuts = require(script:WaitForChild("Shortcuts")),\n\tSections = {{\n'+''.join(f'\t\t{{ name = {q(n)}, point = {i} }},\n' for n,i in starts)+'\t},\n\tRides = {\n'+''.join(f'\t\t{{ name = {q(r["start"]+" to "+r["end"])}, finish = {q(r["end"])}, points = {ride_points(r)} }},\n' for r,_ in RD_)+'\t},\n\tPaths = {\n'+''.join(f'\t\trequire(script:WaitForChild("Path{i+1}")),\n' for i in range(len(paths)))+f'\t}},\n\tBumps = require(script:WaitForChild("Bumps")),\n\tSidewalks = require(script:WaitForChild("Walks")),\n'+(f'\tKmMoved = {MOVED/1000:.4f}, -- km along the commute in the scripts date from before its start moved: this much further\n\tOrigin = {{ x = {(SS[0]["origin"][0]-cx)*SPM:.2f}, z = {-(SS[0]["origin"][1]-cy)*SPM:.2f} }}, -- where UTurns counts from\n' if MOVED else '')+f'\tStreetCell = {street.CELL},\n\tStreet = (function()\n\t\tlocal all = {{}}\n\t\tfor i = 1, {len(STREET.modules())} do\n\t\t\tfor cell, text in pairs(require(script:WaitForChild("Street" .. i))) do all[cell] = text end\n\t\tend\n\t\treturn all\n\tend)(),\n}}\n'
def script(cls,name,src,kids=''): return item(cls,st('Name',name)+st('Source',src,'ProtectedString'),kids)
rd=lambda n:open(f'{HERE}/../../src/{n}',encoding='utf-8').read()
P=[(x_,z_) for x_,z_,*_ in P3];d=(P[1][0]-P[0][0],P[1][1]-P[0][1]);n=math.hypot(*d)
off_=-13 if EXACT else 24  # studs to the right; at ran's start on the left, between the road and the house
spawn=part('Start',P[0][0]-d[1]/n*off_,.5,P[0][1]+d[0]/n*off_,10,1,10,((1,0,0),(0,1,0),(0,0,1)),(66,133,244),272,True,1,'SpawnLocation',st('Neutral','true','bool')+st('Duration',0,'int'))
# put everything on the land
FLATS={'Road','Corner','Joint','Median','Divider','Island','Kerb','Bike lane','Sidewalk','Dash','Side dash','Guide','Shortcut guide','Zebra','Bump bar','Bump block','Railing','River','River bend','Pond'};UP=.2;PAINTED={'Bike lane','Dash','Side dash','Zebra','Bump bar'}
top_=lambda x,y:np.maximum(high(x,y),dirt(x,y))  # never below the land where the net beside a cut differs a little
def lay(t,low):
    # one flat piece, bent along the slope and tilted sideways with it
    name,X,Y,Z,sx,sy,sz,r,col,mat,co,shape,cls,ex,_=t;hf=Hlow if low else top_;x,y=X/SPM,-Z/SPM
    if name in PAINTED|{'Guide','Shortcut guide','Bump block'}: Y+=.09  # a road is bent only where it has to be, so the land under a line can be a little higher than the road there
    # where two surfaces of another colour meet at one height they flicker: pale concrete and sidewalks lie a centimetre above tar, rivers a little below it
    if col==(136,136,132) and name in('Road','Joint','Corner') or name in PAINTED|{'Guide','Shortcut guide','Bump block'} and PALE.intersects(Point(x,y)): Y+=.06
    elif name in('River','River bend'): Y-=.05
    elif name=='Sidewalk': Y+=.04
    if shape==2:
        w=sy/SPM/2;h=hf([x,x+w,x-w,x,x],[y,y,y,y+w,y-w]);n=np.array([-(h[1]-h[2])/2/w,1,(h[3]-h[4])/2/w]);n/=np.linalg.norm(n);b=np.cross(n,(1.,0,0));b/=np.linalg.norm(b);c=np.cross(n,b)
        dip=max((h[1]+h[2])/2,(h[3]+h[4])/2)-h[0]  # in a hollow the land would come through at the edge
        return [(name,X,Y+UP+(h[0]+min(max(dip-.04,0),.06))*SPM,Z,sx,sy,sz,np.array([n,b,c]).T,col,mat,co,shape,cls,ex)]
    ux,uy=r[0][0],-r[2][0];hl=sx/SPM/2;a_,b_=(x-ux*hl,y-uy*hl),(x+ux*hl,y+uy*hl);pr=profile2(*a_,*b_,hf,sz/SPM/2) if name in('Road','Median') and sz>4*SPM else profile(*a_,*b_,hf);o=[];deep=.4 if name in('Road','Median') else 1 if name=='Divider' and sz>8 else 0
    for (t0,h0),(t1,h1) in zip(pr,pr[1:]):
        tm=(t0+t1)/2;mx_,my_=a_[0]+(b_[0]-a_[0])*tm,a_[1]+(b_[1]-a_[1])*tm;w=sz/SPM/2;lanes=[(0,0,0,sz)]  # metres to the right, metres up, rise per metre to the right, width in studs
        if w>1:
            q=hf([mx_-uy*w,mx_,mx_+uy*w],[my_+ux*w,my_,my_-ux*w]);lanes=[(0,0,(q[2]-q[0])/2/w,sz)]
            if name=='Road' and w>2 and (q[0]+q[2])/2-q[1]>.05: lanes=[(sd*w/2,(q[1+sd]-q[1])/2,sd*(q[1+sd]-q[1])/w,sz/2+.05) for sd in(-1,1)]  # where the land rises on both sides, two halves, or grass comes through at the edges
        for off,up_,tilt,sz_ in lanes:
            A_=np.array([ux*(t1-t0)*2*hl,(h1-h0),-uy*(t1-t0)*2*hl]);L=np.linalg.norm(A_);A_=A_/L;S_=np.array([uy,tilt,ux]);S_-=A_*(S_@A_);S_/=np.linalg.norm(S_);N_=np.cross(S_,A_)
            c=np.array([(mx_+uy*off)*SPM,((h0+h1)/2+up_)*SPM+UP,-(my_-ux*off)*SPM])+N_*(Y-deep/2);o.append((name,*c,L*SPM+(.25 if len(pr)>2 else 0),sy+deep,sz_,np.array([A_,N_,S_]).T,col,mat,co,shape,cls,ex))
    return o
for k,v in folders.items():
    o=[];own_=[t for t in v if t[-1]!='fixed' and t[0] not in FLATS]
    at=[t[-1] or (t[1]/SPM,-t[3]/SPM) for t in own_];hs=dict(zip(map(id,own_),high([p[0] for p in at],[p[1] for p in at]))) if own_ else {}
    if k=='Buildings' and own_:
        cs=[[(t[1]+t[7][0][0]*a_*t[4]/2+t[7][0][2]*b_*t[6]/2,t[3]+t[7][2][0]*a_*t[4]/2+t[7][2][2]*b_*t[6]/2) for a_,b_ in((1,1),(1,-1),(-1,1),(-1,-1))] for t in own_];fl=[c for q in cs for c in q]
        gl_=dirt([c[0]/SPM for c in fl],[-c[1]/SPM for c in fl]).reshape(-1,4)
        on_=np.zeros(len(fl),bool);on_[soil.tree.query(shapely.points([(c[0]/SPM,-c[1]/SPM) for c in fl]),predicate='intersects')[0]]=True;on_=on_.reshape(-1,4).all(1)  # past the edge of the land the plain lies 3 m under the lowest land nearby
    for i,t in enumerate(own_):
        h=hs[id(t)]
        if k=='Buildings' and t[0]!='Open roof':  # the walls reach down to the lowest corner
            lo=min(gl_[i].min(),h)-(.3 if on_[i] else 12);top=h*SPM+t[5];o.append((*t[:2],(lo*SPM+top)/2,t[3],t[4],top-lo*SPM,*t[6:-1]))
        else: o.append((*t[:2],t[2]+h*SPM,*t[3:-1]))
    for t in v:
        if t[-1]=='fixed': o.append(t[:-2])
        elif t[0] in FLATS: o+=lay(t,bool(under) and k in('Roads','Markings') and t[0]!='Side dash' and TRZ.contains(Point(t[1]/SPM,-t[3]/SPM)))
    folders[k]=[part_xml(*t) for t in o]
sp_=P[0][0]-d[1]/n*24,P[0][1]+d[0]/n*24;spawn=list(spawn[:-1]);spawn[2]+=float(high(sp_[0]/SPM,-sp_[1]/SPM)[0])*SPM;spawn=part_xml(*spawn)
if WD: WD.draw(placed,box_,[rowbox(r) for r in back_rows])
bliss_=''
if BLISS and not WD:
    F_=flavor_bliss.solo(cx,cy,hills.shift(land,cx,cy),translate(shapely.union_all([g.buffer(w/2) for w,g,_ in allr if g.distance(plot_)<60]),cx,cy),translate(near_route,cx,cy));print('Flavor Bliss',{k:len(v) for k,v in F_.items()})
    bliss_=''.join(item('Folder',st('Name',k),''.join(v)) for k,v in F_.items())
wtree_=WD and WD.finish(folders,item,st,script,a.all_parts)  # folders with the line and the buses, modules, server scripts, player scripts
# everything loads around the player and unloads again behind them, to spare memory; the bike waits for its ground
kids=''.join(item('Folder',st('Name',k),''.join(v)) for k,v in folders.items())+(item('Folder',st('Name','Station'),''.join(item('Folder',st('Name',k),''.join(v)) for k,v in STOP['folders'].items())) if STOP and not WD else '')+(wtree_[0] if WD else bliss_)+spawn
xml='<roblox version="4">'+item('Workspace',st('Name','Workspace')+st('StreamingEnabled','true','bool')+st('StreamingMinRadius',400 if WD else 250,'int')+st('StreamingTargetRadius',700,'int')+st('StreamOutBehavior',2,'token')+st('FallenPartsDestroyHeight',-200,'float'),kids)\
 +item('Lighting',st('Name','Lighting')+st('TimeOfDay','07:00:00')+st('Brightness',2,'float'),item('Atmosphere',st('Name','Haze')+st('Density',.36,'float')+st('Offset',.1,'float')+st('Haze',1.8,'float')+st('Glare',.1,'float')+'<Color3 name="Color"><R>0.78</R><G>0.8</G><B>0.82</B></Color3><Color3 name="Decay"><R>0.55</R><G>0.57</G><B>0.6</B></Color3>'))\
 +item('ReplicatedStorage',st('Name','ReplicatedStorage'),script('ModuleScript','RouteData',data,''.join(script('ModuleScript',k,v) for k,v in mods.items()))+(wtree_[1] if WD else '')+''.join(script('ModuleScript',n,rd(f'shared/{n}.lua')) for n in refresh_scripts.shared())+refresh_scripts.finishes())\
 +item('ServerScriptService',st('Name','ServerScriptService'),script('Script','BikeServer',rd('server/BikeServer.server.lua'))+script('Script','TrafficServer',rd('server/TrafficServer.server.lua'))+(wtree_[2] if WD else ''))\
 +item('StarterPlayer',st('Name','StarterPlayer')+(st('DevCameraOcclusionMode',1,'token') if WD else ''),item('StarterPlayerScripts',st('Name','StarterPlayerScripts'),script('LocalScript','BikeClient',rd('client/BikeClient.client.lua'))+script('LocalScript','Traffic',rd('client/Traffic.client.lua'))+script('LocalScript','Street',rd('client/Street.client.lua'))+(wtree_[3] if WD else '')))+'</roblox>'
open(a.out,'w',encoding='utf-8',newline='\n').write(finish.apply(brandnames.apply(xml)))
print('median',len(med),'runs',round(mline.length),'m, divider',round(divider.length),'m');print(f'scale {LS}: route {RP.length/SPM:.0f} m, main {len(roads)}, side streets {len(sideok)}, buildings {len(placed)}, parts',{k:len(v) for k,v in folders.items()},f'{len(xml)/1e6:.1f} MB')
