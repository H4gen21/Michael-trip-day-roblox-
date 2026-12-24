"""The Flavor Bliss in Alam Sutera: the restaurant streets beside the S61 stop, with The Broadway, the garden in the middle and the car park.
Called by bus.py, so it is in the bus map and in the map with everything. The outlines of the buildings and the names and places of most
restaurants are from Overture Maps. The lanterns over The Broadway, the garden with bean bags and a stage, the carousel and the slides are
described in public articles. The looks of the fronts, the stop's surroundings, the gates and The Broadway follow notes in words, made by eye
(The Broadway as of November 2022, the car parks as of January 2024). Exact spots, sizes, seats and parked vehicles are guesses, and so are
the fronts without a note. Names stand only on the building where the map data or the notes have them. No logos are copied.
(x, y) is metres east and north of the start of route.json."""
import json,math,os,random
import numpy as np,shapely
from shapely.geometry import LineString,Point,Polygon
import hills
F='Flavor Bliss';SPM=1/.28
PLASTIC,CONCRETE,METAL,NEON,BRICK,GRASS,WOOD=272,816,1088,288,848,1280,512;BALL,CYL=0,2
SITE=Polygon([(2489,-452),(2462,-472),(2434,-493),(2450,-514),(2461,-517),(2482,-516),(2499,-505),(2508,-493),(2517,-487),(2540,-468),(2551,-466),(2591,-439),(2636,-405),(2652,-399),(2690,-368),(2708,-347),(2727,-319),(2736,-302),(2738,-172),(2751,-112),(2757,-82),(2742,-72),(2662,-50),(2652,-74),(2628,-140),(2618,-145),(2600,-146),(2594,-178),(2607,-172),(2601,-204),(2593,-228),(2589,-250),(2582,-275),(2575,-296),(2526,-296),(2521,-310),(2516,-385),(2522,-420),(2526,-446)])
# the whole plot in the map data, up to the boulevard: nobody else puts anything here
AREA=SITE.union(Polygon([(2430,-493),(2449,-517),(2465,-532),(2479,-534),(2490,-535),(2498,-529),(2700,-379),(2710,-367),(2715,-354),(2721,-338),(2732,-324),(2738,-309),(2742,-290),(2741,-173),(2772,-71),(2655,-40),(2577,-306),(2522,-294),(2514,-386),(2522,-418),(2525,-434),(2523,-443),(2514,-445),(2491,-447),(2462,-472)]).buffer(0)).buffer(0)
STOP=((2595.46,-469.48),(.8035,.5953))   # where the S61 halts, and which way it faces
GARDEN=[(2650,-184),(2678,-190),(2679,-268),(2650,-268),(2637,-262),(2645,-240)]
BROADWAY=[(2657,-68),(2650,-89),(2634,-142),(2629,-163),(2617,-208),(2598,-279),(2588,-312),(2583,-325)]
WHITE,DARK,GLASS,CREAM,TILE,STEEL,WARM=(240,238,232),(46,46,50),(70,92,106),(228,214,190),(150,78,56),(150,154,158),(255,214,140)
# a row of units along one wall: from, to (the outside is on the right-hand side), height, style, and the name with its colours, or None
RED,GREEN,BLACK,BLUE,BROWN,YELLOW,ORANGE,TEAL,PINK=(182,32,38),(0,98,65),(30,30,32),(24,70,140),(84,54,38),(250,204,40),(222,110,40),(20,118,122),(214,96,130)
U=lambda name,back=BLACK,ink=(255,255,255),**look:(name,back,ink,look)   # look: wall colour, kind of front
GREY,BOX,MAROON,LIME,NAVY=(150,150,148),(206,208,208),(104,28,38),(96,180,60),(30,50,96)
ROWS=[
 ((2712.4,-273),(2710.7,-186.4),6.5,'row',[U('Tekko',RED,wall=GREY),U('Stevan Meat Shop',(170,206,180),RED),U('Pho 24',ORANGE,wall=(60,120,70)),U('Balboni',(196,60,40)),U('Sushi Tei',BLACK,(236,60,50),kind='slats',wall=CREAM),U("Wendy's",(200,30,40)),U('Chagee',(28,50,110)),U('Holy Smokes',BLACK,ORANGE),U('Seorae',BLACK),U('Dapur Sanjaya',BROWN,YELLOW,wall=(214,170,160))]),
 ((2681.3,-187),(2683.1,-273.6),6.5,'terrace',[None]*9),
 ((2626.1,-325.7),(2640.4,-274),8.5,'terrace',[None]*5),((2629.5,-269),(2638,-238.5),8.5,'terrace',[None]*3),((2646.3,-240.1),(2664.3,-174.9),8.5,'terrace',[None]*6),   # towards the garden
 ((2684.3,-328.5),(2698.2,-317),6.5,'row',[U(None,RED,wall=WHITE),U('Ikkudo Ichi',CREAM,GREEN,kind='terrace top',wall=CREAM)]),
 ((2698.2,-317),(2710.4,-296.5),6.5,'row',[U('Betawi Kitchen',MAROON,YELLOW,wall=MAROON),U('Nanyang Kopitiam',GREEN,wall=LIME)]),
 ((2710.4,-296.5),(2712.4,-273),6.5,'row',[U('Sutan Mangkuto',(40,110,60),wall=WHITE),U('Kwetiau 28 Aho',YELLOW,RED,wall=WHITE)]),
 ((2638,-323.7),(2672.6,-331.3),7,'row',[None,U("Nanny's Pavillon",TEAL),None]),
 ((2704.8,-177.3),(2713.1,-147.5),7.5,'row',[U('Kopi Melantjong',BLACK,kind='terrace top',wall=(70,70,74)),U('The Grand Ni Hao',RED,YELLOW,kind='vases',wall=WHITE),U('Lamian Palace',GREY,YELLOW,kind='slats',wall=(120,78,48))]),
 ((2650.1,-130.3),(2641.8,-160.4),8,'row',[U('Academy of Pastry',WHITE,(60,60,70)),None]),
 ((2676.9,-133.8),(2680.6,-120.3),7,'glass',[U('La Glasshouse',WHITE,BLACK)]),
 ((2655.5,-113.3),(2651.7,-126.9),7,'glass',[None]),
 ((2661.8,-93),(2688.1,-100.3),6.5,'row',[U('Cutt & Grill',BLACK,ORANGE),U('Warung Doel',GREEN)]),((2665.6,-79.2),(2661.8,-93),6.5,'row',[None]),
 ((2715.1,-145.2),(2727.9,-98.8),11,'grand',[None,U('She La Vie',(222,206,178),(120,90,50)),None]),
 # The Broadway, seen from the street between the two rows
 ((2621.1,-233.1),(2597.7,-317.8),8.5,'plain',[None,None,None,None,U('GS The Fresh',(0,130,90),kind='shop'),U(None,kind='shop'),None,None]),
 ((2639.2,-168),(2621.1,-233.1),8.5,'plain',[U(None,kind='clapboard'),U('Vintage Vibes',(120,80,40),CREAM,kind='clapboard'),U(None,kind='clapboard'),U(None,kind='mural'),U(None,kind='mural'),U(None,kind='cinema')]),
 ((2583.6,-305.6),(2589.2,-280.6),8,'broadway',[U(None,wall=(176,92,70)),U(None,YELLOW,wall=WHITE),U(None,PINK,wall=(90,130,176))]),
 ((2588.8,-277.8),(2595.2,-265.8),8.5,'broadway',[U('Papuarocks',BLACK,wall=(128,70,56))]),
 ((2596.2,-254.2),(2600,-246.6),8.5,'broadway',[U(None,wall=(90,130,176))]),
 ((2601.2,-245.2),(2606.2,-228.6),8.5,'broadway',[U('Mao Mala',RED,YELLOW,wall=(222,210,188)),U(None,PINK,wall=WHITE)]),
 ((2609.4,-219.6),(2613,-206.8),9,'broadway',[U('Italian Gelato',(40,130,80),wall=(226,216,190),frames=YELLOW)]),
 ((2615.1,-202.4),(2622.3,-170.7),9,'broadway',[U(None,RED,wall=(168,160,148)),None,U(None,wall=(150,76,58),frames=(60,110,80))]),
 # beside the boulevard
 ((2513.7,-464.4),(2520.2,-473.9),4.5,'row',[None]),((2500.6,-473.3),(2513.7,-464.4),4.8,'row',[U('HokBen',(226,228,226),RED,wall=(226,228,226),kind='saw')]),((2520.2,-473.9),(2527.7,-468.8),4.8,'row',[None]),
 ((2544.5,-447.3),(2563.8,-434.2),5,'row',[U('Rumah Buah',(50,56,54),(120,220,90),wall=GLASS,awning=(40,130,60),roof=(112,88,70)),U(None,(50,56,54),wall=GLASS,awning=(40,130,60),roof=(112,88,70))]),
 ((2565.4,-433),(2581.1,-422.5),5.5,'row',[U('Eastern Kopi TM',(196,198,196),(150,110,30),wall=(214,216,214),striped=NAVY),U(None,wall=(214,216,214),striped=NAVY)]),
 ((2600.7,-407.3),(2611.1,-398.3),5,'row',[U('Sarang Oci',RED,wall=WHITE,roof=(30,76,56))]),
 ((2613.9,-395),(2624.5,-387.2),5,'row',[U('The Harvest',BROWN,(236,206,140))]),
 ((2614.1,-369.2),(2620.2,-351.4),5.5,'row',[U('Pisa Kafe',GREEN),U('Ratna Ribs',(150,40,30))]),
 ((2625.1,-380.7),(2628.9,-371.6),4.5,'row',[U('PappaJack',DARK,wall=(120,90,64),roof=(70,72,76))]),
 ((2655.5,-375.6),(2659.1,-363.4),5.5,'row',[U('Starbucks',GREEN,wall=(58,50,46))]),((2647.5,-373.3),(2655.5,-375.6),5.5,'row',[None])]
