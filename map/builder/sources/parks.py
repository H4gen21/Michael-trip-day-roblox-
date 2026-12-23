"""Writes data/parks.json: parks, sports fields and open land inside the neighbourhoods that are built whole, in route.json metres.
usage: parks.py FOLDER   (with land_use, land and infrastructure .parquet, see dl.py)"""
import sys,json
import pyarrow.parquet as pq,shapely
from common import HERE,O,K,CX,areas
D=sys.argv[1];AREA=shapely.union_all([a.buffer(90) for a in areas()]);o=[];masts=[]
KIND={'park':'park','recreation_ground':'park','garden':'park','pitch':'pitch','greenfield':'field','forest':'wood','wood':'wood','grass':'field','cemetery':'field','university':'campus',
 'golf_course':'golf','driving_range':'fairway','fairway':'fairway','green':'putting','tee':'putting','bunker':'sand','farmland':'field','plant_nursery':'field'}
def load(f,cols):
    T=pq.read_table(f'{D}/{f}.parquet',columns=cols+['geometry']);return T.to_pylist(),shapely.transform(shapely.from_wkb(T['geometry'].to_numpy(zero_copy_only=False)),lambda q:(q-O)*[K*CX,K])
for f in('land_use','land'):
    for r,g in zip(*load(f,['class','names'])):
        if r['class'] not in KIND or not AREA.intersects(g) or r['class']=='university' and not any(a.contains(g.centroid) for a in areas()): continue
        for p in getattr(g,'geoms',[g]):
            if p.geom_type=='Polygon' and p.area>60: o.append({'kind':KIND[r['class']],'name':(r['names'] or {}).get('primary'),'outline':[[round(float(v),1) for v in c] for c in p.simplify(.4).exterior.coords]})
# the football field of Kopkamtib: the open data has its name but only a small court; it fills the open block between the streets there
o=[q for q in o if not(q['kind']=='pitch' and shapely.Polygon(q['outline']).distance(shapely.Point(11019,2109))<3)]+[{'kind':'pitch','name':'Lapangan Bola Kopkamtib','size':'full','trees':True,'outline':[[11007,2097],[11033,2097],[11033,2138],[11005,2138]]}]
for r,g in zip(*load('infrastructure',['class','names','height'])):
    if r['class']=='communication_tower' and AREA.intersects(g): c=g.centroid;masts.append([round(c.x,1),round(c.y,1),r['height'] or 60])
json.dump({'greens':o,'masts':masts},open(HERE+'/../data/parks.json','w',encoding='utf-8',newline='\n'),ensure_ascii=False,separators=(',',':'));print(len(o),'greens',masts)
