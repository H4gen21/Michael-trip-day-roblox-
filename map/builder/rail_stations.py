"""Layout of each station on the commuter line, called by rail.py.
Positions are metres along the track from the station's point (a, b) and metres to the left of the eastbound track (t),
taken from the building outlines, platforms and footbridges in the map data. pl holds the platforms from right to left."""
import math
from shapely.geometry import Point,Polygon
def inner(cs,side): v=sorted(c[1] if side==0 else c[2] for c in cs);return v[len(v)//2]   # usual place of a platform's right (0) or left (1) edge
def beside(b,st,look,d,a,c,out,side='t1',which=-1,floors=1,cross=True,**k):
    # station building directly beside a platform, and a walkway over the rails at the platform end to reach the other side
    pl=st['pl'];cs=pl[which];e=max(x[2] for x in cs if d+a-20<=x[0]<=d+c+20) if side=='t1' else min(x[1] for x in cs if d+a-20<=x[0]<=d+c+20)
    j=b.hall(st,look,d+a,d+c,*((e,out) if side=='t1' else (out,e)),side,floors);b.crossing_path(st,pl,**k) if cross else None
    i=len(pl)-1 if which==-1 else which;return dict(holes={i:{2 if side=='t1' else 1:[(d+a,d+c)]}})
def jatake(b,st,look,d):
    f='Station Jatake';b.concourse(st,look,d+2,d+15,-8.5,33,st['pl'],gaps_t1=[(d+2.3,d+14.7)],gaps_t0=())
    b.shell(f,look,d-15,d+26,33,60,.15,3,3.525,[('t0',d+2.3,d+14.7,2),('t1',d,d+11,0),('s0',42,48,0)]);b.box(f,'Hall floor',d-15,d+26,33,60,0,.15,col=(200,198,192),solid=True)
    b.box(f,'Hall floor',d-15,d+26,33,46,6.7,7.2,col=(200,198,192),mat=816,solid=True);b.box(f,'Hall floor',d-15,d+26,33,46,3.3,3.7,col=(200,198,192),mat=816,solid=True)
    b.wall(f,'Hall wall','s',46,d-15,d+26,7.2,8.3,[(d+2,d+10)],.15,col=look['wall'],mat=816,solid=True)
    run=7.05/math.tan(math.radians(33));b.stairs(f,(d+4,46+run,.15),(d+4,46,7.2),2.6,moving=True);b.stairs(f,(d+7.5,46+run,.15),(d+7.5,46,7.2),3.4)
    b.gateline(f,38,d-14.6,d+25.6,7.2,along=True);b.roof(f,'flat',d-17,d+28,32,60.5,10.8,look['roof']);b.sign(f,'STASIUN JATAKE',d+5.5,60.4,8.6,16,1.6,back=(96,38,32))
    for s0,s1 in((d-15.3,d-3),(d+14,d+26.3)):  # brick-red panels beside the louvred middle of the front
        b.box(f,'Brick panel',s0,s1,60.1,60.45,.1,10.7,col=look['wall'],mat=848)
    for s in(d-15.3,d+26.3): b.box(f,'Brick panel',s-.15,s+.15,49.5,60.4,.1,10.7,col=look['wall'],mat=848)
    for i in(1,2):
        for k in(.95,1.55,2.15): b.box(f,'Louvre',d-2.8,d+13.8,60.12,60.42,.15+3.525*i+k,.45+3.525*i+k,col=look['band'],mat=1088)
    # the big flat canopy over the drop-off, on tall columns
    b.box(f,'Entrance canopy',d-20,d+31,59.5,76,11.2,12,col=(176,180,182),mat=1088)
    for k in(-18,-6,5.5,17,29):
        if not b.road_near(*b.E.on(d+k,74.6)): b.part(f,'Hall column',*b.E.on(d+k,74.6),b.hb+5.6,(.7,11.6,.7),b.E.at(d)[2],col=(168,172,176),mat=816,solid=True)
def cicayur(b,st,look,d):
    h=beside(b,st,look,d,-6,10,24);f='Station Cicayur';sheds(b,f,[(d-34,d-21),(d-18,d-5)],43,(70,74,80))
    for k in(-5.6,-3.4,7.4,9.6): b.part(f,'Hall column',*b.E.on(d+k,24.6),b.hb+2.5,(.35,5,.35),b.E.at(d)[2],col=(244,244,240),mat=816,solid=True)
    b.fence(f,'Panel wall',d-60,d+64,21.5,1.9,(158,158,154),(140,140,136),step=8,gaps=[(d-9,d+13)],mat=816);return h
def sheds(b,f,spans,t,col):
    # low sheet roofs on posts over parked motorbikes
    for a,c in spans:
        if not b.clear(a,c,t-2,t+2): continue
        b.box(f,'Bike shed roof',a,c,t-2.2,t+2.2,2.5,2.62,col=col,mat=1088)
        for s in(a+.3,c-.3): b.box(f,'Bike shed post',s-.07,s+.07,t-1.9,t+1.9,2.3,2.5,col=(110,114,118),mat=1088);b.part(f,'Bike shed post',*b.E.on(s,t+1.8),b.hb+1.2,(.14,2.6,.14),b.E.at(s)[2],col=(110,114,118),mat=1088,solid=True)
        b.keep(a,c,t-2.2,t+2.2)
def cisauk(b,st,look,d):
    pl=st['pl'];n=b.street_tower(st,look,d-6,30,1,-1);z=b.street_tower(st,look,d-4,-24,-1,-1)
    b.concourse(st,look,d-12,d+12,-24,30,pl,gaps_t0=[z],gaps_t1=[n],gaps_s1=[(19.4,22.6)]);b.gateline('Station Cisauk',d+0,14.6,29.8,7.2)
    f='Station Cisauk'  # the dark louvres under the roof, and the rounded end over the street
    b.box(f,'Louvre band',d-12.3,d+12.3,-24.3,30.3,12.7,14.3,col=look['band'],mat=1088);b.box(f,'Upper window',d-12.1,d+12.1,-24.1,30.1,11.3,12.2,col=(84,112,134),mat=1568)
    x,y=b.E.on(d,30);u=b.E.at(d)[2]
    for nm,r,h0,h1,col in(('Rounded end',12,10.9,12.7,look['wall']),('Upper window',12.1,11.3,12.2,(84,112,134)),('Louvre band',12.3,12.7,14.3,look['band']),('Roof',13,14.3,14.6,look['roof'])): b.part(f,nm,x,y,b.hb+(h0+h1)/2,(h1-h0,2*r,2*r),u,math.pi/2,col=col,mat=1088 if r>12.1 else 272,shape=2)
    b.sign(f,'Cisauk',d,42.4,12.1,9,2,back=look['band'])
    # the leaning zinc pillars at the exits; that they lean is from a newspaper report, their places are a guess
    for t,sg in((-24,-1),(30,1)):
        for k in(5,10):  # on the other half the stairs come up from the street
            for e in(-1.3,1.3): p,q=b.E.on(d+k,t+sg*.5),b.E.on(d+k+e,t+sg*2.6);b.beam('Station Cisauk','Leaning pillar',(*p,b.hb+.1),(*q,b.hb+10.4),.3,.3,col=(176,182,188),mat=1088)
    # the skywalk to the BSD Intermoda terminal, along its line on the map
    w=max((x['points'] for x in b.R['footbridges'] if x['kind']=='footway' and math.dist(st['at'],x['points'][0])<500 and math.dist(st['at'],x['points'][-1])<500),key=len);w=w if math.dist(w[0],st['at'])<math.dist(w[-1],st['at']) else w[::-1]
    b.skywalk(st,look,[b.E.on(d+12,21)]+[tuple(p) for p in w[1:]],w=3.2)
def serpong(b,st,look,d):
    pl=st['pl'];h=beside(b,st,look,d,-21,23,26,floors=2,cross=False);z=b.street_tower(st,look,d+2,-14,-1,-1);b.concourse(st,look,d-10,d+14,-14,inner(pl[-1],1),pl,gaps_t0=[z]);return h
def rawa_buntu(b,st,look,d): return beside(b,st,look,d,-17,3,26)
def sudimara(b,st,look,d):
    f='Station Sudimara';h=beside(b,st,look,d,-3,37,21,t0=-24);b.shell(f,look,d-13,d+82,-23,-13,.15,1,4.2,[('t0',d+20,d+30,0),('t1',d+20,d+30,0)]);b.box(f,'Hall floor',d-13,d+82,-23,-13,0,.15,col=(200,198,192),solid=True)
    b.roof(f,'flat',d-14,d+83,-24,-12.4,4.4,look['roof']);b.sign(f,'STASIUN SUDIMARA',d+25,-23.4,3.7,14,1.1,back=(24,70,130))
    b.fence(f,'Concrete wall',d-24,d+110,-24.4,1.7,(150,150,146),(134,78,52),step=10,gaps=[(d+17,d+33)],mat=816);return h
JM=-15  # metres right of the line where Jurangmangu's striped fence stands
def jurangmangu(b,st,look,d):
    pl=st['pl'];p=pl[0];h=beside(b,st,look,d,-34,14,-20,'t0',0,cross=False);b.hall(st,look,d-34,d+14,max(c[2] for c in pl[-1] if c[0]>d-40),24,'t1')
    # the footbridge past the platform ends
    s=b.street_tower(st,look,d+64,18,1,-1);z=b.street_tower(st,look,d+64,-12,-1,-1);b.concourse(st,look,d+61,d+67,-12,18,[],gaps_t0=[z],gaps_t1=[s]);b.crossing_path(st,pl)
    # the long low fence of red, orange, white and grey stripes that carries the name, and sheet roofs over the motorbikes
    f='Station Jurangmangu';C=[(200,46,42),(232,126,44),(240,240,236),(150,154,158)];n=0
    for k in range(44):
        s=d+17+k*.75
        if b.clear(s-.2,s+.2,JM-.2,JM+.2): x,y=b.E.on(s,JM);n+=1;b.part(f,'Striped fence',x,y,b.high(x,y)+.9,(.5,1.9,.12),b.E.at(s)[2],col=C[k*7%4 if k%3 else k%4],mat=1088,solid=True)
    b.sign(f,'STASIUN JURANGMANGU',d+33,JM-.25,1.5,12,1,back=(200,46,42)) if n>20 else print('Jurangmangu: no room for the striped fence',n)
    sheds(b,f,[(d+31,d+43),(d+46,d+58)],-25.5,(126,112,100))
    h['holes'][len(pl)-1]={2:[(d-34,d+14)]};return h
def pondok_ranji(b,st,look,d): return beside(b,st,look,d,-66,55,27)
def kebayoran(b,st,look,d):
    pl=st['pl'];n=b.street_tower(st,look,d+10,26,1,-1);z=b.street_tower(st,look,d-20,-12,-1,-1)
    b.concourse(st,look,d-46,d+53,-12,26,pl,gaps_t0=[z],gaps_t1=[n],gaps_s0=[(-11.9,-9)]);b.gateline('Station Kebayoran',d+24,-11.6,25.6,7.2)
    # high beige walls with light grey panels for columns, tall narrow windows between them and dark lattice above
    f='Station Kebayoran'
    for t,sg in((-12,-1),(26,1)):
        for k in range(12):
            s=d-46+99*k/11;x,y=b.E.on(s,t+sg*.25)
            if abs(s-(d-20 if t<0 else d+10))>2.7: b.part(f,'Hall pilaster',x,y,b.hb+10.9,(1.3,8.4,.5),b.E.at(s)[2],col=(186,190,194),mat=1088)  # not in the doorways
            if k<11: x,y=b.E.on(s+4.5,t+sg*.1);b.part(f,'Tall window',x,y,b.hb+12.6,(1.5,3.2,.24),b.E.at(s)[2],col=(70,88,102),mat=1568)
        b.box(f,'Lattice panels',d-46,d+53,t+sg*.05-.12,t+sg*.05+.12,14.4,15.1,col=(66,68,72),mat=1088)
    for t in(-14.5,28.5): b.fence(f,'Green fence',d-70,d+90,t,1.7,(46,124,76),(36,100,62),step=8,gaps=[(d-36,d-14),(d+4,d+30)])
    # the long footbridge from the hall to the busway stop
    f=max((x for x in b.R['footbridges'] if math.dist(st['at'],x['points'][0])<90),key=lambda x:len(x['points']))['points'];i=min(range(len(f)),key=lambda i:math.dist(f[i],(st['at'][0]+74,st['at'][1]-178)))
    b.skywalk(st,look,[b.E.on(d-46,-10.45),b.E.on(d-57,-12.2)]+[tuple(p) for p in f[2:i+1] if math.dist(p,b.E.on(d-57,-12.2))>4],w=2.8)
OLD=21.2
def palmerah(b,st,look,d):
    pl=st['pl'];n=b.street_tower(st,look,d+12,20,1,-1);z=b.street_tower(st,look,d+34,-7,-1,1)
    b.concourse(st,look,d+7,d+111,-7,20,pl,gaps_t0=[z],gaps_t1=[n],gaps_s0=[(.5,3.5)]);b.gateline('Station Palmerah',d+36,-6.6,19.6,7.2);b.gateline('Station Palmerah',d+24,-6.6,19.6,7.2)
    for t,sg in((-7,-1),(20,1)):  # blue braces that hold the big silver roof
        for k in range(12):
            q=d+10+k*8.9;a=lambda e,o,h:(*b.E.on(q+e,t+sg*o),b.hb+h)
            if (d+8<q<d+21 if sg>0 else d+30<q<d+43): continue  # the stairs from the street come up here
            for e in(-2.6,2.6): b.beam('Station Palmerah','Roof brace',a(0,.35,7.4),a(e,1.7,10.9),.22,.22,col=look['accent'],mat=1088)
    # dark blue trusses under the long slope of the roof on the west side, and the old white station house below it
    f='Station Palmerah'
    for k in range(1,7): s=d+12+k*16;b.beam(f,'Roof truss',(*b.E.on(s,20.3),b.hb+7.6),(*b.E.on(s+8,20.3),b.hb+10.7),.2,.25,col=(30,52,104),mat=1088);b.beam(f,'Roof truss',(*b.E.on(s+8,20.3),b.hb+10.7),(*b.E.on(min(s+16,d+111),20.3),b.hb+7.6),.2,.25,col=(30,52,104),mat=1088)
    for s in(d+44,d+52,d+60,d+68,d+76,d+84):
        if b.clear(s,s+18,OLD,OLD+5):
            b.box(f,'Old station house',s,s+18,OLD,OLD+5,-.2,3.7,col=(242,242,238),mat=816,solid=True);b.roof(f,'gable',s-.7,s+18.7,OLD-.7,OLD+5.7,3.7,(140,144,148),rise=1.9)
            for k in(3,9,15): b.box(f,'Old wooden door',s+k-.8,s+k+.8,OLD+4.95,OLD+5.08,0,2.5,col=(116,52,40),mat=512)
            b.keep(s,s+18,OLD,OLD+5);b.fence(f,'Green and white fence',s-14,s,OLD+3,1.3,(60,140,86),(240,240,236),step=3);break
    else: print('Palmerah: no room for the old station house')
    b.fence(f,'Black fence',d+45,d+112,-9.5,1.5,(40,42,46),(240,240,238),step=6)
    # the footbridge at the south end, over the tracks and both streets
    f=max((x for x in b.R['footbridges'] if math.dist(st['at'],x['points'][0])<60),key=lambda x:len(x['points']));b.skywalk(st,dict(look,accent=(226,230,232),roof=(236,238,240)),[tuple(p) for p in f['points']],w=2.6,start=True,gaps=[Polygon([b.E.on(d+a,t) for a,t in((-15,.4),(0,.4),(0,3.6),(-15,3.6))])] )
    b.box('Station Palmerah','Skywalk',d-11.8,d+7,.3,3.7,6.8,7.2,col=(196,196,194),mat=816,solid=True);b.box('Station Palmerah','Skywalk roof',d-11.8,d+7,0,4,10.2,10.35,col=(236,238,240),mat=1088)
    for t in(.35,3.65): b.wall('Station Palmerah','Skywalk rail','s',t,d-11.6,d+7,7.2,8.3,(),.1,col=(226,230,232),mat=1088,solid=True)
def tanah_abang_new(b,d):
    """The building opened in 2025: a glass hall across the tracks and a round entrance hall on Jalan Jatibaru, under a wavy roof.
    The outline is from the map data and the wavy roof and glass from a report; colours and the inside of the outline are guesses. It is not open inside."""
    x0,y0=b.E.on(d);u=b.E.at(d+100)[2];n=(-u[1],u[0]);at=lambda s,t:(x0+u[0]*s+n[0]*t,y0+u[1]*s+n[1]*t);f='Station Tanah Abang';WHITE,PANE,GREY=(238,240,240),(120,160,182),(150,156,162)
    def box(name,s0,s1,t0,t1,h0,h1,**k): x,y=at((s0+s1)/2,(t0+t1)/2);b.part(f,name,x,y,b.hb+(h0+h1)/2,(s1-s0,h1-h0,t1-t0),u,**k)
    H0,H1=7.2,19;hall=[(74,192,-58,-27),(192,278,-56,-19)]
    for s0,s1,t0,t1 in hall:
        box('New hall floor',s0,s1,t0,t1,H0-.8,H0,col=(206,206,202),mat=816,solid=True);box('New hall glass',s0+.6,s1-.6,t0+.6,t1-.6,H0,H1,col=PANE,mat=1568,solid=True)
        for h in(10.6,14.8): box('New hall band',s0,s1,t0,t1,h,h+.8,col=WHITE,mat=1088)
        for k in range(int((s1-s0)/8)+1):  # white fins on both long sides
            s=min(s0+k*8,s1-.3)
            for t in(t0-.2,t1+.2): box('New hall fin',s,s+.35,t-.45,t+.45,H0,H1,col=WHITE,mat=1088)
        box('New hall ground floor',s0+2,s1-2,t0+2,min(t1,-39),0,H0-.8,col=(214,214,210),mat=816,solid=True);box('New hall shop front',s0+4,s1-4,t0+1.8,t0+2.1,.4,4.4,col=PANE,mat=1568)
        for s in(s0+8,(s0+s1)/2,s1-8):  # columns between the tracks and beside them
            for t in(t0+1,t1-.8):
                p=Point(at(s,t))
                if b.allrun.distance(p)>1: box('New hall column',s-.5,s+.5,t-.5,t+.5,-.5,H0-.8,col=GREY,mat=816,solid=True)
    # the wavy roof, in long waves like rails
    wave=lambda s:H1+1.6+1.5*math.sin((s-70)/34*2*math.pi/1.6);S=[70+i*212/24 for i in range(25)]
    for a,c in zip(S,S[1:]):
        t0,t1=(-61,-24) if c<=192 else (-59,-16);p,q=at(a,(t0+t1)/2),at(c,(t0+t1)/2);b.beam(f,'New hall roof',(*p,b.hb+wave(a)),(*q,b.hb+wave(c)),t1-t0,.5,col=(226,230,232),mat=1088,extend=.2)
    # the round entrance hall
    x,y=at(165,-70);drum=lambda name,r,h0,h1,**k:b.part(f,name,x,y,b.hb+(h0+h1)/2,(h1-h0,2*r,2*r),(0,1),math.pi/2,shape=2,**k)
    drum('Round hall base',26.4,-.5,.5,col=(200,198,192),mat=816,solid=True);drum('Round hall glass',25.4,.5,20.4,col=PANE,mat=1568,solid=True)
    for h in(5.6,10.6,14.8): drum('Round hall band',26,h,h+.8,col=WHITE,mat=1088)
    drum('Round hall roof',28.5,20.4,21.2,col=(226,230,232),mat=1088);drum('Round hall roof',21,21.2,22.4,col=WHITE,mat=1088)
    for k in range(20):
        a=math.radians(180+k*180/19);o=(math.cos(a)*26.3,math.sin(a)*26.3);v=(math.cos(a)*u[0]+math.sin(a)*n[0],math.cos(a)*u[1]+math.sin(a)*n[1]);b.part(f,'Round hall fin',*at(165+o[0],-70+o[1]),b.hb+13,(1.1,15,.35),v,col=WHITE,mat=1088)
    box('Round hall canopy',152,178,-103,-93,4.6,5,col=(226,230,232),mat=1088)
    for s in(153,165,177): box('Round hall canopy post',s-.2,s+.2,-102.4,-102,-.3,4.6,col=GREY,mat=1088,solid=True)
    box('Round hall doors',157,173,-96,-95.3,.4,4.2,col=(60,84,98),mat=1568)
    for k,(s,t,wide) in enumerate(((165,-97.2,26),(108,-58.8,28))): xx,yy=at(s,t);b.part(f,'Sign',xx,yy,b.hb+(7.8 if k==0 else 12.9),(wide,1.7,.25),u,col=(24,70,130),kids=b.both('STASIUN TANAH ABANG',col=(255,255,255)))
    b.taken+=[Polygon([at(s,t) for s,t in((s0,t0),(s1,t0),(s1,t1),(s0,t1))]) for s0,s1,t0,t1 in hall]+[Point(x,y).buffer(28)]
def tanah_abang(b,st,look,d):
    pl=[c for c in st['pl'] if c[0][0]<d-110];z=b.street_tower(st,look,d-90,-37,-1,1);b.concourse(st,look,d-112,d-68,-37,3,pl,gaps_t0=[z]);b.gateline('Station Tanah Abang',-33,d-111.6,d-68.4,7.2,along=True)
    f='Station Tanah Abang'  # brown slats under the dark-edged roof, a small arched roof at the end, and the green fence on the street
    for k in range(22):
        s=d-111+k*2
        if not d-93<s<d-87: x,y=b.E.on(s,-37.3);b.part(f,'Brown slats',x,y,b.hb+9.6,(.7,2.8,.16),b.E.at(s)[2],col=(122,82,54),mat=512)
    for t in(-40.3,6.3): b.box(f,'Roof edge',d-115.2,d-64.8,t-.12,t+.12,10.6,11.3,col=look['accent'],mat=1088)
    for s in(d-115.2,d-64.8): b.box(f,'Roof edge',s-.12,s+.12,-40.3,6.3,10.6,11,col=look['accent'],mat=1088)
    b.roof(f,'arch',d-64.6,d-55,-39,-27,9.4,look['roof'],rise=2)
    for s in(d-63.6,d-56):
        for t in(-38,-28):
            x,y=b.E.on(s,t)
            if b.allrun.distance(Point(x,y))>1 and not b.road_near(x,y): b.part(f,'Hall column',x,y,b.hb+4.6,(.35,9.8,.35),b.E.at(s)[2],col=look['post'],mat=1088,solid=True)
    b.fence(f,'Green fence',d-190,d-10,-36.6,1.7,(46,124,76),(36,100,62),step=5,gaps=[(d-96,d-68)])
    tanah_abang_new(b,d)
PLANS={'Jatake':jatake,'Cicayur':cicayur,'Cisauk':cisauk,'Serpong':serpong,'Rawa Buntu':rawa_buntu,'Sudimara':sudimara,'Jurangmangu':jurangmangu,'Pondok Ranji':pondok_ranji,'Kebayoran':kebayoran,'Palmerah':palmerah,'Tanah Abang':tanah_abang}