PAVILIONS=((2516,-410,2572,-352),)   # Bandar Djakarta: a village of open pavilions with tiled roofs
WALLS=[(196,180,156),(176,92,70),(222,210,188),(128,70,56),(168,160,148),(204,150,96),(108,104,104),(214,196,170)]

def unit(a,b): L=math.dist(a,b) or 1;return((b[0]-a[0])/L,(b[1]-a[1])/L)
class Place:
    def __init__(s,b):
        s.b=b;s.rnd=random.Random(5);s.used=[];s.houses=[Polygon(p) for p in json.load(open(os.path.dirname(os.path.abspath(__file__))+'/data/flavor_bliss.json'))]
        s.roads=shapely.union_all([l.buffer(e['w']/2+.6,quad_segs=2) for l,e in zip(b.lines_,b.edges) if l.distance(AREA)<30]+[Polygon(q) for q in b.stop_areas if Polygon(q).distance(AREA)<30]+([b.streets.intersection(AREA.buffer(30)).buffer(.3)] if getattr(b,'streets',None) else []));shapely.prepare(s.roads)
    def p(s,name,x,y,z,size,u=(1,0),h=None,**k): s.b.part(F,name,x,y,(s.b.high(x,y) if h is None else h)+z,size,u,**k)
    def spot(s,x,y,u,L,W,where=SITE):
        """Takes a rectangle of ground if nothing stands there yet."""
        g=Polygon([(x+u[0]*a-u[1]*c,y+u[1]*a+u[0]*c) for a,c in((-L/2,-W/2),(L/2,-W/2),(L/2,W/2),(-L/2,W/2))])
        if not where.contains(g) or s.roads.intersects(g) or any(g.intersects(q) for q in s.used): return False
        s.used.append(g);return True
    def pave(s,name,area,up,col,mat=PLASTIC):
        """Covers an area with a thin skin that follows the land."""
        n=s.b.land
        for i in n.tree.query(area,predicate='intersects'):
            for q in getattr(n.tri[i].intersection(area),'geoms',[n.tri[i].intersection(area)]):
                if q.geom_type!='Polygon' or q.area<.3: continue
                (x0,y0),(x1,y1),(x2,y2)=n.co[i];h=np.linalg.solve([[x0,y0,1],[x1,y1,1],[x2,y2,1]],n.h[i])
                for t in shapely.constrained_delaunay_triangles(q).geoms:
                    s.skin(name,[(x,y,x*h[0]+y*h[1]+h[2]+up) for x,y in list(t.exterior.coords)[:3]],col,mat)
    def skin(s,name,corners,col,mat):
        """A triangle, .3 studs thick, as two wedges."""
        for c,r,z in hills.wedges(*[((x-s.b.cx)*SPM,z*SPM,-(y-s.b.cy)*SPM) for x,y,z in corners],.3):
            R=''.join(f'<R{k}{j}>{r[k][j]:.5g}</R{k}{j}>' for k in range(3) for j in range(3))
            s.b.f.setdefault(F,[]).append(s.b.item('WedgePart',f'<string name="Name">{name}</string><CoordinateFrame name="CFrame"><X>{c[0]:.2f}</X><Y>{c[1]:.3f}</Y><Z>{c[2]:.2f}</Z>{R}</CoordinateFrame><Vector3 name="size"><X>{z[0]:.2f}</X><Y>{z[1]+.06:.2f}</Y><Z>{z[2]+.06:.2f}</Z></Vector3><Color3uint8 name="Color3uint8">{0xFF000000|col[0]<<16|col[1]<<8|col[2]}</Color3uint8><bool name="Anchored">true</bool><bool name="CanCollide">false</bool><bool name="CanQuery">false</bool><bool name="CanTouch">false</bool><bool name="CastShadow">false</bool><token name="Material">{mat}</token><token name="TopSurface">0</token><token name="BottomSurface">0</token>'))
    # ---- buildings
    def shells(s):
        s.blocks=[]
        for g in s.houses:
            s.used.append(g.buffer(.3));c=g.centroid;row=next((r for r in ROWS if g.buffer(1.5).contains(LineString(r[:2]))),None)
            if row is None and c.x<2576 and c.y>-416 and g.area<430: s.pavilion(g);continue
            q=dict((z,k) for z,k in (((2620,-217),'diner'),((2629,-181),'kiosk')) if g.buffer(1).contains(Point(z)))
            if q:   # the railway dining car and a red kiosk, before the long wall on the east side of The Broadway
                m,u,L,W=frame(g.minimum_rotated_rectangle);u=u if u[1]<0 else (-u[0],-u[1]);n=(u[1],-u[0]);h=s.b.high(*m);at=lambda out,along=0:(m[0]+n[0]*(out-1.4)+u[0]*along,m[1]+n[1]*(out-1.4)+u[1]*along)
                if 'diner' in q.values(): s.long('diner',None,MAROON,CREAM,at,u,n,L,3.4,h)
                else: s.p('Kiosk',*m,1.5,(L,3,W),u,h=h,col=RED,solid=True);s.p('Kiosk roof',*m,3.05,(L+.6,.2,W+.8),u,h=h,col=DARK);s.p('Kiosk counter',*at(1.4+W/2),1.5,(L-1.5,1.2,.1),u,h=h,col=(255,232,180))
                continue
            if row is None and g.area<45 and -418<c.y<-365:   # white kiosks of the food court
                m,u,L,W=frame(g.minimum_rotated_rectangle);s.p('Kiosk',*m,1.3,(L,2.7,W),u,col=WHITE,solid=True);s.p('Kiosk counter',*m,1.25,(L-1,.9,W+.1),u,col=(60,64,68));s.tent(*m,u,max(L,W)+.6,2.7,(136,152,140),posts=False);continue
            H=row[2] if row else 4.5;lo=min(s.b.high(*p) for p in g.exterior.coords)-.4;top=s.b.high(c.x,c.y)+H;col=s.rnd.choice([CREAM,(210,204,192),(196,186,170)])
            if g.area<.75*g.minimum_rotated_rectangle.area:   # no simple block: a wall along every side, and a roof cut to the outline
                s.blocks.append(g);c=[*g.exterior.coords]
                for a,e in zip(c,c[1:]): s.p('Restaurant',(a[0]+e[0])/2,(a[1]+e[1])/2,0,(math.dist(a,e)+.2,top-lo,.3),unit(a,e),h=(lo+top)/2,col=col,mat=CONCRETE,solid=True)
                for t in shapely.constrained_delaunay_triangles(g).geoms: s.skin('Restaurant roof',[(x,y,top+.05) for x,y in list(t.exterior.coords)[:3]],(120,116,112),CONCRETE)
                continue
            for z in blocks(g):
                s.blocks.append(z)
                m,u,L,W=frame(z);s.p('Restaurant',*m,0,(L,top-lo,W),u,h=(lo+top)/2,col=col,mat=CONCRETE,solid=True);s.p('Restaurant roof',*m,0,(L-.5,.25,W-.5),u,h=top+.1,col=(120,116,112),mat=CONCRETE)
    def mcdonalds(s):
        """The first building on the boulevard. The outline is from the map data, the look a guess."""
        g=Polygon([(2480.9,-505.8),(2478.9,-502.8),(2469.6,-509.1),(2460.7,-496),(2463.8,-493.9),(2461.2,-490.1),(2479.5,-477.7),(2493,-497.6)]);s.used.append(g.buffer(1));u=unit((2461.2,-490.1),(2479.5,-477.7));n=(u[1],-u[0]);h=s.b.high(2478,-493)
        for x,y,L,W in((2478.6,-491.6,22.1,17.5),(2468.3,-499.2,11,11.6)):
            s.p('Restaurant',x,y,2.4,(L,5.4,W),u,h=h,col=(96,70,56),mat=CONCRETE,solid=True);s.p('Red band',x,y,4.4,(L+.1,.9,W+.1),u,h=h,col=(120,26,32));s.p('Restaurant roof',x,y,5.15,(L+.5,.3,W+.5),u,h=h,col=(52,50,50),mat=CONCRETE)
        c=(2478.6+n[0]*8.75,-491.6+n[1]*8.75);at=lambda e,o:(c[0]+u[0]*e+n[0]*o,c[1]+u[1]*e+n[1]*o)
        s.p('Shop glass',*at(3,.06),1.6,(14,2.9,.14),u,h=h,col=(255,232,180));s.p('Door',*at(3,.15),1.25,(2.2,2.4,.1),u,h=h,col=DARK);s.p('Canopy',*at(3,1),3.3,(15,.22,2.2),u,h=h,col=YELLOW)
        s.p('Sign',*at(3,.25),4.3,(8,1.3,.3),u,h=h,col=RED,kids=s.b.both("McDonald's",col=WHITE));s.names+=1
        e=(2478.6+u[0]*11.05,-491.6+u[1]*11.05);s.p('Shop glass',*e,1.6,(12,2.9,.14),n,h=h,col=(255,232,180));s.p('Sign',e[0]+u[0]*.2,e[1]+u[1]*.2,4.3,(8,1.3,.3),n,h=h,col=RED,kids=s.b.both("McDonald's",col=WHITE))
    def pavilion(s,g):
        m,u,L,W=frame(g.minimum_rotated_rectangle);n=(-u[1],u[0]);h=s.b.high(*m);at=lambda a,c:(m[0]+u[0]*a+n[0]*c,m[1]+u[1]*a+n[1]*c)
        s.p('Pavilion floor',*m,.1,(L,.3,W),u,h=h,col=(170,140,104),mat=WOOD)
        for a in(-1,1):
            for c in(-1,1): s.p('Pavilion post',*at(a*(L/2-.5),c*(W/2-.5)),1.6,(.22,3.2,.22),u,h=h,col=(96,66,44),mat=WOOD,solid=True)
            pitch=math.atan2(1.9,W/2+.6);s.p('Pavilion roof',*at(0,a*(W/4+.3)),4.05,(L+1.2,.2,(W/2+.6)/math.cos(pitch)+.1),u,h=h,roll=-a*pitch,col=TILE,mat=BRICK)
        for a in np.arange(-L/2+2,L/2-1.4,3.4):
            for c in((-W/4,W/4) if W>7 else (0,)): s.table(*at(a,c),u,h+.25,benches=True)
    def table(s,x,y,u,h=None,benches=False,shade=None):
        n=(-u[1],u[0]);h=s.b.high(x,y) if h is None else h
        if benches:
            s.p('Table',x,y,.72,(1.7,.08,.85),u,h=h,col=(140,96,60),mat=WOOD)
            s.p('Table leg',x,y,.35,(1.1,.7,.1),u,h=h,col=(110,74,48),mat=WOOD);s.p('Table leg',x,y,.2,(.1,.4,1.8),u,h=h,col=(110,74,48),mat=WOOD)
            for c in(-.75,.75): s.p('Table bench',x+n[0]*c,y+n[1]*c,.42,(1.7,.08,.35),u,h=h,col=(120,80,50),mat=WOOD)
        else:
            c=s.rnd.choice([(60,60,64),(150,100,60),(180,50,44)]);s.p('Table',x,y,.74,(.8,.06,.8),u,h=h,col=(238,234,226))
            if not shade: s.p('Table leg',x,y,.36,(.1,.72,.1),u,h=h,col=(70,70,74))
            for a in(-.8,.8): s.p('Chair',x+u[0]*a,y+u[1]*a,.24,(.42,.48,.42),u,h=h,col=c);s.p('Chair back',x+u[0]*a*1.24,y+u[1]*a*1.24,.66,(.06,.5,.42),u,h=h,col=c)
            if s.rnd.random()<.3: s.person(x+u[0]*.8,y+u[1]*.8,(-u[0],-u[1]),h,seated=True)
        if shade: s.p('Umbrella pole',x,y,1.3,(.07,2.6,.07),h=h,col=(230,230,226));s.p('Umbrella',x,y,2.55,(2.7,.14,2.7),u,h=h,col=shade)
    def person(s,x,y,u,h=None,seated=False):
        h=(s.b.high(x,y) if h is None else h)-(.35 if seated else 0);s.people+=1
        if not seated: s.p('Legs',x,y,.4,(.24,.8,.34),u,h=h,col=s.rnd.choice([(40,44,56),(74,66,58),(50,60,90)]))
        s.p('Body',x,y,1.12,(.28,.64,.46),u,h=h,col=s.rnd.choice([(60,90,140),(170,60,60),(230,228,220),(70,120,90),(210,170,80),(120,90,140),(50,52,58)]));s.p('Head',x,y,1.58,(.28,)*3,h=h,col=s.rnd.choice([(176,130,96),(176,130,96),(200,170,160),(60,60,70)]),shape=BALL)
    def rows(s):
        for a,b,H,style,units in ROWS:
            u=unit(a,b);n=(u[1],-u[0]);w=math.dist(a,b)/len(units);c=((a[0]+b[0])/2,(a[1]+b[1])/2)
            g=min(s.houses,key=lambda q:q.distance(Point(c[0]-n[0],c[1]-n[1])));hc=s.b.high(g.centroid.x,g.centroid.y)+H
            for i,q in enumerate(units):
                k=(i+.5)*w;x,y=a[0]+u[0]*k,a[1]+u[1]*k
                # the walls are simple blocks that can stand out a little from the outline: put the front on the outermost one
                strip=Polygon([(x+u[0]*e+n[0]*o,y+u[1]*e+n[1]*o) for e,o in((-w/2+.3,-2),(w/2-.3,-2),(w/2-.3,4),(-w/2+.3,4))]);far=max([(X-x)*n[0]+(Y-y)*n[1] for z in s.blocks if z.intersects(strip) for X,Y in getattr(z.intersection(strip),'exterior',LineString()).coords]+[0]);x,y=x+n[0]*far,y+n[1]*far
                h=s.b.high(x+n[0],y+n[1]);top=hc-h;at=lambda out,along=0:(x+n[0]*out+u[0]*along,y+n[1]*out+u[1]*along);name,back,ink,look=q or U(None,s.rnd.choice([(196,60,40),(40,100,80),(70,70,76),(190,140,70)]));wall=look.get('wall') or s.rnd.choice(WALLS);kind=look.get('kind')
                wide=min(w-1,9)
                if style=='plain': s.long(kind,name,back,ink,at,u,n,w,top,h);continue
                if style=='broadway':
                    # brick and plaster fronts of different heights, with upstairs windows and a cornice, like a street in New York
                    t=top+s.rnd.choice([.3,.9,1.5]);col=wall;s.p('Front',*at(.15),t/2-.2,(w-.06,t+.4,.3),u,h=h,col=col,mat=BRICK,solid=True);s.p('Cornice',*at(.3),t,(w-.06,.35,.7),u,h=h,col=s.rnd.choice([WHITE,DARK,CREAM]))
                    for e in((-.3,0,.3) if w>8 else (-.24,.24)): s.p('Window',*at(.32,e*w),5.3,(1.5,2,.1),u,h=h,col=(255,226,160) if s.rnd.random()<.4 else GLASS)
                    if look.get('frames'): s.p('Balcony',*at(.75,.1*w),4.2,(w*.6,.12,1.2),u,h=h,col=DARK,mat=METAL);s.p('Balcony rail',*at(1.3,.1*w),4.75,(w*.6,.9,.08),u,h=h,col=look['frames'],mat=METAL)
                elif style=='grand':
                    s.p('Front',*at(.15),top/2,(w-.1,top,.3),u,h=h,col=(222,206,178),solid=True);s.p('Porch roof',*at(1.4),top+.1,(w,.5,4),u,h=h,col=(60,48,42),mat=WOOD)
                    for e in(-.5,.5): s.p('Column',*at(.7,e*(w-1)),top/2-.4,(.8,top-.8,.8),u,h=h,col=(214,196,166))
                    for e in(-.2,.2): s.p('Window',*at(.32,e*w),6.8,(2,3.4,.1),u,h=h,col=GLASS)
                elif style=='glass':
                    s.p('Front',*at(.1),top/2,(w-.3,top-.4,.2),u,h=h,col=(150,184,196));[s.p('Glass frame',*at(.22,e*w),top/2,(.14,top,.14),u,h=h,col=WHITE) for e in(-.48,-.16,.16,.48)]
                else:
                    s.p('Front',*at(.12),top/2,(w-.15,top,.24),u,h=h,col=wall,solid=True)
                    if kind=='slats': s.p('Slat box',*at(.7),top-1.2,(w-.3,2.4,1),u,h=h,col=(160,112,62),mat=WOOD);[s.p('Slat',*at(1.24,e*w),top-1.2,(.12,2.4,.08),u,h=h,col=(110,72,40),mat=WOOD) for e in(-.4,-.2,0,.2,.4)]
                    if kind=='terrace top': s.p('Terrace opening',*at(.28),top-1.2,(w-.8,1.7,.1),u,h=h,col=(50,42,38));s.p('Terrace rail',*at(.4),top-1.8,(w-.6,.7,.1),u,h=h,col=(140,96,60),mat=WOOD)
                    if kind=='saw': [s.p('Saw roof',*at(.5,(j-1.5)*w/4),top+.35,(w/4,.15,2.6),u,h=h,pitch=.3,col=(214,216,214)) for j in range(4)]
                    if kind=='vases':
                        for e in(-.42,.42): s.p('Vase',*at(1.6,e*w),.8,(1.1,1.1,1.1),u,h=h,col=(236,240,246),shape=BALL);s.p('Vase band',*at(1.6,e*w),.8,(1.16,.3,.8),u,h=h,col=(40,80,170));s.p('Vase neck',*at(1.6,e*w),1.5,(.45,.7,.45),u,h=h,col=(236,240,246))
                    if look.get('roof'):
                        # a low tiled roof that comes down over the front, in two steps
                        for z,o,q_ in((top-.35,.9,2.6),(top+.65,-1.1,3.4)): s.p('Skirt roof',*at(o),z,(w+.1,.18,q_),u,h=h,roll=.42,col=look['roof'],mat=BRICK)
                    if top>5.8 and style=='row' and not kind: s.p('Window band',*at(.26),top-.95,(w-1.4,1,.1),u,h=h,col=GLASS)
                if style!='glass': s.p('Shop glass',*at(.34),1.45,(wide,2.7,.1),u,h=h,col=(255,232,180) if s.rnd.random()<.35 else (62,80,92))
                s.p('Door',*at(.42,s.rnd.choice([-.25,.25])*wide),1.15,(1.6,2.3,.08),u,h=h,col=s.rnd.choice([DARK,(96,62,40),(150,40,36)]))
                if name:
                    hi=min(1.25,wide/(len(name)*.55));s.p('Sign',*at(.5),6.9 if look.get('up') else 3.55,(max(2.6,min(wide,hi*len(name)*.66)),hi,.2),u,h=h,col=back,kids=s.b.both(name,col=ink));s.names+=1
                if style!='grand': s.p('Shop awning',*at(1.1),2.85,(wide,.12,1.6),u,h=h,roll=.22,col=look.get('awning') or WHITE if look.get('striped') else look.get('awning') or (back if name else s.rnd.choice([(170,50,44),(50,96,84),(214,190,140),(70,74,84)])))
                if look.get('striped'): [s.p('Awning stripe',*at(1.1,e*wide),2.87,(wide*.09,.14,1.62),u,h=h,roll=.22,col=look['striped']) for e in(-.4,-.2,0,.2,.4)]
                # seats in front
                if style in('row','terrace') and s.spot(*at(2.6),u,wide,2.2):
                    for e in((-.28,.28) if wide>6 else (0,)): s.table(*at(2.6,e*wide),u,shade=s.rnd.choice([None,(200,50,44),(236,226,200),(40,90,80)]))
                elif style=='broadway':
                    if s.spot(*at(1.7,.22*w),u,2.6,1.4): s.table(*at(1.7,.22*w),u)
                    if s.spot(*at(1.4,-.36*w),u,1.1,.9): s.p('Planter',*at(1.4,-.36*w),.35,(1,.7,.6),u,h=h,col=(90,84,80),mat=CONCRETE);s.p('Bush',*at(1.4,-.36*w),1,(1,)*3,h=h,col=(70,112,56),mat=GRASS,shape=BALL)
    def long(s,kind,name,back,ink,at,u,n,w,top,h):
        """The long halls on the east side of The Broadway."""
        col={'clapboard':(244,244,240),'mural':(110,186,214),'cinema':(66,62,66)}.get(kind,BOX);kind=='diner' or s.p('Front',*at(.12),top/2,(w+.02,top,.24),u,h=h,col=col,solid=True);sign=lambda z,hi,o=.4:s.p('Sign',*at(o),z,(min(w-1,max(3,hi*len(name)*.66)),hi,.2),u,h=h,col=back,kids=s.b.both(name,col=ink))
        if kind=='clapboard':
            for z in(1.2,2.4,3.6,4.8,6): s.p('Board line',*at(.26),z,(w,.06,.06),u,h=h,col=(206,208,206))
            s.p('Trim',*at(.3),6.6,(w,.25,.12),u,h=h,col=RED);s.p('Trim',*at(.3),6.35,(w,.2,.12),u,h=h,col=(30,120,70));s.p('Space mural',*at(.26),top-.9,(w-.2,1.5,.08),u,h=h,col=(38,34,84))
            for e in(-.3,.3): s.p('Shop glass',*at(.34,e*w),1.5,(2.6,2.4,.1),u,h=h,col=(255,232,180))
        if kind=='mural':   # a painted city: towers of many colours under a light sky
            for i in range(9): hi=s.rnd.uniform(2,5.6);s.p('Mural',*at(.27,(i-4)*w/9.4),hi/2+.3,(w/10,hi,.06),u,h=h,col=s.rnd.choice([RED,YELLOW,ORANGE,TEAL,PINK,BLUE,(130,80,160)]));s.p('Mural',*at(.31,(i-4)*w/9.4),hi*.6,(w/22,hi*.5,.05),u,h=h,col=s.rnd.choice([WHITE,YELLOW,NAVY]))
        if kind=='cinema':
            s.p('Cinema canopy',*at(1.4),3.7,(w-.6,1.3,2.8),u,h=h,col=RED);s.p('Film titles',*at(2.84),3.75,(w-1.2,.95,.1),u,h=h,col=WHITE);s.p('Shop glass',*at(.34),1.45,(w-2,2.6,.1),u,h=h,col=(255,232,180))
            for i in range(6): s.p('Bulb',*at(2.6,(i-2.5)*w/6.6),2.98,(.22,)*3,h=h,col=WARM,mat=NEON,shape=BALL)
        if kind=='shop':
            s.p('Shop glass',*at(.34),1.6,(w-.6,3,.1),u,h=h,col=(40,48,54));s.p('Glass canopy',*at(1.3),3.4,(w-.6,.1,2.2),u,h=h,col=(170,204,210),clear=.3)
            if name: sign(4.5,1.3);s.names+=1
        if kind=='diner':   # an old railway dining car
            for z,hi,c,o in((.7,1.1,(120,26,34),1.4),(1.4,.3,CREAM,1.42),(2.05,1,GLASS,1.36),(2.75,.4,STEEL,1.42)): s.p('Diner',*at(o),z,(w-.6,hi,2.4),u,h=h,col=c,mat=METAL if c==STEEL else PLASTIC,solid=True)
            s.p('Diner roof',*at(1.4),2.95,(w-.6,1.1,2.3),u,h=h,col=STEEL,mat=METAL,pitch=0);[s.p('Diner rib',*at(2.64,e*w),2.05,(.12,1,.08),u,h=h,col=STEEL,mat=METAL) for e in(-.36,-.18,0,.18,.36)]
    def tent(s,x,y,u,size,up,col,posts=True):
        """A square roof on four posts that comes to a point."""
        h=s.b.high(x,y);n=(-u[1],u[0])
        if posts: [s.p('Tent post',x+u[0]*a+n[0]*c,y+u[1]*a+n[1]*c,up/2,(.16,up,.16),u,h=h,col=WHITE,mat=METAL,solid=True) for a in(-size/2+.2,size/2-.2) for c in(-size/2+.2,size/2-.2)]
        for i,k in enumerate((1.1,.78,.46,.18)): s.p('Tent roof',x,y,up+.2+i*.42,(size*k,.44,size*k),u,h=h,col=col)
    def food_court(s):
        """The way in between the front buildings: blue tents, a red sail and lanterns."""
        u=unit((2581,-422.5),(2600.7,-407.3));n=(u[1],-u[0]);x,y=2590,-418.5
        for e in(-3.6,3.6): s.tent(x+u[0]*e,y+u[1]*e,u,5.2,3.4,NAVY)
        h=s.b.high(x,y)
        X,Y=2576,-397;h=s.b.high(X,Y);s.p('Mast',X,Y,5,(.3,10,.3),h=h,col=(96,66,44),mat=WOOD,solid=True);s.p('Sign',X+u[0]*.4,Y+u[1]*.4,4.3,(8,.9,.2),u,h=h,col=NAVY,kids=s.b.both('BANDAR DJAKARTA',col=WHITE));s.names+=1;s.p('Sail',X+u[0]*2,Y+u[1]*2,7,(3.8,4.6,.15),u,h=h,col=RED);s.p('Sail',X+u[0]*1.2,Y+u[1]*1.2,9.6,(2.2,.9,.15),u,h=h,col=RED)
        a,c=(2583,-396),(2592,-390);v=unit(a,c);h=s.b.high(*a)
        for z,o in((2.9,0),(2.9,1)):
            q=a if not o else c;s.p('Lantern frame',*q,1.7,(.2,3.4,.2),v,h=h,col=RED,solid=True)
        s.p('Lantern frame',(a[0]+c[0])/2,(a[1]+c[1])/2,3.5,(math.dist(a,c)+.3,.2,.3),v,h=h,col=RED)
        for i in range(8): k=(i+.5)/8;s.p('Red lantern',a[0]+(c[0]-a[0])*k,a[1]+(c[1]-a[1])*k,3,(.55,)*3,h=h,col=(226,40,40),mat=NEON,shape=BALL)
    # ---- the street with the lanterns, and the gates
    def broadway(s):
        l=LineString(BROADWAY);d=5;C=((214,70,60),(255,214,140),(250,240,220));s.used.append(l.buffer(2.6))
        while d<l.length:
            p=l.interpolate(d);u=unit(l.interpolate(d-2).coords[0],l.interpolate(min(l.length,d+2)).coords[0]);n=(-u[1],u[0]);h=s.b.high(p.x,p.y);s.p('Lantern wire',p.x,p.y,5.9,(11,.05,.05),n,h=h,col=DARK)
            for k,a in enumerate((-3.4,0,3.4)): s.p('Lantern',p.x+n[0]*a,p.y+n[1]*a,5.45,(.7,)*3,h=h,col=C[(k+int(d))%3],mat=NEON,shape=BALL)
            d+=9.5
        w=(NAVY,YELLOW,RED,TEAL)
        for k,d in enumerate(np.arange(14,l.length-6,28.5)):   # coloured pennants between the lanterns
            p=l.interpolate(d);q=l.interpolate(d+1);n=unit((p.y,-p.x),(q.y,-q.x));h=s.b.high(p.x,p.y);s.p('Pennant wire',p.x,p.y,6.3,(11,.04,.04),n,h=h,col=DARK)
            for i in range(8): e=(i-3.5)*1.3;s.p('Pennant',p.x+n[0]*e,p.y+n[1]*e,6.05,(.42,.42,.04),n,h=h,col=w[(i+k)%4])
        for d in np.arange(8,l.length-6,24):   # black street lamps with two arms
            p=l.interpolate(d);q=l.interpolate(d+1);v=unit((p.y,-p.x),(q.y,-q.x))
            for e in(-1,1):
                x,y=p.x+v[0]*3.1*e,p.y+v[1]*3.1*e;h=s.b.high(x,y);s.p('Lamp post',x,y,2.3,(.16,4.6,.16),h=h,col=BLACK,mat=METAL);s.p('Lamp arm',x,y,4.3,(1.4,.1,.1),v,h=h,col=BLACK,mat=METAL)
                for o in(-.7,.7): s.p('Lamp',x+v[0]*o,y+v[1]*o,4.55,(.42,)*3,h=h,col=WARM,mat=NEON,shape=BALL)
        # the big letters before a brick wall, and the stage under a tent, both on the west side
        x,y=2617.5,-160;u=unit((2629,-163),(2634,-142));n=(-u[1],u[0]);h=s.b.high(x,y);s.p('Brick wall',x+n[0]*1.2,y+n[1]*1.2,1.7,(13,3.4,.35),u,h=h,col=(118,64,50),mat=BRICK,solid=True)
        for e in(-6.4,-2.1,2.1,6.4): s.p('Wall post',x+n[0]*1.1+u[0]*e,y+n[1]*1.1+u[1]*e,1.8,(.5,3.6,.6),u,h=h,col=(140,140,140),mat=CONCRETE)
        s.p('Broadway letters',x+n[0]*.6,y+n[1]*.6,2.1,(11.6,2.2,.2),u,h=h,col=(92,50,40),kids=s.b.both('BROADWAY',col=(236,30,36)));s.names+=1;s.used.append(Point(x,y).buffer(7))
        for i in range(12): s.p('Bulb',x+u[0]*(i-5.5)*1.03-n[0]*.0+n[0]*.4,y+u[1]*(i-5.5)*1.03+n[1]*.4,3.35,(.2,)*3,h=h,col=WARM,mat=NEON,shape=BALL)
        x,y=2602,-222.5;u=unit((2606,-229),(2609.4,-219.6));h=s.b.high(x,y)
        if s.spot(x,y,u,7,7): s.p('Stage',x,y,.35,(6.6,.7,6),u,h=h,col=(60,56,54),mat=WOOD,solid=True);s.tent(x,y,u,7.4,4.2,CREAM);s.p('Stage back',x+(-u[1])*2.9,y+u[0]*2.9,2.4,(6.4,3.4,.2),u,h=h,col=(40,36,44))
    def gate(s,x,y,u):
        """A lane with a lift barrier and a green ticket machine under a white canopy on one post. u: along the lane."""
        n=(-u[1],u[0]);h=s.b.high(x,y);q=x+n[0]*2.3,y+n[1]*2.3;s.p('Gate post',*q,1.9,(.25,3.8,.25),u,h=h,col=WHITE,mat=METAL)
        for e,t in((-1.5,-.16),(1.5,.16)): s.p('Gate canopy',x+n[0]*(.6+e),y+n[1]*(.6+e),3.85,(3.4,.12,3.1),u,h=h,roll=t,col=(244,246,246))
        s.p('Ticket machine',q[0]-u[0]*1.2,q[1]-u[1]*1.2,.8,(.6,1.6,.5),u,h=h,col=(40,150,80));s.p('Barrier post',*q,.55,(.35,1.1,.4),u,h=h,col=(230,190,60));s.p('Barrier',x+n[0]*2,y+n[1]*2,2.3,(.1,3,.12),u,h=h,col=(220,60,50))
    # ---- the garden
    def garden(s):
        g=Polygon(GARDEN).difference(shapely.union_all([q.buffer(3.6) for q in s.houses]));g=max(getattr(g,'geoms',[g]),key=lambda q:q.area).simplify(1);s.pave('Lawn',g,.08,(96,150,74),GRASS);B=s.b
        x,y=2664,-192.5;u=(1,0);h=B.high(x,y)
        if s.spot(x,y,u,11,6,g.buffer(4)):
            s.p('Stage',x,y,.35,(10,.8,5),u,h=h,col=(70,50,40),mat=WOOD,solid=True);s.p('Stage back',x,y+2.4,2.6,(10,3.8,.25),u,h=h,col=(30,30,34));s.p('Stage roof',x,y,4.7,(10.8,.2,6),u,h=h,col=DARK,mat=METAL)
            for e in(-5,5): s.p('Stage post',x+e,y-2.6,2.4,(.25,4.6,.25),h=h,col=STEEL,mat=METAL,solid=True)
            for e in(-3.6,3.6): s.p('Speaker',x+e,y-1.8,1.4,(.8,1.3,.7),h=h,col=(20,20,22))
        for i in range(24):
            x,y=2664+s.rnd.uniform(-10,10),-206+s.rnd.uniform(-7,7)
            if s.spot(x,y,(1,0),1.5,1.5,g): s.p('Bean bag',x,y,.35,(1.1,)*3,col=s.rnd.choice([RED,YELLOW,BLUE,ORANGE,TEAL,PINK]),shape=BALL)
        x,y=2669,-226;h=B.high(x,y)
        if s.spot(x,y,(1,0),8,8,g):   # the carousel
            up=dict(pitch=math.pi/2,shape=CYL);s.p('Carousel floor',x,y,.25,(.4,7,7),h=h,col=(214,170,90),**up);s.p('Carousel pole',x,y,2.2,(4,.9,.9),h=h,col=(240,226,190),**up);s.p('Carousel roof',x,y,4.1,(.5,7.4,7.4),h=h,col=RED,**up);s.p('Carousel roof',x,y,4.55,(.5,5,5),h=h,col=CREAM,**up);s.p('Carousel roof',x,y,5,(.5,2.4,2.4),h=h,col=RED,**up)
            for i in range(6): a=i*math.pi/3;X,Y=x+2.6*math.cos(a),y+2.6*math.sin(a);v=(-math.sin(a),math.cos(a));s.p('Carousel horse',X,Y,1.3,(1.2,.55,.4),v,h=h,col=s.rnd.choice([WHITE,(230,190,120),(120,80,50)]));s.p('Carousel bar',X,Y,2.2,(.07,3.4,.07),h=h,col=(236,200,90),mat=METAL)
        for x,y,c in((2657,-243,YELLOW),(2668,-243,BLUE)):
            h=B.high(x,y)
            if s.spot(x,y,(1,0),6,2,g): s.p('Slide tower',x-1.8,y,1.1,(1.3,2.2,1.3),h=h,col=RED,solid=True);s.p('Slide',x+.7,y,1.15,(4.3,.14,.9),h=h,pitch=-.5,col=c);s.p('Slide roof',x-1.8,y,3.5,(1.7,.2,1.7),h=h,col=c);[s.p('Slide post',x-1.8+e,y+e,2.8,(.1,1.4,.1),h=h,col=WHITE) for e in(-.6,.6)]
        for i in range(14):
            x,y=s.rnd.uniform(2646,2677),s.rnd.uniform(-264,-188);s.tree(x,y,1,where=g)
    def rain_tree(s,x,y,where=SITE):
        """The old trees along the boulevard: a thick trunk and a very wide, flat crown."""
        if not s.spot(x,y,(1,0),1.7,1.7,where): return False
        k=s.rnd.uniform(.9,1.15);h=s.b.high(x,y);col=s.rnd.choice([(58,96,48),(66,104,50),(52,88,46)]);s.p('Tree trunk',x,y,2.6*k,(.9,5.4*k,.9),h=h,col=(92,78,62),mat=WOOD,solid=True);s.p('Tree climber',x,y,1.6*k,(1.05,1.6,1.05),h=h,col=(72,120,56),mat=GRASS)
        for i in range(4): a=i*math.pi/2+s.rnd.uniform(-.4,.4);s.p('Tree crown',x+2.7*k*math.cos(a),y+2.7*k*math.sin(a),6.8*k+s.rnd.uniform(-.3,.5),(5.2*k,)*3,h=h,col=col,mat=GRASS,shape=BALL)
        return True
    def tree(s,x,y,k=1,palm=False,where=SITE):
        if not s.spot(x,y,(1,0),1.5,1.5,where): return False
        k*=s.rnd.uniform(.85,1.2);h=s.b.high(x,y)
        if palm:
            s.p('Palm trunk',x,y,3.2*k,(.32,6.6*k,.32),h=h,col=(146,134,114),mat=WOOD,solid=True)
            for a in(.3,1.35,2.4): s.p('Palm leaves',x,y,6.5*k,(4.8*k,.14,.9),(math.cos(a),math.sin(a)),h=h,col=(76,124,62),mat=GRASS)
        else: s.p('Tree trunk',x,y,1.5*k,(.35,3.2*k,.35),h=h,col=(104,84,66),mat=WOOD,solid=True);s.p('Tree crown',x,y,4.4*k,(4.4*k,)*3,h=h,col=s.rnd.choice([(66,108,52),(76,120,58),(58,98,50)]),mat=GRASS,shape=BALL)
        return True
    # ---- the car park
    def lamp(s,x,y,u):
        if s.spot(x,y,u,.7,.7): h=s.b.high(x,y);s.p('Lamp post',x,y,2.6,(.14,5.2,.14),h=h,col=DARK,mat=METAL);s.p('Lamp',x,y,5.3,(.55,)*3,h=h,col=WARM,mat=NEON,shape=BALL)
    def car(s,x,y,u):
        h=s.b.high(x,y)+.06;c=s.rnd.choice([(236,236,234),(236,236,234),(40,42,46),(150,154,160),(150,30,34),(52,70,104),(200,190,170)]);tall=s.rnd.choice([1.5,1.7,1.8])
        s.p('Parked car',x,y,.68,(4.2,.72,1.72),u,h=h,col=c,solid=True);s.p('Parked car glass',x-u[0]*.2,y-u[1]*.2,tall-.4,(2.6,.6,1.56),u,h=h,col=(40,48,56));s.p('Parked car roof',x-u[0]*.25,y-u[1]*.25,tall-.08,(2.2,.1,1.5),u,h=h,col=c)
        for e in(-1.3,1.3): s.p('Car wheels',x+u[0]*e,y+u[1]*e,.3,(.62,.62,1.76),u,h=h,col=(26,26,28))
    def parking(s,a,b,side,every=2.6,full=.6):
        """Bays along a line from a to b; the cars stand on its left (side 1) or right (-1)."""
        u=unit(a,b);n=(-u[1]*side,u[0]*side);L=math.dist(a,b);k=0
        while k+every<=L:
            x,y=a[0]+u[0]*(k+every/2)+n[0]*2.5,a[1]+u[1]*(k+every/2)+n[1]*2.5;k+=every
            if not s.spot(x,y,n,5,every-.1): continue
            s.bays+=1;s.b.lay(F,'Bay line',(x-u[0]*every/2-n[0]*2.4,y-u[1]*every/2-n[1]*2.4),(x-u[0]*every/2+n[0]*2.4,y-u[1]*every/2+n[1]*2.4),.12,.05,.075,col=(232,232,228))
            if s.rnd.random()<full: s.car(x,y,n if s.rnd.random()<.6 else (-n[0],-n[1]))
    def motorbikes(s,a,b):
        u=unit(a,b);v=(-u[1],u[0]);k=.4
        while k<math.dist(a,b):
            x,y=a[0]+u[0]*k,a[1]+u[1]*k;k+=.95
            if s.rnd.random()<.2 or not s.spot(x,y,v,1.9,.7): continue
            h=s.b.high(x,y)+.06;c=s.rnd.choice([(180,36,40),(40,44,52),(230,230,228),(40,90,160),(90,94,100)]);s.p('Parked motorbike',x,y,.62,(1.1,.42,.32),v,h=h,col=c);s.p('Parked motorbike',x+v[0]*.55,y+v[1]*.55,.85,(.14,.5,.62),v,h=h,col=c);s.p('Parked motorbike wheels',x,y,.28,(1.75,.54,.12),v,h=h,col=(26,26,28));s.bikes+=1
    def entrance(s):
        for x,y,u in((2642.5,-424,unit((2649,-432),(2643,-426))),(2649.5,-419,unit((2650,-421),(2655,-427))),(2542.5,-482.5,unit((2547,-489),(2541,-481))),(2555,-485.7,unit((2554,-485),(2559,-491)))): s.gate(x,y,u)
        # the grey tower beside the east gate, with a screen
        x,y=2657.6,-412.8;u=unit((2589,-447),(2638,-409));h=s.b.high(x,y);s.p('Sign tower',x,y,3.4,(4.2,6.8,1),u,h=h,col=(120,122,126),mat=CONCRETE,solid=True);s.p('Screen',x,y,5.1,(3.8,2.6,1.1),u,h=h,col=(70,150,210),mat=NEON);s.p('Ad strip',x,y,3.2,(3.8,.7,1.1),u,h=h,col=NAVY)
        s.p('Tower name',x,y,1.6,(3.9,1,1.12),u,h=h,col=(104,106,110),kids=s.b.both('The Flavor Bliss',col=(214,216,220)))
        # the zebra with its lights beside the stop
        a,c=(2601.5,-468.5),(2619,-484);v=unit((2583,-482),(2622,-453));w=unit(a,c);B=s.b
        for l,e in zip(B.lines_,B.edges):
            if e['r'].get('name')!='Jalan Alam Sutera Boulevard' or e['r']['kind']!='primary': continue
            g=l.intersection(LineString([(a[0]-w[0]*8,a[1]-w[1]*8),(c[0]+w[0]*8,c[1]+w[1]*8)]))
            if g.is_empty: continue
            g=g.centroid;v=unit(*l.coords);m=(-v[1],v[0])
            for t in np.arange(-e['w']/2+.6,e['w']/2-.3,1): X,Y=g.x+m[0]*t,g.y+m[1]*t;B.lay(F,'Zebra',(X-v[0]*1.6,Y-v[1]*1.6),(X+v[0]*1.6,Y+v[1]*1.6),.5,.04,bus_up()+.02,col=(238,238,234))
            for t in(1 if m[1]>m[0] else -1,): X,Y=g.x+m[0]*t*(e['w']/2+.9)+v[0]*2.2,g.y+m[1]*t*(e['w']/2+.9)+v[1]*2.2;s.p('Signal pole',X,Y,1.6,(.12,3.2,.12),col=STEEL,mat=METAL);s.p('Signal head',X,Y,3.1,(.3,.9,.3),v,col=(24,26,28));s.p('Signal light',X-v[0]*.16,Y-v[1]*.16,2.9,(.05,.24,.24),v,col=(40,220,110),mat=NEON)
        # a cash machine with zigzag walls
        x,y=2683,-380;s.p('Cash machine',x,y,1.4,(2.4,2.8,2.4),col=WHITE,solid=True);s.p('Cash machine roof',x,y,2.95,(2.7,.35,2.7),col=BLUE);[s.p('Cash machine stripe',x,y,z,(2.44,.22,2.44),col=BLACK) for z in(.6,1.2,1.8,2.4)]
        for x,y in((2637,-455),(2649,-446),(2662,-437)):   # fountains between the two halves of the boulevard
            if min(l.distance(Point(x,y))-e['w']/2 for l,e in zip(s.b.lines_,s.b.edges))<3.2: continue
            h=s.b.high(x,y);up=dict(pitch=math.pi/2,shape=CYL,h=h);s.p('Fountain rim',x,y,.3,(.7,5.4,5.4),col=(206,200,188),mat=CONCRETE,solid=True,**up);s.p('Fountain water',x,y,.4,(.6,4.8,4.8),col=(110,170,190),**up);s.p('Fountain jet',x,y,1.6,(2.6,.35,.35),col=(214,236,244),clear=.35,**up);s.fountains+=1
    def build(s):
        s.names=s.bays=s.bikes=s.fountains=s.people=0;b=s.b;out=SITE.difference(shapely.union_all([q.buffer(-1) for q in s.houses]));street=LineString(BROADWAY).buffer(5,cap_style='flat',join_style='mitre')
        s.pave('Car park',SITE.simplify(.5),.045,(92,94,98));s.shells();s.mcdonalds();s.entrance();s.broadway();s.rows()
        l=LineString(BROADWAY)
        for a,c in zip(BROADWAY,BROADWAY[1:]):
            u=unit(a,c);b.lay(F,'Broadway pavement',a,c,9,.1,.075,col=(196,192,184),mat=CONCRETE,extend=.6);b.lay(F,'Broadway street',a,c,4.4,.1,.095,col=(52,52,56),extend=.6)
            for t in(-2,2): b.lay(F,'Broadway line',(a[0]-u[1]*t,a[1]+u[0]*t),(c[0]-u[1]*t,c[1]+u[0]*t),.12,.05,.11,col=(236,236,232),extend=.1)
        for d in(60,150,225): 
            for e in np.arange(-1.6,1.7,.8): p=l.interpolate(d);q=l.interpolate(d+1.8);u=unit(p.coords[0],q.coords[0]);b.lay(F,'Zebra',(p.x-u[1]*e,p.y+u[0]*e),(q.x-u[1]*e,q.y+u[0]*e),.42,.05,.115,col=(238,238,234))
        s.garden();s.food_court()
        # rows of bays: along the restaurants in the east, in front of the south side and beside the boulevard
        s.parking((2721,-300),(2720,-172),-1);s.parking((2731,-292),(2731,-180),-1,full=.5);s.parking((2720.5,-172),(2721,-300),-1,full=.7)
        s.parking((2602,-346),(2636,-354),1);s.parking((2640,-345),(2672,-343),1,full=.8);s.parking((2664,-374),(2676,-346),-1);s.parking((2682,-365),(2703,-340),-1);s.parking((2538,-458),(2590,-421),1,full=.7);s.parking((2596,-420),(2634,-393),1,full=.7);s.parking((2530,-330),(2574,-339),1);s.parking((2690,-60),(2738,-74),-1);s.parking((2735,-90),(2726,-140),1)
        s.motorbikes((2634,-340),(2612,-336));s.motorbikes((2595,-151),(2616,-146));s.motorbikes((2676,-338),(2690,-334));s.motorbikes((2529,-452),(2541,-456));s.motorbikes((2640,-392),(2660,-380));s.motorbikes((2684,-181),(2708,-183))
        for d in np.arange(12,l.length-8,16): p=l.interpolate(d);q=l.interpolate(d+1);s.person(p.x+s.rnd.uniform(-2,2),p.y,(q.x-p.x,q.y-p.y) if s.rnd.random()<.5 else (p.x-q.x,p.y-q.y))
        # the footpath from the bus stop
        x,y,_=b.places[0]['stand'];c=LineString([(2555,-471),(2589,-447),(2638,-409)]);q=c.interpolate(c.project(Point(x,y)));b.lay(F,'Footpath',(x,y),(q.x,q.y),2.4,.1,.09,col=(142,86,70),mat=BRICK)
        for i in range(5):   # a clipped hedge between the stop and the service road
            a,e=(2566+i*8.2,-466.2+i*5.9),(2572.4+i*8.2,-461.6+i*5.9)
            if LineString([a,e]).distance(LineString([(x,y),(q.x,q.y)]))>2 and not s.roads.intersects(LineString([a,e]).buffer(.5)): b.lay(F,'Hedge',a,e,.8,.7,.7,col=(66,112,54),mat=GRASS)
        # the strip between the service road and the boulevard, which is what riders see first: old rain trees on a lawn, a clipped hedge and grey lamp posts
        front=LineString([(2490,-551),(2516,-532),(2556,-503),(2604,-467),(2649,-432),(2707,-391),(2721,-375)]);k=6
        while k<front.length-4:
            for o in(9.5,13,17,21):
                p=front.interpolate(k);q=front.interpolate(k+1);X,Y=p.x-(q.y-p.y)*o,p.y+(q.x-p.x)*o
                if AREA.contains(Point(X,Y)) and s.rain_tree(X,Y,AREA): break
            k+=13
        for k in np.arange(12,front.length,26):
            p=front.interpolate(k);q=front.interpolate(k+1);o=next((o for o in(5.6,6.3,7,7.7,8.4,9.1) if not s.roads.intersects(Point(p.x-(q.y-p.y)*o,p.y+(q.x-p.x)*o).buffer(.4))),0);X,Y=p.x-(q.y-p.y)*o,p.y+(q.x-p.x)*o
            if o and s.spot(X,Y,(1,0),.6,.6,AREA): h=b.high(X,Y);s.p('Lamp post',X,Y,4,(.18,8,.18),h=h,col=STEEL,mat=METAL);s.p('Lamp arm',X+(q.y-p.y)*.9,Y-(q.x-p.x)*.9,7.9,(.16,.12,2),(q.x-p.x,q.y-p.y),h=h,col=STEEL,mat=METAL)
        s.parking((2452,-500),(2458,-491),1);s.parking((2497,-489),(2488,-476),-1)
        # trees and lamps along the edge and between the bays
        edge=SITE.exterior;d=3
        while d<edge.length:
            p=edge.interpolate(d);q=edge.interpolate(d+1);u=unit((p.x,p.y),(q.x,q.y));n=(-u[1],u[0]);n=n if SITE.contains(Point(p.x+n[0],p.y+n[1])) else (-n[0],-n[1]);south=p.y<-300
            (s.lamp(p.x+n[0]*1.3,p.y+n[1]*1.3,u) if int(d/9)%3==2 else s.rain_tree(p.x+n[0]*2.2,p.y+n[1]*2.2) if south and int(d/9)%3==1 else s.tree(p.x+n[0]*1.4,p.y+n[1]*1.4));d+=9
        for i in range(400):
            x,y=s.rnd.uniform(2490,2750),s.rnd.uniform(-480,-60)
            if s.near(x,y,7): (s.rain_tree if y<-420 or i%9==1 else s.tree if i%4 else lambda x,y:s.lamp(x,y,(1,0)))(x,y)
        print('Flavor Bliss parts',len(b.f[F]),'names',s.names,'bays',s.bays,'motorbikes',s.bikes,'fountains',s.fountains,'people',s.people)
    def near(s,x,y,r): z=Point(x,y).buffer(1);return SITE.buffer(-2).contains(z) and not any(q.distance(z)<r-4 for q in s.used) and LineString(BROADWAY).distance(z)>6
