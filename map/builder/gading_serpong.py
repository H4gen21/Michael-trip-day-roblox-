"""All of Gading Serpong, the part ran marked on a map: Sektor 1D in every map, the rest only in the map with everything.
build_section.py already builds every street and house of an area in route.json; this file holds what is special here: narrow streets
and small houses, lakes, the golf course, trees on the river banks, planted strips between the two sides of a boulevard, the colour of
the ground, and the petrol station with the burger restaurant.
Data: data/gading_serpong.json, made by sources/gading_serpong_data.py. Positions are metres in the map's own frame unless said otherwise."""
import json,math,os,random
import numpy as np,shapely
from shapely.geometry import LineString,Point,Polygon
from landmarks import Kit,SMOOTH,CONC,BRICK,METAL,GRASS,WHITE,GLASS,triangle
HERE=os.path.dirname(os.path.abspath(__file__));NONE=Point(0,0).buffer(0)
SECTOR_GATE=8       # at the entrance of Sektor 1D: a lane on each side of the guard post
SECTOR_STREET=5     # metres: a street in a housing sector, wall to wall for two cars passing slowly
SECTOR_HOUSE=3.8    # metres: the highest wall of a house in Sektor 1D, before its roof
GREENS={'golf':((96,136,66),1280),'fairway':((112,158,72),1280),'putting':((132,180,88),1280),'sand':((222,206,160),1360),'verge':((88,122,66),1280)}
FIRST=['pitch','sand','putting','verge','fairway']  # drawn first; whatever comes later leaves their place free
TREES={'golf':420,'verge':70}  # one tree for every so many square metres
parts=lambda g:[q for q in getattr(g,'geoms',[g]) if q.geom_type=='Polygon' and not q.is_empty]
class Area:
    def __init__(s,areas,cx,cy):
        """areas: the entries of route.json that are in this map."""
        s.cx,s.cy=cx,cy;P={q['id']:Polygon([(x-cx,y-cy) for x,y in q['outline']]) for q in areas}
        s.sector=P.get('sektor1d',NONE);s.town=P.get('gading',NONE).union(P.get('alsut',NONE));s.all=s.sector.union(s.town);s.lakes=[];s.lake=NONE;s.levels=[];s.D=None
        for g in(s.sector,s.town,s.all): shapely.prepare(g)
        if not s.town.is_empty: s.D=json.load(open(HERE+'/data/gading_serpong.json',encoding='utf-8'))
    def mv(s,ps): return [(p[0]-s.cx,p[1]-s.cy) for p in ps]
    def water(s,X):
        """Puts the whole river and the streams of this area in place of the short pieces near the rides."""
        if not s.D: return
        W=Polygon(s.D['water']);shapely.prepare(W);L=shapely.union_all([Polygon(l['outline'],l['holes']) for l in s.D['lakes']]);shapely.prepare(L);mid=lambda p:Point((p[0]+p[2])/2,(p[1]+p[3])/2);new=[]
        for keep,rs in((lambda p:not W.contains(mid(p)),X['rivers']),(lambda p:not L.contains(mid(p)),s.D['rivers'])):
            for r in rs:
                run=[]
                for p in r['pieces']+[None]:
                    if p and keep(p): run.append(p)
                    else:
                        if run: new.append(dict(r,pieces=run))
                        run=[]
        X['rivers']=new;X['ponds']=[p for p in X['ponds'] if not L.intersects(Polygon(p))]
    # ---- lakes: a basin with a bank, so the water lies lower than the land
    def dig(s,C,high,allr):
        """Adds the corners of the basins to the land. Returns the ground they take."""
        if not s.D: return NONE
        for l in s.D['lakes']:
            g=shapely.make_valid(Polygon(s.mv(l['outline']),[s.mv(h) for h in l['holes']]));near=[r.buffer(w/2+3) for w,r,_ in allr if r.distance(g)<w/2+3]
            for q in parts(g.difference(shapely.union_all(near)) if near else g):
                q=q.simplify(1);deep=q.buffer(-4).simplify(1)
                if q.area<250 or deep.is_empty: continue
                ring=lambda p,d:[p.interpolate(k) for k in np.arange(0,p.length-d/2,d)];shore=[p for e in[q.exterior,*q.interiors] for p in ring(e,24)];h=high([p.x for p in shore],[p.y for p in shore]);lv=float(np.percentile(h,8))-.9
                for p,z in zip(shore,h): C.add(p.x,p.y,float(z),6)
                for d in parts(deep):
                    for e in[d.exterior,*d.interiors]:
                        for p in ring(e,18): C.add(p.x,p.y,lv-1.2,3)
                s.lakes.append((q,lv))
        s.lake=shapely.union_all([q for q,_ in s.lakes]) if s.lakes else NONE;shapely.prepare(s.lake);return s.lake
    def surface(s,wedges,part,SPM,col):
        o=[]
        for q,lv in s.lakes:
            for t in shapely.constrained_delaunay_triangles(q.simplify(3).buffer(2.5,quad_segs=1).simplify(1)).geoms:
                for t in s.cut(t):
                    o+=[part('River',*c,*z,r,col,SMOOTH,False,1,'WedgePart')+('fixed',) for c,r,z in wedges(*[(x*SPM,lv*SPM,-y*SPM) for x,y in t.exterior.coords[:3]],.5)]
        return o
    def cut(s,t,most=100):
        """Triangles no longer than this, so that each is drawn when the player comes near."""
        c=list(t.exterior.coords)[:3];L,i=max((math.dist(c[i],c[(i+1)%3]),i) for i in range(3))
        if L<=most: return [t]
        a,b,d=c[i],c[(i+1)%3],c[(i+2)%3];m=((a[0]+b[0])/2,(a[1]+b[1])/2);return s.cut(Polygon([a,m,d]),most)+s.cut(Polygon([m,b,d]),most)
    # ---- what lies between the two sides of a boulevard that no ride uses: a planted strip with a kerb
    def verges(s,sideok,bigside,oneway,tar):
        if not s.D: return []
        U=shapely.union_all([g.buffer(w/2,quad_segs=2) for w,g,_ in sideok if id(g) in bigside and id(g) in oneway and s.town.intersects(g)])
        gap=U.buffer(6,quad_segs=2).buffer(-6.02,quad_segs=2).difference(tar.buffer(.05)).buffer(-.6).buffer(.6,quad_segs=2)
        return [q for q in parts(gap) if q.area>25 and s.town.contains(q)]
    # ---- Sektor 1D: low garden walls close to the narrow streets, open at every carport
    def fences(s,allr,homes,box,tarmac):
        if s.sector.is_empty: return 0
        noway=shapely.union_all([tarmac.intersection(s.sector.buffer(30))]+[g.buffer(w/2+.5) for w,g,_ in allr if s.sector.intersects(g)]);shapely.prepare(noway)
        rnd=random.Random(8);T=shapely.STRtree(homes);n=0
        for w,g,_ in allr:
            if not s.sector.contains(g.centroid) or w>6: continue
            for e in(1,-1):
                o=g.offset_curve(e*(w/2+1.1)) if g.length>3 else LineString()
                for h in getattr(o,'geoms',[o]):
                    for k in np.arange(.5,h.length-3.4,6.4):
                        t=shapely.ops.substring(h,k,k+3.2)
                        if t.length<3 or noway.intersects(t.buffer(.35)) or len(T.query(t.buffer(.2),predicate='intersects')) or not len(T.query(t.centroid.buffer(9),predicate='intersects')): continue
                        c=t.coords;box('Buildings','Garden wall',c[0],c[-1],.18,.55,1.1,rnd.choice(((226,220,208),(198,190,176),(214,184,160),(170,166,158))),CONC,True);n+=1
        return n
    def site(s):
        """Where the petrol station with its own court stands: no lane of the map data is drawn there."""
        c,n=frame(lambda x,y:(x-s.cx,y-s.cy));t=(-n[1],n[0]);return Polygon([(c[0]+t[0]*r+n[0]*o,c[1]+t[1]*r+n[1]*o) for r,o in((-18,-62),(18,-62),(18,18),(-18,18))])
    def yard(s,strip):
        """The paved court of the petrol station: strip(from, to, width) draws one that follows the land."""
        c,n=frame(lambda x,y:(x-s.cx,y-s.cy));t=(-n[1],n[0]);at=lambda r,o:(c[0]+t[0]*r+n[0]*o,c[1]+t[1]*r+n[1]*o);s.court=Polygon([at(r,o) for r,o in((-15,-60),(15,-60),(15,20.5),(-15,20.5))])
        for k in range(5): strip(at(-12+k*6,-60),at(-12+k*6,20.5),6.2)
    # ---- the ground: built-up or green
    def ground(s,allr,homes):
        """Afterwards skin(x, y) knows for every spot whether it is built up."""
        if not s.D: return
        U=shapely.union_all([shapely.box(*h.bounds).buffer(9,quad_segs=1) for h in homes if s.town.intersects(h)]+[g.buffer(w/2+5,quad_segs=1) for w,g,_ in allr if s.town.intersects(g)],grid_size=.01);U=U.buffer(8,quad_segs=1).buffer(-8,quad_segs=1)
        s.golf=shapely.union_all([Polygon(s.mv(g['outline'])).buffer(0) for g in json.load(open(HERE+'/data/parks.json',encoding='utf-8'))['greens'] if g['kind']=='golf']);s.built=U.difference(s.golf);shapely.prepare(s.built)
    def skin(s,tri):
        """Colour and material of a triangle of the land in the area, None elsewhere."""
        t=Polygon(tri);c=t.centroid
        if not s.D or not s.town.contains(c): return None
        if s.lake.contains(c): return (116,104,78),1360
        return ((158,151,138),816) if s.built.intersection(t).area>.45*t.area else ((104,132,78),1280)
    # ---- trees
    def banks(s,beds):
        """(where, one tree for every so many square metres): thick belts on both banks of the river."""
        if not s.D: return []
        L=[(LineString([a[:2],b[:2]]),max(a[2],b[2])) for ch in beds for a,b in zip(ch,ch[1:]) if a[2]>=16 and s.all.buffer(300).contains(Point(a[:2]))]
        return [(q,130) for q in parts(shapely.union_all([l.buffer(w/2+27,quad_segs=2) for l,w in L]).difference(shapely.union_all([l.buffer(w/2+11,quad_segs=2) for l,w in L])))] if L else []
    def rows(s,street,high,paved):
        rnd=random.Random(5);n=0
        for r in s.D['tree_rows'] if s.D else []:
            l=LineString(s.mv(r))
            for k in np.arange(3,l.length,8):
                p=l.interpolate(k)
                if not paved.intersects(p): street.put(True,'T',p.x,p.y,float(high(p.x,p.y)[0]),rnd.uniform(.7,1),rnd.randint(1,99));n+=1
        return n
