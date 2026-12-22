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
# a short stub before a sharp bend would send the rider straight off the road at the start: begin after it
run=0
for i in range(1,len(raw)-1):
    run+=math.dist(raw[i][:2],raw[i-1][:2])
    if run>40: break
    t=abs((math.atan2(raw[i+1][1]-raw[i][1],raw[i+1][0]-raw[i][0])-math.atan2(raw[i][1]-raw[i-1][1],raw[i][0]-raw[i-1][0])+math.pi)%(2*math.pi)-math.pi)
    if t>1: raw=raw[i:];break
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
# real widths where the map data has them, otherwise a usual width for the kind of road
REALW=json.load(open(HERE+'/data/widths.json'));wkey=lambda c:'%.6f,%.6f,%.6f,%.6f'%(*c[0][:2],*c[-1][:2])
SEG=load('segment',['class','names','access_restrictions']);wl=[];wv=[]
for s in SEG:
    s['coords']=shapely.from_wkb(s['geometry']).coords;s['width']=REALW.get(wkey(s['coords']))
    if s['width'] and s['class'] in WIDTH: wl.append(LineString([loc(*p) for p in s['coords']]));wv.append(s['width'])
wtree=STRtree(wl)
facing=[LineString([u,v]) for l in (rl,bl) for u,v in zip(l.coords,l.coords[1:]) if u!=v]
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
def with_width(ps,line,cut=False):
    # adds the width of each piece of the ride to its points; half-metre steps keep the roads in long parts
    o=[]
    for p,q,a_,b_ in zip(ps,ps[1:],line.coords,line.coords[1:]):
        lone=LineString([a_,b_]) if a_!=b_ else None;w=None
        if lone:
            m=lone.interpolate(.5,normalized=True);near_=[(lone.buffer(.6).intersection(wl[i]).length,wv[i]) for i in wtree.query(m.buffer(.5),predicate='intersects')]
            if near_ and max(near_)[0]>.5*lone.length: w=max(near_)[1]
        usual=WIDTH[q[3]] if cut else max(8,WIDTH[q[3]]) if q[4] else 7
        w=min(14,max(3 if cut else 6 if q[4] else 5.5,w)) if w else usual
        if lone and not cut and not q[4]: w=max(4.5,min(w,room(lone)-.5))
        o.append((q,math.floor(2*w)/2))
    out_=[ps[0]+(o[0][1],)];out_+=[q+(w,) for q,w in o];return out_
raw=with_width(raw,rl);back=with_width(back,bl);cuts=[(with_width(ps,l,True),l) for ps,l in cuts]
corr=shapely.unary_union([near_route.buffer(ROAD_REACH),bl.buffer(15)]+[q.buffer(170) for j in junc for q in j[:1]]);shapely.prepare(corr);cand=[];big1=[];big2=[]
# follow every road that meets the ride for a good distance, so a junction looks like one and the road carries on
FOLLOW={'trunk':330,'primary':330,'secondary':330,'tertiary':330,'unclassified':180,'residential':180,'living_street':130,'service':60}
knot=lambda p:(round(p[0]*10),round(p[1]*10));adj={};onride=near_route.buffer(.4).union(bl.buffer(.4));shapely.prepare(onride)
for k,s in enumerate(SEG):
    if s['class'] not in WIDTH: continue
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
    one=any(r['access_type']=='denied' and (r['when'] or {}).get('heading') and not (r['when'] or {}).get('mode') for r in s['access_restrictions'] or [])
    g=LineString([loc(*p) for p in s['coords']]);g=g.intersection(corr.union(shapely.union_all(traced[k]).buffer(.3,cap_style='flat')) if k in traced and not corr.contains(g) else corr)
    if g.geom_type=='GeometryCollection': g=shapely.union_all([q for q in g.geoms if q.geom_type=='LineString'])
    w=WIDTH[s['class']];w=max(7,w*.7) if one and w>=8 else w;w=min(14,max(2.5,s['width'])) if s['width'] else w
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
fr_,br_=runs(raw,rl),runs(back,bl)
roads=[(w,g,True) for w,_,g in fr_];fwd=rl.buffer(1)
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
for _c,_,w,g,one in sorted(cand,key=lambda t:t[:2]):
    if g.intersection(solid.near(g)).length>.5*g.length and (g.length>w or LS<1): continue
    if _c<4: bigside.add(id(g))
    if one and _c<4: oneway.add(id(g))
    side.append((w,g,False));cover(g.buffer(w/2+(4 if LS<1 else .5),quad_segs=2))
