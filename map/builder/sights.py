"""Smaller landmarks along the commute outside Gading Serpong. Positions come from the open map data (power lines, roads) or from the
side of the road at a spot along the ride; shapes and colours were looked at on street photos and are drawn from memory of them."""
import math,shapely
from shapely.geometry import LineString,Point
from landmarks import Kit,SMOOTH,CONC,BRICK,GRASS,METAL,FLAT,WHITE,CREAM,DARK,mosque,triangle
STONE,STEEL,LEAF=(150,148,142),(150,154,158),(58,92,44)
class Along:
    """Places beside the commute: s metres along it, on the left (-1) or the right (1), as near as the road and its sidewalk allow."""
    def __init__(a,w): a.w=w;a.l=w.rides[0]
    def s(a,x,y): return a.l.project(Point(x,y))
    def spot(a,s,side,room=1,least=3,most=40):
        p,q=a.l.interpolate(s-3),a.l.interpolate(s+3);L=p.distance(q);nx,ny=(q.y-p.y)/L*side,-(q.x-p.x)/L*side;m=a.l.interpolate(s);d=least
        while d<most and a.w.paved.intersects(Point(m.x+nx*d,m.y+ny*d).buffer(room)): d+=.5
        return None if d>=most else Kit(a.w,m.x+nx*d,m.y+ny*d,-nx,-ny)
    def clear(a,k,w_,d,back=0):  # nothing built where this stands; back: metres behind the front
        c=[k.at(r,o) for r,o in((-w_/2,-back),(w_/2,-back),(w_/2,-back-d),(-w_/2,-back-d))];g=LineString(c+c[:1]).convex_hull
        return not a.w.paved.intersects(g) and not any(b.intersects(g) for b,p in a.w.boxes if id(p) not in a.w.gone and b.distance(g)<1),g
    def make_room(a,g):
        for b,p in a.w.boxes:
            if b.intersects(g) and p[2]*p[3]<900: a.w.gone.append(id(p))
        a.w.keepout.append(g.buffer(1))
def power_lines(w,lines,wanted):
    """Steel lattice towers and their cables, over the road where the real line crosses it. 38 m high is a guess, the data has no height."""
    H=38
    for run in lines:
        pts=[wanted(*p) for p in run];kits=[]
        if not any(w.near(*p,330) for p in pts): continue
        for i,(x,y) in enumerate(pts):
            (ax,ay),(bx,by)=pts[max(i-1,0)],pts[min(i+1,len(pts)-1)];k=Kit(w,x,y,bx-ax,by-ay);kits.append(k)
            if w.paved.intersects(Point(x,y).buffer(1.5)): continue
            for a_ in(-1,1):
                for b_ in(-1,1):
                    k.box('Pylon',a_*2.4,0,b_*2.4,.35,12,.35,STEEL,METAL);k.box('Pylon',a_*1.4,12,b_*1.4,.3,12,.3,STEEL,METAL,False)
            k.box('Pylon',0,24,0,1.4,H-24,1.4,STEEL,METAL,False)
            for q in range(4):
                f=k.turned(90*q)
                for u,h,step in((0,2.4,12),(12,1.4,12)): f.box('Pylon brace',0,u+step/2,h,math.hypot(2*h,step),.16,.16,STEEL,METAL,False,math.degrees(math.atan2(step,2*h))*(1 if q%2 else -1))
                f.box('Pylon brace',0,12,1.9,4,.2,.2,STEEL,METAL,False)
            for u in(25,29.5,34): k.box('Pylon arm',0,u,0,11-(u-25)*.35,.35,.35,STEEL,METAL,False)
            w.keepout.append(Point(x,y).buffer(5))
        for a,b in zip(kits,kits[1:]):
            if min(w.rides,key=lambda l:l.distance(LineString([(a.x,a.y),(b.x,b.y)]))).distance(LineString([(a.x,a.y),(b.x,b.y)]))>220: continue
            for u in(25,29.5,34):
                for e in(-1,1):
                    o=e*(5.3-(u-25)*.17);p,q=a.at(o,0),b.at(o,0);za,zb=w.high(a.x,a.y)+u-.6,w.high(b.x,b.y)+u-.6;L=math.dist(p,q);m=((p[0]+q[0])/2,(p[1]+q[1])/2);sag=min(5,L*.02)
                    for (p0,h0),(p1,h1) in(((p,za),(m,(za+zb)/2-sag)),((m,(za+zb)/2-sag),(q,zb))):
                        l=math.dist(p0,p1);c=((p0[0]+p1[0])/2,(p0[1]+p1[1])/2);k=Kit(w,*c,-(p1[1]-p0[1]),p1[0]-p0[0])
                        # from the left end to the right end of this piece, seen by its own kit
                        rise=(h1-h0) if (p1[0]-p0[0])*k.t[0]+(p1[1]-p0[1])*k.t[1]>0 else h0-h1
                        k.box('Power cable',0,(h0+h1)/2-w.high(*c),0,math.hypot(l,rise),.09,.09,(40,40,44),SMOOTH,False,math.degrees(math.atan2(rise,l)))
