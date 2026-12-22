import numpy as np,subprocess
from scipy.signal import butter,sosfilt,fftconvolve
from scipy.io import wavfile
sr=48000
class S:
    def __init__(s,d,seed):s.N=int(sr*d);s.o=np.zeros((s.N,2));s.r=np.random.default_rng(seed)
    def add(s,t,x,g=1,pan=0.):
        i=int(t*sr);n=min(len(x),s.N-i)
        if n<=0:return
        s.o[i:i+n,0]+=x[:n]*g*np.cos((pan+1)*np.pi/4);s.o[i:i+n,1]+=x[:n]*g*np.sin((pan+1)*np.pi/4)
    def noi(s,n):return s.r.normal(size=n)
    def out(s,ad,wet=.012,dec=4.6,L=1.3,hi=3600):
        n=int(sr*L);ir=np.stack([s.noi(n) for _ in(0,1)],1)*np.exp(-np.arange(n)/sr*dec)[:,None]
        w=np.stack([F(F(fftconvolve(s.o[:,c],ir[:,c])[:s.N],hi,'low'),220,'high') for c in(0,1)],1);o=s.o+w*wet
        o*=np.clip((s.N-np.arange(s.N))/(sr*.6),0,1)[:,None];o=np.tanh(o*1.05);o*=.89/np.abs(o).max()
        wavfile.write(ad+'.wav',sr,(o*32767).astype('<i2'));subprocess.run(['ffmpeg','-v','error','-y','-i',ad+'.wav','-b:a','96k',ad+'.mp3'],check=True)
        print(ad,' '.join(f'{np.sqrt((o[int(a*sr):int((a+.2)*sr)]**2).mean()):.2f}' for a in np.arange(0,s.N/sr-.2,.2)))
def T(d):return np.arange(int(sr*d))/sr
def F(x,f,k):return sosfilt(butter(2,f,k,fs=sr,output='sos'),x)
def tel(f,d=1.6,br=.5,m=((1,1,3.2),(2.0,.32,5.5),(3.01,.16,9),(5.4,.07,22))):
    t=T(d);return sum(a*(br*2 if k>2 else 1)*np.sin(2*np.pi*f*k*t)*np.exp(-t*c) for k,a,c in m)*np.minimum(t/.003,1)
def can(f,d=2.2):return tel(f,d,.5,((1,1,2.4),(2.76,.38,4.2),(5.40,.20,7),(8.93,.09,12)))
def vur(s,t0,f=49,d=1.7,k=3.1,g=.92,dr=88):
    t=T(d);ph=2*np.pi*np.cumsum(f+dr*np.exp(-t*26))/sr;s.add(t0,np.tanh(1.7*np.sin(ph)*np.exp(-t*k)),g);s.add(t0,F(s.noi(len(t)),900,'low')*np.exp(-t*24),.5*g)
def ped(s,t0,fs,d,g,at=.03,dc=1.75,lp=1500):
    t=T(d)
    for f in fs:
        for dt in(-.7,.7):s.add(t0,F(sum(np.sin(2*np.pi*(f+dt)*k*t)/k**1.6 for k in range(1,7)),lp,'low')*np.minimum(t/at,1)*np.exp(-t*dc),g,dt*.8)
def nef(s,t0,d,g,lo=250,hi=3800,yk=False):
    t=T(d);x=np.clip(t/d,0,1);s.add(t0,F(s.noi(len(t)),[lo,hi],'band')*(x**3 if yk else np.sin(np.pi*x**1.7)**2),g)
def tik(s,t0,g=.4):t=T(.3);s.add(t0,np.sin(2*np.pi*92*t)*np.exp(-t*17)*g+F(s.noi(len(t)),1800,'low')*np.exp(-t*90)*.2)
def h1(n):return (np.sin(n*127.1+3.7)*43758.5453)%1
# ── NEON
s=S(4.6,2);
def viz(t0,d,g,f=100):
    t=T(d);x=np.sign(np.sin(2*np.pi*f*t))*.5+np.sin(2*np.pi*f*2*t)*.3;s.add(t0,F(x+s.noi(len(t))*.12,[260,3200],'band')*np.minimum(t/.004,1)*np.minimum((d-t)/.01,1).clip(0),g)
def yan(t0,sd,g,f):
    for i in range(7):
        if h1(np.floor(i)+sd)>=.45:viz(t0+i/42,1/42,g*1.5,f)
    t=T(.05);s.add(t0,F(s.noi(len(t)),3000,'high')*np.exp(-t*140),g*1.6)
