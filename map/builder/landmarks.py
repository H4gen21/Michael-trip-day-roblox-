"""Landmarks along the rides: the clock tower, the monument, gates, malls, campuses, hospitals and petrol stations.
Positions and outlines come from the open map data; shapes and colours follow open street photos (KartaView, mostly 2020)
or are marked as a guess in the list at the bottom. Names are plain text signs, no logos are copied."""
import json,math,os,re
import shapely
from shapely.geometry import LineString,Point,Polygon
from shapely.ops import nearest_points
SPM=1/.28
SMOOTH,CONC,BRICK,GLASSM,GRASS,MARBLE,METAL=272,816,848,1568,1280,784,1088
FLAT=((0,1,0),(-1,0,0),(0,0,1))
WHITE,CREAM,DARK,GLASS=(238,238,234),(228,220,200),(52,50,50),(58,84,108)
hexc=lambda c:c if isinstance(c,str) else '%02x%02x%02x'%c
class Kit:
    """Builds in metres in front of a facade or around a middle point: r to the right, u up from the ground, o towards the viewer."""
    def __init__(s,W,x,y,nx,ny):
        n=math.hypot(nx,ny);s.W,s.x,s.y,s.n=W,x,y,(nx/n,ny/n);s.t=(-ny/n,nx/n)
    def at(s,r,o): return s.x+s.t[0]*r+s.n[0]*o,s.y+s.t[1]*r+s.n[1]*o
    def turned(s,deg,r=0,o=0):
        a=math.radians(deg);x,y=s.at(r,o);nx,ny=s.n;return Kit(s.W,x,y,nx*math.cos(a)-ny*math.sin(a),nx*math.sin(a)+ny*math.cos(a)).same(s)
    def same(s,o): s.base=o.anchor();return s
    base=None
    def anchor(s): return s.base or (s.x,s.y)
    def _p(s,name,x,y,u,a,b,c,rot,col,mat,solid,shape,cls='Part'):
        s.W.parts.append((name,x*SPM,u*SPM,-y*SPM,a*SPM,b*SPM,c*SPM,rot,col,mat,solid,shape,cls,'',s.anchor()))
    def rot(s): c,d=s.t[0],-s.t[1];return ((c,0,-d),(0,1,0),(d,0,c))
    def box(s,name,r,u,o,w,h,d,col,mat=SMOOTH,solid=True,tilt=0):
        # u is the underside; tilt turns the box in the plane of the facade, in degrees
        x,y=s.at(r,o);R=s.rot()
        if tilt: a=math.radians(tilt);c_,s_=math.cos(a),math.sin(a);R=tuple((q[0]*c_+q[1]*s_,-q[0]*s_+q[1]*c_,q[2]) for q in R)
        s._p(name,x,y,u+h/2,w,h,d,R,col,mat,solid,1)
    def pillar(s,name,r,u,o,h,dia,col,mat=SMOOTH,solid=True): x,y=s.at(r,o);s._p(name,x,y,u+h/2,h,dia,dia,FLAT,col,mat,solid,2)
    def ball(s,name,r,u,o,dia,col,mat=SMOOTH): x,y=s.at(r,o);s._p(name,x,y,u,dia,dia,dia,((1,0,0),(0,1,0),(0,0,1)),col,mat,False,0)
    def disc(s,name,r,u,o,dia,thick,col,mat=SMOOTH):  # a round plate that faces the viewer; u is its middle
        x,y=s.at(r,o);nx,nz=s.n[0],-s.n[1];s._p(name,x,y,u,thick,dia,dia,((nx,0,-nz),(0,1,0),(nz,0,nx)),col,mat,False,2)
    def sign(s,r,u,o,w,h,text,ink=(255,255,255),back='none',far=True):
        x,y=s.at(r,o);s.W.street.put(far,'S',x,y,s.W.high(*s.anchor())+u,s.W.turn(*s.n),w,h,hexc(back),hexc(ink),text=text)
    def arch(s,name,r,u,o,span,d,ring,col,mat,n=7):  # half ring of blocks over an opening of this span
        R=span/2+ring/2
        for k in range(n):
            a=math.pi*(k+.5)/n;s.box(name,r+math.cos(a)*R,u+math.sin(a)*R-ring/2,o,math.pi*R/n*1.12,ring,d,col,mat,True,math.degrees(a)-90)