# keep only side streets that connect back to the route
net=shapely.unary_union([g.buffer(w/2+.3) for w,g,_ in roads]);left=side;sideok=[]
while True:
    shapely.prepare(net);hit=[s for s in left if s[1].buffer(s[0]/2+.3).intersects(net)]
    if not hit: break
    left=[s for s in left if s not in hit];sideok+=hit;net=shapely.unary_union([net]+[g.buffer(w/2+.3) for w,g,_ in hit])
allr=roads+sideok
# sidewalks on the outer (left) side of each direction, open where a street joins
SW=1.6;tar=shapely.unary_union([g.buffer(w/2) for w,g,_ in allr]).buffer(SW/2-.05);walks=[]
for w,_,g in fr_+br_:
    o=g.offset_curve(w/2+.1+SW/2).difference(tar) if g.length>3 else LineString()
    walks+=[q for q in getattr(o,'geoms',[o]) if q.geom_type=='LineString' and q.length>1.5]
# roads that lead away from a junction: sidewalks on the big ones
for w,g,_ in sideok if ALL else []:
    if id(g) not in bigside or g.length<12: continue
    for sd in((1,) if id(g) in oneway else (1,-1)):
        o=g.offset_curve(sd*(w/2+.1+SW/2)).difference(tar)
        walks+=[q for q in getattr(o,'geoms',[o]) if q.geom_type=='LineString' and q.length>4]
# median of a divided road: the gap between the two directions is paved over, with a concrete divider
# down the middle that opens at the lights, at crossing streets and at U-turn gaps. The other direction is
# the way back, the route itself where it doubles back after a U-turn, or a one-way street beside it.
opp=[];oppw=[];used=set();own_=[]
for w,g in [(w,g) for w,two,g in fr_+br_ if not two]+[(w,g) for w,g,_ in sideok if id(g) in oneway]:
    for u,v in zip(g.coords,g.coords[1:]):
        if u!=v: opp.append(LineString([u,v]));oppw.append(w);own_.append(id(g))
otree=STRtree(opp);med=[];cur=[];done=[]
def close_run():
    global cur
    if len(cur)>1: med.append(cur);done.append(LineString([q[:2] for q in cur]))
    cur=[]
for fw,two,line in fr_:
    s=0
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
holes=[q.buffer(8) for j in junc for q in j]  # the divider ends about where traffic stops for the light
for sg in SEG if med else []:
    g=LineString([loc(*p) for p in sg['coords']])
    if not g.intersects(mline): continue
    for x_ in getattr(g.intersection(mline),'geoms',[g.intersection(mline)]):
        if x_.geom_type!='Point': continue
        sm,sg_=mline.project(x_),g.project(x_)
        a1,a2=mline.interpolate(sm-1),mline.interpolate(sm+1);c1,c2=g.interpolate(max(sg_-1,0)),g.interpolate(min(sg_+1,g.length))
        cosang=abs((a2.x-a1.x)*(c2.x-c1.x)+(a2.y-a1.y)*(c2.y-c1.y))/((a1.distance(a2) or 1)*(c1.distance(c2) or 1))
        if cosang<.87: holes.append(x_.buffer((sg['width'] or WIDTH.get(sg['class'],4))/2+3))  # crosses at more than 30 degrees
for l in [rl,bl]+[l for _,l in cuts]:  # the ride itself, its way back and the shortcuts always get through
    x_=l.intersection(mline);holes+=[q.buffer(7) for q in getattr(x_,'geoms',[x_]) if q.geom_type=='Point']