yan(.30,3,.16,120);tik(s,.30,.25);yan(.54,11,.22,100);vur(s,.68,55,1.4,3.6,.80);ped(s,.68,(116.54,174.61,233.08,349.23,440),2.4,.040,lp=1900)
viz(.70,2.2,.022,100)
for i,f in enumerate((466.16,523.25,587.33,698.46,880,932.33,1046.5,1174.66,1396.91,1396.91,1760)):yan(.80+i*.066,i*5+2,.035,140);s.add(.84+i*.066,tel(f,1.1,.3),.060,-.7+i*.14)
nef(s,2.08,.95,.26);[s.add(2.32+i*.07,tel(f,1.4,.3),.08,.5-i*.25) for i,f in enumerate((698.46,880,1046.5,1396.91))];ped(s,2.78,(116.54,233.08,349.23,587.33),1.5,.03,dc=2.2)
s.out('neon')
# ── ALTIN
s=S(5.2,5);nef(s,.02,.64,.24,200,2200,True);ped(s,.05,(73.42,110),.62,.05,at=.5,dc=.0,lp=700);tik(s,.30,.3)
vur(s,.66,41,2.4,2.0,.95,70);vur(s,.70,62,1.2,4,.3)
ped(s,.66,(73.42,110,146.83,220,293.66,369.99),3.0,.050,at=.05,dc=1.05,lp=2300);t=T(2.0);s.add(.66,F(s.noi(len(t)),6000,'high')*np.exp(-t*3.2),.10)
for i,f in enumerate((587.33,739.99,880,1108.73,1174.66,1479.98)):s.add(.80+i*.14,can(f,1.8),.050,-.6+i*.24)
for i in range(16):s.add(1.6+i*.045,can(2349+s.r.integers(0,5)*294,.6),.008,s.r.uniform(-.9,.9))
nef(s,2.34,1.0,.28);ped(s,2.98,(73.42,146.83,220,293.66,440),1.9,.042,at=.12,dc=1.5,lp=2000);vur(s,3.02,49,1.0,5,.3)
s.out('altin',.016,3.2,1.8)
# ── BLOK
s=S(4.0,8);t=T(.12);s.add(.18,np.sin(2*np.pi*np.cumsum(500+3200*t)/sr)*np.exp(-t*26),.28);tik(s,.30,.55);nef(s,.44,.22,.45,400,5000,True)
def alk(t0,g):
    for d in(0,.011,.021):t=T(.16);s.add(t0+d,F(s.noi(len(t)),[900,5200],'band')*np.exp(-t*(90 if d<.02 else 26)),g)
vur(s,.66,52,.6,6.5,1.0,120);alk(.66,.42)
for i,f in enumerate((98,98,116.54,130.81,98)):t=T(.2);s.add(.66+[0,.17,.34,.51,.68][i],np.tanh(2.2*F(np.sign(np.sin(2*np.pi*f*t)),700,'low'))*np.exp(-t*13),.26)
vur(s,1.00,52,.4,9,.6,120);alk(1.17,.24)
for i,f in enumerate((392,466.16,523.25,587.33,698.46,783.99,932.33,1046.5,1174.66,1174.66,1567.98)):s.add(1.02+i*.036,tel(f,.5,.7),.085,-.6+i*.12)
vur(s,1.46,49,.8,5,.55,90);ped(s,1.46,(196,233.08,293.66,392),.9,.05,at=.005,dc=4.5,lp=2600)
nef(s,1.82,.72,.34);vur(s,2.44,49,.7,6,.45);ped(s,2.44,(98,196,293.66,466.16),1.2,.045,at=.02,dc=3,lp=2200)
s.out('blok',.006,7,.7)
# ── YILBAŞI
s=S(6.4,12);zil=lambda t0,g:[s.add(t0+s.r.uniform(0,.012),tel(f*s.r.uniform(.99,1.01),.28,.6,((1,1,16),(1.52,.6,20),(2.31,.4,26))),g,s.r.uniform(-.5,.5)) for f in(3150,3720,4310,5080)]
t=T(4.4);s.add(0,F(s.noi(len(t)),[180,700],'band')*(.6+.4*np.sin(2*np.pi*.35*t))*np.minimum(t/.5,1)*np.minimum((4.4-t)/.8,1),.035) # hafif rüzgâr
tik(s,.30,.2);s.add(.30,can(659.26,1.5),.09)
t=T(.5);s.add(.36,np.sin(2*np.pi*np.cumsum(900+1500*(t/.5)**1.4+18*np.sin(2*np.pi*31*t))/sr)*(t/.5)**1.5*np.minimum((.5-t)/.02,1),.045) # fişek yükseliyor
def pat(t0,g,pan):
    t=T(1.1);ph=2*np.pi*np.cumsum(46+70*np.exp(-t*30))/sr;s.add(t0,np.sin(ph)*np.exp(-t*6.5),g,pan*.4);s.add(t0,F(s.noi(len(t)),1300,'low')*np.exp(-t*11),g*.65,pan)
    for i in range(38):
        a=.18+s.r.beta(1.5,2.6)*1.0;u=T(.02);s.add(t0+a,F(s.noi(len(u)),2600,'high')*np.exp(-u*s.r.uniform(200,500)),g*.17*(1.3-a),np.clip(pan+s.r.uniform(-.5,.5),-1,1))
vur(s,.86,49,1.8,2.9,.85);pat(.86,.42,0)
for t0,g,pn in((1.28,.20,-.7),(1.60,.20,.7),(2.02,.20,-.1),(2.36,.13,.8),(2.68,.17,-.8),(3.02,.19,.3)):pat(t0,g,pn)
ped(s,.86,(110,164.81,220,277.18,329.63),3.2,.040,at=.05,dc=.95,lp=1700)
for i in range(11):zil(.86+i*.2375,.020 if i%2 else .032)
# özgün küçük çan ezgisi (La majör)
for i,f in enumerate((880,1108.73,1318.51,1661.22,1479.98,1318.51,1108.73,1318.51,1760,1661.22,2217.46)):s.add(1.02+i*.2375*.5 if i<5 else 1.02+.59+(i-5)*.2375,can(f,1.9),.085,-.5+.1*i)
nef(s,3.32,1.0,.24);[s.add(3.60+i*.075,can(f,2.0),.07,.6-i*.3) for i,f in enumerate((1108.73,1318.51,1760,2217.46,2637.02))];ped(s,4.02,(110,220,329.63,554.37),2.0,.036,at=.08,dc=1.5)
s.out('yilbasi',.017,3.0,2.0,5200)