class World:
    def __init__(w,street,turn,high,paved,placed,roads,rides):
        w.street,w.turn,w.paved,w.placed,w.roads,w.rides=street,turn,paved,placed,roads,rides;w.high=lambda x,y:float(high(x,y)[0])
        w.parts=[];w.keepout=[];w.views=[];w.clear=[];w.colour={};w.gone=[];w.notes=[]
        w.boxes=[(shapely.affinity.translate(shapely.affinity.rotate(shapely.box(-p[2]/2,-p[3]/2,p[2]/2,p[3]/2),p[4],origin=(0,0),use_radians=True),p[0],p[1]),p) for p in placed]
    def road(w,x,y): return min((nearest_points(l,Point(x,y))[0] for l in w.rides),key=lambda p:p.distance(Point(x,y)))
    def view(w,x,y,back=(100,70,45,20)):
        # keeps trees out of the line between the riders who come closer and a name
        r=min(w.rides,key=lambda q:q.distance(Point(x,y)));s=r.project(Point(x,y));q=[(p.x,p.y) for p in(r.interpolate(max(s-b,0)) for b in back)]
        w.views.append(shapely.convex_hull(shapely.multipoints(q+[(x,y)])).buffer(7))
    def board(w,x,y,name,ink,back,back_by=30,wide=11,high=2.4,left=True):
        """A large name board beside the road, turned to the riders who come closer. Not in the photos: it is there so the place can be read."""
        r=min(w.rides,key=lambda q:q.distance(Point(x,y)));s=max(r.project(Point(x,y))-back_by,12);tr=shapely.STRtree([g for g,_ in w.boxes])
        best=None
        for d in(0,6,-6,12,-12,18,24,30,-24,-36):
            a,b=r.interpolate(max(s+d-3,0)),r.interpolate(min(s+d+3,r.length));L=a.distance(b);ux,uy=(b.x-a.x)/L,(b.y-a.y)/L
            for o in range(8,64):
                for sd in((1,-1) if left else (-1,1)):
                    c=r.interpolate(s+d);k=Kit(w,c.x-uy*sd*o*.5,c.y+ux*sd*o*.5,-ux-uy*sd*-.45,-uy+ux*sd*-.45);site=Polygon([k.at(p,q) for p,q in((-wide/2,-.6),(wide/2,-.6),(wide/2,.6),(-wide/2,.6))])
                    if w.paved.intersects(site) or len(tr.query(site.buffer(.5),predicate='intersects')) or any(q.intersects(site) for q in w.keepout): continue
                    n=min(len(v) for v in w.sights([(*k.at(e*wide*.45,.5),k.n,high/2+.8,None) for e in(-1,1)],90))
                    if best is None or n>best[0]: best=(n,k,site)
                    break
                if best and best[0]>=5: break
            if best and best[0]>=5: break
        if best:
                    _,k,site=best
                    k.box('Name board',0,-.4,0,wide+.8,high+1.9,.7,back,CONC);k.box('Name board foot',0,-.4,0,wide+1.6,.9,1.4,(120,118,112),CONC);k.sign(0,.75+high/2,.45,wide,high,name,ink);k.turned(180).sign(0,.75+high/2,.45,wide,high,name,ink)
                    w.keepout.append(site.buffer(2));w.view(k.x,k.y,(80,55,30));e=[r.interpolate(max(r.project(Point(k.x,k.y))-b,0)) for b in(60,25)];w.clear.append(shapely.convex_hull(shapely.multipoints([(q.x,q.y) for q in e]+[k.at(-wide/2,.5),k.at(wide/2,.5)])));return k
        w.notes.append('no room for a name board: '+name)
    _tree=None
    def sights(w,spots,far=170,eye=2.4):
        """For every spot (x, y, normal, height, own block): which points of the rides see it, and how large it looks there."""
        if w._tree is None:
            w._tree=shapely.STRtree([g for g,_ in w.boxes]);w._eyes=[]
            for r in w.rides:
                for s in range(20,int(r.length),12): a,b=r.interpolate(s),r.interpolate(s+6);L=a.distance(b) or 1;w._eyes.append((a.x,a.y,(b.x-a.x)/L,(b.y-a.y)/L))
            w._eyetree=shapely.STRtree([Point(e[:2]) for e in w._eyes])
        rays=[];keys=[]
        for i,(x,y,n,h,own) in enumerate(spots):
            for j in w._eyetree.query(Point(x,y),predicate='dwithin',distance=far):
                ex,ey,ux,uy=w._eyes[j];dx,dy=x-ex,y-ey;D=math.hypot(dx,dy)
                if D<14 or (dx*ux+dy*uy)/D<.6 or -(dx*n[0]+dy*n[1])/D<.3: continue
                rays.append(LineString([(ex,ey),(x,y)]));keys.append((i,int(j),D,-(dx*n[0]+dy*n[1])/D))
        hidden=set()
        if rays:
            for a,b in zip(*w._tree.query(rays,predicate='intersects')):
                g,p=w.boxes[b];i,j,D,_=keys[a];h,own=spots[i][3:]
                if g is own or a in hidden: continue
                t=g.distance(Point(w._eyes[j][:2]))/D  # the nearest point of the block on this line of sight
                if p[5]>eye+(h-eye)*t+.3: hidden.add(a)
        out=[{} for _ in spots]
        for a,(i,j,D,c) in enumerate(keys):
            if a not in hidden: out[i][j]=c/D
        return out
    def near(w,x,y,d=120): return any(l.distance(Point(x,y))<d for l in w.rides)
    def front(w,blocks,view):
        # the long side of the nearest block that looks at the viewer: a kit on its middle, its length and the height of the block
        best=None
        for g,p in blocks:
            for k in range(4):
                a=p[4]+k*math.pi/2;l,d=(p[3],p[2]) if k%2==0 else (p[2],p[3]);n=(math.cos(a),math.sin(a));m=(p[0]+n[0]*d/2,p[1]+n[1]*d/2)
                v=(view[0]-m[0],view[1]-m[1]);D=math.hypot(*v) or 1;c=(v[0]*n[0]+v[1]*n[1])/D
                if c<.25 or l<4: continue
                q=l**.7*c/(D+15)
                if best is None or q>best[0]: best=(q,m,n,l,p[5],(p[0],p[1]))
        if not best: return None
        k=Kit(w,*best[1],*best[2]);k.base=best[5];return k,best[3],best[4]
    def spot(w,x,y,r):  # the nearest place where something of this size stands clear of the roads
        for d in range(0,30):
            for a in range(0,360,20):
                p=Point(x+d*math.cos(math.radians(a)),y+d*math.sin(math.radians(a)))
                if not w.paved.intersects(p.buffer(r)): return p.x,p.y
        return x,y
def clock_tower(w,x,y):
    v=w.road(x,y);k=Kit(w,x,y,v.x-x,v.y-y);RED,TRIM=(134,58,44),(226,214,192);B=9.4
    k.pillar('Clock tower lawn',0,-.6,0,.9,24,(96,128,72),GRASS);k.box('Clock tower step',0,0,0,B+2.4,.7,B+2.4,TRIM,CONC)
    for sr in(-1,1):
        for so in(-1,1): k.box('Clock tower leg',sr*(B/2-1.2),.7,so*(B/2-1.2),2.4,8.3,2.4,RED,BRICK);k.box('Clock tower capital',sr*(B/2-1.2),6.1,so*(B/2-1.2),2.7,.45,2.7,TRIM,CONC,False)
    k.box('Clock tower',0,9,0,B,8.6,B,RED,BRICK);k.box('Clock tower cornice',0,17.4,0,B+.9,.6,B+.9,TRIM,CONC);k.box('Clock tower top',0,18,0,B,2.9,B,RED,BRICK);k.box('Clock tower cap',0,20.9,0,B+.3,.25,B+.3,TRIM,CONC)
    for q in range(4):
        f=k.turned(90*q);o=B/2
        f.box('Clock tower arch',0,8.6,o-1.2,4.7,.5,2.3,RED,BRICK)
        f.arch('Clock tower arch trim',0,6.4,o+.02,4.2,.25,.4,TRIM,CONC)
        f.box('Clock frame',0,12.1,o,3.9,4.4,.2,TRIM,CONC,False);f.box('Clock back',0,12.35,o+.05,3.4,3.9,.2,(40,38,38),SMOOTH,False)
        f.disc('Clock face',0,14.3,o+.2,3,.12,(246,244,236))
        for deg,l in((55,.85),(210,1.25)):  # ten past seven
            a=math.radians(deg);f.box('Clock hand',math.sin(a)*l/2,14.3+math.cos(a)*l/2-l/2,o+.3,.12,l,.06,DARK,SMOOTH,False,-deg)
        for sr in(-1,1):
            for j in range(2): f.box('Clock tower panel',sr*(2.6+j*.95),12.2,o,.6,4.1,.16,TRIM,CONC,False);f.box('Clock tower panel',sr*(2.6+j*.95),12.45,o+.03,.3,3.6,.16,(120,50,40),SMOOTH,False)
        f.sign(0,19.45,o+.1,8.4,2.2,'Alam Sutera',(240,232,214))
    w.keepout.append(Point(x,y).buffer(13));w.view(x,y,(130,100,70,40,15))
