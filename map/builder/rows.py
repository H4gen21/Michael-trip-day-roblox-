"""The houses behind the first row: whole rows of them as one block with one roof, so a dense neighbourhood looks dense and costs little."""
import math,numpy as np,shapely,shapely.ops,shapely.affinity
from shapely.geometry import LineString
def boxes(m,depth=0):
    # upright boxes (middle, length, width, angle) that together cover an outline fairly well
    q=m.minimum_rotated_rectangle
    if q.geom_type!='Polygon' or m.area<18: return []
    c=list(q.exterior.coords);a,b=math.dist(c[0],c[1]),math.dist(c[1],c[2])
    if a<b: c=c[1:]+c[1:2];a,b=b,a
    if b<3: return []
    if depth>5 or (m.area>.74*q.area and a<=45):
        s=min(1,max(.75,math.sqrt(m.area/q.area)));return [(q.centroid.x,q.centroid.y,a*s,b*s,math.atan2(c[1][1]-c[0][1],c[1][0]-c[0][0]))]
    mid=lambda p,r:((p[0]+r[0])/2,(p[1]+r[1])/2);cut=shapely.affinity.scale(LineString([mid(c[0],c[1]),mid(c[2],c[3])]),1.2,1.2)
    return [o for h in shapely.ops.split(m,cut).geoms for g in getattr(h.buffer(-.4).buffer(.4,join_style='mitre'),'geoms',[h]) if g.geom_type=='Polygon' for o in boxes(g,depth+1)]
def rows(houses,blocked):
    """houses: [(outline, height)] not drawn yet; blocked(polygon): whether something stands there. Returns [(x,y,length,width,angle,height)]."""
    out=[]
    for low in(True,False):
        P=[(g,h) for g,h in houses if (h<9)==low]
        if not P: continue
        tree=shapely.STRtree([g for g,_ in P]);join=1.6 if low else .5
        u=shapely.union_all([g.buffer(join,join_style='mitre') for g,_ in P],grid_size=.01).buffer(-join,join_style='mitre')
        for m in getattr(u,'geoms',[u]):
            m=shapely.Polygon(m.exterior) if m.geom_type=='Polygon' and sum(shapely.Polygon(r).area for r in m.interiors)<60 else m
            for x,y,a,b,t in boxes(m):
                b_=shapely.affinity.translate(shapely.affinity.rotate(shapely.box(-a/2,-b/2,a/2,b/2),t,origin=(0,0),use_radians=True),x,y)
                if blocked(b_): continue
                near=[P[i] for i in tree.query(b_,predicate='intersects')]
                if near: out.append((x,y,a,b,t,float(np.average([h for _,h in near],weights=[g.area for g,_ in near]))))
    return out
