"""Writes data/bus.json and data/bus_buildings.parquet: the Transjakarta trip from Flavor Bliss to Stasiun Palmerah, in route.json metres.
usage: bus_data.py FOLDER GTFS HEIGHTS
FOLDER  segment, infrastructure, building, water and place .parquet from Overture Maps (dl.py, with W,S,E,N=106.63,-6.262,106.83,-6.17)
GTFS    the unpacked Transjakarta feed (copy in the Mobility Database, feed mdb-1909)
HEIGHTS Google Open Buildings 2.5D tiles for the same area, with tiles.json (see tiles.py)
Stops, headways and the course of each line come from the feed. The course is then matched to the roads in the map data."""
import sys,os,csv,json,math,itertools
import numpy as np,networkx as nx,pyarrow as pa,pyarrow.parquet as pq,pyarrow.compute as pc,shapely,shapely.ops
from shapely.geometry import LineString,Point
from shapely.strtree import STRtree
from common import HERE,O,K,CX
D,FEED,TILES=sys.argv[1:4];OUT=HERE+'/../data/'
xy=lambda g:shapely.transform(g,lambda q:(q-O)*[K*CX,K]);name=lambda s:(s['names'] or {}).get('primary')
read=lambda f:list(csv.DictReader(open(f'{FEED}/{f}.txt',encoding='utf-8-sig')))
R2=lambda c:[[round(x,2),round(y,2)] for x,y in c]
sub=shapely.ops.substring
# ---- the lines: id, trip in the feed, first and last metre of its course that this map shows
LINES=[('s61e','S61-R01',45,23850),('s61w','S61-R02',5950,29880),('9ep','9E-L01',13200,16730),('9ek','9E-L01',4440,7600)]
SHOWN={'s61e':('Flavor Bliss','Petamburan'),'s61w':('Petamburan','Flavor Bliss'),'9ep':('Kota Bambu Arah Selatan','St. Palmerah 1'),'9ek':('Ps. Palmerah','Kota Bambu Arah Utara')}
trips={t['trip_id']:t for t in read('trips')};want={l[1] for l in LINES};sid={trips[t]['shape_id']:t for t in want};shape={};times={}
for a in read('shapes'):
    if a['shape_id'] in sid: shape.setdefault(sid[a['shape_id']],[]).append((int(a['shape_pt_sequence']),(float(a['shape_pt_lon'])-O[0])*K*CX,(float(a['shape_pt_lat'])-O[1])*K))
places={s['stop_id']:s for s in read('stops')};sec=lambda t:sum(int(v)*k for v,k in zip(t.split(':'),(3600,60,1)))
for a in read('stop_times'):
    if a['trip_id'] in want: times.setdefault(a['trip_id'],[]).append((int(a['stop_sequence']),a['stop_id'],sec(a['arrival_time'])))
freq={a['trip_id']:a for a in read('frequencies')}
course={k:sub(LineString([p[1:] for p in sorted(shape[t])]),a,b) for k,t,a,b in LINES}
# ---- roads near the course, as a network
near=shapely.union_all([c.simplify(1).buffer(330) for c in course.values()]);shapely.prepare(near);tight=shapely.union_all([c.simplify(1).buffer(30) for c in course.values()]);shapely.prepare(tight)
T=pq.read_table(D+'/segment.parquet',columns=['subtype','class','names','road_flags','level_rules','width_rules','access_restrictions','geometry']);T=T.filter(pc.equal(T['subtype'],'road'));G=xy(shapely.from_wkb(T['geometry'].to_numpy(zero_copy_only=False)));ix=np.nonzero(shapely.intersects(near,G))[0]
CARS={'motorway','trunk','primary','secondary','tertiary','unclassified','residential','service','living_street'};S=[];FOOT=[]
for s,g in zip(T.take(ix).to_pylist(),G[ix]):
    if s['class'] in('footway','steps','pedestrian') and any('is_bridge' in f['values'] for f in s['road_flags'] or []): FOOT.append(LineString(R2(g.coords)))
    if s['class'] not in CARS: continue
    ahead=back=False
    for r in s['access_restrictions'] or []:
        w=r['when'] or {}
        if r['access_type']=='denied' and w.get('heading') and not w.get('mode'): ahead|=w['heading']=='backward';back|=w['heading']=='forward'
    c=[tuple(p) for p in R2(g.coords)];c=[p for i,p in enumerate(c) if i==0 or p!=c[i-1]]
    if len(c)<2: continue
    if back: c=c[::-1]
    flip=lambda v:[1-v[1],1-v[0]] if back else v
    lv=[(*flip(r['between'] or [0,1]),r['value']) for r in s['level_rules'] or [] if r['value']];br=[flip(f['between'] or [0,1]) for f in s['road_flags'] or [] if 'is_bridge' in f['values']]
    S.append(dict(kind=s['class'],name=name(s),one=ahead or back,link=any('is_link' in f['values'] for f in s['road_flags'] or []),width=s['width_rules'][0]['value'] if s['width_rules'] else None,line=LineString(c),level=lv,bridge=br))
