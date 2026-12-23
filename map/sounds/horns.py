"""Makes the horns of all vehicles as one sound file, horns.wav, and prints where each one is for src/shared/Horns.lua.
usage: horns.py [OUT.wav]
Calculated from scratch, no recordings: a disc horn is a steel membrane that hits its core f times a second, so the
sound is a row of sharp ticks that ring in the tone disc (around 2 to 4 kHz). A trumpet horn is rounder and deeper.
Each horn has a start, a steady second that loops without a gap, and an end."""
import sys,wave
import numpy as np
RATE=44100
# pitch in Hz of one or two membranes, brightness of the tone disc in Hz, how sharp it is, and how much it rattles.
# From sources: factory horns of small Indonesian cars are a single low tone disc, a high and low pair is usual on
# bigger cars, horn makers put low at about 400 and high at about 500 Hz. The exact pitch per model is a guess.
HORNS={
 'Scoopy2017':((445,),3100,.95,.05),'Vario125':((425,),2900,.95,.05),'Vario150':((418,),2850,.95,.05),'NMAX':((400,),2500,.8,.04),
 'Calya':((412,),2500,.75,.03),'Ayla':((420,),2600,.8,.04),'Brio':((435,),2600,.75,.03),
 'Xenia':((400,),2300,.7,.03),'Xpander':((390,),2200,.65,.02),'Pajero':((405,505),2300,.6,.02),
 'Carry':((430,),2700,.9,.08),'Angkot':((440,),2800,.95,.12),'Bus':((310,372),1300,.35,.01)}
START,STEADY,END,GAP=.12,1.0,.09,.12
def tone(name,t,seed):
    pitches,disc,sharp,rattle=HORNS[name];rng=np.random.default_rng(seed);o=np.zeros(len(t))
    for f in pitches:
        n=int(15000//f);k=np.arange(1,n+1);hz=k*f
        body=1/(1+(hz/900)**2);ring=sharp*np.exp(-((hz-disc)/(disc*.32))**2)+.35*sharp*np.exp(-((hz-disc*2.1)/(disc*.5))**2)
        a=(body+ring)*rng.uniform(.75,1.25,n);p=rng.uniform(-.6,.6,n)
        # the small unsteadiness of a real horn; whole numbers of waves a second keep the loop without a gap
        wob=1+rattle*(np.sin(2*np.pi*23*t+1)+.6*np.sin(2*np.pi*37*t+2)+.4*np.sin(2*np.pi*61*t))
        o+=(a[:,None]*np.sin(2*np.pi*hz[:,None]*t+p[:,None])).sum(0)*wob
    return o
def horn(name,seed):
    t=np.arange(int((START+STEADY+END)*RATE))/RATE;o=tone(name,t,seed)
    o/=np.abs(o).max();o=np.tanh(1.6*o)/np.tanh(1.6)
    up=.035 if name=='Bus' else .012
    return o*np.clip(t/up,0,1)**.7*np.clip((START+STEADY+END-t)/END,0,1)**1.5
def siren():
    # electronic siren, "wail": up and down between 650 and 1450 Hz in 4 s, the last value fits the first
    t=np.arange(4*RATE)/RATE;hz=1050-400*np.cos(2*np.pi*t/4);ph=2*np.pi*np.cumsum(hz)/RATE;ph*=round(ph[-1]/(2*np.pi))*2*np.pi/ph[-1]
    o=sum(np.sin(k*ph)/k**1.3 for k in(1,2,3,5,7));return o/np.abs(o).max()
if __name__=='__main__':
    out=[];at=0
    def put(name,o,loop):
        global at
        out.extend([o,np.zeros(int(GAP*RATE))]);print(f'	{name} = {{ {at:.3f}, {at+len(o)/RATE:.3f}, {at+loop[0]:.3f}, {at+loop[1]:.3f} }},');at+=len(o)/RATE+GAP
    for i,n in enumerate(HORNS): put(n,horn(n,i),(START,START+STEADY))
    put('Ambulance',siren(),(0,4))
    d=(np.concatenate(out)*.8*32767).astype('<i2')
    with wave.open(sys.argv[1] if len(sys.argv)>1 else 'horns.wav','wb') as w: w.setnchannels(1);w.setsampwidth(2);w.setframerate(RATE);w.writeframes(d.tobytes())
    print(f'{at:.1f} s')
