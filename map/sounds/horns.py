"""Makes the horns of all vehicles, one sound file each, in the folder horns/. src/shared/Horns.lua plays them.
usage: horns.py [FOLDER]
Calculated from scratch, no recordings: a disc horn is a steel membrane that hits its core f times a second, so the
sound is a row of sharp ticks that ring in the tone disc (around 2 to 4 kHz). A trumpet horn is rounder and deeper.
Each horn has a start, a steady part and an end. Every pitch is a whole number of Hz, so any whole second of the steady
part repeats without a gap; the game repeats seconds 1 to 4, and 1 to 15 for the bikes you ride yourself. The siren is one whole turn of 4 s."""
import os,sys,wave
import numpy as np
RATE=44100
# pitch in Hz of one or two membranes, brightness of the tone disc in Hz, how sharp it is, and how much it rattles.
# The tones of the cars were measured from a video of 62 Indonesian cars, give or take 5 Hz (Ayla and the second tone of
# the Carry are less sure). Their overtones around 2400 to 3700 Hz are about as strong as the tone itself. The disc and
# the rest per model, the Varios (near a Vario 160 at 434 Hz), the angkot and the bus are a guess. Measured: NMAX 380 Hz (418 in another
# clip), overtones near 2650 and 3030 Hz 10 to 17 dB louder than the tone; Scoopy 448 Hz, year not known.
# body: how much of the deep part there is. Motorbikes have hardly any and sound thin, cars are full.
HORNS={
 'Scoopy2017':((448,),3700,1.2,.03,.2),'Vario125':((434,),3150,1.1,.14,.25),'Vario150':((419,),2300,1.1,.05,.35),'NMAX':((380,),2850,1.2,.02,.25),
 'Calya':((348,),2900,1,.03,1),'Ayla':((346,498),3300,1,.04,.8),'Brio':((376,),2500,.9,.02,1),
 'Xenia':((353,420),3000,.9,.02,1),'Xpander':((362,419),2600,.9,.02,1.1),'Pajero':((366,419),2400,.9,.02,1.4),
 'Carry':((399,411),3400,1.1,.06,.7),'Angkot':((365,),2900,1.1,.16,.6),'Bus':((310,372),1300,.35,.01,1.2)}
START,STEADY,END=.12,4.2,.09
PLAYER,LONG=('Scoopy2017','Vario125'),15.2 # your own horn: long enough that holding it hardly ever gets to the repeat
def tone(name,t,seed):
    pitches,disc,sharp,rattle,deep=HORNS[name];rng=np.random.default_rng(seed);o=np.zeros(len(t))
    for f in pitches:
        n=int(15000//f);k=np.arange(1,n+1);hz=k*f
        body=deep/(1+(hz/900)**2);ring=sharp*np.exp(-((hz-disc)/(disc*.32))**2)+.35*sharp*np.exp(-((hz-disc*2.1)/(disc*.5))**2)
        a=(body+ring)*rng.uniform(.75,1.25,n);p=rng.uniform(-.6,.6,n)
        # the small unsteadiness of a real horn; whole numbers of waves a second keep the loop without a gap
        wob=1+rattle*(np.sin(2*np.pi*23*t+1)+.6*np.sin(2*np.pi*37*t+2)+.4*np.sin(2*np.pi*61*t))
        o+=(a[:,None]*np.sin(2*np.pi*hz[:,None]*t+p[:,None])).sum(0)*wob
    return o
def horn(name,seed):
    whole=START+(LONG if name in PLAYER else STEADY)+END;t=np.arange(int(whole*RATE))/RATE;o=tone(name,t,seed)
    o=loud(o)
    up=.035 if name=='Bus' else .012
    return o*np.clip(t/up,0,1)**.7*np.clip((whole-t)/END,0,1)**1.5
def siren():
    # electronic siren, "wail": up and down between 650 and 1450 Hz in 4 s, the last value fits the first
    t=np.arange(4*RATE)/RATE;hz=1050-400*np.cos(2*np.pi*t/4);ph=2*np.pi*np.cumsum(hz)/RATE;ph*=round(ph[-1]/(2*np.pi))*2*np.pi/ph[-1]
    o=sum(np.sin(k*ph)/k**1.3 for k in(1,2,3,5,7));return loud(o)
def loud(o): # evens out the peaks, so it is loud without clipping
    o=o/np.sqrt((o**2).mean());o=np.tanh(1.5*o);return o/np.abs(o).max()*.97
if __name__=='__main__':
    folder=sys.argv[1] if len(sys.argv)>1 else os.path.dirname(os.path.abspath(__file__))+'/horns'
    os.makedirs(folder,exist_ok=True)
    for i,name in enumerate([*HORNS,'Ambulance']):
        o=siren() if name=='Ambulance' else horn(name,i)
        with wave.open(f'{folder}/{name}.wav','wb') as w: w.setnchannels(1);w.setsampwidth(2);w.setframerate(RATE);w.writeframes((o*32767).astype('<i2').tobytes())
        print(f'{name:12} {len(o)/RATE:.2f} s, level {20*np.log10(np.sqrt((o**2).mean())):.1f} dB')