N=nx.MultiDiGraph();E=[];own=[];tree=None
def network():
    global tree
    N.clear();E.clear();own.clear()
    for i,s in enumerate(S):
        c=list(s['line'].coords);m=s['line'].centroid
        # the feed's line runs a few metres beside the road, so keep it off the lay-bys in Alam Sutera and the inner toll road at Slipi
        if s['kind']=='service' and m.x<4300 or s['kind']=='motorway' and m.x>18600 and m.y<5600: continue
        for w in ([c] if s['one'] else [c,c[::-1]]):
            for a,b in zip(w,w[1:]): N.add_edge(a,b,w=math.dist(a,b)*(1.6 if s['kind']=='service' else 1),k=len(E));E.append(LineString([a,b]));own.append(i)
    tree=STRtree(E)
def match(sh,step=25,R=30):
    """The most likely chain of road pieces under a course (Viterbi over the pieces near each point)."""
    P=[];C=[]
    for d in np.arange(0,sh.length+1,step):
        p=sh.interpolate(d);a,b=sh.interpolate(max(0,d-4)),sh.interpolate(min(sh.length,d+4));n=a.distance(b) or 1;u=((b.x-a.x)/n,(b.y-a.y)/n);c=[]
        for k in tree.query(p.buffer(R),predicate='intersects'):
            (x,y),(X,Y)=E[k].coords
            if ((X-x)*u[0]+(Y-y)*u[1])/E[k].length>-.2: c.append((k,E[k].project(p),E[k].distance(p)))
        if c: P.append(d);C.append(sorted(c,key=lambda t:t[2])[:12])
    cost=[c[2]**2/60 for c in C[0]];steps=[]
    for i in range(1,len(C)):
        new=[1e9]*len(C[i]);src=[0]*len(C[i]);gap=P[i]-P[i-1]
        for j,(k,o,_) in enumerate(C[i-1]):
            if cost[j]>=1e8: continue
            far=nx.single_source_dijkstra_path_length(N,E[k].coords[-1],cutoff=gap*3+80,weight='w')
            for m,(q,p,e) in enumerate(C[i]):
                r=p-o if q==k and p>=o-3 else E[k].length-o+far.get(E[q].coords[0],1e9)+p;v=cost[j]+abs(r-gap)/4+e*e/60
                if v<new[m]: new[m]=v;src[m]=j
        assert min(new)<1e8,('no way on at',P[i],C[i][0]);cost=new;steps.append(src)
    j=int(np.argmin(cost));o=[j]
    for b in steps[::-1]: j=b[j];o.append(j)
    o=o[::-1];ks=[C[0][o[0]][0]]
    for i in range(1,len(C)):
        q=C[i][o[i]][0]
        if q==ks[-1]: continue
        p=nx.shortest_path(N,E[ks[-1]].coords[-1],E[q].coords[0],weight='w');ks+=[min(N[a][b].values(),key=lambda e:e['w'])['k'] for a,b in zip(p,p[1:])]+[q]
    return ks
