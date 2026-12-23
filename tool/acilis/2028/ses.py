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
# ── 2028: GERİ SAYIM
s=S(6.4,28)
def bip(t0,f,g):t=T(.16);s.add(t0,(np.sin(2*np.pi*f*t)+.18*np.sin(2*np.pi*3*f*t))*np.minimum(t/.003,1)*np.exp(-t*13),g)
def tok(t0,g):t=T(.5);s.add(t0,np.tanh(1.5*np.sin(2*np.pi*np.cumsum(62+95*np.exp(-t*34))/sr))*np.exp(-t*8),g);s.add(t0,F(s.noi(len(t)),[700,4200],'band')*np.exp(-t*60),g*.35)
# makine: saniyede 24 kare tıkırtısı
for i in range(38):
    u=T(.018);s.add(.04+i/24,F(s.noi(len(u)),[1400,5200],'band')*np.exp(-u*260),.075*(1.25 if i%2 else 1),.25 if i%2 else -.25)
t=T(1.64);s.add(0,F(s.noi(len(t)),[90,420],'band')*np.minimum(t/.12,1)*np.minimum((1.64-t)/.03,1),.05)
for t0,f in((.12,587.33),(.62,587.33),(1.12,880)):bip(t0,f,.17);tok(t0,.46);s.add(t0,tel(f/2,.5,.4),.09)
for t0 in(.32,.82):nef(s,t0,.30,.30,500,5200,True)
nef(s,1.22,.40,.42,250,6500,True);t=T(.40);s.add(1.22,np.sin(2*np.pi*np.cumsum(260+900*(t/.4)**2)/sr)*(t/.4)**2*np.minimum((.4-t)/.01,1),.10)
# sıfır: vuruş, parlak akor, konfeti hışırtısı
vur(s,1.62,49,1.8,2.8,.95,95);t=T(.5);s.add(1.62,F(s.noi(len(t)),[500,6000],'band')*np.exp(-t*20),.42)
t=T(1.5);s.add(1.62,F(s.noi(len(t)),5200,'high')*np.exp(-t*3.6),.085)
ped(s,1.62,(73.42,146.83,220,293.66,369.99,440,587.33),2.9,.042,at=.008,dc=1.15,lp=3000)
for i in range(70):
    a=.05+s.r.beta(1.2,3.)*1.9;u=T(.03);s.add(1.62+a,F(s.noi(len(u)),[2500,9000],'band')*np.exp(-u*s.r.uniform(120,320)),.055*(1.2-a*.45),s.r.uniform(-.9,.9))
# özgün, kısa parlak ezgi (Re majör)
for i,f in enumerate((587.33,739.99,880,1174.66,1108.73,880,1174.66,1479.98,1760)):s.add(1.88+i*.125,can(f,1.8),.080,-.6+.15*i)
for t0,f in((3.10,1174.66),(3.10,1479.98),(3.35,1760)):s.add(t0,can(f,1.8),.05)
nef(s,3.52,1.0,.25);[s.add(3.80+i*.07,can(f,2.0),.065,.6-i*.3) for i,f in enumerate((880,1174.66,1479.98,1760,2349.32))];ped(s,4.18,(73.42,146.83,293.66,440,587.33),2.0,.036,at=.08,dc=1.5)
s.out('y28/sayim',.014,3.2,1.8,5200)
