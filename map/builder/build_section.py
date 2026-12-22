"""Turns one section of the commute, or the whole route, into a Roblox place file (.rbxlx).
usage: build_section.py --section 5 --out FILE   or   build_section.py --section all --out FILE
The whole route keeps side streets and buildings to a narrower strip, so it stays light.
The scripts come from src/. The data folder holds segment.parquet and building.parquet from Overture Maps, with heights measured from
Google Open Buildings 2.5D Temporal (2023, CC BY 4.0). Road and vehicle widths stay
life-size; --length-scale only shortens distances between places (1 = real length)."""
import argparse,json,math,os,random
import pyarrow.parquet as pq,pyarrow.compute as pc,shapely
from shapely.geometry import LineString,Point
from shapely.strtree import STRtree
from shapely.affinity import translate
import shapely.ops
from xml.sax.saxutils import escape
A=argparse.ArgumentParser();A.add_argument('--section',default='5',help='1 to 5, or all');A.add_argument('--length-scale',type=float,default=1)
HERE=os.path.dirname(os.path.abspath(__file__));A.add_argument('--data',default=HERE+'/data');A.add_argument('--out',required=True);a=A.parse_args()
LS=a.length_scale;ALL=a.section=='all'
SPM=1/0.28;ROAD_REACH=45 if ALL else 60;BUILD_REACH=38 if ALL else 55
random.seed(7)
R=json.load(open(HERE+'/../route.json',encoding='utf-8'))
ORG=R['origin_lonlat'];CX=math.cos(math.radians(6.22));K=111320
unpack=lambda ds:[(p[0],p[1],d['name'] or 'Unnamed road',d['road_class'],d['two_way']) for d in ds for p in d['points']]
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
if ALL:
    SS=R['sections'];raw=join([unpack(s['roads']) for s in SS]);back=join([unpack(s['oncoming']) for s in SS[::-1]]);sec=dict(start=SS[0]['start'],end=SS[-1]['end'])
else:
    sec=next(s for s in R['sections'] if s['id']==int(a.section));SS=[sec];raw=unpack(sec['roads']);back=unpack(sec['oncoming'])
# a section can begin on the wrong side of a divided road and loop back past its start: skip that loop
run=0;cut=0
for i in range(1,len(raw)):
    run+=math.dist(raw[i][:2],raw[i-1][:2])
    if run>500: break
    if run>60 and math.dist(raw[i][:2],raw[0][:2])<25: cut=i
raw=raw[cut:]
xs=[p[0] for p in raw];ys=[p[1] for p in raw];cx,cy=(min(xs)+max(xs))/2,(min(ys)+max(ys))/2
def loc(lo,la): return (((lo-ORG[0])*K*CX-cx)*LS,((la-ORG[1])*K-cy)*LS)
rl=LineString([((p[0]-cx)*LS,(p[1]-cy)*LS) for p in raw]);bl=LineString([((p[0]-cx)*LS,(p[1]-cy)*LS) for p in back])
# shortcuts (jalan tikus) that lie fully inside this map
cuts=[]
for k in R.get('shortcuts',[]):
    if ALL: cuts.append((unpack(k['roads']),LineString([((x-cx)*LS,(y-cy)*LS) for d in k['roads'] for x,y in d['points']])))
near_route=shapely.union_all([rl]+[l for _,l in cuts])
# real traffic lights near the route, grouped into junctions
sig=[]
for lo,la in json.load(open(HERE+'/data/signals.json')):
    q=Point(*loc(lo,la))
    if rl.distance(q)<30*max(LS,.4): sig.append(q)
junc=[]
for q in sorted(sig,key=lambda q:rl.project(q)):
    if junc and abs(rl.project(q)-rl.project(junc[-1][-1]))<60*LS: junc[-1].append(q)
    else: junc.append([q])
