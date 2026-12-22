# keeps buildings near the route and adds measured heights (Google Open Buildings 2.5D Temporal, 2023, CC BY 4.0)
import json,math,os,numpy as np,pyarrow as pa,pyarrow.parquet as pq,shapely,pyproj,rasterio,time
from rasterio.features import geometry_mask
from rasterio.windows import from_bounds
from concurrent.futures import ProcessPoolExecutor
R=json.load(open(os.path.dirname(os.path.abspath(__file__))+'/../../route.json',encoding='utf-8'));O=R['origin_lonlat'];cx=math.cos(math.radians(6.22))
L=[shapely.LineString([(O[0]+x/(111320*cx),O[1]+y/111320) for x,y in r['points']]) for s in R['sections']+R['shortcuts'] for k in('roads','oncoming') for r in s.get(k,[])]
ml=shapely.union_all(L)
t=pq.read_table('/tmp/data/building_all.parquet',columns=['height','num_floors','names','class','bbox','geometry','sources'])
g=shapely.from_wkb(t['geometry'].to_numpy(zero_copy_only=False));shapely.prepare(near:=ml.buffer(130/111320))
keep=np.nonzero(shapely.intersects(near,g))[0];t=t.take(keep);g=g[keep]
T=pyproj.Transformer.from_crs(4326,32748,always_xy=True)
u=shapely.transform(g,lambda q:np.column_stack(T.transform(q[:,0],q[:,1])))
def work(a):
    f,idx,gs=a;o=[]
    with rasterio.open('/tmp/ob/'+f) as r:
        for i,q in zip(idx,gs):
            x0,y0,x1,y1=q.bounds;w=from_bounds(x0-.5,y0-.5,x1+.5,y1+.5,r.transform).round_offsets().round_lengths(op='ceil')
            try:
                h=r.read(2,window=w,boundless=False);p=r.read(3,window=w)
                m=geometry_mask([q],h.shape,r.window_transform(w),invert=True)&(h>0)
                if m.sum()>=8:o.append((i,float(np.percentile(h[m],75)),float(p[m].mean())))
            except Exception:pass
    return o
jobs=[]
c=shapely.centroid(u);X,Y=shapely.get_x(c),shapely.get_y(c)
for f in json.load(open('/tmp/ob/tiles.json')):
    b=rasterio.open('/tmp/ob/'+f).bounds;ix=np.nonzero((X>=b.left)&(X<b.right)&(Y>=b.bottom)&(Y<b.top))[0]
    ix=ix[np.lexsort((X[ix]//256,Y[ix]//256))]
    for k in np.array_split(ix,max(1,len(ix)//2500)): jobs.append((f,k,u[k]))
H=np.full(len(u),np.nan)
if __name__=='__main__':
    T0=time.time()
    with ProcessPoolExecutor(4) as ex:
        for o in ex.map(work,jobs):
            for i,h,p in o:H[i]=h
    n=t['num_floors'].to_pylist();oh=t['height'].to_pylist()
    print(len(u),'buildings, measured',int(np.isfinite(H).sum()),f'{time.time()-T0:.0f}s, percentiles',np.nanpercentile(H,[5,25,50,75,95,99]).round(1))
    for fl in(1,2,3,4,(5,8),(9,60)):
        lo,hi=fl if isinstance(fl,tuple) else(fl,fl);v=[H[i] for i in range(len(u)) if n[i] and lo<=n[i]<=hi and np.isfinite(H[i])]
        if v:print('mapped floors',fl,'count',len(v),'median measured m',round(float(np.median(v)),1))
    t=t.append_column('measured_height',pa.array([None if not np.isfinite(h) else round(float(h),1) for h in H],pa.float64()))
    pq.write_table(t.drop(['sources']),'/tmp/data/building_route.parquet',compression='zstd')