def banyan(w,x,y):
    """The huge old banyan alone on the big lawn in Alam Sutera."""
    while w.paved.intersects(Point(x,y).buffer(3)): x-=1
    k=Kit(w,x,y,0,-1);BARK=(104,90,76)
    k.pillar('Banyan trunk',0,-.5,0,7,3.2,BARK,CONC)
    for i in range(6): a=i*math.pi/3;k.pillar('Banyan root',math.cos(a)*2,-.5,math.sin(a)*2,5.5,.7,BARK,CONC,False)
    for r,u,o,d,c in((0,10.5,0,17,(44,72,36)),(-7,9,2,13,(50,80,40)),(7,9.2,-1,13.5,(40,68,34)),(1,9,7,12.5,(52,82,42)),(-1,9,-7,12.5,(44,74,38)),(0,14,0,11,(56,86,44))): k.ball('Banyan crown',r,u,o,d,c,GRASS)
    w.keepout.append(Point(x,y).buffer(13))
def long_wall(a,s0,s1,side,piece,least=3):
    """Pieces of 8 m along the road; piece(kit) draws one. Side streets and buildings leave a gap."""
    n=0
    for i in range(int((s1-s0)//8)):
        k=a.spot(s0+4+8*i,side,.6,least,32)
        if k and a.clear(k,8,.5)[0]: piece(k);n+=1
    return n
def academy(k):
    # Pusdik Lantas: pale stone below, cream above, dark red-brown pillars, gold ironwork on top
    k.box('Academy wall',0,0,-.3,8,.9,.4,STONE,CONC);k.box('Academy wall',0,.9,-.3,8,1.7,.3,CREAM,CONC)
    k.box('Academy ironwork',0,2.6,-.3,7.4,.7,.08,(204,166,70),METAL,False);k.box('Academy pillar',-4,0,-.3,.7,3.5,.7,(108,52,40),CONC)
def creeper(k): k.box('Creeper wall',0,0,-.4,8.2,4.2,.7,LEAF,GRASS)
def graha_raya_exit(w,a,x,y):
    s=a.s(x,y);n=sum(long_wall(a,s-70,s-6,e,creeper) for e in(-1,1));k=a.spot(s-4,-1,1.2,3,25)
    if k:
        k.box('Graha Raya portal',-4.2,0,-.8,1.6,7.5,1.6,STONE,CONC);k.box('Graha Raya portal',4.2,0,-.8,1.6,7.5,1.6,STONE,CONC);k.box('Graha Raya portal',0,5.6,-.8,10,2.2,1.4,(128,126,122),CONC)
        k.sign(0,6.7,.05,8.4,1.3,'GRAHA RAYA');w.view(*k.at(0,1));w.keepout.append(Point(k.x,k.y).buffer(7))
    # the apartment tower on its parking block, right behind the left wall
    for d in range(14,60,3):
        t=a.spot(s-40,-1,1,3,25)
        if not t: break
        ok,g=a.clear(t,34,24,d)
        if ok or d>50:
            if not ok and w.paved.intersects(g): break
            a.make_room(g);t.box('Apartment parking',0,0,-d-12,34,13,24,(196,194,188),CONC)
            for i in range(4): t.box('Apartment parking',0,1.6+3.2*i,-d-12,34.2,1.1,24.2,(70,72,74),CONC,False)
            t.box('Apartment',0,13,-d-12,26,66,16,(224,224,220),CONC)
            for i in range(11): t.box('Apartment windows',0,15+6*i,-d-12,26.2,2.6,16.2,(96,112,124),SMOOTH,False)
            for e in(-9,0,9): t.box('Apartment',e,13,-d-12,2.4,67,16.6,(168,170,170),CONC,False)
            break
    return n
def market(w,a,x,y):
    """Ciledug market: stalls under bright tarpaulins with motorbikes parked in front."""
    s=a.s(x,y);T=((36,92,176),(196,48,42),(40,136,84));n=0
    for i in range(18):
        k=a.spot(s-60+i*6.5,1,.8,3,40)
        if not k or not a.clear(k,4.5,2.5,.4)[0]: continue
        c=T[(i*5)%3];n+=1
        k.box('Market stall',0,0,-1.8,4,.9,1.4,(142,104,70),816,False);k.box('Market goods',0,.9,-1.8,3.6,.35,1.1,((214,130,40),(92,146,60),(190,60,50))[i%3],SMOOTH,False)
        k.box('Market tarpaulin',0,2.5,-1.7,5,.08,3.2,c,SMOOTH,False)
        for e in(-2.3,2.3): k.box('Market pole',e,0,-.4,.09,2.5,.09,(120,120,120),METAL,False)
        w.keepout.append(Point(k.at(0,-1.6)).buffer(3))
    return n
def leaf_panels(w,x,y):
    """The roundabout in Graha Raya: three tall white panels with a leaf cut out, on a round lawn with a clipped hedge."""
    r=w.road(x,y);k=Kit(w,x,y,r.x-x,r.y-y)
    for q in range(3):
        f=k.turned(120*q,0,0);f.box('Leaf panel',0,0,2.6,2.6,9,.3,WHITE,SMOOTH)
        for i,(u,e) in enumerate(((2,.5),(3.4,-.5),(4.8,.5),(6.2,-.5),(7.4,0))): f.box('Leaf cut',e*.8,u,2.6,1,.42,.36,(120,150,96),SMOOTH,False,35 if e>0 else -35)
    for q in range(12): f=k.turned(30*q);f.box('Clipped hedge',0,0,5.2,2.8,.8,.9,LEAF,GRASS,False)
    w.keepout.append(Point(x,y).buffer(7))
def white_mosque(w,a,x,y):
    """The mosque right at the road near Jalan Raya Kebayoran Lama: white, dark grey dome, pointed arches."""
    s=a.s(x,y);k=a.spot(s,-1,1,3,20)
    if not k: return 'no spot for the mosque'
    ok,g=a.clear(k,16,16,2)
    if w.paved.intersects(g): return 'no room for the mosque'
    a.make_room(g);k.box('Mosque',0,0,-10,16,8,15,WHITE,CONC);k.box('Mosque edge',0,8,-10,16.6,.7,15.6,(214,214,210),CONC,False)
    for e in(-5.2,0,5.2): k.box('Mosque arch',e,.3,-2.45,3,4,.2,(70,78,84),SMOOTH,False);k.box('Mosque arch',e,3.55,-2.45,2.15,2.15,.19,(70,78,84),SMOOTH,False,45)
    k.pillar('Dome ring',0,8.7,-10,1.8,9.4,WHITE,CONC,False);k.ball('Dome',0,11.6,-10,9,(74,78,84));k.pillar('Dome tip',0,16,-10,1.6,.2,(204,166,60),SMOOTH,False)
    for i in(-1,1): k.box('Mosque fence',i*5.4,0,-.4,5,1,.25,WHITE,CONC)
def classical(w,a,x,y):
    """The white building with columns and a gable at the Rawa Belong corner."""
    from landmarks import triangle
    f=Kit(w,x,y,*(lambda r:(r.x-x,r.y-y))(w.road(x,y)))
    for d in range(0,24,2):
        k=Kit(w,x-f.n[0]*d,y-f.n[1]*d,*f.n);ok,g=a.clear(k,20,14)
        if not w.paved.intersects(g): break
    else: return 'no room for the classical building'
    a.make_room(g);k.box('Classical house',0,0,-8,20,17,12,WHITE,CONC);k.box('Balustrade',0,17,-8,20.6,1,12.6,(222,222,216),CONC,False)
    for e in(-7,-3.5,0,3.5,7): k.pillar('Column',e,0,-1.2,13,1,WHITE,CONC)
    k.box('Portico',0,13,-1.4,17,1.2,2.2,(228,228,222),CONC,False)
    for e in(-1,1): triangle(k,'Gable',e*4.25,14.2,-1.4,8.5,3.4,1.6,(232,232,228),e>0)
    for u in(1.2,5,8.8): k.box('Classical windows',0,u,-1.95,17.5,2.2,.12,(74,88,98),SMOOTH,False)
def direction_board(w,a,x,y):
    """A real green direction board; what it says was read on a street photo."""
    k0=a.spot(a.s(x,y),-1,.5,3,14)
    if not k0: return 'no spot for the green board'
    p,q=a.l.interpolate(a.s(x,y)-4),a.l.interpolate(a.s(x,y));k=Kit(w,k0.x,k0.y,p.x-q.x,p.y-q.y)
    k.pillar('Board pole',0,0,0,7.4,.28,STEEL,METAL);k.box('Board',0,5,.25,4.6,2.3,.12,(0,104,62),SMOOTH,False)
    k.sign(0,6.75,.34,4.4,.6,'↑ Kebayoran Lama, Senayan');k.sign(0,6.1,.34,4.4,.6,'→ Cidodol, Cipulir');k.sign(0,5.45,.34,4.4,.6,'← Tol Jakarta-Merak, Kebon Jeruk');w.view(*k.at(0,1))
def suites(w,a,x,y):
    """Permata Hijau Suites: wide blocks on a shared base. The height is from the map data, the widths are guessed from the outlines beside it."""
    r=w.road(x,y);f=Kit(w,x,y,r.x-x,r.y-y);best=None
    for d in range(-14,30,2):
        for e in range(-14,15,4):
            k=Kit(w,*f.at(e,-d),*f.n);ok,g=a.clear(k,46,22)
            if not w.paved.intersects(g.buffer(1)): best=k;break
        if best: break
    else: return 'no room for the suites'
    k=best;a.make_room(g);PALE,GLASS,EDGE=(226,220,208),(84,100,116),(190,180,164)
    for b,p in w.boxes:  # the single needle that stood here
        if p[5]>60 and b.distance(Point(x,y))<25: w.gone.append(id(p))
    k.box('Suites base',0,0,-11,46,13,22,EDGE,CONC)
    for i in range(3): k.box('Suites windows',0,2+4*i,-11,46.2,1.8,22.2,GLASS,SMOOTH,False)
    for e,wide,h in((-10,24,123),(13,19,96)):
        k.box('Suites',e,13,-11,wide,h,17,PALE,CONC)
        for i in range(int(h//9)): k.box('Suites windows',e,16+9*i,-11,wide+.2,4.6,17.2,GLASS,SMOOTH,False)
        for q in(-.5,-.17,.17,.5): k.box('Suites',e+q*(wide-1.2),13,-11,1.2,h+1.5,17.7,PALE,CONC,False)
        k.box('Suites roof',e,13+h,-11,wide*.5,4,9,EDGE,CONC,False)
    k.sign(0,10.6,.2,24,2,'PERMATA HIJAU SUITES',(34,48,84));w.view(*k.at(0,0))
    return 'built'
def bridge_railing(w,runs):
    """The river bridge on Jalan Pos Pengumben: white and yellow concrete railings with crosses, blue-green pillars with a round lamp at the ends."""
    Y,TEAL,n=(236,196,60),(112,178,170),0
    for l in runs:
        m=max(1,round(l.length/2.6))
        for i in range(m):
            p,q=l.interpolate(i/m,normalized=True),l.interpolate((i+1)/m,normalized=True);b=p.distance(q)
            if b<.5: continue
            k=Kit(w,(p.x+q.x)/2,(p.y+q.y)/2,-(q.y-p.y),q.x-p.x);n+=1
            for u in(.12,.92): k.box('Bridge railing',0,u,0,b,.17,.22,WHITE,CONC)
            for e in(-1,1): k.box('Bridge railing cross',0,.55,0,math.hypot(b-.3,.6),.12,.12,WHITE,CONC,False,e*math.degrees(math.atan2(.6,b-.3)))
            k.box('Bridge railing post',-b/2,0,0,.3,1.2,.3,Y,CONC)
        if l.length>8:
            for p in(l.interpolate(0),l.interpolate(l.length)):
                k=Kit(w,p.x,p.y,0,1);k.box('Bridge pillar',0,0,0,.8,2.6,.8,TEAL,CONC);k.box('Bridge pillar',0,2.6,0,1,.2,1,WHITE,CONC,False);k.ball('Bridge lamp',0,3.15,0,.7,(250,246,226))
    return n
def sheds(w,a,s0,s1):
    """Long, low, open sheds that sell stone and building material, set back behind a wide forecourt, left of the road."""
    n=0;s=s0
    while s<s1:
        k=a.spot(s+11,-1,1,3,20);s+=25
        if not k: continue
        ok,g=a.clear(k,22,11,7)
        if w.paved.intersects(g): continue
        for b,p in w.boxes:  # houses on the forecourt and where the shed stands
            if b.intersects(g) or b.intersects(LineString([k.at(-11,0),k.at(11,0),k.at(11,-7),k.at(-11,-7)]).convex_hull): w.gone.append(id(p))
        w.keepout.append(g.buffer(2));w.keepout.append(LineString([k.at(-9,-4),k.at(9,-4)]).buffer(4));n+=1
        k.box('Shed roof',0,4.1,-12.5,22,.35,11.5,(74,74,76),METAL,False);k.box('Shed wall',0,-.4,-17.6,22,4.5,.3,(168,164,156),CONC)
        for e in(-10.5,-3.5,3.5,10.5): k.box('Shed post',e,-.4,-7.4,.25,4.5,.25,(120,122,124),METAL)
        for i in range(5):  # slabs of stone against each other, and blocks on the forecourt
            c=((150,148,142),(96,92,88),(186,176,158),(168,120,96),(206,200,188))[(i+n)%5]
            k.box('Stone slabs',-8.4+4.2*i,-.3,-10.5,2.6,2,1.1,c,CONC)
            if i%2==n%2: k.box('Stone blocks',-8+4*i,-.3,-5.4,1.5,1,1.2,c,CONC)
    return n
def coffee_house(w,a,x,y):
    """The black and grey building with wooden slats at km 22.85: J.CO and MAKO."""
    k=a.spot(a.s(x,y),-1,1,3,20);BLACK,GREY,WOOD=(38,38,42),(112,114,118),(150,104,64)
    if not k: return 'no spot for J.CO'
    ok,g=a.clear(k,24,13,7)
    if w.paved.intersects(g): return 'no room for J.CO'
    a.make_room(g);w.keepout.append(LineString([k.at(-11,-3),k.at(11,-3)]).buffer(4))
    for b,p in w.boxes:
        # also the small shops that would hide it from riders who come closer
        if b.area<200 and b.intersects(LineString([k.at(-26,0),k.at(26,0),k.at(11,-8),k.at(-26,-8)]).convex_hull): w.gone.append(id(p))
    k.box('Coffee house',-5,0,-13.5,14,15,13,BLACK,CONC);k.box('Coffee house',7,0,-13.5,10,12.5,13,GREY,CONC)
    k.box('Coffee house glass',-5,.3,-6.95,12.6,3.4,.12,(92,108,116),SMOOTH,False);k.box('Coffee house glass',7,.3,-6.95,8.8,3.4,.12,(92,108,116),SMOOTH,False)
    for i in range(9): k.box('Wooden slat',-10.6+1.4*i,7.6,-6.85,.4,6.6,.3,WOOD,SMOOTH,False)
    for i in range(3): k.box('Coffee house glass',7,4.6+2.6*i,-6.95,8.4,1.3,.12,(70,84,92),SMOOTH,False)
    k.sign(-5,5.6,-6.7,9,2.2,'J.CO');k.sign(7,4.05,-6.7,8,1.1,'Mako Bakery & Cake');w.view(*k.at(-5,-5))
    # the black pole sign; its four panels keep only their colours
    k.box('Pole sign',10.6,0,-1.2,.35,7.6,.35,BLACK,METAL)
    for i,c in enumerate(((196,44,40),(232,190,60),(120,30,34),(24,24,26))): k.box('Pole sign panel',10.6,7-1.35*i,-1.2,1.7,1.25,.5,c,SMOOTH,False)
    return 'built'
def road_barriers(w,runs):
    """Rows of orange plastic road barriers, end to end, so nobody rides through: each run is a polyline of (x, y) points."""
    n=0
    for pts in runs:
        line=LineString(pts);L=line.length;m=max(1,round(L/1.3))
        for i in range(m):
            a,b=line.interpolate(i/m,normalized=True),line.interpolate((i+1)/m,normalized=True)
            seg=math.dist((a.x,a.y),(b.x,b.y));k=Kit(w,(a.x+b.x)/2,(a.y+b.y)/2,-(b.y-a.y),b.x-a.x);n+=1
            k.box('Road barrier',0,0,0,max(.2,seg-.06),.95,.4,(232,92,36),SMOOTH);k.box('Road barrier panel',0,.25,0,max(.15,seg*.72),.45,.44,(240,196,60),SMOOTH,False)
        w.keepout.append(line.buffer(1.5))
    return n
def start_house(w,x,y):
    # the house at the start of the commute, as ran described it: grey, two floors, a slanted roof. No number or name on it
    b=next(((g,p) for g,p in w.boxes if g.contains(Point(x,y))),None)
    if not b: return
    s0=w.rides[0].interpolate(0);k,L,_=w.front([b],(s0.x,s0.y));D=b[1][2]*b[1][3]/L;w.gone.append(id(b[1]));w.keepout.append(b[0].buffer(.5))
    WALL,TRIM,ROOF_,PANE=(150,152,154),(92,94,98),(70,72,78),(44,58,70);H=6.2;up=2.2
    k.box('House',0,-.5,-D/2,L,H+.5,D,WALL,CONC);triangle(k,'House gable',0,H,-D/2,L,up,D,WALL,True)
    k.box('House roof',0,H+up/2+.02,-D/2,math.hypot(L,up)+.9,.2,D+1,ROOF_,SMOOTH,True,math.degrees(math.atan2(up,L)))
    k.box('House ledge',0,3,.35,L,.18,.9,TRIM,SMOOTH,False);k.box('House door',L*.3,0,.03,1,2.2,.1,(84,62,48),SMOOTH,False)
    for r_,u,wide,high_ in((-L*.18,.9,3,1.4),(-L*.24,4,2.2,1.5),(L*.24,4,2.2,1.5)):
        k.box('House window frame',r_,u-.08,.02,wide+.16,high_+.16,.08,TRIM,SMOOTH,False);k.box('House window',r_,u,.05,wide,high_,.08,PANE,SMOOTH,False)
    for i in(-1,1):  # the sides: only where nothing is built against them
        c=Point(k.at(i*(L/2+.6),-D/2))
        if any(g.contains(c) for g,p in w.boxes if p is not b[1]): continue
        for u in(.9,4): k.box('House window',i*(L/2+.02),u,-D*.4,.08,1.4,2,PANE,SMOOTH,False)
    return round(L,1),round(D,1)
def sector_gate(w,a,x,y):
    # the entrance of Sektor 1D on Jalan Kelapa Puan: a broad red beam over both lanes on pale piers with slits, the guard post on a planted
    # island in the middle, white garden walls along the road behind it. The barriers stand open. Red and white are the colours of 2024
    s=a.s(x,y);m,q=a.l.interpolate(s),a.l.interpolate(s+2);k=Kit(w,m.x,m.y,q.x-m.x,q.y-m.y);RED,PALE_,GREY=(188,62,34),(206,198,178),(96,98,102)
    k.box('Gate beam',0,3.5,0,13.4,.95,2.6,RED);k.box('Gate ceiling',0,3.38,0,12.6,.12,2.4,(222,220,212),SMOOTH,False);k.box('Gate tank',0,4.45,-.2,3,1.1,1.6,GREY,CONC)
    for i in(-1,1):
        k.box('Gate pier',i*5.3,0,0,1.9,3.38,.6,PALE_,CONC);k.box('Gate end wall',i*6.4,0,0,.3,3.38,2,GREY,CONC)
        for j in range(4): k.box('Gate slit',i*(4.75+j*.36),.5,0,.14,2.3,.64,(92,78,64),SMOOTH,False)
        k.box('Barrier post',i*.9,0,1.5*i,.24,1,.3,(224,124,40));k.box('Barrier arm',i*1,1,1.5*i,.08,2.3,.1,(236,236,232),SMOOTH,False,-i*4)
    k.box('Guard post',0,0,0,1.5,1,1.9,PALE_,CONC);k.box('Guard post window',0,1,0,1.4,1.3,1.8,(70,86,92),SMOOTH);k.box('Guard post roof',0,2.3,0,1.6,.14,2.1,WHITE);k.box('Guard post top',0,2.44,0,1.5,.94,1.6,GREY,CONC)
    k.sign(0,1.5,1,.9,.6,'1D',(226,226,220),far=False)
    k.box('Gate island',0,0,2.5,1.4,.2,3,(168,166,160),CONC);k.box('Gate plants',0,.2,2.5,1.1,.35,2.6,LEAF,GRASS,False)
    for o in(1.7,2.7): k.ball('Gate plants',0,.6,o,1,LEAF,GRASS)
    w.keepout.append(Point(m.x,m.y).buffer(9));w.view(m.x,m.y)
    def wall(g):
        g.box('Garden wall',0,0,-.2,8.02,2.6,.25,(224,224,220),CONC)
        for r in(-2.7,0,2.7): g.box('Garden wall vent',r,1.7,-.2,1,.4,.3,(120,122,124),SMOOTH,False)
    return 1+sum(long_wall(a,s-19,s-2,sd,wall,4) for sd in(-1,1))
def build(w,lines,wanted,railings=(),moved=0):
    a=Along(w)
    if a.l.length<20000: return
    P=lambda x,y:wanted(x,y);n={}
    power_lines(w,lines,wanted);banyan(w,*P(3571,230))
    n['academy wall']=long_wall(a,a.s(*P(4090,8)),a.s(*P(4262,-12)),-1,academy);n['creeper']=graha_raya_exit(w,a,*P(7147,1900));n['stalls']=market(w,a,*P(8991,1705))
    leaf_panels(w,*P(6810,1015));n['mosque']=white_mosque(w,a,*P(16819,2960));n['classical']=classical(w,a,*P(17274,3730));n['board']=direction_board(w,a,*P(15650,2600))
    n['sector gate']=sector_gate(w,a,*P(-48.5,1061.5))
    n['start house']=start_house(w,*P(-16,1088))
    n['suites']=suites(w,a,*P(17302,3058));n['railing']=bridge_railing(w,railings);n['sheds']=sheds(w,a,10490-moved,10920-moved);n['J.CO']=coffee_house(w,a,*P(13826,2412))
    # the entrance into Gading Serpong from Jalan Raya Serpong: the divider runs on to the turn, and a second row stands on the island,
    # so nobody cuts across against the traffic. No opening is left for a motorbike, also not beside the pillar of the footbridge; the turn itself stays open between them
    # the southern median row seals the gap between the two green medians (starting north of the lower concrete cap) and hugs the right edge
    # of the upper green median + concrete end-cap with positive clearance; the lower curve wraps around the front-left of the upper concrete cap
    # without conflicting with any median border, and the upper sweeping curve guides traffic up-right to the far median (matching Box 1).
    # Found from studs X,Z: x/SPM+8535, -z/SPM-2046
    n['barriers']=road_barriers(w,[(P(1510.22,1106.68),P(1523.89,1086.65)),(P(1521.88,1094.03),P(1522.58,1092.81),P(1523.18,1091.52),P(1523.72,1090.13),P(1524.07,1088.68),P(1524.3,1087.2),P(1524.36,1085.72),P(1524.16,1084.13)),(P(1531.72,1088.2),P(1532.71,1086.16),P(1533.82,1083.53),P(1534.8,1080.81),P(1535.64,1077.99),P(1536.43,1075.14),P(1537.13,1072.23),P(1537.65,1069.19),P(1537.81,1066.42),P(1537.76,1064.01),P(1537.54,1062.34)),(P(1549.1,1048.2),P(1547.2,1051.1)),(P(1546.5,1052.1),P(1544.8,1055.1)),(P(1518.9,1071.5),P(1509.9,1084.6)),(P(1435.9,1221.0),P(1440.9,1214.0))])
    print('sights',n)
