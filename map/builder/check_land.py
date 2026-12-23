"""Looks for holes in the land of the commuter line, with every part cut to the 2,048 studs that Studio allows.
usage: check_land.py FILE [EAST NORTH]   (the middle of the map: 8535 -2046 for places/world.rbxlx; fails when a hole over 4 m2 lies within 100 m of the track; the outer rim of the land does not count)"""
import sys,numpy as np,shapely,lxml.etree as ET
import rail
from shapely.geometry import Polygon,Point
S=rail.SPM;CX,CY=map(float,sys.argv[2:4]) if len(sys.argv)>3 else (8500,-2500);b=rail.Builder(CX,CY);Q=[]
for _,i in ET.iterparse(sys.argv[1],tag='Item',huge_tree=True):
    if i.get('class') not in('Part','WedgePart'): continue
    p={q.get('name'):q for q in i.find('Properties')}
    if p['Name'].text!='Ground': continue
    c=[float(q.text) for q in p['CFrame']];o=np.array(c[:3]);r=np.array(c[3:]).reshape(3,3);z=[min(float(q.text),2048)/2 for q in p['size']]
    pts=[(a*z[0],y*z[1],k*z[2]) for a in(1,-1) for y in(1,-1) for k in(1,-1) if i.get('class')=='Part' or not(y==1 and k==-1)]
    if i.get('class')=='WedgePart':  # the side with the largest upward facing area
        F=[[(a*z[0],-z[1],-z[2]),(a*z[0],-z[1],z[2]),(a*z[0],z[1],z[2])] for a in(1,-1)]+[[(z[0],-z[1],-z[2]),(z[0],z[1],z[2]),(-z[0],z[1],z[2]),(-z[0],-z[1],-z[2])]]
    else: F=[[(z[0],z[1],z[2]),(z[0],z[1],-z[2]),(-z[0],z[1],-z[2]),(-z[0],z[1],z[2])]]
    for f in F:
        g=Polygon([((v:=o+r@np.array(e))[0]/S+CX,-v[2]/S+CY) for e in f])
        if g.area>.01: Q.append(g if g.is_valid else g.buffer(0))
U=shapely.union_all(Q,grid_size=.01);print(len(Q),'faces, area',round(U.area))
miss=b.zone.buffer(-3).difference(U.buffer(.05))
out=sorted((g for g in shapely.get_parts(miss) if g.area>.5),key=lambda g:-g.area);print(len(out),'holes over 0.5 m2')
bad=0
for g in out[:25]:
    c=g.representative_point();bad+=g.area>4 and b.E.line.distance(c)<100 and 200<b.E.line.project(c)<b.E.length-50;d=b.E.line.project(c);n=min(b.R['stations'],key=lambda s:abs(s['d']-d));print(round(g.area,1),'m2, track km',round(d/1000,2),'from track',round(b.E.line.distance(c)),n['name'],round(d-n['d']),'over water' if any(l.contains(c) for l,_ in b.lakes) else '')
print('FAIL' if bad else 'OK');sys.exit(bad>0)
