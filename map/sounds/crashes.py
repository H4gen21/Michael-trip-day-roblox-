"""Makes the sounds of crashes as one sound file, crashes.wav, and prints where each one is for src/shared/Crash.lua.
usage: crashes.py [OUT.wav]
Calculated from scratch, no recordings. A panel of steel or plastic that is hit rings at many uneven pitches that die
away quickly; crumpling is hundreds of such small hits after each other; glass is a shower of short high ticks. There is
no long low rumble anywhere, because that is what makes a sound an explosion."""
import sys,wave
import numpy as np
RATE=44100
GAP=.12
def times(length): return np.arange(int(length*RATE))/RATE
def band(rng,length,low,high):
    """noise between two pitches"""
    n=int(length*RATE);f=np.fft.rfftfreq(n,1/RATE);s=np.fft.rfft(rng.normal(size=n))
    s*=1/(1+(low/np.maximum(f,1))**4)/(1+(f/high)**4);o=np.fft.irfft(s,n);return o/np.abs(o).max()
def ring(rng,length,low,high,modes,die):
    """one hit on a panel: modes at uneven pitches, the high ones die away first; die in seconds"""
    t=times(length);hz=np.exp(rng.uniform(np.log(low),np.log(high),modes));o=np.zeros(len(t))
    for f in hz: o+=rng.uniform(.3,1)*(low/f)**.35*np.sin(2*np.pi*f*t+rng.uniform(0,6.3))*np.exp(-t/(die*(low/f)**.5*rng.uniform(.6,1.4)))
    return o/np.abs(o).max()
def thud(length,hz,die):
    """the body of the vehicle: dull and very short"""
    t=times(length);return np.sin(2*np.pi*(hz*t+hz*.012*(1-np.exp(-t/.02))))*np.exp(-t/die)
def add(o,at,what,loud):
    i=int(at*RATE);n=min(len(what),len(o)-i)
    if n>0: o[i:i+n]+=what[:n]*loud
def crumple(rng,o,start,length,hits,low,high,loud):
    """many small hits, dense at first"""
    for _ in range(hits):
        at=min(rng.exponential(length/3),length);add(o,start+at,ring(rng,.09,low*rng.uniform(.7,1.4),high,7,rng.uniform(.008,.03)),loud*rng.uniform(.2,1)*np.exp(-1.6*at/length))
def glass(rng,o,start,length,hits,loud):
    for _ in range(hits):
        at=min(rng.exponential(length/2.6),length);add(o,start+at,ring(rng,.12,rng.uniform(2800,5200),11000,5,rng.uniform(.006,.035)),loud*rng.uniform(.15,1)*np.exp(-1.3*at/length))
def done(o,push,fade):
    o=o/np.abs(o).max();o=np.tanh(push*o)/np.tanh(push);t=times(len(o)/RATE)[:len(o)]
    return o*np.clip(t/.0015,0,1)*np.clip((len(o)/RATE-t)/fade,0,1)
def scrape(seed): # paint along paint: hissing, uneven, no hit in it
    rng=np.random.default_rng(seed);L=.55;t=times(L);rough=np.interp(t,np.linspace(0,L,38),rng.uniform(.25,1,38))
    o=(band(rng,L,900,4200)+.5*band(rng,L,2100,2700)+.35*band(rng,L,250,600))*rough*np.sin(np.pi*np.clip(t/L,0,1))**.6
    return done(o,1.1,.1)*.55
def knock(seed): # a bumper: one dull knock of hard plastic
    rng=np.random.default_rng(seed);o=np.zeros(int(.3*RATE))
    add(o,0,thud(.25,rng.uniform(125,150),.035),1);add(o,0,ring(rng,.2,260,1500,12,.022),.8);add(o,.018+rng.uniform(0,.02),ring(rng,.12,420,2200,8,.012),.3)
    return done(o,1.1,.08)*.6
def crunch(seed): # bodywork that gives way: metal and plastic
    rng=np.random.default_rng(seed);o=np.zeros(int(.8*RATE))
    add(o,0,thud(.25,105,.045),.9);add(o,0,ring(rng,.5,240,3800,26,.07),.9);crumple(rng,o,.005,.38,110,500,5200,.5)
    add(o,.03,band(rng,.1,900,3500)*np.exp(-times(.1)/.03),.5) # plastic that snaps
    add(o,rng.uniform(.25,.4),ring(rng,.35,700,5000,9,.05),.2) # a part that lands
    return done(o,1.7,.2)*.8
def crash(seed): # the big one: metal that folds, windows that go, and parts that come down
    rng=np.random.default_rng(seed);o=np.zeros(int(1.9*RATE))
    add(o,0,thud(.3,88,.06),1);add(o,0,ring(rng,.9,170,4200,40,.12),1.1);crumple(rng,o,.004,.7,260,380,5600,.6)
    add(o,.09,ring(rng,.6,210,3600,26,.09),.6);add(o,.09,thud(.25,110,.05),.5) # it hits twice
    glass(rng,o,.05,1.1,230,.42)
    for at in(.62,.95,1.2): add(o,at+rng.uniform(-.08,.08),ring(rng,.5,600,6000,10,.08),rng.uniform(.12,.25))
    return done(o,2,.35)*.95
def skid(seed): # locked tyres: a rough, unsteady squeal
    rng=np.random.default_rng(seed);L=1.3;t=times(L);wander=np.interp(t,np.linspace(0,L,26),rng.uniform(-1,1,26));o=np.zeros(len(t))
    for hz,loud in((820,1),(1010,.6),(1290,.45)):
        ph=2*np.pi*np.cumsum(hz*(1-.12*t/L+.02*wander)+18*np.sin(2*np.pi*31*t))/RATE
        o+=loud*(np.sin(ph)+.45*np.sin(2*ph)+.2*np.sin(3*ph))
    o=o/np.abs(o).max()*np.interp(t,np.linspace(0,L,40),rng.uniform(.55,1,40))+.35*band(rng,L,700,3500)
    return done(o*np.clip(t/.05,0,1),1.2,.4)*.5
KINDS={'scrape':scrape,'knock':knock,'crunch':crunch,'crash':crash,'skid':skid}
if __name__=='__main__':
    out=[];at=0
    for i,(kind,make) in enumerate(KINDS.items()):
        spots=[]
        for take in(0,1): # two of each, so that it does not repeat itself
            o=make(10*i+take);out.extend([o,np.zeros(int(GAP*RATE))]);spots.append(f'{{ {at:.3f}, {at+len(o)/RATE:.3f} }}');at+=(len(o)+int(GAP*RATE))/RATE
            s=np.abs(np.fft.rfft(o))**2;f=np.fft.rfftfreq(len(o),1/RATE);e=np.cumsum(o**2)/np.sum(o**2)
            print(f'  -- {kind} {take+1}: middle of the sound at {np.sum(f*s)/np.sum(s):.0f} Hz, {100*s[f<80].sum()/s.sum():.0f}% below 80 Hz, 90% over after {np.argmax(e>.9)/RATE:.2f} s, loudness {np.sqrt(np.mean(o**2)):.2f}')
        print(f'	{kind} = {{ {", ".join(spots)} }},')
    d=(np.concatenate(out)*32767*.95).astype('<i2')
    with wave.open(sys.argv[1] if len(sys.argv)>1 else 'crashes.wav','wb') as w: w.setnchannels(1);w.setsampwidth(2);w.setframerate(RATE);w.writeframes(d.tobytes())
    print(f'{at:.1f} s')