def sutera_gate(w,x,y):
    x,y=w.spot(x,y,2.6);v=(2466,-548) if False else None;k=Kit(w,x,y,w.tower[0]-x,w.tower[1]-y);W_=(240,240,236)
    for sr in(-1,1):
        k.box('Gate pillar',sr*4.2,0,0,2.3,10.2,2.3,W_,CONC);k.box('Gate pillar cap',sr*4.2,9.1,0,2.8,.4,2.8,W_,CONC);k.box('Gate pillar cap',sr*4.2,10.2,0,2.7,.5,2.7,W_,CONC);k.box('Gate side',sr*2.45,0,0,1.2,5.4,1.4,(226,226,220),CONC)
    k.box('Gate beam',0,7.4,0,6.1,2,1.4,(226,226,220),CONC);k.arch('Gate arch',0,5.2,0,3.7,1.4,.8,W_,CONC)
    for so in(1,-1): (k if so>0 else k.turned(180)).sign(0,8.9,.8,5.6,1.2,'Alam Sutera',(0,140,140))
    w.keepout.append(Point(x,y).buffer(7));w.view(x,y,(80,50,25))
def monument(w,x,y):
    k=Kit(w,x,y,1,0);SHAFT,BASE=(226,214,178),(96,84,74)
    k.pillar('Monument lawn',0,-.6,0,.8,30,(104,138,74),GRASS)
    for r,u,h in((13,.2,.6),(10,.8,.6),(7.4,1.4,.7)): k.pillar('Monument step',0,u,0,h,r,BASE,CONC)
    k.pillar('Monument foot',0,2.1,0,2.6,4.6,SHAFT,CONC);k.pillar('Monument ring',0,4.7,0,.4,5,(206,190,150),CONC)
    k.pillar('Monument',0,5.1,0,13.2,2.7,SHAFT,CONC)
    for u in(7.5,14.8): k.pillar('Monument ring',0,u,0,.3,3,(206,190,150),CONC)
    k.pillar('Monument band',0,18.3,0,.9,3.3,(150,44,36));k.pillar('Monument capital',0,19.2,0,.7,3.9,(206,190,150),CONC)
    for q in range(8):  # leaves of the crown, leaning outwards
        f=k.turned(45*q);f.box('Monument leaf',0,19.8,1.5,1.4,2,.7,(92,40,34) if q%2 else (84,84,46),SMOOTH,False)
    k.ball('Monument top',0,21.2,0,2.6,(92,40,34));w.keepout.append(Point(x,y).buffer(15));w.view(x,y)
BRANDS={'pertamina':((206,32,40),(0,92,170),'PERTAMINA',['Pertalite','Pertamax','Pertamax Turbo','Dexlite']),'shell':((250,205,20),(214,30,36),'Shell',['Super','V-Power','V-Power Diesel']),'bp':((0,130,62),(250,220,40),'bp',['BP 90','BP 92','BP Ultimate'])}
def station(w,x,y,brand,name,roof=None):
    """A petrol station: raised canopy on columns, pumps, a price board at the road and a small shop behind."""
    col,col2,text,fuels=BRANDS[brand];v=w.road(x,y)
    if roof:
        x,y,l1,l2,a=roof;q=max(range(4),key=lambda q:math.cos(a+q*math.pi/2)*(v.x-x)+math.sin(a+q*math.pi/2)*(v.y-y));n=(math.cos(a+q*math.pi/2),math.sin(a+q*math.pi/2));L,D=(l1,l2) if q%2 else (l2,l1)
    else:
        L,D=17,10;d=math.hypot(v.x-x,v.y-y) or 1;n=((v.x-x)/d,(v.y-y)/d);x,y=w.spot(x,y,7)
        site=Point(x,y).buffer(9)
        for g,p in w.boxes:
            if g.intersects(site) and p[2]*p[3]<220: w.gone.append(id(p))
        if any(g.intersects(site) and p[2]*p[3]>=220 for g,p in w.boxes): return totem(w,x,y,n,brand,name)
    k=Kit(w,x,y,*n);H=5.2;NAVY=(24,40,78)
    k.box('Forecourt',0,-.4,0,L+7,.55,D+7,(176,176,172),CONC)
    k.box('Canopy',0,H,0,L,.9,D,WHITE,SMOOTH,False)
    for sr,so,W_,D_ in((0,D/2,L+.3,.3),(0,-D/2,L+.3,.3),(L/2,0,.3,D+.3),(-L/2,0,.3,D+.3)):
        k.box('Canopy edge',sr,H-.05,so,W_,.75,D_,col,SMOOTH,False);k.box('Canopy edge',sr,H+.7,so,W_+.06,.28,D_+.06,col2 if brand!='pertamina' else WHITE,SMOOTH,False)
    m=max(2,round(L/9))
    for i in range(m):
        r=(i-(m-1)/2)*L/m
        rows=max(1,round(D/11))
        for so in[(j-(rows-1)/2)*D/rows for j in range(rows)]:
            k.box('Canopy column',r,.1,so,.5,H,.5,WHITE);k.box('Pump island',r,.1,so,3.6,.22,1.1,(236,200,60) if brand=='pertamina' else (210,210,206),CONC)
            for sr in(-1.1,1.1): k.box('Fuel pump',r+sr,.3,so,.8,1.7,.55,col)
    inkc=(255,255,255) if brand!='shell' else (214,30,36)
    for f_,l_,o_ in((k,L,D/2),(k.turned(90),D,L/2),(k.turned(-90),D,L/2)): f_.box('Station name',0,H-.1,o_+.1,min(l_*.75,15),2.3,.35,col,SMOOTH,False);f_.sign(0,H+1.05,o_+.36,min(l_*.72,14.4),2.1,text,inkc)
    w.view(*k.at(0,D/2))
    if not roof or D>13:
        o=-D/2-4.2
        if not w.paved.intersects(Point(k.at(0,o)).buffer(4)): k.box('Station shop',0,-.3,o,min(L*.6,14),3.9,4.5,WHITE);k.box('Station shop band',0,2.9,o,min(L*.6,14)+.2,.7,4.7,col2 if brand!='bp' else col,SMOOTH,False);k.box('Station shop window',0,.2,o+2.25,min(L*.6,14)*.8,2.4,.1,GLASS,SMOOTH,False)
    w.keepout.append(Polygon([k.at(a,b) for a,b in((-L/2-4,-D/2-5),(L/2+4,-D/2-5),(L/2+4,D/2+5),(-L/2-4,D/2+5))]))
    totem(w,*k.at(L/2+2.5,D/2+3),n,brand,name)
