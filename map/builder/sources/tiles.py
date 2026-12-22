import json,pyproj,shapely,math,subprocess,os
from concurrent.futures import ThreadPoolExecutor
R=json.load(open(os.path.dirname(os.path.abspath(__file__))+'/../../route.json',encoding='utf-8'));O=R['origin_lonlat'];cx=math.cos(math.radians(6.22))
T=pyproj.Transformer.from_crs(4326,32748,always_xy=True)
L=[]
for s in R['sections']+R['shortcuts']:
    for k in('roads','oncoming'):
        for r in s.get(k,[]):L.append(shapely.LineString([T.transform(O[0]+x/(111320*cx),O[1]+y/111320) for x,y in r['points']]))
c=shapely.unary_union(L).buffer(150)
M=json.load(open('/tmp/ob/2f_EPSG_32748_2023_06_30.json'));need=[]
for ts in M['tilesets']:
    for s in ts['sources']:
        a=s['affineTransform'];d=s['dimensions'];x,y=a['translateX'],a['translateY']
        if c.intersects(shapely.box(x,y-d['height']*.5,x+d['width']*.5,y)):need.append(M['uriPrefix'].replace('gs://','https://storage.googleapis.com/')+s['uris'][0])
need=sorted(set(need));print(need)
def g(u):
    o='/tmp/ob/'+os.path.basename(u);subprocess.run(['curl','-sf','-m','100','-o',o,u]);return o,os.path.getsize(o) if os.path.exists(o) else None
with ThreadPoolExecutor(6) as x:print(list(x.map(g,need)))
json.dump([os.path.basename(u) for u in need],open('/tmp/ob/tiles.json','w'))
