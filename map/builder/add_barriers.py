"""Stands the orange barriers ran drew on the map (2026-12-25) into a finished place file, without a world build.
sights.py has the same four runs, so the next build holds them anyway. Safe to run twice.
usage: add_barriers.py FILE"""
import math,re,sys
SPM=1/.28
RUNS=[[(-25354,-11668),(-25336,-11643)],[(-25046,-11201),(-25014,-11132)],[(-24991,-11155),(-24981,-11123),(-24985,-11091)],[(-25096,-11272),(-25075,-11244)]]
f=sys.argv[1];t=open(f,encoding='utf-8').read()
if 'referent="RANBARRIER' in t: sys.exit('already there')
def num(s,k): return float(re.search(rf'<{k}>([^<]*)</{k}>',s)[1])
# the ground under the barriers: the top of every ground part near them
ground=[]
for m in re.finditer(r'<Item class="(Part|WedgePart)" referent="[^"]*"><Properties><string name="Name">(?:Ground|Road|Bridge)</string>(.*?)</Properties>',t,re.S):
    s=m[2];p=[num(s,k) for k in 'XYZ']
    if abs(p[0]+25100)>2500 or abs(p[2]+11350)>2500: continue
    r=[[num(s,f'R{a}{b}') for b in range(3)] for a in range(3)];size=re.search(r'name="size">(.*?)</Vector3>',s)[1];h=[num(size,k)/2 for k in 'XYZ']
    if m[1]=='WedgePart':
        sx=1 if r[1][0]>0 else -1;q=[(sx*h[0],-h[1],-h[2]),(sx*h[0],-h[1],h[2]),(sx*h[0],h[1],h[2])]
    else: q=[(a*h[0],h[1],b*h[2]) for a,b in((1,1),(1,-1),(-1,-1),(-1,1))]
    ground.append([[p[i]+sum(r[i][j]*v[j] for j in range(3)) for i in range(3)] for v in q])
def top(x,z):
    best=None
    for q in ground:
        for a,b,c in [(q[0],q[i],q[i+1]) for i in range(1,len(q)-1)]:
            d=(b[2]-c[2])*(a[0]-c[0])+(c[0]-b[0])*(a[2]-c[2])
            if abs(d)<1e-9: continue
            u=((b[2]-c[2])*(x-c[0])+(c[0]-b[0])*(z-c[2]))/d;v=((c[2]-a[2])*(x-c[0])+(a[0]-c[0])*(z-c[2]))/d
            if u>=-1e-6 and v>=-1e-6 and u+v<=1+1e-6:
                y=u*a[1]+v*b[1]+(1-u-v)*c[1];best=y if best is None else max(best,y)
    return best
# copy an existing barrier and its panel, so look and collision are the builder's
pair={n:re.search(rf'<Item class="Part" referent="[^"]*"><Properties><string name="Name">{n}</string>.*?</Item>',t,re.S) for n in('Road barrier','Road barrier panel')}
old=pair['Road barrier'][0];p=old.split('<CoordinateFrame name="CFrame">')[1]
offset=num(p,'Y')-num(old.split('name="size">')[1],'Y')/2-top(num(p,'X'),num(p,'Z'))  # how far a barrier's foot is above the ground part
out=[];n=0
for run in RUNS:
    for (x0,z0),(x1,z1) in zip(run,run[1:]):
        L=math.dist((x0,z0),(x1,z1));m=max(1,round(L/(1.3*SPM)));ax,az=(x1-x0)/L,(z1-z0)/L
        for i in range(m):
            x,z=x0+(x1-x0)*(i+.5)/m,z0+(z1-z0)*(i+.5)/m;foot=top(x,z)+offset
            for name,up,long,high,thick,solid in(('Road barrier',.475,L/m-.06*SPM,.95,.4,True),('Road barrier panel',.475,L/m*.72,.45,.44,False)):
                s=pair[name][0];y=foot+(.475 if name=='Road barrier' else .25+.225)*SPM;n+=1
                cf=''.join(f'<{k}>{v:.5f}</{k}>' for k,v in zip(['X','Y','Z']+[f'R{a}{b}' for a in range(3) for b in range(3)],[x,y,z,ax,0,-az,0,1,0,az,0,ax]))
                s=re.sub(r'referent="[^"]*"',f'referent="RANBARRIER{n}"',s,1)
                s=re.sub(r'(<CoordinateFrame name="CFrame">).*?(</CoordinateFrame>)',lambda q:q[1]+cf+q[2],s,flags=re.S)
                s=re.sub(r'(name="size">).*?(</Vector3>)',lambda q:q[1]+f'<X>{long:.3f}</X><Y>{high*SPM:.3f}</Y><Z>{thick*SPM:.3f}</Z>'+q[2],s,flags=re.S)
                out.append(s)
i=pair['Road barrier'].start();t=t[:i]+''.join(out)+t[i:]
open(f,'w',encoding='utf-8').write(t);print('added',n,'parts, foot offset',round(offset,2))
