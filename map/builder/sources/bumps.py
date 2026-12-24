"""Writes data/bumps.json: speed bumps and rumble strips on the rides and in the areas that are built whole, as [x, y, kind] in route.json metres.
They are points in OpenStreetMap that Overture Maps leaves out, so they come from the Daylight Map Distribution, which has every point with its tags.
Reads about 10 GB from S3 and takes 10 to 20 minutes. usage: bumps.py"""
import os,json,time,collections
from concurrent.futures import ThreadPoolExecutor
import pyarrow.fs as fs,pyarrow.parquet as pq,pyarrow.compute as pc
import shapely
from common import HERE,O,K,CX,lines,areas
W,S,E,N=106.60,-6.335,106.82,-6.16;KINDS={'bump':'bump','hump':'bump','table':'bump','rumble_strip':'rumble'}
proxy=os.environ.get('HTTPS_PROXY');f=fs.S3FileSystem(anonymous=True,region='us-west-2',connect_timeout=15,request_timeout=90,**({'proxy_options':proxy} if proxy else {}))
files=[x.path for x in f.get_file_info(fs.FileSelector('daylight-openstreetmap/parquet/osm_features/release=v1.58/type=node')) if x.size]
def group(job):
    path,i=job
    for tries in range(5):
        try:
            t=pq.ParquetFile(f.open_input_file(path)).read_row_group(i,columns=['min_lon','min_lat','tags']);x,y=t['min_lon'],t['min_lat']
            near=pc.and_(pc.and_(pc.greater(x,W),pc.less(x,E)),pc.and_(pc.greater(y,S),pc.less(y,N)))
            return [(r['min_lon'],r['min_lat'],dict(r['tags']).get('traffic_calming')) for r in t.filter(near).to_pylist()]
        except OSError as e: err=e;time.sleep(2)
    raise err
jobs=[(p,i) for p in files for i in range(pq.ParquetFile(f.open_input_file(p)).num_row_groups)]
with ThreadPoolExecutor(3) as pool: found=[((x-O[0])*K*CX,(y-O[1])*K,KINDS[k]) for l in pool.map(group,jobs) for x,y,k in l if k in KINDS]
SEEN=[(-46,1068,'bump')]  # painted bars across the road behind the gate of Sektor 1D, seen on Street View
near=shapely.union_all([shapely.union_all(lines()).buffer(6)]+areas());shapely.prepare(near)
o=sorted([round(x,1),round(y,1),k] for x,y,k in found+SEEN if near.contains(shapely.Point(x,y)))
json.dump(o,open(HERE+'/../data/bumps.json','w',newline='\n'),separators=(',',':'));print(collections.Counter(k for *_,k in o))