if med: holes+=[g.buffer(w/2+.5,cap_style='flat') for w,g,_ in sideok if id(g) not in used and g.distance(mline)<w]  # nor on a U-turn link that bends round the end of a divider
if med: holes+=[l.buffer(2.2) for l in (rl,bl)]  # nothing stands in a rider's lane where the two directions squeeze together
holes=shapely.unary_union(holes) if holes else Point(0,0).buffer(0)
divider=mline.difference(holes) if med else LineString()
mfill=shapely.unary_union([LineString([p[:2],q[:2]]).buffer(max(p[2],q[2],1)/2,cap_style='flat') for m in med for p,q in zip(m,m[1:])]) if med else Point(0,0).buffer(0)
paved=shapely.unary_union([g.buffer(w/2+.8) for w,g,_ in allr]+[g.buffer(w/2+2.2) for w,g,_ in roads]+[l.buffer(3.6) for _,l in cuts]+[mfill]);shapely.prepare(paved)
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
bs=[]
for b in load('building',['height','num_floors','names','measured_height']):
    g=shapely.from_wkb(b['geometry']);c=g.centroid;gx,gy=loc(c.x,c.y)
    if near_route.distance(Point(gx,gy))>BUILD_REACH+350 and not along_branch(Point(gx,gy).buffer(20),99): continue
    real=shapely.make_valid(shapely.transform(g,lambda q:(q-[c.x,c.y])*[K*CX,K]))
    # measured from the wall, so a mall counts as near even though its middle is far; big ones show from further away
    d=near_route.distance(translate(real,gx,gy))
    if d>(BUILD_REACH+120 if real.area>800 else BUILD_REACH+(20 if ALL else 0) if real.area>60 else BUILD_REACH+(5 if ALL else -8)) and not along_branch(translate(real,gx,gy),real.area): continue
    if any(math.dist((gx,gy),m)<20 for m in monuments): continue
    ps=sorted((q for o in getattr(real,'geoms',[real]) if o.geom_type=='Polygon' for q in pieces(o)),key=lambda q:-q.area)
    hh=b['height'] or (b['num_floors'] and b['num_floors']*3.5) or b['measured_height'] or random.choice([4,4,7,7,10])
    for i,m in enumerate(ps):
        q=list(m.exterior.coords);l1,l2=math.dist(q[0],q[1]),math.dist(q[1],q[2])
        if min(l1,l2)<2 or max(l1,l2)>(35 if LS<1 else 500): continue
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
    col=(62,63,68) if main or id(g) in cutroads or id(g) in bigside else (84,84,88)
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
PAVE=6  # a gap wider than this many metres is a green strip in real life, so it stays grass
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
        if L>.1 and 2<max(q[2] for q in m[i:k+1])<=PAVE+2: folders['Roads'].append(part('Median',(x+u)/2,.05,(z+v)/2,L+.6,.1,max(q[2] for q in m[i:k+1])*SPM,yaw(u-x,v-z),(62,63,68),272,False))
        i=k
DH,DW=.8*SPM,.5*SPM
for q in getattr(divider,'geoms',[divider]):
    if q.geom_type!='LineString' or q.length<5: continue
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
DL,DS=(16,64) if ALL else (9,26)
s=0
while s<RP.length: strip(RP,s,DL,.5,.15,(235,235,235),'Dash',272);s+=DS
for w,two,g in br_:
    if two: continue
    q=LineString([(x*SPM,-y*SPM) for x,y in g.coords]);s=0
    while s<q.length: strip(q,s,DL,.5,.15,(235,235,235),'Dash',272);s+=DS
for w,g,_ in sideok if ALL else []:
    if id(g) in bigside and g.length>25:
        q=LineString([(x*SPM,-y*SPM) for x,y in g.coords]);s=20
        while s<q.length-15: strip(q,s,DL,.5,.09,(225,225,225),'Dash',272);s+=DS
gl=RP.offset_curve(-7)  # y is flipped (z = south), so the left of travel is negative here
for q in getattr(gl,'geoms',[gl]):
    c=list(q.simplify(.3).coords)
    for p,r in zip(c,c[1:]): strip(LineString([p,r]),0,1e9,.7,.17,(66,133,244),'Guide',288)
