"""Writes data/power.json: the high-voltage lines near the rides, in route.json metres. Each line is the list of its towers.
usage: power.py FOLDER   (with infrastructure .parquet, see dl.py)"""
import sys,json
import pyarrow.parquet as pq,shapely
from common import HERE,O,K,CX,lines
ride=shapely.union_all(lines());T=pq.read_table(sys.argv[1]+'/infrastructure.parquet',columns=['class','geometry'])
G=shapely.transform(shapely.from_wkb(T['geometry'].to_numpy(zero_copy_only=False)),lambda q:(q-O)*[K*CX,K]);C=T['class'].to_pylist()
near=ride.buffer(330);shapely.prepare(near);o=[];seen=set()
for c,g in zip(C,G):
    if c!='power_line' or not near.intersects(g): continue
    run=[]
    for p in [tuple(round(float(v),1) for v in q) for q in g.coords]+[None]:
        if p and near.contains(shapely.Point(p)): run.append(p);continue
        if run: o.append(run)
        run=[]
# two lines on the same towers are drawn once
keep=[]
for r in sorted(o,key=len,reverse=True):
    if len(r)>1 and not all(any(shapely.Point(p).distance(shapely.Point(q))<12 for k in keep for q in k) for p in r): keep.append(r)
json.dump(keep,open(HERE+'/../data/power.json','w',newline='\n'),separators=(',',':'));print(len(keep),'lines',sum(map(len,keep)),'towers',keep)
