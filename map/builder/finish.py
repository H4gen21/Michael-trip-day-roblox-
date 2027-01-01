"""Last touches on a finished place file: what the roads are made of.
build_section.py calls it when it writes a map and refresh_scripts.py on finished maps, so neither needs the other. Doing it twice changes nothing.

Roads are asphalt and the pale ones concrete, instead of smooth plastic. The grain of asphalt darkens it, so its colour is a little lighter.
Scenery.client.lua knows roads by these colours and keeps overlapping pieces from flickering."""
import re
ROAD={(62,63,68):(1376,(82,83,87)),(68,69,74):(1376,(88,89,93)),(74,75,80):(1376,(92,93,97)),(136,136,132):(816,(136,136,132))}  # colour: material (1376 asphalt, 816 concrete) and new colour
whole=lambda c:c[0]*65536+c[1]*256+c[2]
ROAD={whole(c):(m,whole(d)) for c,(m,d) in ROAD.items()}

def roads(t):
    part=re.compile(r'<string name="Name">(?:Road|Joint|Corner|Median)</string>.*?</Properties>',re.S);n=0
    def one(m):
        nonlocal n
        c=re.search(r'name="Color3uint8">(\d+)<',m[0]);k=c and ROAD.get(int(c[1])&0xffffff)
        if not k or '<token name="Material">272<' not in m[0]: return m[0]
        n+=1;return m[0].replace('<token name="Material">272<',f'<token name="Material">{k[0]}<').replace(c[0],f'name="Color3uint8">{0xff000000|k[1]}<')
    t=part.sub(one,t)
    def look(m):
        nonlocal n
        k=ROAD.get(int(m[2]))
        if not k: return m[0]
        n+=1;return f'{m[1]}{k[1]}, {k[0]}, 0, false,'
    return re.sub(r'(\{ "[BCW]", )(\d+), 272, 0, false,',look,t),n

def apply(t):
    t,n=roads(t)
    if n: print('finish: road surfaces',n)
    return t