# shortcuts (jalan tikus) get their own orange line, so they are easy to find and follow
for _,l in cuts:
    g=LineString([(x*SPM,-y*SPM) for x,y in l.coords]).simplify(.25*SPM).offset_curve(-1.2*SPM)
    for q in getattr(g,'geoms',[g]):
        c=list(q.simplify(.3).coords)
        for p,r in zip(c,c[1:]): strip(LineString([p,r]),0,1e9,.7,.17,(255,150,30),'Shortcut guide',288)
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
        if wide.intersects(shapely.box(x,z,x+T_,z+T_)): folders['Ground'].append(part('Ground',x+T_/2,-10,z+T_/2,T_,20,T_,((1,0,0),(0,1,0),(0,0,1)),(118,140,98),272,True))
        z+=T_
    x+=T_
# water lies flat on the ground; bridges get a railing where the ride crosses a river
X_=json.load(open(HERE+'/data/extras.json',encoding='utf-8'));I3=((1,0,0),(0,1,0),(0,0,1));mv=lambda p:((p[0]-cx)*LS,(p[1]-cy)*LS);folders['Water']=[];wet=[]
def box(f,name,p,q,wide_,y,high,col,mat,solid_,extend=0):
    (x,z),(u,v)=(p[0]*SPM,-p[1]*SPM),(q[0]*SPM,-q[1]*SPM);L=math.dist((x,z),(u,v))
    if L>.1: folders[f].append(part(name,(x+u)/2,y*SPM,(z+v)/2,L+extend*SPM,high*SPM,wide_*SPM,yaw(u-x,v-z),col,mat,solid_))
BLUE=(74,104,98)
for rv in X_['rivers']:
    last=None
    for x0,y0,x1,y1,w in rv['pieces']:
        p,q=mv((x0,y0)),mv((x1,y1))
        if corr.distance(LineString([p,q]))>250: continue
        box('Water','River',p,q,w,.007,.014,BLUE,272,False)
        folders['Water'].append(part('River bend',q[0]*SPM,.007*SPM,-q[1]*SPM,.014*SPM,w*SPM,w*SPM,FLAT,BLUE,272,False,2))
        wet.append((w,LineString([p,q])))
        if rv['name'] and rl.distance(LineString([p,q]))<1 and last!=rv['name']: m=LineString([p,q]).centroid;labels.append((m.x*SPM,16,-m.y*SPM,rv['name'],True));last=rv['name']
for pd in X_['ponds']:
    g=shapely.Polygon([mv(p) for p in pd])
    if near_route.distance(g)>90: continue
    x0,y0,x1,y1=g.bounds;y=y0
    while y<y1:
        for q in getattr(g.intersection(LineString([(x0-1,y+2),(x1+1,y+2)])),'geoms',[g.intersection(LineString([(x0-1,y+2),(x1+1,y+2)]))]):
            if q.geom_type=='LineString' and q.length>1: c=q.coords;box('Water','Pond',c[0],c[-1],4,.007,.014,BLUE,272,False)
        y+=4
bigwet=shapely.union_all([g.buffer(w/2+3,cap_style='flat') for w,g in wet if w>=8]) if wet else Point(0,0).buffer(0)
open_=shapely.union_all([g.buffer(w/2+1) for w,g,_ in sideok if g.distance(bigwet)<5]+[l.buffer(3) for l in (rl,bl)]) if not bigwet.is_empty else bigwet
for w,_,g in fr_+br_:
    if g.length<3 or g.distance(bigwet)>20: continue
    q=g.offset_curve(w/2+2.1).intersection(bigwet).difference(open_)
    for h in getattr(q,'geoms',[q]):
        if h.geom_type!='LineString' or h.length<4: continue
        c=list(h.simplify(.3).coords)
        for a_,b_ in zip(c,c[1:]): box('Roads','Railing',a_,b_,.25,.5,1,(150,152,156),816,True,.2)