# ---- the petrol station with the burger restaurant on Jalan Boulevard Gading Serpong. Names as ran wants them for the release.
FUEL,BURGER,BEDS,HALL='PERTAMUANI','BURGER','KING KOIL','THE AGATHON'
ROOF=((638,1216),(699,1199),(701.5,1209.5))  # two corners of its roof in the map data and the middle of the front, metres of route.json
def frame(to):
    """The middle of the front of the station and the direction towards the road; to(x, y) turns metres of route.json into those of the map."""
    a,b,c=(to(*p) for p in ROOF);n=(b[0]-a[0],b[1]-a[1]);L=math.hypot(*n);return c,(n[0]/L,n[1]/L)
def station(w):
    """Seen from the boulevard: a drive on both sides, a planted island with the tall price sign, the restaurant with its brick tower in front
    of the station roof, a wall with a mattress shop on the left and the white classical hall on the right."""
    # n points along the station roof towards the road
    c,n=frame(w.wanted);k=Kit(w,*c,*n)
    BLACK,RED,BROWN,TAN=(34,34,36),(206,32,40),(158,96,70),(196,164,120)
    for g,p in w.boxes:  # the roof in the map data covers the restaurant as well: both are drawn here
        q=Point(p[0],p[1]);r=(q.x-c[0])*k.t[0]+(q.y-c[1])*k.t[1];o=(q.x-c[0])*n[0]+(q.y-c[1])*n[1]
        if -66<o<14 and -13<r<11.5: w.gone.append(id(p))
    # ---- the restaurant: glass hall on the left, brick tower, glass stair tower on the right
    R=k.turned(0,1.5,-6);D=11
    R.box('Restaurant',-5,0,-D/2,9,7.4,D,(222,208,180),CONC);R.box('Restaurant roof',-5.2,7.4,-D/2+.8,10.4,.45,D+2,BLACK,SMOOTH,False)
    for u,h in((.2,3),(4,3)): R.box('Restaurant glass',-5,u,.06,8.4,h,.16,(84,104,116),SMOOTH,False)
    R.box('Restaurant band',-5,3.3,.12,9,.6,.3,BLACK,SMOOTH,False)
    for r in(-9.3,-6.4,-3.5): R.box('Restaurant frame',r,0,.2,.22,7.4,.25,BLACK,SMOOTH,False)
    R.box('Brick tower',2.4,0,-D/2+.5,5.8,9.4,D+1,BROWN,BRICK);R.box('Tower cap',2.4,9.4,-D/2+.5,6,.25,D+1.2,BLACK,SMOOTH,False)
    R.disc('Round sign',2.4,7.4,1.12,3,.2,(236,120,40));R.disc('Round sign edge',2.4,7.4,1.06,3.3,.16,(250,244,230));R.sign(2.4,7.4,1.26,2.7,.95,BURGER,(255,255,255))
    R.box('Menu board',2.4,1.6,1.08,3.6,3.4,.14,(196,40,34),SMOOTH,False);R.sign(2.4,4.1,1.18,3.3,.8,BURGER,(255,240,210),far=False)
    R.box('Stair tower',7,0,-D/2+.8,3.2,9.2,D,TAN,CONC);R.box('Stair glass',7,.3,.86,2.3,8.2,.14,(70,92,104),SMOOTH,False)
    for u in(2.6,5.2,7.8): R.box('Stair floor',7,u,.96,2.5,.16,.12,BLACK,SMOOTH,False)
    R.pillar('Water tank',4.6,9.6,-4,1.9,1.7,RED,SMOOTH,False)
    # ---- the station behind it
    S=k.turned(0,0,-43);S.base=S.at(0,0);H=5.2;W_,L_=20,32
    S.box('Canopy',0,H,0,W_,.9,L_,WHITE,SMOOTH,False)
    for r,o,a_,b_ in((0,L_/2,W_+.3,.3),(0,-L_/2,W_+.3,.3),(W_/2,0,.3,L_+.3),(-W_/2,0,.3,L_+.3)): S.box('Canopy edge',r,H-.05,o,a_,1,b_,RED,SMOOTH,False)
    for r in(-5.5,5.5):
        for o in(-10,0,10):
            S.box('Canopy column',r,.1,o,.5,H,.5,WHITE);S.box('Pump island',r,.1,o,1.2,.22,4,(236,200,60),CONC)
            for e in(-1.2,1.2): S.box('Fuel pump',r,.3,o+e,.6,1.7,.8,RED)
    for q in(0,): S.sign(0,H+.5,L_/2+.2,9,.9,FUEL,(255,255,255))
    S.box('Station office',0,0,-L_/2-3,14,4,5,WHITE);S.box('Station office band',0,3,-L_/2-3,14.2,.7,5.2,(0,92,170),SMOOTH,False)
    # ---- the island at the kerb: two drives, one on each side
    I=k.turned(0,-5,16);I.base=I.at(0,0)
    I.box('Planted island',0,-.3,0,11,.55,3.6,(92,120,64),GRASS);I.box('Low wall',.6,.2,-1.4,9.4,.7,.35,(92,72,60),BRICK)
    for o in(-1.85,1.85): I.box('Kerb',0,-.3,o,11.4,.6,.25,(232,232,228),CONC,False)
    for r in(-5.6,5.6): I.box('Kerb',r,-.3,0,.25,.6,3.7,(40,40,42),CONC,False)
    for r in(-4,-1,3.4): I.ball('Shrub',r,.7,.6,1.3,(86,126,58),GRASS)
    # the price sign: a tall white blade with a red lower half. It stands across the road, so riders read it as they come
    P=Kit(w,*I.at(1,-.2),-k.t[0]*.5+n[0],-k.t[1]*.5+n[1]);P.base=I.anchor()
    P.box('Price sign',0,0,0,2.7,11.4,.7,WHITE);P.box('Price sign red',0,1.6,0,2.2,4.6,.76,RED,SMOOTH,False);P.box('Price sign edge',1.25,0,0,.3,11.4,.8,(0,92,170),SMOOTH,False)
    for q in(0,180):
        f=P.turned(q);f.sign(0,9.6,.42,2.4,.8,FUEL,(206,32,40))
        for i,t in enumerate(('Pertalite','Pertamax','Pertamax Turbo','Dexlite')): f.sign(0,5.5-i*1.05,.44,2,.6,t,(255,255,255),far=False)
    # ---- the neighbours: white wall and mattress shop on the left, the hall on the right
    k.box('Side wall',-15.6,0,-26,.25,2,44,WHITE,CONC);k.box('Side wall',16.4,0,8,.25,1.6,9,WHITE,CONC)
    B=k.turned(0,-19.5,12);B.box('Shop board post',-2.4,0,0,.35,5.2,.35,BLACK,METAL);B.box('Shop board post',2.4,0,0,.35,5.2,.35,BLACK,METAL);B.box('Shop board',0,5.2,0,6.4,3.3,.5,(30,30,32));B.sign(0,6.9,.3,5.8,2,BEDS,(232,226,206))
    B.ball('Gold dome',4.8,6.2,-3,2.4,(206,152,52),METAL);B.pillar('Gold dome tip',4.8,7.2,-3,1.2,.25,(206,152,52),METAL,False);B.box('Dome house',4.8,0,-3,2.6,5,2.6,(236,232,222),CONC)
    w.keepout.append(Polygon([k.at(r,o) for r,o in((-13,-64),(12,-64),(12,19),(-24,19),(-24,6),(-13,6))]))
    w.clear.append(Polygon([k.at(r,o) for r,o in((-25,0),(14,0),(14,24),(-25,24))]))  # no tree or stall in front of it
    w.view(*k.at(0,2),back=(90,60,35,15))
    hall(w,k)