pad=(ROAD_REACH+80)/LS;W,S,E,N=ORG[0]+(min(xs)-pad)/(K*CX),ORG[1]+(min(ys)-pad)/K,ORG[0]+(max(xs)+pad)/(K*CX),ORG[1]+(max(ys)+pad)/K
def load(n,cols):
    t=pq.read_table(f'{a.data}/{n}.parquet',columns=cols+['bbox','geometry']);b=t['bbox'].combine_chunks();g=lambda k:pc.struct_field(b,k)
    return t.filter(pc.and_(pc.and_(pc.less(g('xmin'),E),pc.greater(g('xmax'),W)),pc.and_(pc.less(g('ymin'),N),pc.greater(g('ymax'),S)))).to_pylist()
WIDTH={'trunk':12,'primary':10,'secondary':8,'tertiary':6.5,'unclassified':5,'residential':4.5,'living_street':2.8,'service':3.5}
RANK=list(WIDTH)
corr=shapely.unary_union([near_route.buffer(ROAD_REACH),bl.buffer(15)]+[q.buffer(170) for j in junc for q in j[:1]]);shapely.prepare(corr);cand=[];big1=[];big2=[]
for s in load('segment',['class','names','access_restrictions']):
    if s['class'] not in WIDTH: continue
    bb=s['bbox'];p0,p1=loc(bb['xmin'],bb['ymin']),loc(bb['xmax'],bb['ymax'])
    if not corr.intersects(shapely.box(*p0,*p1)): continue
    one=any(r['access_type']=='denied' and (r['when'] or {}).get('heading') and not (r['when'] or {}).get('mode') for r in s['access_restrictions'] or [])
    g=LineString([loc(*p) for p in shapely.from_wkb(s['geometry']).coords]).intersection(corr)
    w=WIDTH[s['class']];w=max(7,w*.7) if one and w>=8 else w
    if RANK.index(s['class'])<4:
        for q in getattr(g,'geoms',[g]):
            if q.geom_type=='LineString' and q.length>.5: (big1 if one else big2).append(q)
    for q in getattr(g,'geoms',[g]):
        if q.geom_type=='LineString' and q.length>.5: cand.append((RANK.index(s['class']),-q.length,w,q,one))
# route first, split by road name/class so widths can follow; life-size widths
def rw(c,two): return max(8,WIDTH[c]) if two else 7
def runs(pts_,line):
    out=[]
    for p,q,a_,b_ in zip(pts_,pts_[1:],line.coords,line.coords[1:]):
        if a_==b_: continue
        k=(rw(q[3],q[4]),q[4])
        if out and out[-1][0]==k: out[-1][1].append(b_)
        else: out.append((k,[a_,b_]))
    return [(w,two,LineString(ps)) for (w,two),ps in out]
fr_,br_=runs(raw,rl),runs(back,bl)
roads=[(w,g,True) for w,_,g in fr_];fwd=rl.buffer(1)
for w,two,g in br_:
    g=g.difference(fwd) if two else g
    roads+=[(w,q,True) for q in getattr(g,'geoms',[g]) if q.length>1]
side=[]
for ps,l in cuts:
    for p,q,a_,b_ in zip(ps,ps[1:],l.coords,l.coords[1:]):
        if a_!=b_: side.append((WIDTH[q[3]],LineString([a_,b_]),False))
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
solid=Grid();keepg=[]
def cover(g):
    for q in getattr(g,'geoms',[g]): keepg.append(q);solid.add(q)