chain=lambda ks:[E[ks[0]].coords[0]]+[E[q].coords[1] for q in ks]
network();M9=match(course['9ep']);c9=chain(M9)
# S61 comes down from the toll road just before the Kota Bambu stop. The map data has no link there, so add one
def put_vertex(line_of,p):
    l=line_of['line'];c=list(l.coords);d=l.project(Point(p));q=tuple(round(v,2) for v in l.interpolate(d).coords[0]);i=next(i for i in range(1,len(c)) if l.project(Point(c[i]))>=d-1e-6 or i==len(c)-1)
    if q not in c: c.insert(i,q);line_of['line']=LineString(c)
    return q
l9=LineString(c9);aim=min((l9.interpolate(d) for d in range(0,int(l9.length))),key=lambda p:abs(p.y-6122));e9=min(M9,key=lambda k:E[k].distance(aim))
toll=min((s for s in S if s['kind']=='motorway' and s['one'] and s['line'].coords[0][1]>s['line'].coords[-1][1]),key=lambda s:s['line'].distance(Point(18773,6190)));lv0=toll['line'].length
def keep_spans(s,p):  # shares of the length stay right when a point on the line itself is added
    return put_vertex(s,p)
a_=keep_spans(toll,(18773,6190));b_=keep_spans(S[own[e9]],(aim.x,aim.y))
S.append(dict(kind='trunk',name=None,one=True,link=True,width=6.5,line=LineString([a_,b_]),level=[],bridge=[]))
network();M={k:match(course[k]) for k in('s61w','9ep','9ek')};c9=chain(M['9ep'])
full=match(LineString([p for p in course['s61e'].coords if p[1]>6230 or p[0]<18500]));cE=chain(full)
tail=nx.shortest_path(N,cE[-1],b_,weight='w') if cE[-1]!=b_ else [b_]
PATH={k:chain(v) for k,v in M.items()};PATH['s61e']=cE+tail[1:]+c9[c9.index(b_)+1:c9.index(min(c9,key=lambda p:math.dist(p,course['s61e'].coords[-1])))+1]
for k,c in PATH.items():
    l=LineString(c);print(k,round(l.length),'m, feed',round(course[k].length),'m, furthest apart',round(max(course[k].distance(Point(p)) for p in l.segmentize(20).coords),1))
    assert all(N.has_edge(a,b) for a,b in zip(c,c[1:])),k
ALL=shapely.union_all([LineString(c) for c in PATH.values()]);shapely.prepare(ALL)
# ---- stops
infra=pq.read_table(D+'/infrastructure.parquet',columns=['class','names','source_tags','geometry']);ig=xy(shapely.from_wkb(infra['geometry'].to_numpy(zero_copy_only=False)));k_=np.nonzero(shapely.dwithin(ig,ALL,80))[0];infra=[(x,g) for x,g in zip(infra.take(k_).to_pylist(),ig[k_])]
tags=lambda x:dict(x['source_tags'] or [])
lines=[]
for k,t,_,_ in LINES:
    l=LineString(PATH[k]);a,b=SHOWN[k];o=[];on=False;t0=sorted(times[t])[0][2];used=0
    for _,i,at in sorted(times[t]):
        s=places[i];p=Point((float(s['stop_lon'])-O[0])*K*CX,(float(s['stop_lat'])-O[1])*K);on|=s['stop_name']==a and l.distance(p)<40
        if not on: continue
        d=used+sub(l,used,l.length).project(p);used=d
        t_=[tags(x) for x,g in infra if x['class']=='bus_stop' and g.distance(p)<18];hall=i[0]=='G' and s['stop_name']!='Ps. Palmerah'
        o.append(dict(name=s['stop_name'],id=i,at=R2([(p.x,p.y)])[0],d=round(d,1),feed=at-t0,hall=hall,shelter=any(v.get('shelter')=='yes' for v in t_)))
        if s['stop_name']==b and len(o)>1: break
    assert o[-1]['name']==b,k
    lines.append(dict(id=k,route=trips[t]['route_id'],to=trips[t]['trip_headsign'] or '',headway=int(freq[t]['headway_secs']),first=freq[t]['start_time'],last=freq[t]['end_time'],stops=o,path=R2(PATH[k])));print(k,[(s['name'],s['d'],s['shelter'],s['hall']) for s in o])
