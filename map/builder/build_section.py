"""Turns one section of the commute into a Roblox place file (.rbxlx).
usage: build_section.py --section 5 --length-scale 1 --out FILE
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
A=argparse.ArgumentParser();A.add_argument('--section',type=int,default=5);A.add_argument('--length-scale',type=float,default=1)
HERE=os.path.dirname(os.path.abspath(__file__));A.add_argument('--data',default=HERE+'/data');A.add_argument('--out',required=True);a=A.parse_args()
LS=a.length_scale
SPM=1/0.28;ROAD_REACH=60;BUILD_REACH=55
random.seed(7)
R=json.load(open(HERE+'/../route.json',encoding='utf-8'));sec=next(s for s in R['sections'] if s['id']==a.section)
ORG=R['origin_lonlat'];CX=math.cos(math.radians(6.22));K=111320
unpack=lambda ds:[(p[0],p[1],d['name'] or 'Unnamed road',d['road_class'],d['two_way']) for d in ds for p in d['points']]
raw=unpack(sec['roads']);back=unpack(sec['oncoming'])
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
corr=shapely.unary_union([rl.buffer(ROAD_REACH),bl.buffer(15)]+[q.buffer(170) for j in junc for q in j[:1]]);cand=[];big1=[];big2=[]
for s in load('segment',['class','names','access_restrictions']):
    if s['class'] not in WIDTH: continue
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
solid=shapely.unary_union([g.buffer(w/2+(3 if LS<1 else 0)) for w,g,_ in roads])
side=[]
for r,_,w,g,one in sorted(cand,key=lambda t:t[:2]):
    if g.intersection(solid).length>.5*g.length and (g.length>w or LS<1): continue
    side.append((w,g,False));solid=solid.union(g.buffer(w/2+(4 if LS<1 else .5),quad_segs=2))
# keep only side streets that connect back to the route
net=shapely.unary_union([g.buffer(w/2+.3) for w,g,_ in roads]);left=side;sideok=[]
while True:
    hit=[s for s in left if s[1].buffer(s[0]/2+.3).intersects(net)]
    if not hit: break
    left=[s for s in left if s not in hit];sideok+=hit;net=shapely.unary_union([net]+[g.buffer(w/2+.3) for w,g,_ in hit])
allr=roads+sideok
# sidewalks on the outer (left) side of each direction, open where a street joins
SW=1.6;tar=shapely.unary_union([g.buffer(w/2) for w,g,_ in allr]);walks=[]
for w,_,g in fr_+br_:
    o=g.offset_curve(w/2+.1+SW/2).difference(tar.buffer(SW/2-.05)) if g.length>3 else LineString()
    walks+=[q for q in getattr(o,'geoms',[o]) if q.geom_type=='LineString' and q.length>1.5]
# median of a divided road: the gap between the two directions is paved over, with a concrete divider
# down the middle that opens at the lights, at crossing streets and at U-turn gaps
def at(runs_,q): return min(runs_,key=lambda r:r[2].distance(q))
med=[];cur=[];s=0
while bl.length and s<=rl.length:
    p=rl.interpolate(s);p1,p2=rl.interpolate(max(s-1,0)),rl.interpolate(min(s+1,rl.length));tx,ty=p2.x-p1.x,p2.y-p1.y;tn=math.hypot(tx,ty) or 1
    rx,ry=ty/tn,-tx/tn  # to the right of travel, where the other direction runs in Indonesia
    hit=LineString([(p.x,p.y),(p.x+rx*45,p.y+ry*45)]).intersection(bl);ok=False
    if not hit.is_empty:
        b=min((h for h in getattr(hit,'geoms',[hit]) if h.geom_type=='Point'),key=p.distance,default=None)
    if not hit.is_empty and b is not None:
        d=p.distance(b);fw,bw=at(fr_,p),at(br_,b);gap=d-(fw[0]+bw[0])/2
        sb=bl.project(b);b1,b2=bl.interpolate(max(sb-1,0)),bl.interpolate(min(sb+1,bl.length))
        ok=not fw[1] and .6<gap<30 and (b2.x-b1.x)*tx+(b2.y-b1.y)*ty<-.85*tn*b1.distance(b2)  # running the other way
    if ok: o=fw[0]/2+gap/2;cur.append((p.x+rx*o,p.y+ry*o,gap+2))  # middle of the gap; 1 m under each road edge
    elif cur: med.append(cur);cur=[]
    s+=4
if cur: med.append(cur)
med=[m for m in med if len(m)>1]
mline=shapely.unary_union([LineString([q[:2] for q in m]) for m in med])
# openings: anything that crosses the median, such as a side street or a U-turn link, and every junction with lights
holes=[q.buffer(8) for j in junc for q in j]  # the divider ends about where traffic stops for the light
for sg in load('segment',['class']) if med else []:
    g=LineString([loc(*p) for p in shapely.from_wkb(sg['geometry']).coords])
    if not g.intersects(mline): continue
    for x_ in getattr(g.intersection(mline),'geoms',[g.intersection(mline)]):
        if x_.geom_type!='Point': continue
        sm,sg_=mline.project(x_),g.project(x_)
        a1,a2=mline.interpolate(sm-1),mline.interpolate(sm+1);c1,c2=g.interpolate(max(sg_-1,0)),g.interpolate(min(sg_+1,g.length))
        cosang=abs((a2.x-a1.x)*(c2.x-c1.x)+(a2.y-a1.y)*(c2.y-c1.y))/((a1.distance(a2) or 1)*(c1.distance(c2) or 1))
        if cosang<.87: holes.append(x_.buffer(WIDTH.get(sg['class'],4)/2+3))  # crosses at more than 30 degrees
holes=shapely.unary_union(holes) if holes else Point(0,0).buffer(0)
divider=mline.difference(holes) if med else LineString()
mfill=shapely.unary_union([LineString([q[:2] for q in m]).buffer(max(q[2] for q in m)/2,cap_style='flat') for m in med]) if med else Point(0,0).buffer(0)
paved=shapely.unary_union([g.buffer(w/2+.8) for w,g,_ in allr]+[g.buffer(w/2+2.2) for w,g,_ in roads]+[mfill]);shapely.prepare(paved)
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
    g=shapely.from_wkb(b['geometry']);c=g.centroid;gx,gy=loc(c.x,c.y);d=rl.distance(Point(gx,gy))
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
    P=pts(g,.25);f=folders['Roads' if main else 'Side streets'];ws=w*SPM;top=.12 if main else .06
    col=(62,63,68) if main else (84,84,88)
    for (x,z),(u,v) in zip(P,P[1:]):
        L=math.dist((x,z),(u,v))
        if L<.05: continue
        f.append(part('Road',(x+u)/2,top/2,(z+v)/2,L,top,ws,yaw(u-x,v-z),col,272,False))
    for x,z in P: f.append(part('Joint',x,top/2,z,top,ws,ws,FLAT,col,272,False,2))
for r in allr: road(*r)
# median: long pieces of tarmac just under the road top, cut where the median bends or widens
for m in med:
    i=0
    while i<len(m)-1:
        k=i+1
        while k+1<len(m):
            ch=LineString([m[i][:2],m[k+1][:2]])
            if any(ch.distance(Point(q[:2]))>.3 for q in m[i+1:k+1]) or max(q[2] for q in m[i:k+2])-min(q[2] for q in m[i:k+2])>1: break
            k+=1
        (x,z),(u,v)=[(q[0]*SPM,-q[1]*SPM) for q in (m[i],m[k])];L=math.dist((x,z),(u,v))
        if L>.1: folders['Roads'].append(part('Median',(x+u)/2,.05,(z+v)/2,L+.6,.1,max(q[2] for q in m[i:k+1])*SPM,yaw(u-x,v-z),(62,63,68),272,False))
        i=k
DH,DW=.8*SPM,.5*SPM
for q in getattr(divider,'geoms',[divider]):
    if q.geom_type!='LineString' or q.length<2: continue
    Q=pts(q,.15)
    for (x,z),(u,v) in zip(Q,Q[1:]):
        L=math.dist((x,z),(u,v))
        if L>.1: folders['Roads'].append(part('Divider',(x+u)/2,DH/2,(z+v)/2,L+DW*.5,DH,DW,yaw(u-x,v-z),(196,196,190),816,True))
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
s=0
while s<RP.length: strip(RP,s,9,.5,.15,(235,235,235),'Dash',272);s+=26
for w,two,g in br_:
    if two: continue
    q=LineString([(x*SPM,-y*SPM) for x,y in g.coords]);s=0
    while s<q.length: strip(q,s,9,.5,.15,(235,235,235),'Dash',272);s+=26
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
mx,mz,Mx,Mz=RP.bounds;m=ROAD_REACH*SPM+300;x=mx-m
while x<Mx+m:
    z=mz-m
    while z<Mz+m:
        sx,sz=min(1024,Mx+m-x),min(1024,Mz+m-z)
        folders['Ground'].append(part('Ground',x+sx/2,-2,z+sz/2,sx,4,sz,((1,0,0),(0,1,0),(0,0,1)),(118,140,98),272,True));z+=1024
    x+=1024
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
    N=[n for n in NG if 60<math.dist(n,(c.x,c.y))<230]
    src=[n for n in N if not set(NG.predecessors(n))-set(NG.successors(n)) and NG.in_degree(n)<=1 and NG.out_degree(n)>=1]
    dst=[n for n in N if not set(NG.successors(n))-set(NG.predecessors(n)) and NG.out_degree(n)<=1 and NG.in_degree(n)>=1]
    for u in src:
        D,PP=nx.single_source_dijkstra(NG,u,weight='w')
        for v in dst:
            if v not in PP or u==v: continue
            g=LineString(PP[v]);straight=math.dist(u,v)
            if straight<130 or g.length>1.2*straight or g.distance(c)>35 or g.intersection(own).length>.45*g.length or not g.intersects(rl): continue
            found.append((g.length,g,[NG[x][y]['two'] for x,y in zip(PP[v],PP[v][1:])]))
kept_=[]
for _,g,tw in sorted(found,key=lambda t:-t[0]):
    if any(g.intersection(o.buffer(2)).length>.6*g.length and g.project(Point(o.coords[0]))<g.project(Point(o.coords[-1])) for o in kept_): continue
    kept_.append(g);paths.append(([(x*SPM,-y*SPM,4 if t else 3.5,t) for (x,y),t in zip(g.coords,tw+tw[-1:])],stops(g,1),True))
tf=lambda b:str(bool(b)).lower()
PT='\tPaths = {\n'+''.join('\t\t{ cross = '+tf(c)+', stops = { '+' '.join(f'{{ s = {a_*SPM:.1f}, phase = {ph} }},' for a_,ph in st_)+' }, points = {\n'+''.join(f'\t\t\t{{ x = {x:.2f}, z = {z:.2f}, hw = {h}, two = {tf(t)} }},\n' for x,z,h,t in p)+'\t\t} },\n' for p,st_,c in paths)+'\t},\n'
print('paths',[(round(LineString([q[:2] for q in p]).length/SPM),[round(a_) for a_,_ in st_],'cross' if c else '') for p,st_,c in paths],'junctions',len(junc),'walks',len(walks))
data=f'-- {R["attribution"]}\nreturn {{\n\tStudsPerMetre = {SPM:.4f},\n\tLengthScale = {LS},\n\tFinish = {q(sec["end"])},\n\tPoints = {{\n'+''.join(f'\t\t{{ x = {x:.2f}, z = {z:.2f}, name = {q(n)} }},\n' for (x,z),n in zip(P,names))+'\t},\n\tLabels = {\n'+''.join(f'\t\t{{ x = {x:.1f}, y = {y:.1f}, z = {z:.1f}, text = {q(t)}, road = {str(b).lower()} }},\n' for x,y,z,t,b in labels)+'\t},\n'+PT+'}\n'
def script(cls,name,src): return item(cls,st('Name',name)+st('Source',src,'ProtectedString'))
rd=lambda n:open(f'{HERE}/../../src/{n}',encoding='utf-8').read()
d=(P[1][0]-P[0][0],P[1][1]-P[0][1]);n=math.hypot(*d)
spawn=part('Start',P[0][0]-d[1]/n*24,.5,P[0][1]+d[0]/n*24,10,1,10,((1,0,0),(0,1,0),(0,0,1)),(66,133,244),272,True,1,'SpawnLocation',st('Neutral','true','bool')+st('Duration',0,'int'))
kids=''.join(item('Folder',st('Name',k),''.join(v)) for k,v in folders.items())+spawn
xml='<roblox version="4">'+item('Workspace',st('Name','Workspace')+st('StreamingEnabled','true','bool')+st('FallenPartsDestroyHeight',-200,'float'),kids)\
 +item('Lighting',st('Name','Lighting')+st('TimeOfDay','07:00:00')+st('Brightness',2,'float'))\
 +item('ReplicatedStorage',st('Name','ReplicatedStorage'),script('ModuleScript','RouteData',data))\
 +item('ServerScriptService',st('Name','ServerScriptService'),script('Script','BikeServer',rd('server/BikeServer.server.lua')))\
 +item('StarterPlayer',st('Name','StarterPlayer'),item('StarterPlayerScripts',st('Name','StarterPlayerScripts'),script('LocalScript','BikeClient',rd('client/BikeClient.client.lua'))+script('LocalScript','Traffic',rd('client/Traffic.client.lua'))))+'</roblox>'
open(a.out,'w',encoding='utf-8',newline='\n').write(xml)
print('median',len(med),'runs',round(mline.length),'m, divider',round(divider.length),'m');print(f'scale {LS}: route {RP.length/SPM:.0f} m, main {len(roads)}, side streets {len(sideok)}, buildings {len(placed)}, parts',{k:len(v) for k,v in folders.items()},f'{len(xml)/1e6:.1f} MB')