for w,g,_ in roads+side:
    for k in range(0,max(1,int(g.length//60))+1):
        q=shapely.ops.substring(g,k*60,min(g.length,k*60+60))
        if q.length>0: cover(q.buffer(w/2+(3 if LS<1 else 0)))
for r,_,w,g,one in sorted(cand,key=lambda t:t[:2]):
    if g.intersection(solid.near(g)).length>.5*g.length and (g.length>w or LS<1): continue
    side.append((w,g,False));cover(g.buffer(w/2+(4 if LS<1 else .5),quad_segs=2))
# keep only side streets that connect back to the route
net=shapely.unary_union([g.buffer(w/2+.3) for w,g,_ in roads]);left=side;sideok=[]
while True:
    shapely.prepare(net);hit=[s for s in left if s[1].buffer(s[0]/2+.3).intersects(net)]
    if not hit: break
    left=[s for s in left if s not in hit];sideok+=hit;net=shapely.unary_union([net]+[g.buffer(w/2+.3) for w,g,_ in hit])
allr=roads+sideok
# sidewalks on the outer (left) side of each direction, open where a street joins
SW=1.6;tar=shapely.unary_union([g.buffer(w/2) for w,g,_ in allr]);walks=[]
for w,_,g in fr_+br_:
    o=g.offset_curve(w/2+.1+SW/2).difference(tar.buffer(SW/2-.05)) if g.length>3 else LineString()
    walks+=[q for q in getattr(o,'geoms',[o]) if q.geom_type=='LineString' and q.length>1.5]
paved=shapely.unary_union([g.buffer(w/2+.8) for w,g,_ in allr]+[g.buffer(w/2+2.2) for w,g,_ in roads]);shapely.prepare(paved)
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
bs=[]
for b in load('building',['height','num_floors','names','measured_height']):
    g=shapely.from_wkb(b['geometry']);c=g.centroid;gx,gy=loc(c.x,c.y);d=near_route.distance(Point(gx,gy))
    if d>BUILD_REACH: continue
    real=shapely.make_valid(shapely.transform(g,lambda q:(q-[c.x,c.y])*[K*CX,K]))
    ps=sorted((q for o in getattr(real,'geoms',[real]) if o.geom_type=='Polygon' for q in pieces(o)),key=lambda q:-q.area)
    hh=b['height'] or (b['num_floors'] and b['num_floors']*3.5) or b['measured_height'] or random.choice([4,4,7,7,10])
    for i,m in enumerate(ps):
        q=list(m.exterior.coords);l1,l2=math.dist(q[0],q[1]),math.dist(q[1],q[2])
        if min(l1,l2)<2 or max(l1,l2)>(35 if LS<1 else 200): continue
        o=m.centroid;bs.append((d,gx+o.x,gy+o.y,translate(m,-o.x,-o.y),l1,l2,math.atan2(q[1][1]-q[0][1],q[1][0]-q[0][0]),b if i==0 else {**b,'names':None},hh,id(b)))
bs.sort(key=lambda t:t[0]);placed=[];grid={}
for d,gx,gy,m,l1,l2,an,b,h,bid in bs:
    for shrink in (1,.8,.6):
        mm=translate(shapely.affinity.scale(m,shrink,shrink,origin=(0,0)),gx,gy)
        if min(l1,l2)*shrink<2 or paved.intersects(mm): continue
        k=(int(gx//40),int(gy//40));near=[o for i in range(-4,5) for j in range(-4,5) for o in grid.get((k[0]+i,k[1]+j),[])]
        if any(o[1]!=bid and mm.intersection(o[0]).area>.03*mm.area for o in near): continue
        grid.setdefault(k,[]).append((mm,bid))
        placed.append((gx,gy,l1*shrink,l2*shrink,an,h,(b['names'] or {}).get('primary')));break
# ---- XML
out=[];ref=0
def item(cls,props,kids=''):
    global ref;ref+=1
    return f'<Item class="{cls}" referent="R{ref}"><Properties>{props}</Properties>{kids}</Item>'
st=lambda k,v,t='string':f'<{t} name="{k}">{escape(str(v))}</{t}>'
def part(name,X,Y,Z,sx,sy,sz,r,col,mat,collide,shape=1,cls='Part',extra=''):
    m=''.join(f'<R{i}{j}>{r[i][j]:.6g}</R{i}{j}>' for i in range(3) for j in range(3))
    c=0xFF000000|col[0]<<16|col[1]<<8|col[2];b=lambda v:'true' if v else 'false'
    return item(cls,st('Name',name)+f'<CoordinateFrame name="CFrame"><X>{X:.3f}</X><Y>{Y:.3f}</Y><Z>{Z:.3f}</Z>{m}</CoordinateFrame><Vector3 name="size"><X>{sx:.3f}</X><Y>{sy:.3f}</Y><Z>{sz:.3f}</Z></Vector3><Color3uint8 name="Color3uint8">{c}</Color3uint8>'
     +st('Anchored','true','bool')+st('CanCollide',b(collide),'bool')+st('CanQuery',b(collide),'bool')+st('CastShadow',b(collide),'bool')+st('Material',mat,'token')+st('shape',shape,'token')+st('TopSurface',0,'token')+st('BottomSurface',0,'token')+extra)
def yaw(dx,dz):  # rotation whose +X axis points along (dx,dz)
    n=math.hypot(dx,dz);c,s=dx/n,dz/n
    return ((c,0,-s),(0,1,0),(s,0,c))
FLAT=((0,1,0),(-1,0,0),(0,0,1)) # cylinder axis (X) turned vertical
def pts(g,tol): return [(x*SPM,-y*SPM) for x,y in g.simplify(tol).coords]
folders={'Roads':[],'Side streets':[],'Sidewalks':[],'Markings':[],'Buildings':[],'Ground':[]}
def road(w,g,main):
    P=[(x*SPM,-y*SPM) for x,y in g.simplify(.25).segmentize(400).coords];f=folders['Roads' if main else 'Side streets'];ws=w*SPM;top=.12 if main else .06
    col=(62,63,68) if main else (84,84,88)
    for (x,z),(u,v) in zip(P,P[1:]):
        L=math.dist((x,z),(u,v))
        if L<.05: continue
        f.append(part('Road',(x+u)/2,top/2,(z+v)/2,L,top,ws,yaw(u-x,v-z),col,272,False))
    for i,(x,z) in enumerate(P):
        # round off real bends and the ends of the main road; a nearly straight joint needs nothing
        if 0<i<len(P)-1:
            t=abs((math.atan2(P[i+1][1]-z,P[i+1][0]-x)-math.atan2(z-P[i-1][1],x-P[i-1][0])+math.pi)%(2*math.pi)-math.pi)
            if t*ws<(1.2 if main else 2.5): continue
        elif not main and ALL and w>3: continue
        f.append(part('Joint',x,top/2,z,top,ws,ws,FLAT,col,272,False,2))
for r in allr: road(*r)
for g in walks:
    P=pts(g,.2)
    for (x,z),(u,v) in zip(P,P[1:]):
        L=math.dist((x,z),(u,v))
        if L>.1: folders['Sidewalks'].append(part('Sidewalk',(x+u)/2,.125,(z+v)/2,L+.6,.25,SW*SPM,yaw(u-x,v-z),(172,168,160),816,False))
# dashed centre line plus a blue guide line on the left, where Indonesia rides
P=pts(rl,.25);RP=LineString(P)
def strip(line,start,length,w,y,col,name,mat):
    p,q=line.interpolate(start),line.interpolate(min(start+length,line.length))
    if p.distance(q)>.1: folders['Markings'].append(part(name,(p.x+q.x)/2,y,(p.y+q.y)/2,p.distance(q),.04,w,yaw(q.x-p.x,q.y-p.y),col,mat,False))
DL,DS=(16,64) if ALL else (9,26)
s=0
while s<RP.length: strip(RP,s,DL,.5,.15,(235,235,235),'Dash',272);s+=DS
for w,two,g in br_:
    if two: continue
    q=LineString([(x*SPM,-y*SPM) for x,y in g.coords]);s=0
    while s<q.length: strip(q,s,DL,.5,.15,(235,235,235),'Dash',272);s+=DS
gl=RP.offset_curve(-7)  # y is flipped (z = south), so the left of travel is negative here
for q in getattr(gl,'geoms',[gl]):
    c=list(q.simplify(.3).coords)
    for p,r in zip(c,c[1:]): strip(LineString([p,r]),0,1e9,.7,.17,(66,133,244),'Guide',288)
PAL=[(222,214,200),(205,196,180),(236,230,218),(190,198,200),(214,184,160),(180,160,145),(200,210,190),(226,200,150)]
labels=[]
for gx,gy,l1,l2,an,h,nm in placed:
    X,Z=gx*SPM,-gy*SPM;H=h*SPM
    folders['Buildings'].append(part(nm or 'Building',X,H/2,Z,l1*SPM,H,l2*SPM,yaw(math.cos(an),-math.sin(an)),random.choice(PAL),816,True))
    if nm: labels.append((X,H+4,Z,nm,False))
wide=shapely.union_all([LineString([(x*SPM,-y*SPM) for x,y in l.coords]) for l in [rl,bl]+[l for _,l in cuts]]).buffer(ROAD_REACH*SPM+300,quad_segs=2);shapely.prepare(wide)
mx,mz,Mx,Mz=wide.bounds;T_=1024;x=mx
while x<Mx:
    z=mz
    while z<Mz:
        if wide.intersects(shapely.box(x,z,x+T_,z+T_)): folders['Ground'].append(part('Ground',x+T_/2,-2,z+T_/2,T_,4,T_,((1,0,0),(0,1,0),(0,0,1)),(118,140,98),272,True))
        z+=T_
    x+=T_
# landmarks: simple stand-ins until they are modelled
folders['Landmarks']=[]
for l in R.get('landmarks',[]):
    lx,ly=(l['at'][0]-cx)*LS,(l['at'][1]-cy)*LS
    if near_route.distance(Point(lx,ly))>60 or l['kind']!='clock_tower': continue
    X,Z=lx*SPM,-ly*SPM;I=((1,0,0),(0,1,0),(0,0,1));f=folders['Landmarks'];H=70
    f.append(part('Clock tower base',X,2,Z,4,26,26,FLAT,(190,186,176),816,True,2))
    f.append(part('Clock tower',X,H/2,Z,9,H,9,I,(232,224,206),816,True))
    f.append(part('Clock tower head',X,H+6,Z,12,12,12,I,(214,200,170),816,True))
    f.append(part('Clock tower roof',X,H+13.5,Z,8,3,8,I,(120,72,58),816,True))
    for k in range(4):
        dx,dz=((1,0),(0,1),(-1,0),(0,-1))[k]
        f.append(part('Clock face',X+dx*6.1,H+6,Z+dz*6.1,.3,9,9,yaw(dx,dz),(250,250,245),272,False,2))
        # hands stand at ten past seven
        for ang,ln in((60,3.6),(215,2.4)):
            t=math.radians(ang);u,v=math.sin(t)*ln/2,math.cos(t)*ln/2
            right=(dz,0,-dx)
            up=(right[0]*math.sin(t),math.cos(t),right[2]*math.sin(t));nx_=(dx,0,dz)
            zz=(nx_[1]*up[2]-nx_[2]*up[1],nx_[2]*up[0]-nx_[0]*up[2],nx_[0]*up[1]-nx_[1]*up[0])
            f.append(part('Clock hand',X+dx*6.35+right[0]*u,H+6+v,Z+dz*6.35+right[2]*u,.2,ln,.5,tuple((nx_[i],up[i],zz[i]) for i in range(3)),(30,30,34),272,False))
    labels.append((X,H+20,Z,l['name'],False))
# finish gate across the end of the route
(e0,e1),(u,v)=P[-2],P[-1];fr=RP.interpolate(RP.length-20);n=math.hypot(u-e0,v-e1);dx,dz=(u-e0)/n,(v-e1)/n;hw=8*SPM
for sgn in(-1,1): folders['Markings'].append(part('Gate post',fr.x-dz*sgn*hw,11,fr.y+dx*sgn*hw,2,22,2,yaw(dx,dz),(0,96,170),272,True))
folders['Markings'].append(part('Gate beam',fr.x,23,fr.y,2,4,2*hw+2,yaw(dx,dz),(0,96,170),272,True))
labels.append((fr.x,29,fr.y,sec['end']+' (finish)',True))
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
def lane(pts_,line):
    sp=list(line.simplify(.25).coords);rc=list(line.coords);j=0;o=[]
    for p in sp:
        while rc[j]!=p: j+=1
        k=pts_[min(j+1,len(pts_)-1)];o.append((p[0]*SPM,-p[1]*SPM,rw(k[3],k[4])/2,k[4]))
    return o
def stops(line,phase):
    o=[]
    for j in junc:
        c=shapely.union_all(j).centroid
        near=[line.project(q) for q in j if line.distance(q)<30]
        if near and min(near)>20 and line.length-max(near)>5: o.append((min(near)-7,phase))
    return o
near=lambda line,c:line.distance(c)
paths=[(lane(raw,rl),stops(rl,0),False),(lane(back,bl),stops(bl,0),False)]
small=[]
for ps,l in cuts:
    sp=[(p[0]*SPM,-p[1]*SPM,WIDTH[k[3]]/2,True,k[2]) for p,k in zip(l.coords,ps[1:]+ps[-1:])]
    sp=[p for i,p in enumerate(sp) if i==0 or p[:2]!=sp[i-1][:2]];small.append(sp)
    last=None
    for x_,z_,_,_,nme in sp:
        if nme not in(last,'Unnamed road'): labels.append((x_,14,z_,nme,True));last=nme
own=shapely.unary_union([rl.buffer(5),bl.buffer(5)])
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
    N=[n for n in NG if abs(n[0]-c.x)<230 and 60<math.dist(n,(c.x,c.y))<230]
    src=[n for n in N if not set(NG.predecessors(n))-set(NG.successors(n)) and NG.in_degree(n)<=1 and NG.out_degree(n)>=1]
    dst=[n for n in N if not set(NG.successors(n))-set(NG.predecessors(n)) and NG.out_degree(n)<=1 and NG.in_degree(n)>=1]
    for u in src:
        D,PP=nx.single_source_dijkstra(NG,u,weight='w',cutoff=600)
        for v in dst:
            if v not in PP or u==v: continue
            g=LineString(PP[v]);straight=math.dist(u,v)
            if straight<130 or g.length>1.2*straight or g.distance(c)>35 or g.intersection(own).length>.45*g.length or not g.intersects(rl): continue
            found.append((g.length,g,[NG[x][y]['two'] for x,y in zip(PP[v],PP[v][1:])]))
kept_=[]
for _,g,tw in sorted(found,key=lambda t:-t[0]):
    if any(g.intersection(o.buffer(2)).length>.6*g.length and g.project(Point(o.coords[0]))<g.project(Point(o.coords[-1])) for o in kept_): continue
    kept_.append(g);paths.append(([(x*SPM,-y*SPM,4 if t else 3.5,t) for (x,y),t in zip(g.coords,tw+tw[-1:])],stops(g,1),True))
for sp in small:
    for q_ in(sp,sp[::-1]): paths.append(([p[:4] for p in q_],[],'small'))
tf=lambda b:str(bool(b)).lower()
def path_src(p,st_,c): return '{ cross = '+tf(c==True)+', small = '+tf(c=='small')+', stops = { '+' '.join(f'{{ s = {a_*SPM:.1f}, phase = {ph} }},' for a_,ph in st_)+' }, points = {\n'+''.join(f'\t{{ x = {x:.1f}, z = {z:.1f}, hw = {h}, two = {tf(t)} }},\n' for x,z,h,t in p)+'} }'
print('paths',[(round(LineString([q[:2] for q in p]).length/SPM),len(p),[round(a_) for a_,_ in st_],c or '') for p,st_,c in paths],'junctions',len(junc),'walks',len(walks))
# where each section starts, as an index into Points
starts=[]
for s_ in SS:
    p=s_['roads'][0]['points'][0];d_=rl.project(Point((p[0]-cx)*LS,(p[1]-cy)*LS))*SPM
    i=max(1,min(range(1,len(P)),key=lambda i:abs(RP.project(Point(P[i-1]))-d_)));starts.append((s_['start'],1 if s_ is SS[0] else i))
# Studio cannot edit scripts over 200,000 characters, so the data is split over child modules
mods={'Points':'return {\n'+''.join(f'\t{{ x = {x:.2f}, z = {z:.2f}, name = {q(n)} }},\n' for (x,z),n in zip(P,names))+'}\n',
 'Labels':'return {\n'+''.join(f'\t{{ x = {x:.1f}, y = {y:.1f}, z = {z:.1f}, text = {q(t)}, road = {tf(b)} }},\n' for x,y,z,t,b in labels)+'}\n',
 'Shortcuts':'return {\n'+''.join('{\n'+''.join(f'\t{{ x = {x:.1f}, z = {z:.1f}, name = {q(n)} }},\n' for x,z,_,_,n in sp)+'},\n' for sp in small)+'}\n'}
for i,p in enumerate(paths): mods[f'Path{i+1}']='return '+path_src(*p)+'\n'
assert max(map(len,mods.values()))<190000,{k:len(v) for k,v in mods.items()}
data=f'-- {R["attribution"]}\nreturn {{\n\tStudsPerMetre = {SPM:.4f},\n\tLengthScale = {LS},\n\tFinish = {q(sec["end"])},\n\tPoints = require(script.Points),\n\tLabels = require(script.Labels),\n\tShortcuts = require(script.Shortcuts),\n\tSections = {{\n'+''.join(f'\t\t{{ name = {q(n)}, point = {i} }},\n' for n,i in starts)+'\t},\n\tPaths = {\n'+''.join(f'\t\trequire(script.Path{i+1}),\n' for i in range(len(paths)))+'\t},\n}\n'
def script(cls,name,src,kids=''): return item(cls,st('Name',name)+st('Source',src,'ProtectedString'),kids)
rd=lambda n:open(f'{HERE}/../../src/{n}',encoding='utf-8').read()
d=(P[1][0]-P[0][0],P[1][1]-P[0][1]);n=math.hypot(*d)
spawn=part('Start',P[0][0]-d[1]/n*24,.5,P[0][1]+d[0]/n*24,10,1,10,((1,0,0),(0,1,0),(0,0,1)),(66,133,244),272,True,1,'SpawnLocation',st('Neutral','true','bool')+st('Duration',0,'int'))
# the ground stays loaded everywhere, so a bike that jumps to another section has something to land on
kids=''.join(item('Model',st('Name',k)+st('ModelStreamingMode',2,'token'),''.join(v)) if k=='Ground' else item('Folder',st('Name',k),''.join(v)) for k,v in folders.items())+spawn
xml='<roblox version="4">'+item('Workspace',st('Name','Workspace')+st('StreamingEnabled','true','bool')+st('FallenPartsDestroyHeight',-200,'float'),kids)\
 +item('Lighting',st('Name','Lighting')+st('TimeOfDay','07:00:00')+st('Brightness',2,'float'))\
 +item('ReplicatedStorage',st('Name','ReplicatedStorage'),script('ModuleScript','RouteData',data,''.join(script('ModuleScript',k,v) for k,v in mods.items())))\
 +item('ServerScriptService',st('Name','ServerScriptService'),script('Script','BikeServer',rd('server/BikeServer.server.lua')))\
 +item('StarterPlayer',st('Name','StarterPlayer'),item('StarterPlayerScripts',st('Name','StarterPlayerScripts'),script('LocalScript','BikeClient',rd('client/BikeClient.client.lua'))+script('LocalScript','Traffic',rd('client/Traffic.client.lua'))))+'</roblox>'
open(a.out,'w',encoding='utf-8').write(xml)
print(f'scale {LS}: route {RP.length/SPM:.0f} m, main {len(roads)}, side streets {len(sideok)}, buildings {len(placed)}, parts',{k:len(v) for k,v in folders.items()},f'{len(xml)/1e6:.1f} MB')