# ---- which roads to draw: everything close by, and whatever crosses on a bridge until it is well back on the ground
REACH={'motorway':75,'trunk':75,'primary':75,'secondary':75,'tertiary':65,'unclassified':50,'residential':50,'living_street':38,'service':42}
keepers={k:ALL.buffer(r) for k,r in REACH.items()};[shapely.prepare(v) for v in keepers.values()]
RANK=['motorway','trunk','primary','secondary','tertiary','unclassified','residential','living_street','service'];adj={}
for i,s in enumerate(S):
    c=s['line'].coords
    for j,(a,b) in enumerate(zip(c,c[1:])): adj.setdefault(a,[]).append((b,i,j));adj.setdefault(b,[]).append((a,i,j))
take=set();on=[set(zip(c,c[1:])) for c in PATH.values()];on=set().union(*on);cross=[]
for i,s in enumerate(S):
    c=s['line'].coords
    for j,e in enumerate(zip(c,c[1:])):
        l=LineString(e)
        if e in on or e[::-1] in on or keepers[s['kind']].contains(l) or l.length>60 and keepers[s['kind']].intersection(l).length>40: take.add((i,j))
        if (s['bridge'] or s['level']) and e not in on and l.crosses(ALL): cross.append((i,j))
for i,j in cross:
    c=S[i]['line'].coords;rank=RANK.index(S[i]['kind']);take.add((i,j));todo=[(c[j],0,c[j+1]),(c[j+1],0,c[j])];done={}
    while todo:
        p,run,was=todo.pop()
        if run>210 or done.get(p,1e9)<=run: continue
        done[p]=run
        for q,m,n in adj[p]:
            if q!=was and RANK.index(S[m]['kind'])<=max(rank,5): take.add((m,n));todo.append((q,run+math.dist(p,q),p))
roads=[]
for i,s in enumerate(S):
    c=list(s['line'].coords);js=sorted(j for ii,j in take if ii==i);L=s['line'].length;at=[0]
    for a,b in zip(c,c[1:]): at.append(at[-1]+math.dist(a,b))
    for _,g in itertools.groupby(enumerate(js),key=lambda t:t[1]-t[0]):
        g=[j for _,j in g];p=c[g[0]:g[-1]+2];lo,hi=at[g[0]],at[g[-1]+1];cut=lambda a,b:[round(max(a*L,lo)-lo,1),round(min(b*L,hi)-lo,1)]
        r=dict(kind=s['kind'],points=R2(p))
        if s['name']: r['name']=s['name']
        if s['one']: r['one']=1
        if s['link']: r['link']=1
        if s['width']: r['width']=round(s['width'],1)
        lv=[cut(a,b)+[v] for a,b,v in s['level'] if min(b*L,hi)-max(a*L,lo)>.5]
        if lv: r['level']=lv
        roads.append(r)
foot=[]
for f in FOOT:
    if f.length>12 and f.crosses(ALL): foot.append(R2(f.coords))
spots=dict(booths=[R2([(g.x,g.y)])[0] for x,g in infra if x['class']=='toll_booth'],lights=[R2([(g.x,g.y)])[0] for x,g in infra if x['class']=='traffic_signals'],pylons=[R2([(g.x,g.y)])[0] for x,g in infra if x['class']=='power_tower'])
water=[]
W=pq.read_table(D+'/water.parquet',columns=['subtype','names','geometry']);wg=xy(shapely.from_wkb(W['geometry'].to_numpy(zero_copy_only=False)));wet=ALL.buffer(120,quad_segs=3)
for i in np.nonzero(shapely.crosses(wg,ALL))[0]:
    w=W.slice(int(i),1).to_pylist()[0]
    if wg[i].geom_type=='LineString' and w['subtype'] in('river','canal','stream'):
        q=wg[i].intersection(wet);water+=[dict(kind=w['subtype'],name=name(w),points=R2(l.simplify(1).coords)) for l in getattr(q,'geoms',[q]) if l.geom_type=='LineString' and l.length>20]