# footbridges and toll roads that pass over the route
folders['Overhead']=[];overs=0;clear=shapely.union_all([g.buffer(w/2+.4) for w,g,_ in allr if g.distance(near_route)<60]);shapely.prepare(clear)
for fb in X_['footbridges']:
    l=LineString([mv(p) for p in fb])
    if rl.distance(l)>1: continue
    c=[l.coords[0],l.coords[-1]];n=l.length;ux,uy=(c[1][0]-c[0][0])/n,(c[1][1]-c[0][1])/n
    c=[(c[0][0]-ux*3.5,c[0][1]-uy*3.5),(c[1][0]+ux*3.5,c[1][1]+uy*3.5)];overs+=1
    box('Overhead','Footbridge',*c,2.4,5.6,.4,(176,178,180),816,True)
    for sd in(-1.15,1.15): box('Overhead','Footbridge rail',(c[0][0]-uy*sd,c[0][1]+ux*sd),(c[1][0]-uy*sd,c[1][1]+ux*sd),.1,6.4,1.2,(66,120,170),272,False)
    for e in c:
        if not clear.intersects(Point(e).buffer(.4)): folders['Overhead'].append(part('Footbridge post',e[0]*SPM,2.7*SPM,-e[1]*SPM,.6*SPM,5.4*SPM,.6*SPM,I3,(150,152,156),816,True))
