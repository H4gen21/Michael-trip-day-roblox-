"""Writes data/widths.json: the real width in metres of each road near the route, from Overture Maps (width_rules).
usage: widths.py SEGMENT_PARQUET   (a segment download that includes the width_rules column)"""
import sys,os,json,math
import pyarrow.parquet as pq,shapely
HERE=os.path.dirname(os.path.abspath(__file__));R=json.load(open(HERE+'/../../route.json',encoding='utf-8'))
O=R['origin_lonlat'];CX=math.cos(math.radians(6.22));K=111320
line=shapely.union_all([shapely.LineString(d['points']) for s in R['sections'] for k in('roads','oncoming') for d in s[k] if len(d['points'])>1]+[shapely.LineString(d['points']) for c in R['shortcuts'] for d in c['roads'] if len(d['points'])>1])
T=pq.read_table(sys.argv[1],columns=['geometry','width_rules']);W=T['width_rules'].to_pylist()
G=shapely.from_wkb(T['geometry'].to_numpy(zero_copy_only=False));M=shapely.transform(G,lambda q:(q-O)*[K*CX,K])
area=line.buffer(300);shapely.prepare(area);o={}
for g,m,w in zip(G,M,W):
    if w and area.intersects(m): c=g.coords;o['%.6f,%.6f,%.6f,%.6f'%(*c[0][:2],*c[-1][:2])]=round(w[0]['value'],1)
json.dump(o,open(HERE+'/../data/widths.json','w',newline='\n'),separators=(',',':'));print(len(o))
