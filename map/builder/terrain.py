"""Ground height for the map. ground(x, y) takes route.json metres (east, north of the start) and returns metres above sea level."""
import os,json,math
import numpy as np
_H=os.path.dirname(os.path.abspath(__file__))
_O=json.load(open(_H+'/../route.json',encoding='utf-8'))['origin_lonlat'];_CX=math.cos(math.radians(6.22));_K=111320
_z=np.load(_H+'/data/ground.npz');_A=_z['dm']/10.;_g=_z['geo']
_W=_z['water']/10.
def ground(x,y,_G=None):
    A_=_A if _G is None else _G
    c=(_O[0]+np.asarray(x,float)/(_K*_CX)-_g[0])/_g[1]-.5;r=(_O[1]+np.asarray(y,float)/_K-_g[2])/_g[3]-.5
    i=np.clip(np.floor(r).astype(int),0,_A.shape[0]-2);j=np.clip(np.floor(c).astype(int),0,_A.shape[1]-2);u=np.clip(r-i,0,1);v=np.clip(c-j,0,1)
    o=A_[i,j]*(1-u)*(1-v)+A_[i+1,j]*u*(1-v)+A_[i,j+1]*(1-u)*v+A_[i+1,j+1]*u*v
    return float(o) if np.ndim(x)==0 else o
def water_level(x,y):
    """Lowest height the satellite saw close by, which over a river is the water."""
    return ground(x,y,_W)
