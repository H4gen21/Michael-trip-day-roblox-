"""Writes data/ground.npz: ground height above sea level on a 30 m grid, from the Copernicus GLO-30 elevation model.
That model sees roofs and treetops, so anything narrower than about 200 m that stands above its surroundings is taken off.
Run extras.py first, it says where the rivers are.
usage: elevation.py TIF   (Copernicus_DSM_COG_10_S07_00_E106_00_DEM.tif, from the public copernicus-dem-30m bucket)"""
import sys,os,numpy as np,rasterio
from rasterio.windows import from_bounds
HERE=os.path.dirname(os.path.abspath(__file__));BOX=(106.56,-6.37,106.85,-6.15)
def spread(A,n,op):
    Q=np.pad(A,n,mode='edge');o=None;h,w=A.shape
    for i in range(-n,n+1):
        for j in range(-n,n+1):
            if i*i+j*j<=(n+.3)**2: v=Q[n+i:n+i+h,n+j:n+j+w];o=v.copy() if o is None else op(o,v)
    return o
def blur(A,s):
    n=int(3*s+1);k=np.exp(-np.arange(-n,n+1)**2/2/s/s);k/=k.sum()
    for ax in(0,1):
        Q=np.pad(A,[(n,n) if x==ax else (0,0) for x in(0,1)],mode='edge');A=np.apply_along_axis(lambda v:np.convolve(v,k,'valid'),ax,Q)
    return A
def main(tif,n=3,s=1.5):
    r=rasterio.open(tif);w=from_bounds(*BOX,r.transform).round_offsets().round_lengths();a=r.read(1,window=w).astype(float);t=r.window_transform(w)
    g=blur(spread(spread(a,n,np.minimum),n,np.maximum),s)
    return a,g,t
def fill_rivers(g,t,reach=70):
    """Lifts the ground over wide rivers to the level of the land beside them, so roads cross on a level bridge.
    The builder digs the river bed itself."""
    import json,math,shapely
    R=json.load(open(HERE+'/../../route.json',encoding='utf-8'));O=R['origin_lonlat'];CX=math.cos(math.radians(6.22));K=111320
    X=json.load(open(HERE+'/../data/extras.json',encoding='utf-8'));P=[shapely.LineString([p[:2],p[2:4]]).buffer(p[4]/2+reach) for r in X['rivers'] for p in r['pieces'] if p[4]>14]
    U=shapely.union_all(P);h,w=g.shape;jj,ii=np.meshgrid(np.arange(w),np.arange(h));x=((t.c+(jj+.5)*t.a)-O[0])*K*CX;y=((t.f+(ii+.5)*t.e)-O[1])*K
    m=shapely.contains_xy(U,x,y);o=g.copy()
    for _ in range(600):
        v=(np.roll(o,1,0)+np.roll(o,-1,0)+np.roll(o,1,1)+np.roll(o,-1,1))/4;o[m]=v[m]
    return o
if __name__=='__main__':
    a,g,t=main(sys.argv[1]);water=spread(a,1,np.minimum);g=fill_rivers(g,t)
    np.savez_compressed(HERE+'/../data/ground.npz',water=np.round(water*10).astype(np.int16),dm=np.round(g*10).astype(np.int16),geo=np.array([t.c,t.a,t.f,t.e]))
    print(g.shape,'metres above sea level',np.percentile(g,[0,5,50,95,100]).round(1))