def hall(w,k):
    """The long white hall next door: tall arched windows between columns, on the end wall at the road."""
    x,y=w.wanted(669,1246);own=[p for g,p in w.boxes if g.distance(Point(x,y))<2]
    if not own: w.notes.append(HALL+' has no building in the map data');return
    p=max(own,key=lambda p:p[2]*p[3]);H=max(12.5,p[5]);w.colour[(p[0],p[1])]=((240,238,230),816,None)
    e=max(((math.cos(p[4]+i*math.pi/2),math.sin(p[4]+i*math.pi/2),p[2] if i%2==0 else p[3],p[3] if i%2==0 else p[2]) for i in range(4)),key=lambda t:t[0]*k.n[0]+t[1]*k.n[1]+(.0 if t[2]>t[3] else -1))
    f=Kit(w,p[0]+e[0]*e[2]/2,p[1]+e[1]*e[2]/2,e[0],e[1]);f.base=(p[0],p[1]);W=e[3];STONE,PANE=(236,232,220),(62,72,84)
    f.box('Hall front',0,0,.25,W+.6,H+.8,.6,STONE,CONC);f.box('Hall cornice',0,H+.8,.45,W+1.4,.5,1.1,WHITE,CONC,False);f.box('Hall cornice',0,4.4,.5,W+.9,.4,.8,WHITE,CONC,False)
    n=5;s=W/n
    for i in range(n+1): f.pillar('Hall column',(i-n/2)*s*.97,4.8,.75,H-4.2,.55,WHITE,CONC,False)
    for i in range(n):
        r=(i-(n-1)/2)*s
        for u in(5.2,9): f.box('Hall window',r,u,.6,s*.5,2.4,.12,PANE,SMOOTH,False);f.disc('Hall arch',r,u+2.4,.58,s*.5,.1,PANE)
        f.box('Hall shop window',r,.3,.6,s*.78,3.4,.12,(52,58,66),SMOOTH,False)
    # a triangular gable over the middle with the name under it, a flat white roof over the ground floor
    for e in(-1,1): triangle(f,'Hall gable',e*W*.14,H+1.3,.45,W*.28,2.6,.9,STONE,e<0)
    f.box('Hall porch roof',0,3.7,2.2,W+.6,.35,3.4,WHITE,CONC,False)
    f.box('Hall board',0,H-1.7,1.1,W*.44,1.9,.12,(24,24,26),SMOOTH,False);f.sign(0,H-.75,1.22,W*.4,1.3,HALL,(236,214,160));w.view(*f.at(0,1))