R=dict(attribution='© OpenStreetMap contributors, ODbL, via Overture Maps 2026-12-16.0. Lines, stops and headways: Transjakarta GTFS feed',lines=lines,roads=roads,footbridges=foot,water=water,spots=spots)
json.dump(R,open(OUT+'bus.json','w',encoding='utf-8',newline='\n'),ensure_ascii=False,separators=(',',':'))
# ---- buildings, with heights measured from the satellite tiles
B=pq.read_table(D+'/building.parquet',columns=['height','num_floors','names','class','geometry']);raw=shapely.from_wkb(B['geometry'].to_numpy(zero_copy_only=False));g=xy(raw);d=np.full(len(g),1e9);i=np.nonzero(shapely.dwithin(g,ALL,170))[0];d[i]=shapely.distance(g[i],ALL);ar=shapely.area(g)
cx=shapely.get_x(shapely.centroid(g));toll=(cx>4350)&(cx<18300)
keep=np.nonzero((ar>45)&((d<np.where(toll,40,60))|(ar>800)&(d<np.where(toll,95,165))|(ar>250)&(d<75)))[0];B=B.take(keep);raw=raw[keep];g=g[keep]
P=pq.read_table(D+'/place.parquet',columns=['names','basic_category','confidence','geometry']);P=P.filter(pc.greater(P['confidence'],.9)).to_pylist();pt=xy(shapely.from_wkb([p['geometry'] for p in P]));tr=STRtree(g)
label={}
for a,b in zip(*tr.query(pt,predicate='intersects')):
    if any(w in (P[a]['basic_category'] or '') for w in('hospital','mall','college','university','museum')) and P[a]['confidence']>label.get(b,(0,))[0] and shapely.area(g[b])>500: label[b]=(P[a]['confidence'],P[a]['names']['primary'])
import pyproj,rasterio
from rasterio.features import geometry_mask
from rasterio.windows import from_bounds
tf=pyproj.Transformer.from_crs(4326,32748,always_xy=True);u=shapely.transform(raw,lambda q:np.column_stack(tf.transform(q[:,0],q[:,1])));H=[None]*len(u)
for f in json.load(open(TILES+'/tiles.json')):
    with rasterio.open(TILES+'/'+f) as r:
        b=r.bounds
        for i in sorted((i for i in range(len(u)) if H[i] is None and b.left<u[i].centroid.x<b.right and b.bottom<u[i].centroid.y<b.top),key=lambda i:(-u[i].centroid.y//256,u[i].centroid.x)):
            x0,y0,x1,y1=u[i].bounds;w=from_bounds(x0-.5,y0-.5,x1+.5,y1+.5,r.transform).round_offsets().round_lengths(op='ceil');h=r.read(2,window=w)
            if not h.size: continue
            m=geometry_mask([u[i]],h.shape,r.window_transform(w),invert=True)&(h>0)
            if m.sum()>=8: H[i]=round(float(np.percentile(h[m],75)),1)
t=B.drop(['geometry','names']).append_column('name',pa.array([name(b) for b in B.to_pylist()],pa.string())).append_column('place',pa.array([label.get(i,(0,None))[1] for i in range(len(g))],pa.string())).append_column('measured_height',pa.array(H,pa.float64())).append_column('geometry',pa.array([shapely.to_wkb(shapely.set_precision(q,.01)) for q in g],pa.binary()))
pq.write_table(t,OUT+'bus_buildings.parquet',compression='zstd');print('roads',len(roads),'footbridges',len(foot),'spots',{k:len(v) for k,v in spots.items()},'buildings',t.num_rows,'measured',sum(h is not None for h in H),{i:v[1] for i,v in label.items()})