def totem(w,x,y,n,brand,name):
    x,y=w.spot(x,y,1);col,col2,text,fuels=BRANDS[brand];v=w.road(x,y);d=l=None
    # across the road, so riders read it as they come
    r=min(w.rides,key=lambda q:q.distance(Point(x,y)));s=r.project(Point(x,y));a,b=r.interpolate(max(s-5,0)),r.interpolate(s+5);k=Kit(w,x,y,a.x-b.x,a.y-b.y)
    k.box('Price board',0,-.3,0,3.4,8.4,.6,col);k.box('Price board band',0,5.2,0,3.46,.35,.66,col2,SMOOTH,False);k.box('Price board panel',0,1.1,0,3,3.9,.68,(24,30,52) if brand!='shell' else WHITE,SMOOTH,False)
    for q in(0,180):
        f=k.turned(q);f.sign(0,6.8,.4,3.2,1.6,text,(255,255,255) if brand!='shell' else (214,30,36))
        for i,t in enumerate(fuels): f.sign(0,4.4-i*.92,.4,2.7,.7,t,(255,255,255) if brand!='shell' else (30,30,30),far=False)
    w.keepout.append(Point(x,y).buffer(2.5));w.view(x,y,(80,50,25))
def dress(w,x,y,name,wall,glass=None,ink=(255,255,255),view=None,extra=None,mat=816,top=None,size=42,text=None,back='none',end=False,reach=3,least=0,blocks=None):
    """Colours the real footprint around this point and puts the name on the side the rider sees."""
    own=blocks or w.shape(x,y);B=[t for t in w.boxes if own and t[1] in own]
    if not B: w.notes.append(name+' has no building in the map data');return
    for g,p in B: w.colour[(p[0],p[1])]=(wall,mat,glass)
    v=view or (lambda q:(q.x,q.y))(w.road(x,y));f=w.front(B,v)
    if not f: w.notes.append(name+' has no side towards the road');return
    k,L,h=f;W_=min(L*.85,size,h*2.6);tall=min(6.5,max(1.5,W_/6.5))
    if text is not False and view: k.sign(0,(top or h-.6-tall/2),.7,min(W_,max(6,len(text or name)*tall*.72)),tall,text or name,ink,back);w.view(*k.at(0,1))
    elif text is not False:
        # on the walls where riders can really read it: the best one, and a second one for the stretch that cannot see the first
        S=[]
        for g,p in sorted(B,key=lambda t:min(r.distance(t[0]) for r in w.rides)-t[1][5])[:10]:
            for i in range(4):
                a=p[4]+i*math.pi/2;l,d=(p[3],p[2]) if i%2==0 else (p[2],p[3]);H=p[5];wide=min(l*.85,size,H*2.6);high=min(6.5,max(1.5,wide/6.5));wide=min(wide,max(6,len(text or name)*high*.72))
                if l<4: continue
                q=Kit(w,p[0]+math.cos(a)*d/2,p[1]+math.sin(a)*d/2,math.cos(a),math.sin(a));q.base=(p[0],p[1]);o=max((l-wide)/2-.4,0)
                for r in({0,o,-o} if o>3 else {0}): S.append((q,r,wide,high,H,g))
        V=[w.sights([(*s[0].at(s[1]+e*s[2]*.45,1),s[0].n,s[4]-.6-s[3]/2,s[5]) for s in S]) for e in(-1,0,1)]  # both ends and the middle
        seen=[{j:c*s[2]*(1 if j in l and j in r else .25) for j,c in m.items()} for s,l,m,r in zip(S,*V)];got={}
        for _ in(0,1):
            i=max(range(len(S)),key=lambda i:sum(max(c-got.get(j,0),0) for j,c in seen[i].items()));gain=sum(max(c-got.get(j,0),0) for j,c in seen[i].items())
            if gain<max(.12,.3*sum(got.values())): break
            q,r,wide,high,H,_g=S[i];q.sign(r,(top or H-.6-high/2),.7,wide,high,text or name,ink,back)
            for j in sorted(seen[i],key=lambda j:-seen[i][j])[:6:2]: w.views.append(LineString([w._eyes[j][:2],q.at(r,1)]).buffer(6))
            for j,c in seen[i].items(): got[j]=max(got.get(j,0),c)
        if not got: w.notes.append('no ride sees the name '+(text or name))
    if extra: extra(k,L,h)
    also=ALSO.get(name)
    if view or not also: return
    p=Point(w.wanted(*also[0]));f=w.front(B,(p.x,p.y))
    if text is not False and f and math.hypot(f[0].x-k.x,f[0].y-k.y)>12: r=0;W_=min(f[1]*.85,size,h*2.6);tall=min(6.5,max(1.5,W_/6.5));W_=min(W_,max(6,len(text or name)*tall*.72));f[0].sign(0,(top or f[2]-.6-tall/2),.7,W_,tall,text or name,ink,back);w.views.append(shapely.LineString([(p.x,p.y),f[0].at(0,1)]).buffer(6));also[1](*f)
