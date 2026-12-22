"""Writes data/rail.json: the commuter line from Jatake to Tanah Abang, in route.json metres.
usage: rail_data.py FOLDER   (with segment, infrastructure, c_building, c_water and c_land_use .parquet from Overture Maps)
Also writes data/rail_buildings.parquet: building outlines near the line and around the stations."""
import sys,os,json,math,collections
import pyarrow as pa,pyarrow.parquet as pq,pyarrow.compute as pc,shapely,shapely.ops,networkx as nx,numpy as np
from shapely.geometry import LineString,Point
from shapely.strtree import STRtree
HERE=os.path.dirname(os.path.abspath(__file__));D=sys.argv[1];OUT=HERE+'/../data/'
O=json.load(open(HERE+'/../../route.json',encoding='utf-8'))['origin_lonlat'];K=111320;CX=math.cos(math.radians(6.22))
xy=lambda g:shapely.transform(g,lambda q:(q-O)*[K*CX,K])
name=lambda s:(s['names'] or {}).get('primary')
parts=lambda g,t='LineString':[q for q in getattr(g,'geoms',[g]) if q.geom_type==t]
R1=lambda c:[[round(x,2),round(y,2)] for x,y in c]
STATIONS=['Jatake','Cicayur','Cisauk','Serpong','Rawa Buntu','Sudimara','Jurangmangu','Pondok Ranji','Kebayoran','Palmerah','Tanah Abang']
seg=pq.read_table(D+'/segment.parquet',columns=['subtype','class','names','road_flags','rail_flags','access_restrictions','geometry'])
rail=[(s,xy(shapely.from_wkb(s['geometry']))) for s in seg.filter(pc.equal(seg['subtype'],'rail')).to_pylist() if s['class']=='standard_gauge']
infra=[(x,xy(shapely.from_wkb(x['geometry']))) for x in pq.read_table(D+'/infrastructure.parquet').filter(pc.field('class').isin(['platform','railway_station','bridge','parking','motorcycle_parking','bus_stop','power_tower'])).to_pylist()]
box=shapely.box(-6300,-12000,20700,6800)
# ---- the running lines. OpenStreetMap draws double track in the direction trains run (on the right in Indonesia)
G=nx.DiGraph()
for s,g in rail:
    if not g.intersects(box): continue
    c=[(round(x,1),round(y,1)) for x,y in g.coords]
    for a,b in zip(c,c[1:]):
        d=math.dist(a,b)
        if d: G.add_edge(a,b,w=d*(1 if name(s) else 1.3)); G.has_edge(b,a) or G.add_edge(b,a,w=d*4)
near=lambda p:min(G.nodes,key=lambda q:math.dist(p,q))
WEST_E,WEST_W=near((-6185,-11630)),near((-6185,-11626))
EDGE=-3250;TOP=6243  # the line starts here, about 1 km west of Jatake, and ends at the buffer end of platforms 5 and 6 at Tanah Abang
def platform_track(x,y=6150,low=5985):
    # the track that passes near x beside platforms 5 and 6, followed both ways from there
    a,b=min(((a,b) for a,b in G.edges if a[1]<=y<b[1]),key=lambda e:abs(e[0][0]+(y-e[0][1])*(e[1][0]-e[0][0])/(e[1][1]-e[0][1])-x))
    c=[a,b];turn=lambda p,q,r:abs((math.atan2(r[1]-q[1],r[0]-q[0])-math.atan2(q[1]-p[1],q[0]-p[0])+math.pi)%(2*math.pi)-math.pi)
    while c[-1][1]<TOP: c.append(min((n for n in G.successors(c[-1]) if n!=c[-2]),key=lambda n:turn(c[-2],c[-1],n)))
    while c[0][1]>low: c.insert(0,min((n for n in G.successors(c[0]) if n!=c[1]),key=lambda n:turn(c[1],c[0],n)))
    return c
def cut(p):  # keep the part inside the map
    l=LineString(p);q=max(parts(l.intersection(shapely.box(EDGE,-12000,21000,TOP))),key=lambda q:q.length)
    c=[l.project(Point(q.coords[k])) for k in(0,-1)]
    return shapely.ops.substring(l,min(c),max(c))
