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

T7,T3,D0=1.02,3.42,1.96
s=S(6.2,77)
def kal(f,d=1.1,b=.35):t=T(d);return (np.sin(2*np.pi*f*t)*np.exp(-t*5.2)+b*np.sin(2*np.pi*2.0*f*t)*np.exp(-t*8)+.12*np.sin(2*np.pi*5.4*f*t)*np.exp(-t*24))*np.minimum(t/.002,1)
def hisir(t0,d,g,lo=2200,hi=9000,n=26,pan=0.):  # folyo hışırtısı
    for _ in range(n):
        a=s.r.uniform(0,d);u=T(.05);s.add(t0+a,F(s.noi(len(u)),[lo,hi],'band')*np.exp(-u*s.r.uniform(60,220)),g*s.r.uniform(.4,1),np.clip(pan+s.r.uniform(-.5,.5),-1,1))
def cus(t0,f,g):  # kuş cıvıltısı
    for i,(a,b) in enumerate(((1,1.25),(1.18,.95),(1.05,1.35))):
        t=T(.055);s.add(t0+i*.075,np.sin(2*np.pi*np.cumsum(f*(a+(b-a)*t/.055))/sr)*np.sin(np.pi*t/.055)**1.5,g,.55)
def gicir(t0,d,f0,f1,g):  # gerilen lastik
    t=T(d);u=t/d;f=f0*(f1/f0)**(u**1.6)*(1+.05*np.sin(2*np.pi*27*t));x=np.sin(2*np.pi*np.cumsum(f)/sr);x=np.tanh(2.6*x)*(.55+.45*np.sign(np.sin(2*np.pi*np.cumsum(38+60*u)/sr)));s.add(t0,F(x,[500,4200],'band')*u**1.4*np.minimum((d-t)/.008,1),g)
def pat(t0,g,f=150,k=1.):
    t=T(.5);s.add(t0,s.noi(len(t))*np.exp(-t*170/k),g*1.1);s.add(t0,F(s.noi(len(t)),[500,5200],'band')*np.exp(-t*34/k),g*.62);s.add(t0,np.sin(2*np.pi*np.cumsum(60+f*np.exp(-t*42))/sr)*np.exp(-t*11/k),g*.9)
    hisir(t0+.03,.55*k,g*.16,n=int(30*k))
def hava(t0,d,g):  # şişirme
    t=T(d);u=t/d;x=s.noi(len(t));a=F(x,[900,2600],'band');b=F(x,[2400,7000],'band');s.add(t0,(a*(1-u)+b*u)*np.minimum(t/.03,1)*np.minimum((d-t)/.02,1)*(.45+.55*u),g)
    f=170*(2.6)**u;s.add(t0,np.sin(2*np.pi*np.cumsum(f)/sr)*np.minimum(t/.03,1)*np.minimum((d-t)/.03,1),g*.55)
def dok(t0,f,g,p=0.):  # balonların birbirine değmesi
    t=T(.35);s.add(t0,np.sin(2*np.pi*np.cumsum(f*(1+.6*np.exp(-t*45)))/sr)*np.exp(-t*17),g,p);hisir(t0,.10,g*.10,n=7,pan=p)
# sabah: perde açılır
nef(s,.02,.62,.16,350,3600);ped(s,.05,(146.83,220,293.66,369.99,440),2.2,.026,at=.55,dc=.55,lp=1300)
cus(.20,2900,.030);cus(.62,3300,.022)
# 2027 yükselir
nef(s,.12,.55,.20,220,2600)
for i,(f,p) in enumerate(((146.83,-.5),(185,.5),(146.83,-.4),(220,.5))):dok(.44+i*.065,f,.20,p);s.add(.45+i*.065,kal(f*4),.07,p)
gicir(T7-.32,.31,330,1050,.085)
pat(T7,.95,190,1.15)
hava(T7+.05,.46,.17);dok(T7+.50,293.66,.34,.3);hisir(T7+.30,.45,.045,n=30,pan=.35)
# altın 8
vur(s,1.55,55,1.3,4.0,.50,60);ped(s,1.55,(146.83,220,293.66,369.99,493.88,587.33),2.0,.034,at=.012,dc=1.3,lp=2700)
for i,f in enumerate((880,1174.66,1479.98,1760)):s.add(1.55+i*.085,kal(f,1.4),.105,-.3+.25*i)
# ad gelir
nef(s,D0-.06,.75,.26,300,4200)
for i,f in enumerate((587.33,659.26,739.99,880,987.77,1174.66,739.99,880,987.77,1174.66,1318.51,1479.98)):
    q=D0+.34+.045*(i%6)+(.13 if i>5 else 0);s.add(q,kal(f,1.0),.085,-.6+.24*(i%6));dok(q,f/4,.05,-.6+.24*(i%6))
vur(s,2.80,55,1.2,4.4,.42,55);ped(s,2.80,(110,146.83,220,293.66,369.99,440,587.33),2.2,.032,at=.03,dc=1.1,lp=2500)
for i,f in enumerate((1174.66,1479.98,1760,2349.32)):s.add(2.80+i*.06,can(f,1.9),.045,-.5+.33*i)
gicir(T3-.22,.21,620,1700,.05);pat(T3,.50,320,.7)
nef(s,T3+.02,.92,.30,260,5200);[s.add(T3+.52+i*.06,can(f,2.0),.060,.6-i*.3) for i,f in enumerate((880,1174.66,1479.98,1760,2349.32))]
ped(s,T3+.78,(146.83,220,293.66,369.99,587.33),1.9,.036,at=.06,dc=1.6,lp=2300)
s.out('balon',.011,4.2,1.4,5600)
