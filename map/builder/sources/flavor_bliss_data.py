"""Writes data/flavor_bliss.json: the outlines of the buildings of The Flavor Bliss in Alam Sutera, in route.json metres.
usage: flavor_bliss_data.py FOLDER   (with building.parquet from Overture Maps, made by dl.py)"""
import json,sys
import pyarrow.parquet as pq,shapely
from common import CX,HERE,K,O
sys.path.insert(0,HERE+'/..')
from flavor_bliss import SITE
T=pq.read_table(sys.argv[1]+'/building.parquet',columns=['id','geometry']);G=shapely.transform(shapely.from_wkb(T['geometry'].to_numpy(zero_copy_only=False)),lambda q:(q-O)*[K*CX,K]);o=[]
for g in G[shapely.intersects(SITE,G)]:
    g=max(getattr(g,'geoms',[g]),key=lambda q:q.area).simplify(.5);c=g.centroid
    if SITE.contains(c) and g.area>20: o.append([[round(x,1),round(y,1)] for x,y in g.exterior.coords][:-1])
json.dump(o,open(HERE+'/../data/flavor_bliss.json','w'),separators=(',',':'));print(len(o),'buildings')
