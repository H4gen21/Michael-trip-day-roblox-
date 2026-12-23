import json,pyproj,shapely,math,subprocess,os
from concurrent.futures import ThreadPoolExecutor
from common import O,CX as cx,lines,areas
T=pyproj.Transformer.from_crs(4326,32748,always_xy=True)
to=lambda q:[T.transform(O[0]+x/(111320*cx),O[1]+y/111320) for x,y in q.coords]
c=shapely.unary_union([shapely.LineString(to(l)).buffer(150) for l in lines()]+[shapely.Polygon(to(a.exterior)) for a in areas()])
M=json.load(open('/tmp/ob/2f_EPSG_32748_2023_06_30.json'));need=[]
for ts in M['tilesets']:
    for s in ts['sources']:
        a=s['affineTransform'];d=s['dimensions'];x,y=a['translateX'],a['translateY']
        if c.intersects(shapely.box(x,y-d['height']*.5,x+d['width']*.5,y)):need.append(M['uriPrefix'].replace('gs://','https://storage.googleapis.com/')+s['uris'][0])
need=sorted(set(need));print(need)
def g(u):
    o='/tmp/ob/'+os.path.basename(u)
    if os.path.exists(o): return o,os.path.getsize(o)
    subprocess.run(['curl','-sf','-m','100','-o',o,u]);return o,os.path.getsize(o) if os.path.exists(o) else None
with ThreadPoolExecutor(6) as x:print(list(x.map(g,need)))
json.dump([os.path.basename(u) for u in need],open('/tmp/ob/tiles.json','w'))