def smooth(l):
    # round the corners of the drawn line, so rails and trains bend instead of turning at a point
    c=[l.coords[0]]
    for p in l.coords[1:]:
        if math.dist(p,c[-1])>.5: c.append(p)
    o=[c[0]]
    for a,b,d in zip(c,c[1:],c[2:]):
        u,v=math.dist(a,b),math.dist(b,d);t=min(u,v,70)*.5
        turn=abs((math.atan2(d[1]-b[1],d[0]-b[0])-math.atan2(b[1]-a[1],b[0]-a[0])+math.pi)%(2*math.pi)-math.pi)
        if turn<.002: o.append(b);continue
        p=(b[0]+(a[0]-b[0])*t/u,b[1]+(a[1]-b[1])*t/u);q=(b[0]+(d[0]-b[0])*t/v,b[1]+(d[1]-b[1])*t/v)
        n=max(2,min(8,math.ceil(turn/.012)))
        for k in range(n+1):
            w=k/n;o.append(tuple((1-w)**2*p[i]+2*w*(1-w)*b[i]+w*w*q[i] for i in(0,1)))
    o.append(c[-1]);return LineString(o).simplify(.02)
# a train cannot turn back on itself at a switch, so search over pieces of track that follow on smoothly
LG=nx.DiGraph();bend=lambda p,q,r:abs((math.atan2(r[1]-q[1],r[0]-q[0])-math.atan2(q[1]-p[1],q[0]-p[0])+math.pi)%(2*math.pi)-math.pi)
for a,b in G.edges:
    for c in G.successors(b):
        if c!=a and bend(a,b,c)<.5: LG.add_edge((a,b),(b,c),w=G[b][c]['w'])
def ride(a,b):
    LG.add_edges_from([('from',(a,c),dict(w=0)) for c in G.successors(a)]+[((c,b),'to',dict(w=0)) for c in G.predecessors(b)])
    p=nx.shortest_path(LG,'from','to',weight='w')[1:-1];LG.remove_nodes_from(['from','to']);return [e[0] for e in p]+[b]
paths={}
for nm,x in(('5',20274),('6',20283.4)):
    e=platform_track(x)
    paths['east'+nm]=smooth(cut(ride(WEST_E,e[-1])));paths['west'+nm]=smooth(cut(ride(e[-1],WEST_W)))
print({k:round(v.length) for k,v in paths.items()})
run=paths['east6'].simplify(.3)  # both tracks run side by side, so one is enough to find what is near
widen=lambda d:shapely.union_all([p.simplify(.05).buffer(d,quad_segs=4) for p in paths.values()])
# ---- stations and platforms
st=[];plat=[(x,g) for x,g in infra if x['class']=='platform' and g.geom_type=='Polygon' and 'railway' in str(x['source_tags'])]
for n in STATIONS:
    p=next(g for x,g in infra if x['class']=='railway_station' and name(x)==n)
    if n=='Tanah Abang': p=Point(20279,6130)
    P=[R1(g.exterior.coords) for x,g in plat if g.distance(p)<(250 if n=='Tanah Abang' else 120)]
    st.append(dict(name=n,at=R1([(p.x,p.y)])[0],platforms=P))
# ---- everything else that is close to the line
near5=widen(45);shapely.prepare(near5);hub=shapely.union_all([Point(s['at']).buffer(420 if s['name'] in('Cisauk','Palmerah') else 170) for s in st]);zone=near5.union(hub);shapely.prepare(zone);shapely.prepare(hub)
side=[];hub_=hub.buffer(250);run_=widen(.8);shapely.prepare(run)
rail=[(s,g) for s,g in rail if g.distance(run)<60]
for s,g in rail:
    for q in parts(g.intersection(hub_).difference(run_)): 
        if q.length>12: side.append(R1(smooth(q).coords))
def spans(flags,what):
    o=[]
    for f in flags or []:
        if what in f['values']: o.append(f['between'] or [0,1])
    return o
bridges=[]
for s,g in rail:
    for a,b in spans(s['rail_flags'],'is_bridge'):
        q=shapely.ops.substring(g,a*g.length,b*g.length)
        if q.length>2 and q.distance(run)<7: bridges.append(R1(q.simplify(.1).coords))
