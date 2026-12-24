"""Writes data/gading_serpong.json: the rivers, streams, lakes and rows of trees inside the Gading Serpong and Alam Sutera areas, in route.json metres.
usage: gading_serpong_data.py FOLDER   (with water and land .parquet from Overture Maps, see dl.py)"""
import sys,json,math
import pyarrow.parquet as pq,shapely
from shapely.geometry import LineString,Point
from common import HERE,O,K,CX,R
AREA=shapely.union_all([shapely.Polygon(a['outline']) for a in R['areas'] if a['id'] in('gading','alsut')])
WATER=AREA.buffer(60).union(shapely.box(-250,850,2050,1950))  # the river goes on past the bridges of the commute
def geo(f,cols):
    T=pq.read_table(f'{sys.argv[1]}/{f}.parquet',columns=cols+['geometry']);g=shapely.transform(shapely.from_wkb(T['geometry'].to_numpy(zero_copy_only=False)),lambda q:(q-O)*[K*CX,K]);m=shapely.intersects(WATER,g);return list(zip(T.filter(m).to_pylist(),g[m]))
parts=lambda g,t:[q for q in getattr(g,'geoms',[g]) if q.geom_type==t]
W=geo('water',['subtype','class','names']);o=dict(water=[[round(v,1) for v in p] for p in WATER.exterior.coords],rivers=[],lakes=[],tree_rows=[])
P=shapely.union_all([g for s,g in W if g.geom_type in('Polygon','MultiPolygon') and s['subtype'] in('river','stream','canal')])
for s,g in W:
    n=(s['names'] or {}).get('primary')
    if g.geom_type in('Polygon','MultiPolygon') and s['subtype'] not in('river','stream','canal') and s['class']!='swimming_pool':
        for q in parts(g,'Polygon'):
            if q.area>250 and q.intersection(WATER).area>.5*q.area: q=q.simplify(1.2);o['lakes'].append(dict(name=n,outline=[[round(x,1),round(y,1)] for x,y in q.exterior.coords],holes=[[[round(x,1),round(y,1)] for x,y in h.coords] for h in q.interiors if shapely.Polygon(h).area>60]))
    if g.geom_type!='LineString' or s['subtype'] not in('river','stream','canal'): continue
    for l in parts(g.intersection(WATER),'LineString'):
        if l.length<15: continue
        c=list(l.simplify(1.5).segmentize(20).coords);piece=[]
        for a,b in zip(c,c[1:]):
            m=((a[0]+b[0])/2,(a[1]+b[1])/2);L=math.dist(a,b);w=8 if s['subtype']=='river' else 3
            if L<.1: continue
            if P.intersects(Point(m)):  # as wide as the drawn river, and in the middle of it
                nx,ny=-(b[1]-a[1])/L,(b[0]-a[0])/L
                h=[q for q in parts(LineString([(m[0]-nx*90,m[1]-ny*90),(m[0]+nx*90,m[1]+ny*90)]).intersection(P),'LineString') if q.distance(Point(m))<1]
                if h: q=h[0];w=min(q.length,110,2.3*max(P.boundary.distance(q.interpolate(.5,normalized=True)),2));k=q.interpolate(.5,normalized=True);dx,dy=k.x-m[0],k.y-m[1];a,b=(a[0]+dx,a[1]+dy),(b[0]+dx,b[1]+dy)
            piece.append([round(v,1) for v in (*a,*b,w)])
        o['rivers'].append(dict(name=n,pieces=piece))
for s,g in geo('land',['class']):
    if s['class']=='tree_row' and g.geom_type=='LineString' and AREA.intersects(g): o['tree_rows'].append([[round(x,1),round(y,1)] for x,y in g.coords])
json.dump(o,open(HERE+'/../data/gading_serpong.json','w',encoding='utf-8',newline='\n'),ensure_ascii=False,separators=(',',':'))
print('lakes',len(o['lakes']),'rivers',[(r['name'],len(r['pieces']),max(p[4] for p in r['pieces'])) for r in o['rivers']],'tree rows',len(o['tree_rows']))
