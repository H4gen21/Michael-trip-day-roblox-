"""Writes data/extras.json: rivers, ponds, footbridges, zebra crossings and toll roads that pass over the route, in route.json metres.
usage: extras.py FOLDER   (with water, segment and infrastructure .parquet from Overture Maps)"""
import sys,os,json,math
import pyarrow.parquet as pq,shapely,shapely.ops
from shapely.geometry import LineString,Point
HERE=os.path.dirname(os.path.abspath(__file__));R=json.load(open(HERE+'/../../route.json',encoding='utf-8'))
O=R['origin_lonlat'];CX=math.cos(math.radians(6.22));K=111320
rl=shapely.union_all([LineString(d['points']) for s in R['sections'] for k in('roads','oncoming') for d in s[k] if len(d['points'])>1])
def geo(f,cols):
    T=pq.read_table(f'{sys.argv[1]}/{f}.parquet',columns=cols+['geometry']);return zip(T.to_pylist(),shapely.transform(shapely.from_wkb(T['geometry'].to_numpy(zero_copy_only=False)),lambda q:(q-O)*[K*CX,K]))
near=rl.buffer(260);shapely.prepare(near);o=dict(rivers=[],ponds=[],footbridges=[],overpasses=[])
C=lambda g:[[round(x,1),round(y,1)] for x,y in g.coords]
parts=lambda g,t:[q for q in getattr(g,'geoms',[g]) if q.geom_type==t]
W=[(s,g) for s,g in geo('water',['subtype','class','names']) if g.intersects(near)]
polys=[g for s,g in W if g.geom_type in('Polygon','MultiPolygon') and s['subtype'] in('river','stream','canal')];P=shapely.union_all(polys) if polys else None
for s,g in W:
    n=(s['names'] or {}).get('primary')
    if s['subtype']=='pond' and g.geom_type=='Polygon' and g.distance(rl)<80: o['ponds'].append([[round(x,1),round(y,1)] for x,y in g.simplify(1).exterior.coords])
    if g.geom_type!='LineString' or s['subtype'] not in('river','stream','canal'): continue
    for l in parts(g.intersection(near),'LineString'):
        if l.length<15 or l.distance(rl)>80: continue
        l=l.simplify(1.5).segmentize(20);c=list(l.coords);piece=[]
        for a,b in zip(c,c[1:]):
            m=((a[0]+b[0])/2,(a[1]+b[1])/2);L=math.dist(a,b);w=8 if s['subtype']=='river' else 3
            if L<.1: continue
            if P is not None and P.intersects(Point(m)):
                nx,ny=-(b[1]-a[1])/L,(b[0]-a[0])/L
                h=[q for q in parts(LineString([(m[0]-nx*90,m[1]-ny*90),(m[0]+nx*90,m[1]+ny*90)]).intersection(P),'LineString') if q.distance(Point(m))<1]
                if h: q=h[0];w=min(q.length,110,2.3*max(P.boundary.distance(q.interpolate(.5,normalized=True)),2));k=q.interpolate(.5,normalized=True);dx,dy=k.x-m[0],k.y-m[1];a,b=(a[0]+dx,a[1]+dy),(b[0]+dx,b[1]+dy)
            piece.append([round(v,1) for v in (*a,*b,w)])
        o['rivers'].append(dict(name=n,pieces=piece))
for s,g in geo('segment',['class','names','road_flags']):
    if 'is_bridge' not in str(s['road_flags']): continue
    if s['class'] in('footway','pedestrian','steps') and g.intersects(rl): o['footbridges'].append(C(g))
    if s['class']=='motorway' and g.intersects(rl):
        for l in parts(g.intersection(rl.buffer(140)),'LineString'):
            if l.intersects(rl): o['overpasses'].append(dict(name=(s['names'] or {}).get('primary'),points=C(l.simplify(.5))))
# underpasses that the ride goes through: the covered part only, the builder adds the ramps
o['underpasses']=[]
for s,g in geo('segment',['names','level_rules']):
    for r in s['level_rules'] or []:
        if r['value']<0 and r['between'] and g.distance(rl)<1:
            l=shapely.ops.substring(g,*r['between'],normalized=True)
            if l.intersection(rl.buffer(1)).length>.8*l.length: o['underpasses'].append(dict(name=(s['names'] or {}).get('primary'),points=C(l)))
# zebra crossings on or beside the ride
o['crossings']=[[round(g.x,1),round(g.y,1)] for s,g in geo('infrastructure',['class']) if s['class']=='crossing' and g.geom_type=='Point' and g.distance(rl)<2]
json.dump(o,open(HERE+'/../data/extras.json','w',newline='\n',encoding='utf-8'),ensure_ascii=False,separators=(',',':'));print({k:len(v) for k,v in o.items()},[r['name'] for r in o['rivers']])