def mall_sms(k,L,h):
    # the side along the ride is the white car park with louvres and a ramp
    W_=min(L,150);n=int(W_//9);rows=max(2,int((h-9)//4.4))
    for i in range(n):
        for u in range(rows): k.box('Louvres',(i-(n-1)/2)*9,3+u*4.4,.05,7,2.4,.3,(104,84,70),SMOOTH,False)
    k.box('Ramp',0,2.2,2.4,W_*.6,1.1,4,WHITE,CONC,True,5)
def mall_sms_entrance(k,L,h):
    # what a rider sees from the start: a glass front with a canopy under the name (a guess, no photo shows it)
    W_=min(L*.9,46);k.box('Mall glass',0,0,.1,W_,h*.55,.4,(92,130,160),SMOOTH,False)
    for i in range(7): k.box('Mall column',(i-3)*W_/6.2,0,.4,1,h*.55,.8,WHITE,CONC,False)
    k.box('Mall canopy',0,5,2.2,W_*.6,.6,4.5,(200,40,40),SMOOTH,False);k.box('Mall band',0,h*.55,.35,W_+1,.9,.9,(200,40,40),SMOOTH,False)
def mall_alsut(k,L,h):
    # red mosaic panels over a grey base
    tones=[(150,52,44),(172,70,52),(128,44,44),(186,112,60),(160,60,48)];n=max(6,int(min(L,120)//4));w_=min(L,120)/n
    k.box('Mall base',0,0,.2,min(L,120),4.6,.5,(120,122,124),CONC,False)
    for i in range(n):
        for u in range(4): k.box('Mosaic panel',(i-(n-1)/2)*w_,4.7+u*(h-5)/4,.2+.1*((i+u)%2),w_*.98,(h-5)/4*.97,.3,tones[(i*3+u*2+i*u)%5],SMOOTH,False)
def binus_alsut(k,L,h):
    for i in(-1,1): k.box('Campus fin',i*(L/2-.6),0,.3,1.2,h+1.5,1,(0,120,190),SMOOTH,False)
    k.box('Campus entrance',0,0,3,min(L*.5,18),.35,6,WHITE,CONC);k.box('Campus entrance roof',0,5,3,min(L*.5,18),.5,6.5,(240,130,40),SMOOTH)
    k.sign(0,6.3,6.4,12,1.4,'BINUS UNIVERSITY',(0,110,180))
def binus_anggrek(k,L,h):
    for i in(-1,1): k.box('Campus glass',i*L*.32,2,.1,L*.14,h-4,.3,(54,104,150),SMOOTH,False)
def hospital(k,L,h):
    k.box('Hospital entrance roof',0,4.2,3,min(L*.35,16),.6,7,WHITE,CONC);k.sign(0,4.5,6.6,9,1,'UGD  EMERGENCY',(255,255,255),(200,30,36))
    c=min(L*.42,24);k.box('Cross',c,h-4.4,.4,3,.9,.3,(0,140,90),SMOOTH,False);k.box('Cross',c,h-5.45,.4,.9,3,.3,(0,140,90),SMOOTH,False)
def living_world(k,L,h):
    n=12;W_=min(L,110)
    for i in range(n):  # the white roof that sweeps down over the entrance
        t=(i-(n-1)/2)/n;k.box('Sweeping roof',t*W_,8.5+7*abs(math.cos(t*2.2))-1,5,W_/n*1.05,.7,12,WHITE,SMOOTH,False,-t*24)
    k.box('Entrance glass',0,0,.3,W_*.5,9,.4,(92,130,160),SMOOTH,False);k.sign(-W_*.33,7,1,14,3.4,'LIVING WORLD',(255,255,255),(24,92,168))
def tangsel_gate(w,x,y):
    # stands across Jalan Raya Serpong
    r=min(w.rides,key=lambda q:q.distance(Point(x,y)));s=r.project(Point(x,y));a,b=r.interpolate(s-6),r.interpolate(s+6);p=r.interpolate(s);k=Kit(w,p.x,p.y,a.x-b.x,a.y-b.y);TEAL,GREY=(64,160,170),(132,138,140)
    free=[o for o in[i*.5 for i in range(-80,81)] if not w.roadway.intersects(Point(k.at(o,0)).buffer(1.5))]
    left,right=max(o for o in free if o<0),min(o for o in free if o>4)
    far=[o for o in free if o>right+7];right2=far[0] if far and far[0]<34 else right
    for o in(left,right2):
        k.box('Gate tower',o,0,0,2.6,6.6,2.6,(222,232,232),CONC)
        for u in range(5): k.box('Gate tile',o,.4+u*1.25,0,2.7,.55,2.7,TEAL,SMOOTH,False)
        k.box('Gate tower top',o,6.6,0,3,2.6,3,(96,140,150),CONC);k.box('Gate tower cap',o,9.2,0,3.4,.4,3.4,WHITE,CONC)
    m=(left+right2)/2;k.box('Gate beam',m,6.9,0,right2-left,1.6,1.4,GREY,METAL);sm=min(right2-left-6,24)
    k.box('Gate screen',m-sm*.27,5.9,.3,sm*.42,4,1.6,(20,20,24),SMOOTH);k.box('Gate name board',m+sm*.24,6,.3,sm*.5,3.4,1.5,(206,208,204),CONC);k.box('Gate roof',m+sm*.24,9.4,.3,sm*.54,.5,2,WHITE,CONC);k.box('Gate roof',m+sm*.24,9.9,.3,sm*.12,1.3,1.6,WHITE,CONC)
    w.keepout.append(shapely.ops.substring(r,max(s-70,0),s+8).buffer(16))  # no trees in front of the name
    k.sign(m+sm*.24,8.5,1.1,sm*.46,1.2,'SELAMAT DATANG',(40,60,66));k.sign(m+sm*.24,7.1,1.1,sm*.46,.9,'KOTA TANGERANG SELATAN',(0,120,130))
def bronze_columns(w,x,y):
    # rows of bronze columns that step down along an orange wall, and a billboard over the road (km 4.1)
    r=min(w.rides,key=lambda q:q.distance(Point(x,y)));s0=r.project(Point(x,y));Z=[9,8,7,6,5.2,4.6,4.2,4,4.2,4.6,5.2,6,6.6,7]
    for i,h in enumerate(Z):
        for sd in(1,-1):
            p,q=r.interpolate(s0+i*2.6),r.interpolate(s0+i*2.6+1);k=Kit(w,p.x,p.y,p.x-q.x,p.y-q.y)
            o=next((v*.5*-sd for v in range(4,70) if not w.paved.intersects(Point(k.at(v*.5*-sd,0)).buffer(.8))),None)
            if o is None or abs(o)>30: continue
            k.box('Bronze column',o,0,0,1.1,h,1.1,(128,98,56),METAL);k.box('Orange wall',o+(.9 if o>0 else -.9)*0,0,0,1.5,1,2.7,(176,84,44),CONC)
    w.keepout.append(shapely.ops.substring(r,s0-3,s0+38).buffer(26,cap_style='flat'))
def anggrek_gate(w,x,y):
    # the grey corrugated fence and guard post in front of the campus
    r=min(w.rides,key=lambda q:q.distance(Point(x,y)));s=r.length;n=0
    for d in range(12,64,4):
        p,q=r.interpolate(s-d),r.interpolate(s-d+1);k=Kit(w,p.x,p.y,p.x-q.x,p.y-q.y)
        for v in range(8,30):
            c=Point(k.at(-v*.5,0))
            if not w.paved.intersects(c.buffer(.3)):
                k.box('Campus fence',-v*.5-.3,0,0,.25,2.6,4.05,(150,154,156),METAL)
                if n%3==1: k.box('Campus mural',-v*.5-.16,.5,0,.1,1.7,3,[(196,40,44),(60,140,80),(240,150,40),(0,110,180)][n//3%4],SMOOTH,False)
                n+=1;break
    p=r.interpolate(s-10);q=r.interpolate(s-9);k=Kit(w,p.x,p.y,p.x-q.x,p.y-q.y);x_,y_=w.spot(*k.at(-7,0),1.8);g=Kit(w,x_,y_,p.x-x_,p.y-y_)
    g.box('Guard post',0,0,0,2.6,2.8,2.4,WHITE,CONC);g.box('Guard post window',0,1,.05,2,1.1,2.5,GLASS,SMOOTH,False);g.box('Guard post roof',0,2.8,0,3.6,.35,3.4,(90,94,98),CONC);g.sign(0,3.75,1.6,6,1.1,'BINUS UNIVERSITY',(255,255,255),(0,110,180))
    w.keepout.append(Point(x_,y_).buffer(4))
def mosque(w,blocks):
    # a dome over the largest block and one minaret; real outline, the look is a guess
    if not blocks: return
    x,y,l1,l2,an,h,_=max(blocks,key=lambda p:p[2]*p[3]);small=min(l1,l2)
    for p in blocks: w.colour[(p[0],p[1])]=((236,238,228),816,None)
    v=w.road(x,y);k=Kit(w,x,y,math.cos(an),math.sin(an));tone=[(40,130,84),(204,166,60),(60,140,150),(210,214,214)][int(abs(x)+abs(y))%4];d=max(3,min(small*.55,12))
    k.pillar('Dome ring',0,h,0,d*.16,d*1.05,WHITE,CONC);k.ball('Dome',0,h+d*.3,0,d,tone);k.pillar('Dome tip',0,h+d*.78,0,1.2,.15,(204,166,60),SMOOTH,False)
    r,o=max(((a*(l2/2+1),b*(l1/2+1)) for a in(-1,1) for b in(-1,1)),key=lambda q:-Point(k.at(*q)).distance(v))
    if w.paved.intersects(Point(k.at(r,o)).buffer(1)): r,o=r*.8,o*.8
    t=h+7+d*.4;k.pillar('Minaret',r,0,o,t,1.7,WHITE,CONC);k.pillar('Minaret balcony',r,t-2.6,o,.4,2.6,tone);k.ball('Minaret dome',r,t+.3,o,2,tone)
# name, spot in the building, wall colour, glass colour, letters
# Colours by what people know the place for: words in the name, wall, glass, letters. The names come from the open map data.
RED,BLUE,GREEN,NAVY=(206,28,36),(16,84,168),(0,122,72),(34,48,84);PALE=(230,230,226)
STYLES=[('mcdonald',(150,32,30),None,(255,200,40)),('pizza hut',(198,40,36),None,WHITE),('aeon|æon',(236,232,234),None,(170,20,110)),('hypermart',PALE,None,RED),('lotte',PALE,None,RED),('super indo|superindo',PALE,None,RED),
 ('farmers market',(232,236,226),None,GREEN),('transmart',PALE,None,RED),('ramayana|borobudur',(226,214,190),None,RED),('hari hari',PALE,None,RED),('giant',PALE,None,GREEN),('mitra ?10|depo bangunan|ace hardware|electronic city',PALE,None,RED),
 ('bca|bank central asia',(224,232,240),(44,92,150),BLUE),('toyota|honda|nissan|suzuki',(238,238,238),(70,84,96),RED),('byd|denza|bmw|xpeng',(238,238,238),(60,72,84),NAVY),('gramedia|kompas',(226,230,234),(60,100,140),BLUE),
 ('duta buah',(240,232,206),None,GREEN),('sinpasa|intermoda|pasar',(232,206,160),None,(150,60,20)),('atria',(214,200,180),(74,84,92),(120,70,30)),('mercure',(222,218,212),(70,70,96),(96,40,110)),('tentrem',(214,198,170),(76,72,66),(120,84,40)),
 ('hotel|episode|solitaire',(222,212,196),(74,84,92),(130,84,36)),('rs |rsu|hospital|rumah sakit',WHITE,(86,132,150),GREEN),('living plaza|living world',PALE,None,BLUE),('manggala|museum',(206,184,152),None,(90,56,30)),
 ('smp|sma|sd |tk|sekolah|school|universitas|gedung',(236,230,212),None,NAVY),('permata hijau|melrose|icon residences|apartemen|tower|residence|springwood|brooklyn',(226,220,208),(84,100,116),NAVY)]
CHAINS=re.compile("mcdonald|pizza hut|permata hijau suites|atria|super ?indo|bca$|kompas|ace hardware",re.I)
def known(name): return bool(CHAINS.search(name))
def name_buildings(w,named):
    """Large letters on every larger building with a name in the open map data, on the side the rider sees."""
    n=0  # the names say where they stand, so a building behind others gets none
    for name,g,blocks,kind in sorted(named,key=lambda t:-t[1].area):
        blocks=[p for p in blocks if (p[0],p[1]) not in w.colour]
        if not blocks or name.lower() in('ruko','rusun') or len(name)>60 or 'pertamina' in name.lower() or min(r.distance(g) for r in w.rides)>130: continue
        wall,glass,ink=next(((a,b,c) for t,a,b,c in STYLES if re.search(r'(?:^|\b)(?:%s)'%t,name,re.I)),(PALE,None,NAVY))
        text=re.split(r' - | \(',re.sub(r'(\w)\s*-\s+(?=\w{2,3}\b)',r'\1 ',name))[-1 if name.startswith('Yayasan') else 0].strip(' )');c=g.representative_point();dress(w,c.x,c.y,name,wall,glass,WHITE if sum(ink)<560 else ink,size=max(26,min(60,g.area**.5*.35)),back=ink if sum(ink)<560 else wall,text=text.upper() if len(text)<4 else text,blocks=blocks);n+=1
    print('buildings with large names',n)
BUILDINGS=[('SUMMARECON MALL SERPONG',99,-71,WHITE,None,(200,30,36),mall_sms),('Mall @ Alam Sutera',2882,1987,(196,192,184),None,(255,255,255),mall_alsut),('BINUS UNIVERSITY',2406,1796,(232,234,236),(44,92,140),(0,110,180),binus_alsut),
 ('BINUS UNIVERSITY',17137,4286,(224,226,226),(54,104,150),(0,110,180),binus_anggrek),('BINUS UNIVERSITY',17044,4238,(214,208,192),(54,104,150),(0,110,180),None),('RS EMC ALAM SUTERA',2626,-555,WHITE,(86,132,150),(0,120,110),hospital),
 ('LIVING WORLD',2890,-508,(222,222,218),None,(24,92,168),living_world),('BETHSAIDA HOSPITAL',-547,-1644,(226,232,238),(36,104,176),(255,255,255),None),('CBD CILEDUG',8947,1798,(222,196,150),None,(200,30,36),None),
 ('RAMAYANA',9997,1449,(226,214,190),None,(200,30,36),None),('RS SARI ASIH',10096,1291,WHITE,(70,130,110),(0,130,80),None)]
BOARDS=[('SUMMARECON MALL SERPONG',14,62,0,WHITE,(176,28,36)),('HACHI GRILL',3490,728,8,WHITE,(150,30,30)),('BINUS UNIVERSITY',17172,4215,22,WHITE,(0,96,170)),('BINUS UNIVERSITY',2478,1800,25,WHITE,(0,96,170)),('Mall @ Alam Sutera',2700,1930,0,WHITE,(150,40,36)),('RS EMC ALAM SUTERA',2570,-492,20,WHITE,(0,120,110)),('LIVING WORLD',2800,-380,10,WHITE,(24,92,168)),
 ('TRANSMART GRAHA RAYA',5325,-46,25,WHITE,RED),('QBIG BSD CITY',1130,-4860,0,WHITE,(230,110,20)),('NATIONAL HIGH',15103,2516,15,WHITE,(20,60,120)),('PASAR MODERN INTERMODA',1690,-8925,-70,WHITE,(30,110,70))]
ALSO={'SUMMARECON MALL SERPONG':((14,55),mall_sms_entrance)}  # a second spot from which the name must be readable: here the start of the ride
# footbridges as the street photos show them: position, billboard, side panels, handrail. Billboards carry no real advert.
BRIDGES=[(1438,1218,(214,212,206),(120,120,116),(150,152,154)),(1547,1051,(236,138,178),(60,130,130),(44,58,96)),(1680,771,(238,240,242),(226,228,230),(44,58,96)),(2006,348,(244,244,242),(96,160,72),(44,58,96)),
 (2200,-57,(250,212,40),(54,62,90),(44,58,96)),(2385,-447,(246,206,60),(104,176,66),(44,58,96)),(1149,1580,(150,196,232),(236,236,236),(58,56,92)),(15092,2546,None,(222,224,222),(222,224,222))]
def bridge_style(fb): return min(BRIDGES,key=lambda b:math.dist(b[:2],fb[len(fb)//2]))
def rail_colour(fb): return bridge_style(fb)[4]
def footbridge(w,l,fb,at,clear):
    _,_,board,side,rail=bridge_style(fb);mx,my=at;r=min(w.rides,key=lambda q:q.distance(Point(mx,my)));s=r.project(Point(mx,my));a,b=r.interpolate(max(s-4,0)),r.interpolate(s+4)
    (x0,y0),(x1,y1)=l.coords[0],l.coords[-1];nx,ny=-(y1-y0),x1-x0
    if nx*(b.x-a.x)+ny*(b.y-a.y)>0: nx,ny=-nx,-ny
    k=Kit(w,mx,my,nx,ny);k.base=(mx,my);e=sorted((q[0]-mx)*k.t[0]+(q[1]-my)*k.t[1] for q in((x0,y0),(x1,y1)));lo,hi=e[0]-3.4,e[1]+3.4;m,L=(lo+hi)/2,hi-lo
    if board:
        W_=min(L*.62,17);k.box('Billboard',m,6.7,1.45,W_,4.7,.5,board,SMOOTH,False);k.box('Billboard frame',m,11.4,1.45,W_+.3,.25,.7,(70,72,76),SMOOTH,False)
        for sd in(-1,1): k.box('Bridge panel',m+sd*(L+W_)/4,6.5,1.35,(L-W_)/2,2.3,.25,side,SMOOTH,False)
        ink=(38,40,46);k.sign(m,9,1.75,W_*.7,2.2,'RUANG IKLAN',ink);k.turned(180,0,0).sign(-m,9,-1.15,W_*.7,2.2,'RUANG IKLAN',ink)
    else:
        k.box('Bridge roof',m,8.9,0,L+1,.25,3.2,(236,236,232),SMOOTH,False)
        for i in range(4): k.box('Bridge roof post',lo+.5+(L-1)*i/3,6,1.1,.18,2.9,.18,rail,SMOOTH,False)
    # stairs at both ends, along the road
    solid=[g for g,p in w.boxes if g.distance(Point(mx,my))<L]
    for q in(lo,hi):
        for sd in(1,-1):
            f=Kit(w,*k.at(q,0),*k.t);f.base=(mx,my);site=Polygon([f.at(u,v) for u,v in((sd*1.3,-1),(sd*10.4,-1),(sd*10.4,1),(sd*1.3,1))])
            if clear.intersects(site) or w.paved.intersects(site) or any(g.intersects(site) for g in solid): continue
            f.box('Bridge stairs',sd*5.8,2.6,0,10.6,.4,1.9,(150,152,156),CONC,False,-sd*32);f.box('Bridge stairs rail',sd*5.8,3.5,.95,10.6,.9,.1,rail,SMOOTH,False,-sd*32);w.keepout.append(site.buffer(1));break
    free=[v*.5 for v in range(int(lo*2)+8,int(hi*2)-7) if not clear.intersects(Point(k.at(v*.5,0)).buffer(.75))]
    if free: k.box('Bridge pillar',min(free,key=lambda v:abs(v-m)),0,0,1,5.6,1.1,(168,168,164),CONC)
    for u in(lo+2,m,hi-2): w.view(*k.at(u,0),(110,80,50,20))
def spans(w,x,y,far=34):
    """Where the road runs at this spot, seen by the rider: a kit on the ride, and the free strips to the left, in the middle and to the right."""
    r=min(w.rides,key=lambda q:q.distance(Point(x,y)));s=r.project(Point(x,y));a,b,p=r.interpolate(max(s-6,0)),r.interpolate(s+6),r.interpolate(s);k=Kit(w,p.x,p.y,a.x-b.x,a.y-b.y)
    free=[o for o in[i*.5 for i in range(-far*2,far*2+1)] if not w.roadway.intersects(Point(k.at(o,0)).buffer(.6))];left=max(o for o in free if o<0);mid=min(o for o in free if o>1);end=mid
    while end+.5 in free: end+=.5
    return k,left,mid,end,min((o for o in free if o>end+4),default=end)
def paramount_gate(w,x,y):
    # the white gate with two arches and a golden dome over Boulevard Gading Serpong
    k,l,m0,m1,rr=spans(w,x,y);WALL,GOLD,NIGHT=(238,234,222),(206,160,40),(70,80,96);l-=.3;print('paramount gate',l,m0,m1,rr)
    if rr==m1: rr=m1+(m0-l)
    top=max(m0-l,rr-m1)/2+3.2
    for a,b,n in((l-3.4,l,'Gate pier'),(m0,max(m1,m0+1.6),'Gate pier'),(rr,rr+3.4,'Gate pier')): k.box(n,(a+b)/2,0,0,b-a,top+.4,4,WALL,CONC)
    for a,b in((l,m0),(m1,rr)): k.arch('Gate arch',(a+b)/2,top-(b-a)/2-2.4,0,b-a,3.8,2.3,WALL,CONC,9)
    c=(l+rr)/2;W_=rr-l+6.8;k.box('Gate wall',c,top,0,W_,3.6,4,WALL,CONC);k.box('Gate cornice',c,top+3.6,0,W_+.8,.5,4.8,WHITE,CONC,False)
    for i in(0,1,6,7): k.box('Gate window',c+(i-3.5)*W_/8.6,top+1,2.02,1.1,1.6,.1,NIGHT,SMOOTH,False)
    for i in(-3,-2,2,3): k.ball('Gate ball',c+i*W_/7,top+4.6,0,1.1,GOLD)
    k.pillar('Gate drum',c,top+4.1,0,2,7,WALL,CONC,False);k.ball('Gate dome',c,top+6,0,7,GOLD);k.pillar('Gate spire',c,top+9,0,4,.3,GOLD,SMOOTH,False)
    wings=[(g,p) for g,p in w.boxes if g.distance(LineString([k.at(l-22,0),k.at(rr+22,0)]))<3]  # the open data has the wings of the gate
    for g,p in wings: w.colour[(p[0],p[1])]=(WALL,CONC,None)
    print('gate wings',len(wings))
    for sd,e in((-1,l-3.4),(1,rr+3.4)):
        n=next((n for n in(18,12,6) if not w.paved.intersects(Polygon([k.at(e+sd*u,v) for u,v in((.6,-1.6),(n,-1.6),(n,1.6),(.6,1.6))])) and not any(g.distance(Point(k.at(e+sd*n/2,0)))<n/2 for g,_ in wings)),0)
        if n:
            k.box('Gate wing',e+sd*n/2,0,0,n,7,3.2,WALL,CONC);k.box('Gate wing top',e+sd*n/2,7,0,n+.4,.4,3.8,WHITE,CONC,False)
            for i in range(n//6):
                for u,h in((.4,3),(4.4,1.6)): k.box('Gate window',e+sd*(3+i*6),u,1.62,2.6,h,.1,NIGHT,SMOOTH,False)
    n=min(16,W_*.48);k.box('Gate name wall',c,top-1.2,2.1,n,4.6,.3,(26,40,84),SMOOTH,False);k.sign(c,top,2.35,n-.8,2,'PARAMOUNT LAND',WHITE);k.sign(c,top+2.2,2.35,n*.55,2,'IL LAGO',(244,206,90))
    r=min(w.rides,key=lambda q:q.distance(Point(x,y)));s=r.project(Point(x,y));w.keepout.append(LineString([k.at(l-22,0),k.at(rr+22,0)]).buffer(4));w.views.append(shapely.ops.substring(r,max(s-120,0),s).buffer(9))
def gantry(w,x,y):
    k,l,m0,m1,rr=spans(w,x,y);rr=rr if rr>m1 else m1
    for u in(6.6,8): k.box('Gantry beam',(l+rr)/2,u,0,rr-l+1,.25,.9,(214,216,216),METAL,False)
    for o in(l-.2,rr+.2): k.box('Gantry post',o,0,0,.45,8.2,.6,(200,202,204),METAL)
def market_fence(w,x,y,length=110):
    # the red, yellow and green railing on the median at Pasar Palmerah
    r=min(w.rides,key=lambda q:q.distance(Point(x,y)));s=r.project(Point(x,y));C=[(204,40,40),(236,184,40),(40,140,70)]
    for i in range(length//8):
        a,b=r.interpolate(s+i*8),r.interpolate(s+i*8+8);p=r.interpolate(s+i*8+4);k=Kit(w,p.x,p.y,(b.y-a.y),-(b.x-a.x))  # faces across the road
        o=next((v*.25 for sg in(1,) for v in range(6,60) if not w.roadway.intersects(Point(k.at(0,v*.25)).buffer(.05))),None)
        if o is not None and o<8:
            for j in(-1,1): k.box('Market fence',j*2,.95,o,3.7,1.1,.15,C[(i*2+(j>0))%3],METAL,False)
def build(w,places,roofs,landmarks,shape,roadway,wanted):
    w.shape,w.roadway,w.wanted=shape,roadway,wanted
    for l in landmarks:
        if not w.near(l['x'],l['y'],60): continue
        if l['kind']=='clock_tower': w.tower=(l['x'],l['y']);clock_tower(w,l['x'],l['y']);sutera_gate(w,*wanted(2508,-553))
        else: monument(w,l['x'],l['y'])
    for x,y,f in((1486,1151,tangsel_gate),(1428,1246,bronze_columns)):
        x,y=wanted(x,y)
        if w.near(x,y,25): f(w,x,y)
    for name,x,y,wall,glass,ink,extra in BUILDINGS:
        x,y=wanted(x,y)
        if w.near(x,y,200): dress(w,x,y,name,wall,glass,ink,extra=extra,back=WHITE if 'BINUS' in name else 'none',end=glass==(54,104,150))
    for x,y,near,f in((-496,-1955,25,paramount_gate),(2625,1800,25,gantry),(18590,3599,25,market_fence)):
        x,y=wanted(x,y)
        if w.near(x,y,near): f(w,x,y)
    if w.near(*wanted(4312,-33),15):
        x,y=w.spot(*wanted(4320,-44),6);k=Kit(w,x,y,-1,.35);k.box('Letter hedge',0,0,0,13,.7,1.6,(66,100,48),GRASS);k.sign(0,1.75,0,12,2.1,'GRAHA RAYA',WHITE)
        for r_ in(-5,0,5): k.pillar('Letter tree trunk',r_,0,-5,3.2,.35,(96,76,56));k.ball('Letter tree',r_,4.6,-5,4.6,(58,98,46),GRASS);w.keepout.append(Point(x,y).buffer(8))
    for name,x,y,back_by,ink,col in BOARDS:
        left='MALL' not in name.upper() and x<17000;x,y=wanted(x,y)
        if w.near(x,y,60): w.board(x,y,name,ink,col,back_by,left=left)
    x,y=wanted(18764,3616)  # across the junction in front of the start at Stasiun Palmerah
    if w.near(x,y,20): k=Kit(w,x,y,.1,-1);k.box('Name board',0,-.4,0,11.8,4.3,.7,(200,40,36),CONC);k.sign(0,1.95,.45,11,2.4,'STASIUN PALMERAH',WHITE);k.turned(180).sign(0,1.95,.45,11,2.4,'STASIUN PALMERAH',WHITE);w.keepout.append(Point(x,y).buffer(8))
    x,y=wanted(17178,4269)
    if w.near(x,y,5): anggrek_gate(w,x,y)
    for r in w.rides: w.views.append(shapely.ops.substring(r,max(r.length-110,0),r.length).buffer(9))  # the finish arch stays in sight
    done=[]
    for nm,x,y,kind,cat in places:
        x,y=wanted(x,y);t=nm.lower()
        if kind!='fuel' or 'hotdog' in t or not w.near(x,y,60) or any(math.dist((x,y),q)<75 for q in done): continue
        roof=min((q for q in roofs if math.dist(q[:2],(x,y))<48),key=lambda q:math.dist(q[:2],(x,y)),default=None);done.append((x,y))
        brand='shell' if 'shell' in t else 'bp' if 'bp' in t.split() or 'bp-akr' in t else 'pertamina';station(w,x,y,brand,nm,roof)
    return w