roads=[];foot=[]
W=json.load(open(OUT+'widths.json'))
rd=seg.filter(pc.equal(seg['subtype'],'road'));rg=shapely.from_wkb(rd['geometry'].to_numpy(zero_copy_only=False));hit=np.nonzero(shapely.intersects(zone,xy(rg)))[0]
for s,g0 in zip(rd.take(hit).to_pylist(),rg[hit]):
    g=xy(g0);cl=s['class']
    B=[shapely.ops.substring(g,a*g.length,b_*g.length) for a,b_ in spans(s['road_flags'],'is_bridge')];T=[shapely.ops.substring(g,a*g.length,b_*g.length) for a,b_ in spans(s['road_flags'],'is_tunnel')]
    one=any(r['access_type']=='denied' and (r['when'] or {}).get('heading') and not (r['when'] or {}).get('mode') for r in s['access_restrictions'] or [])
    if cl in('footway','steps','pedestrian'):
        if B and g.intersects(hub): foot.append(dict(kind=cl,points=R1(g.coords)))
        continue
    if cl in('path','track','cycleway','unknown','bridleway',None): continue
    w=W.get('%.6f,%.6f,%.6f,%.6f'%(*g0.coords[0][:2],*g0.coords[-1][:2]))
    keep=g if any(q.distance(run)<4 for q in B) else g.intersection(zone)
    over=shapely.union_all(B) if B else LineString();under=shapely.union_all(T) if T else LineString()
    for q in parts(keep):
        if q.length>2: roads.append(dict(kind=cl,name=name(s),one=one,width=w,points=R1(q.simplify(.15).coords),bridge=[R1(z.coords) for z in parts(q.intersection(over.buffer(.2)) if B else LineString()) if z.length>1],tunnel=[R1(z.coords) for z in parts(q.intersection(under.buffer(.2)) if T else LineString()) if z.length>1]))
water=[];wet=run.buffer(200,quad_segs=4)
for s in pq.read_table(D+'/c_water.parquet').to_pylist():
    g=xy(shapely.from_wkb(s['geometry']))
    if g.distance(run)>200: continue
    g=shapely.make_valid(g).intersection(wet)
    for q in parts(g): water.append(dict(kind=s['subtype'],name=name(s),line=R1(q.simplify(.5).coords)))
    for q in parts(g,'Polygon'): water.append(dict(kind=s['subtype'],name=name(s),area=R1(q.simplify(.7).exterior.coords)))
# parking, bus stops and pylons near the stations
spots=[]
for x,g in infra:
    if x['class'] not in('parking','motorcycle_parking','bus_stop','power_tower') or g.distance(run)>450 or min(g.distance(Point(s['at'])) for s in st)>420: continue
    if g.geom_type=='Polygon': spots.append(dict(kind=x['class'],name=name(x),area=R1(g.simplify(.5).exterior.coords)))
    elif g.geom_type=='Point': spots.append(dict(kind=x['class'],name=name(x),at=R1([(g.x,g.y)])[0]))
json.dump(dict(spots=spots,attribution='© OpenStreetMap contributors, ODbL, via Overture Maps 2026-12-16.0',paths={k:R1(v.coords) for k,v in paths.items()},stations=st,sidings=side,bridges=bridges,footbridges=foot,roads=roads,water=water),open(OUT+'rail.json','w',encoding='utf-8',newline='\n'),ensure_ascii=False,separators=(',',':'))
t=pq.read_table(D+'/c_building.parquet',columns=['height','num_floors','names','class','bbox','geometry']);g=xy(shapely.from_wkb(t['geometry'].to_numpy(zero_copy_only=False)))
t=t.filter(pa.array(shapely.intersects(zone,g)));pq.write_table(t,OUT+'rail_buildings.parquet',compression='zstd')
print('sidings',len(side),'bridges',[round(LineString(b).length) for b in bridges],'roads',len(roads),'crossing',sum(LineString(r['points']).intersects(run) for r in roads),'foot',len(foot),'water',len(water),'buildings',t.num_rows)
