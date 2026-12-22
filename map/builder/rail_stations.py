"""Layout of each station on the commuter line, called by rail.py.
Positions are metres along the track from the station's point (a, b) and metres to the left of the eastbound track (t),
taken from the building outlines, platforms and footbridges in the map data. pl holds the platforms from right to left."""
import math
from shapely.geometry import Polygon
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
    b.gateline(f,38,d-14.6,d+25.6,7.2,along=True);b.roof(f,'wing',d-17,d+28,32,62,10.8,look['roof'],rise=2.6);b.sign(f,'STASIUN JATAKE',d+5.5,60.4,8.6,16,1.6,back=look['accent'])
    b.box(f,'Entrance canopy',d-6,d+17,60,67,4.1,4.4,col=look['roof'],mat=1088)
    for k in(-5,5.5,16): b.part(f,'Hall column',*b.E.on(d+k,66.4),b.hb+2.05,(.4,4.1,.4),b.E.at(d)[2],col=look['wall'],mat=816,solid=True)
def cicayur(b,st,look,d): return beside(b,st,look,d,-6,10,24)
def cisauk(b,st,look,d):
    pl=st['pl'];n=b.street_tower(st,look,d-6,30,1,-1);z=b.street_tower(st,look,d-4,-24,-1,-1)
    b.concourse(st,look,d-12,d+12,-24,30,pl,gaps_t0=[z],gaps_t1=[n],gaps_s1=[(19.4,22.6)]);b.gateline('Station Cisauk',d+0,14.6,29.8,7.2)
    # the skywalk to the BSD Intermoda terminal, along its line on the map
    w=max((x['points'] for x in b.R['footbridges'] if x['kind']=='footway' and math.dist(st['at'],x['points'][0])<500 and math.dist(st['at'],x['points'][-1])<500),key=len);w=w if math.dist(w[0],st['at'])<math.dist(w[-1],st['at']) else w[::-1]
    b.skywalk(st,look,[b.E.on(d+12,21)]+[tuple(p) for p in w[1:]],w=3.2)
def serpong(b,st,look,d):
    pl=st['pl'];h=beside(b,st,look,d,-21,23,26,floors=2,cross=False);z=b.street_tower(st,look,d+2,-14,-1,-1);b.concourse(st,look,d-10,d+14,-14,inner(pl[-1],1),pl,gaps_t0=[z]);return h
def rawa_buntu(b,st,look,d): return beside(b,st,look,d,-17,3,26)
def sudimara(b,st,look,d):
    f='Station Sudimara';h=beside(b,st,look,d,-3,37,21,t0=-24);b.shell(f,look,d-13,d+82,-23,-13,.15,1,4.2,[('t0',d+20,d+30,0),('t1',d+20,d+30,0)]);b.box(f,'Hall floor',d-13,d+82,-23,-13,0,.15,col=(200,198,192),solid=True)
    b.roof(f,'flat',d-14,d+83,-24,-12.4,4.4,look['roof']);b.sign(f,'STASIUN SUDIMARA',d+25,-23.4,3.7,14,1.1,back=look['accent']);return h
def jurangmangu(b,st,look,d):
    pl=st['pl'];p=pl[0];h=beside(b,st,look,d,-34,14,-20,'t0',0,cross=False);b.hall(st,look,d-34,d+14,max(c[2] for c in pl[-1] if c[0]>d-40),24,'t1')
    # the footbridge past the platform ends
    s=b.street_tower(st,look,d+64,18,1,-1);z=b.street_tower(st,look,d+64,-12,-1,-1);b.concourse(st,look,d+61,d+67,-12,18,[],gaps_t0=[z],gaps_t1=[s]);b.crossing_path(st,pl)
    h['holes'][len(pl)-1]={2:[(d-34,d+14)]};return h
def pondok_ranji(b,st,look,d): return beside(b,st,look,d,-66,55,27)
def kebayoran(b,st,look,d):
    pl=st['pl'];n=b.street_tower(st,look,d+10,26,1,-1);z=b.street_tower(st,look,d-20,-12,-1,-1)
    b.concourse(st,look,d-46,d+53,-12,26,pl,gaps_t0=[z],gaps_t1=[n],gaps_s0=[(-11.9,-9)]);b.gateline('Station Kebayoran',d+24,-11.6,25.6,7.2)
    # the long footbridge from the hall to the busway stop
    f=max((x for x in b.R['footbridges'] if math.dist(st['at'],x['points'][0])<90),key=lambda x:len(x['points']))['points'];i=min(range(len(f)),key=lambda i:math.dist(f[i],(st['at'][0]+74,st['at'][1]-178)))
    b.skywalk(st,look,[b.E.on(d-46,-10.45),b.E.on(d-57,-12.2)]+[tuple(p) for p in f[2:i+1] if math.dist(p,b.E.on(d-57,-12.2))>4],w=2.8)
def palmerah(b,st,look,d):
    pl=st['pl'];n=b.street_tower(st,look,d+12,20,1,-1);z=b.street_tower(st,look,d+34,-7,-1,1)
    b.concourse(st,look,d+7,d+111,-7,20,pl,gaps_t0=[z],gaps_t1=[n],gaps_s0=[(.5,3.5)]);b.gateline('Station Palmerah',d+36,-6.6,19.6,7.2);b.gateline('Station Palmerah',d+24,-6.6,19.6,7.2)
    for t,sg in((-7,-1),(20,1)):  # blue braces that hold the big silver roof
        for k in range(12):
            q=d+10+k*8.9;a=lambda e,o,h:(*b.E.on(q+e,t+sg*o),b.hb+h)
            for e in(-2.6,2.6): b.beam('Station Palmerah','Roof brace',a(0,.35,7.4),a(e,1.7,10.9),.22,.22,col=look['accent'],mat=1088)
    # the footbridge at the south end, over the tracks and both streets
    f=max((x for x in b.R['footbridges'] if math.dist(st['at'],x['points'][0])<60),key=lambda x:len(x['points']));b.skywalk(st,dict(look,accent=(226,230,232),roof=(236,238,240)),[tuple(p) for p in f['points']],w=2.6,start=True,gaps=[Polygon([b.E.on(d+a,t) for a,t in((-15,.4),(0,.4),(0,3.6),(-15,3.6))])] )
    b.box('Station Palmerah','Skywalk',d-11.8,d+7,.3,3.7,6.8,7.2,col=(196,196,194),mat=816,solid=True);b.box('Station Palmerah','Skywalk roof',d-11.8,d+7,0,4,10.2,10.35,col=(236,238,240),mat=1088)
    for t in(.35,3.65): b.wall('Station Palmerah','Skywalk rail','s',t,d-11.6,d+7,7.2,8.3,(),.1,col=(226,230,232),mat=1088,solid=True)
def tanah_abang(b,st,look,d):
    pl=[c for c in st['pl'] if c[0][0]<d-110];z=b.street_tower(st,look,d-90,-37,-1,1);b.concourse(st,look,d-112,d-68,-37,3,pl,gaps_t0=[z]);b.gateline('Station Tanah Abang',-33,d-111.6,d-68.4,7.2,along=True)
PLANS={'Jatake':jatake,'Cicayur':cicayur,'Cisauk':cisauk,'Serpong':serpong,'Rawa Buntu':rawa_buntu,'Sudimara':sudimara,'Jurangmangu':jurangmangu,'Pondok Ranji':pondok_ranji,'Kebayoran':kebayoran,'Palmerah':palmerah,'Tanah Abang':tanah_abang}
