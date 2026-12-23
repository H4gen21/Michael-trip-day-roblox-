"""Writes data/widths.json: the real width in metres of each road near the route, from Overture Maps (width_rules).
usage: widths.py SEGMENT_PARQUET   (a segment download that includes the width_rules column)"""
import sys,os,json,math
import pyarrow.parquet as pq,shapely
from common import HERE,O,K,CX,lines,areas
line=shapely.union_all(lines())
T=pq.read_table(sys.argv[1],columns=['geometry','width_rules']);W=T['width_rules'].to_pylist()
G=shapely.from_wkb(T['geometry'].to_numpy(zero_copy_only=False));M=shapely.transform(G,lambda q:(q-O)*[K*CX,K])
area=line.buffer(420).union(shapely.union_all(areas()));shapely.prepare(area);o={}
for g,m,w in zip(G,M,W):
    if w and area.intersects(m): c=g.coords;o['%.6f,%.6f,%.6f,%.6f'%(*c[0][:2],*c[-1][:2])]=round(w[0]['value'],1)
json.dump(o,open(HERE+'/../data/widths.json','w',newline='\n'),separators=(',',':'));print(len(o))
