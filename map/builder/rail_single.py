"""One station of the commuter line on its own, for the road maps.
    s=station('Palmerah',cx,cy)
cx, cy: the point of the map (metres east and north of the route's origin) that sits at X 0, Z 0. Heights are metres above sea level, like the road maps.
Drawn: platforms, hall, footbridges, boards, people, tracks and wires for `reach` metres to both sides. Not drawn: streets, buildings, ground."""
import math
import shapely
from shapely.geometry import Point,Polygon
import rail,rail_areas
def station(name,cx,cy,reach=250,prefix='RS'):
    """Returns a dict:
    folders  {folder name: [items as file text]}, to go into Workspace as Folders
    solid    [(name, x, y, height, size, direction, pitch)] in metres, for ride checks
    ground   outline of the level ground under the station and its tracks. Leave out roads' side objects and buildings that touch it
    corners  [(x, y, height)] for the land net: add them before the map's own corners so that the ground meets the station
    footprint  outline of what stands on the ground (platforms and halls)
    door     (x, y) of the entrance, labels [(x, y, height, text)]"""
    b=rail.Builder(cx,cy);st=next(s for s in b.R['stations'] if s['name']==name);d=st['d'];b.span=(max(0,d-reach),min(b.E.length,d+reach))
    b.R['stations']=[st];b.crossroads=None;b.cross=[];b.n=0;b.prefix=prefix
    b.tracks();b.wires();b.build_station(st);b.fronts=[];b.built=[];b.block=shapely.union_all([b.allrun,*b.taken,*b.halls]);shapely.prepare(b.block)
    y=rail_areas.Yard(b);rail_areas.spans(b);rail_areas.fittings(b,y,st,rail.LOOK[name]);rail_areas.hall_people(b,y,st)
    lo,hi=b.span;ground=shapely.union_all([Polygon([b.E.on(max(a,lo),l),b.E.on(max(a,lo),r),b.E.on(min(e,hi),r),b.E.on(min(e,hi),l)]) for a,_,e,_,l,r in b.slabs if a<hi and e>lo]).buffer(.5)
    own=[Polygon([b.E.on(c[0],c[1]) for c in cs]+[b.E.on(c[0],c[2]) for c in cs[::-1]]) for cs in st['pl']]
    near=ground.buffer(70);corners=[c for c in b.corners if near.contains(Point(c[:2]))]
    return dict(folders=b.f,solid=b.solid,ground=ground,corners=corners,footprint=shapely.union_all(own+b.halls),door=st['door'],height=b.bed(*st['at']),labels=b.labels)
if __name__=='__main__':
    import sys,time
    for n in sys.argv[1:] or ('Palmerah','Cisauk'):
        t=time.time();s=station(n,8500,-2500);print(n,{k:len(v) for k,v in s['folders'].items()},sum(map(len,s['folders'].values())),'parts',f"{s['ground'].area:.0f} m2 of ground, bounds",[round(v) for v in s['ground'].bounds],len(s['corners']),'corners, door',[round(v) for v in s['door']],f"height {s['height']:.1f}, {time.time()-t:.0f} s")