for ov in X_['overpasses']:
    l=LineString([mv(p) for p in ov['points']])
    if rl.distance(l)>1: continue
    c=list(l.coords);overs+=1
    for a_,b_ in zip(c,c[1:]):
        box('Overhead','Toll road',a_,b_,12,7.6,1.4,(158,158,154),816,True,.6)
    for k in range(int(l.length//30)+1):
        p=l.interpolate(k*30)
        if not clear.intersects(p.buffer(1.4)): folders['Overhead'].append(part('Toll road pillar',p.x*SPM,3.45*SPM,-p.y*SPM,6.9*SPM,2.2*SPM,2.2*SPM,FLAT,(158,158,154),816,True,2))
for c_ in X_.get('crossings',[]):  # zebra crossings: white bars side by side across each carriageway
    p=Point(mv(c_))
    for w,two,l in fr_+[t for t in br_ if not t[1]]:
        if l.distance(p)>2 or l.length<8: continue
        k_=min(max(l.project(p),3),l.length-3);m0,m1=l.interpolate(k_-1.5),l.interpolate(k_+1.5);ux,uy=(m1.x-m0.x)/3,(m1.y-m0.y)/3;n_=int(w//1.1)
        for j_ in range(n_):
            o_=(j_-(n_-1)/2)*1.1;box('Markings','Zebra',(m0.x-uy*o_,m0.y+ux*o_),(m1.x-uy*o_,m1.y+ux*o_),.55,.045,.012,(235,235,235),272,False)
print('overhead',overs,'river pieces',len(wet))
# landmarks: simple stand-ins until they are modelled
folders['Landmarks']=[]
for l in R.get('landmarks',[]):
    lx,ly=(l['at'][0]-cx)*LS,(l['at'][1]-cy)*LS
    if near_route.distance(Point(lx,ly))>60: continue
    if l['kind']=='rotunda':  # a round base, a ring of columns and a dome
        X,Z=lx*SPM,-ly*SPM;f=folders['Landmarks'];STONE=(226,220,204)
        f.append(part('Rotunda base',X,.5*SPM,Z,1*SPM,18*SPM,18*SPM,FLAT,STONE,816,True,2))
        for k in range(8): f.append(part('Rotunda column',X+math.cos(k*math.pi/4)*6*SPM,5*SPM,Z+math.sin(k*math.pi/4)*6*SPM,8*SPM,1*SPM,1*SPM,FLAT,STONE,816,True,2))
        f.append(part('Rotunda ring',X,9.5*SPM,Z,1*SPM,14.5*SPM,14.5*SPM,FLAT,STONE,816,True,2))
        f.append(part('Rotunda dome',X,10*SPM,Z,12*SPM,12*SPM,12*SPM,I3,(150,170,160),816,True,0))
        labels.append((X,18*SPM,Z,l['name'],False));continue
    if l['kind']!='clock_tower': continue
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
def lane(runs_):
    # each stretch is simplified on its own, so its width holds for all of it
    o=[(p[0]*SPM,-p[1]*SPM,w/2,two) for w,two,g in runs_ for p in g.simplify(.25).coords[:-1]]
    p=runs_[-1][2].coords[-1];return o+[(p[0]*SPM,-p[1]*SPM,*o[-1][2:])]
def stops(line,phase):
    o=[]
    for j in junc:
        c=shapely.union_all(j).centroid
        near=[line.project(q) for q in j if line.distance(q)<30]
        if near and min(near)>20 and line.length-max(near)>5: o.append((min(near)-7,phase))
    return o
near=lambda line,c:line.distance(c)
paths=[(lane(fr_),stops(rl,0),False),(lane(br_),stops(bl,0),False)]
small=[]
for ps,l in cuts:
    sp=[(p[0]*SPM,-p[1]*SPM,k[5]/2,True,k[2]) for p,k in zip(l.coords,ps[1:]+ps[-1:])]
    sp=[p for i,p in enumerate(sp) if i==0 or p[:2]!=sp[i-1][:2]];small.append(sp)
    last=None;k_=R['shortcuts'][len(small)-1]
    labels.append((sp[0][0],20,sp[0][1],'Jalan tikus: '+k_['name'],False));labels.append((sp[-1][0],20,sp[-1][1],'Back to '+k_['joins']['road'],False))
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
data=f'-- {R["attribution"]}\nreturn {{\n\tStudsPerMetre = {SPM:.4f},\n\tLengthScale = {LS},\n\tFinish = {q(sec["end"])},\n\tPoints = require(script:WaitForChild("Points")),\n\tLabels = require(script:WaitForChild("Labels")),\n\tShortcuts = require(script:WaitForChild("Shortcuts")),\n\tSections = {{\n'+''.join(f'\t\t{{ name = {q(n)}, point = {i} }},\n' for n,i in starts)+'\t},\n\tPaths = {\n'+''.join(f'\t\trequire(script:WaitForChild("Path{i+1}")),\n' for i in range(len(paths)))+'\t},\n}\n'
def script(cls,name,src,kids=''): return item(cls,st('Name',name)+st('Source',src,'ProtectedString'),kids)
rd=lambda n:open(f'{HERE}/../../src/{n}',encoding='utf-8').read()
d=(P[1][0]-P[0][0],P[1][1]-P[0][1]);n=math.hypot(*d)
spawn=part('Start',P[0][0]-d[1]/n*24,.5,P[0][1]+d[0]/n*24,10,1,10,((1,0,0),(0,1,0),(0,0,1)),(66,133,244),272,True,1,'SpawnLocation',st('Neutral','true','bool')+st('Duration',0,'int'))
# the ground stays loaded everywhere, so a bike that jumps to another section has something to land on
kids=''.join(item('Model',st('Name',k)+st('ModelStreamingMode',2,'token'),''.join(v)) if k=='Ground' else item('Folder',st('Name',k),''.join(v)) for k,v in folders.items())+spawn
xml='<roblox version="4">'+item('Workspace',st('Name','Workspace')+st('StreamingEnabled','true','bool')+st('FallenPartsDestroyHeight',-200,'float'),kids)\
 +item('Lighting',st('Name','Lighting')+st('TimeOfDay','07:00:00')+st('Brightness',2,'float'),item('Atmosphere',st('Name','Haze')+st('Density',.36,'float')+st('Offset',.1,'float')+st('Haze',1.8,'float')+st('Glare',.1,'float')+'<Color3 name="Color"><R>0.78</R><G>0.8</G><B>0.82</B></Color3><Color3 name="Decay"><R>0.55</R><G>0.57</G><B>0.6</B></Color3>'))\
 +item('ReplicatedStorage',st('Name','ReplicatedStorage'),script('ModuleScript','RouteData',data,''.join(script('ModuleScript',k,v) for k,v in mods.items())))\
 +item('ServerScriptService',st('Name','ServerScriptService'),script('Script','BikeServer',rd('server/BikeServer.server.lua')))\
 +item('StarterPlayer',st('Name','StarterPlayer'),item('StarterPlayerScripts',st('Name','StarterPlayerScripts'),script('LocalScript','BikeClient',rd('client/BikeClient.client.lua'))+script('LocalScript','Traffic',rd('client/Traffic.client.lua'))))+'</roblox>'
open(a.out,'w',encoding='utf-8',newline='\n').write(xml)
print('median',len(med),'runs',round(mline.length),'m, divider',round(divider.length),'m');print(f'scale {LS}: route {RP.length/SPM:.0f} m, main {len(roads)}, side streets {len(sideok)}, buildings {len(placed)}, parts',{k:len(v) for k,v in folders.items()},f'{len(xml)/1e6:.1f} MB')
