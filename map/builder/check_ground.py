"""Looks for holes under the road: samples the solid ground every metre along every ride and shortcut, in three lines,
and the land beside it every 10 metres, out to 60 metres.
usage: check_ground.py FILE   (exits with an error when there is a gap)"""
import sys,re,math,numpy as np,shapely,lxml.etree as ET
S=1/.28;src={};Q=[];TOP=[]
for i in ET.parse(sys.argv[1],ET.XMLParser(huge_tree=True)).getroot().iter('Item'):
    c=i.get('class')
    if c=='ModuleScript': p={q.get('name'):q.text for q in i.find('Properties')};src[p['Name']]=p['Source'];continue
    if c not in('Part','WedgePart'): continue
    p={q.get('name'):q for q in i.find('Properties')}
    if p['Name'].text not in('Ground','Bridge'): continue
    g=lambda k:float(p['CFrame'].find(k).text);o=np.array([g('X'),g('Y'),g('Z')]);r=np.array([[g(f'R{a}{b}') for b in range(3)] for a in range(3)]);z=[min(float(q.text),2048)/2 for q in p['size']]  # Studio cuts parts to 2048 studs
    # the top face seen from above, at its real size: no margin, so a gap shows as a gap
    if c=='WedgePart': f=[[(a*z[0],-z[1],-z[2]),(a*z[0],z[1],z[2])] for a in(1,-1)];f=[*f[0],*f[1][::-1]];faces=[f,[(a*z[0],b*z[1]*1,c_) for a,b,c_ in((1,-1,-z[2]),(1,-1,z[2]),(1,1,z[2]))],[(a*z[0],b*z[1],c_) for a,b,c_ in((-1,-1,-z[2]),(-1,-1,z[2]),(-1,1,z[2]))]]
    else: faces=[[(a*z[0],z[1],b*z[2]) for a,b in((1,1),(1,-1),(-1,-1),(-1,1))]]
    for f in faces:
        q=np.array([o+r@np.array(v) for v in f]);n=np.cross(q[1]-q[0],q[2]-q[0]);l=np.linalg.norm(n)
        if l<1e-9 or abs(n[1]/l)<.2: continue
        Q.append(shapely.Polygon(q[:,[0,2]]));TOP.append((q[0],n/l))
T=shapely.STRtree(Q)
def ground(x,z,y):
    b=None
    for k in T.query(shapely.Point(x,z),predicate='intersects'):
        p,n=TOP[k];h=p[1]-(n[0]*(x-p[0])+n[2]*(z-p[2]))/n[1]
        if h<=y+4 and (b is None or h>b): b=h
    return b
bad=0
for name in sorted(src):
    if name=='Points' or name.startswith('Ride_'): lines=[src[name]]
    elif name=='Shortcuts': lines=src[name].split('},\n{')
    else: continue
    for t in lines:
        pt=[tuple(map(float,m)) for m in re.findall(r'x = ([-\d.]+), y = ([-\d.]+), z = ([-\d.]+)',t)]
        s=0;gaps=[];last={}
        for a,b in zip(pt,pt[1:]):
            L=math.dist(a,b);n=max(1,int(L/S));ux,uz=((b[0]-a[0])/L,(b[2]-a[2])/L) if L else (1,0)
            for k in range(n):
                q=[a[i]+(b[i]-a[i])*k/n for i in range(3)]
                for o in(-1.5*S,0,1.5*S):
                    x,z=q[0]-uz*o,q[2]+ux*o;h=ground(x,z,q[1])
                    if h is None or h<q[1]-5:
                        # a slit thinner than a wheel does not count
                        if any((v:=ground(x+dx,z+dz,q[1])) is not None and v>q[1]-5 for dx,dz in((.25,0),(-.25,0),(0,.25),(0,-.25))): continue
                        d=s+L*k/n
                        if gaps and d-gaps[-1][1]<3*S: gaps[-1][1]=d
                        else: gaps.append([d,d,[round(v) for v in q],h and round(h-q[1],1)])
            s+=L
        side=[]
        for a,b in zip(pt,pt[1:]):
            L=math.dist(a,b)
            if not L: continue
            ux,uz=(b[0]-a[0])/L,(b[2]-a[2])/L
            for k in range(int(L/(10*S))+1):
                q=[a[i]+(b[i]-a[i])*min(1,k*10*S/L) for i in range(3)]
                for o in range(5,61,5):
                    for e in(1,-1):
                        x,z=q[0]-uz*o*S*e,q[2]+ux*o*S*e
                        if all(ground(x+dx,z+dz,1e4) is None for dx,dz in((0,0),(.3,.1),(-.1,-.3))): side.append((round(x),round(z)))
        bad+=len(side);print('   land beside it:',len(side),'spots without ground',side[:6])
        bad+=len(gaps);print(f'{name}: {s/S/1000:.2f} km,',f'{len(gaps)} gaps',[(f'km {a/S/1000:.3f} to {b/S/1000:.3f}',at,'ground',h) for a,b,at,h in gaps[:8]])
sys.exit(bad>0)