def frame(z):
    c=list(z.exterior.coords);a,b,d=c[0],c[1],c[2];L,W=math.dist(a,b),math.dist(b,d);m=z.centroid
    return ((m.x,m.y),unit(a,b),L,W) if L>=W else ((m.x,m.y),unit(b,d),W,L)
def blocks(g):
    import rail
    r=g.minimum_rotated_rectangle;return [r] if g.area>.93*r.area else rail.blocks(g)
def bus_up():
    import bus
    return bus.UP
def build(b): Place(b).build()
def solo(cx,cy,land,streets,road,reach=130):
    """The part of The Flavor Bliss that can be seen from the road, with the bus stop, for a map without the buses.
    land: the net of the ground around (cx, cy). streets: the tarmac, road: the ride. Returns folders of parts."""
    import bus
    class Solo(bus.Bus):
        def __init__(s):
            s.cx,s.cy=cx,cy;s.prefix='F';s.span=None;s.n=0;s.f={};s.labels=[];s.avoid=None;s.solid=[];s.memo={};s.land=land;s.streets=streets;s.stop_areas=[];s.places=[]
            s.lines_=[];s.edges=[]
            for r in json.load(open(os.path.dirname(os.path.abspath(__file__))+'/data/bus.json',encoding='utf-8'))['roads']:
                l=LineString(r['points'])
                if l.distance(AREA)>30 or r['kind']=='service' and SITE.contains(l): continue
                for a,b in zip(r['points'],r['points'][1:]): s.lines_.append(LineString([a,b]));s.edges.append(dict(r=r,w=r.get('width') or 4.4))
            (x,y),u=STOP;n=(-u[1],u[0]);o=bus.to_kerb(streets,(x-n[0]*3,y-n[1]*3),u,12)-3-1.6;x,y=x+n[0]*o,y+n[1]*o;h=s.high(x,y);P=lambda a,t,z:(x+u[0]*a+n[0]*t,y+u[1]*a+n[1]*t,h+z)
            s.kerb_stop(dict(name='Flavor Bliss',routes=[('S61','Petamburan')]),P,u,n,dict(shelter=True));s.stop_areas.append([P(d,t,0)[:2] for d,t in((-8,1.3),(8,1.3),(8,7),(-8,7))]);s.places.append(dict(stand=P(-1,2.8,.2)))
        def part(s,f,name,x,y,*a,**k):
            if road.distance(Point(x,y))<reach: super().part(f,name,x,y,*a,**k)
    b=Solo();build(b);return b.f
