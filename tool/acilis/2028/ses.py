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

G0,D0=1.50,4.02
s=S(6.9,2028)
N_=dict(D1=36.71,A1=55.,D2=73.42,G2=98.,A2=110.,B2=123.47,D3=146.83,E3=164.81,Fs3=185.,G3=196.,A3=220.,B3=246.94,Cs4=277.18,D4=293.66,E4=329.63,Fs4=369.99,G4=392.,A4=440.,B4=493.88,Cs5=554.37,D5=587.33,E5=659.26,Fs5=739.99,A5=880.,B5=987.77,D6=1174.66,Fs6=1479.98,A6=1760.)
def zarf(d,at,re):t=T(d);return np.minimum(t/at,1)**1.4*np.clip((d-t)/re,0,1)**1.3
def yay(t0,n,d,g,at=.35,re=.5,lp=(500,3200),pan=0.,ses=7):  # yaylılar: birbirinden hafif kaçık testere dişleri
    t=T(d);f=N_[n];x=np.zeros((len(t),2))
    for i in range(ses):
        dt=(i-(ses-1)/2)*.0022+s.r.normal(0,.0005);vb=1+.0032*np.sin(2*np.pi*(5.1+s.r.uniform(-.4,.4))*t+s.r.uniform(0,6))*np.minimum(t/.5,1);ph=np.cumsum(f*(1+dt)*vb)/sr+s.r.uniform();w=2*(ph%1)-1;p=(i/(ses-1)-.5)*1.3
        x[:,0]+=w*np.cos((p+1)*np.pi/4);x[:,1]+=w*np.sin((p+1)*np.pi/4)
    a=F(x.T,lp[0]+f*1.2,'low');b=F(x.T,lp[1]+f*1.5,'low');u=np.minimum(t/(at*1.8),1)**1.5;y=(a*(1-u)+b*u)*zarf(d,at,re)/ses
    s.add(t0,y[0],g*1.4,np.clip(pan-.5,-1,1));s.add(t0,y[1],g*1.4,np.clip(pan+.5,-1,1))
def boru(t0,n,d,g,pan=0.,at=.07):  # korno
    t=T(d);f=N_[n];vb=1+.004*np.sin(2*np.pi*5.3*t)*np.clip((t-.25)/.4,0,1);e=zarf(d,at,min(.35,d*.5))
    for dt in(-.0016,.0013):
        ph=2*np.pi*np.cumsum(f*(1+dt)*vb)/sr;x=sum(np.sin(k*ph)*a*e**(1+.32*k) for k,a in((1,1),(2,.72),(3,.55),(4,.34),(5,.22),(6,.13),(7,.08),(8,.05)));s.add(t0,x,g*.5,pan)
def koro(t0,n,d,g,at=.5,pan=0.):
    t=T(d);f=N_[n];x=0
    for i in range(5):ph=np.cumsum(f*(1+s.r.normal(0,.003))*(1+.005*np.sin(2*np.pi*(4.6+i*.25)*t+i)))/sr;x=x+(2*((ph+s.r.uniform())%1)-1)
    y=sum(F(x,[c*.90,c*1.10],'band')*a for c,a in((640,1.),(1080,.62),(2650,.20)));s.add(t0,y*zarf(d,at,.7),g*.5,pan)
def can2(t0,f,g,d=4.6):  # gece yarısı çanı
    t=T(d);x=sum(a*np.sin(2*np.pi*f*k*t+p)*np.exp(-t*c) for k,a,c,p in((.5,.55,.55,0),(1,.9,.8,1),(1.19,.55,1.2,2),(1.51,.40,1.6,0),(2.01,.62,1.5,1),(2.52,.24,2.6,3),(2.98,.26,2.9,0),(4.1,.20,3.8,2),(5.3,.12,5.5,1),(6.8,.07,8.,0)));x*=1+.10*np.sin(2*np.pi*1.7*t);s.add(t0,x*np.minimum(t/.002,1)+F(s.noi(len(t)),[1200,5200],'band')*np.exp(-t*70)*.35,g)
def tiktak(t0,g,y):
    t=T(.12);f=1900 if y else 1450;s.add(t0,np.sin(2*np.pi*f*t)*np.exp(-t*120)*.55+np.sin(2*np.pi*f*2.63*t)*np.exp(-t*190)*.32+F(s.noi(len(t)),[900,6500],'band')*np.exp(-t*260)*.8,g,-.12 if y else .12);t=T(.22);s.add(t0,np.sin(2*np.pi*(150 if y else 118)*t)*np.exp(-t*34),g*.75)
def timpani(t0,f,g):t=T(1.5);s.add(t0,(np.sin(2*np.pi*np.cumsum(f*(1+.10*np.exp(-t*30)))/sr)*np.exp(-t*3.4)+.35*np.sin(2*np.pi*f*1.5*t)*np.exp(-t*6))+F(s.noi(len(t)),700,'low')*np.exp(-t*40)*.5,g)
def patla(t0,g,pan):
    t=T(1.1);a=t0+.06;s.add(a,F(s.noi(len(t)),240,'low')*np.exp(-t*7)*2.6+np.sin(2*np.pi*np.cumsum(46+70*np.exp(-t*22))/sr)*np.exp(-t*7.5)*.8,g,pan);s.add(a,F(s.noi(len(t)),[500,3200],'band')*np.exp(-t*26),g*.28,pan)
    for _ in range(46):u=T(.02);s.add(a+.16+s.r.beta(1.5,2.6)*.95,F(s.noi(len(u)),[2400,9000],'band')*np.exp(-u*s.r.uniform(250,600)),g*.11*s.r.uniform(.3,1),np.clip(pan+s.r.uniform(-.25,.25),-1,1))
def ruzgar(t0,d,g):
    t=T(d);x=s.noi(len(t));e=.55+.45*np.sin(2*np.pi*.62*t-1.1);c=np.stack([F(x,[a,a*1.9],'band') for a in(260,420,680)]);u=(e*2);k=np.clip(1-np.abs(u-np.arange(3)[:,None]),0,1);s.add(t0,(c*k).sum(0)*(.35+.65*e)*zarf(d,.35,.8),g,-.2);x=s.noi(len(t));s.add(t0,F(x,[300,1100],'band')*(.3+.7*np.sin(2*np.pi*.5*t+.6)**2)*zarf(d,.4,.8),g*.6,.5)
# gece: rüzgâr, uzak pedal
ruzgar(0.,3.4,.17);yay(.0,'D2',1.95,.16,at=.9,re=.4,lp=(120,420));yay(.15,'A2',1.8,.09,at=1.,re=.35,lp=(150,600));koro(.35,'A3',1.5,.035,at=.9)
for k in range(3):tiktak(G0-1.17+.39*k,.62+.08*k,k%2)
# yükseliş
for i in range(26):q=.80+.68*(1-(1-i/25)**1.6);timpani(q,73.42,.05+.17*(i/25)**2)
nef(s,.62,.90,.24,300,5200,True);yay(.75,'Cs5',.77,.05,at=.72,re=.03,lp=(600,5200));yay(.75,'E5',.77,.04,at=.72,re=.03,lp=(600,5200))
# 12
can2(G0,293.66,.52);can2(G0,146.83,.40,5.);vur(s,G0,41,2.2,2.2,.85,80);timpani(G0,73.42,.42);t=T(2.2);s.add(G0,F(s.noi(len(t)),4200,'high')*np.exp(-t*2.3),.085)
for n,p in(('D2',0),('A2',-.3),('D3',.3),('Fs3',-.2),('A3',.2),('D4',0),('Fs4',.3),('A4',-.3)):yay(G0,n,1.22,.062,at=.10,re=.25,pan=p)
for n,p in(('D4',-.4),('Fs4',.4),('A4',0)):koro(G0,n,1.25,.075,at=.12,pan=p)
for n,p in(('G2',0),('D3',-.3),('G3',.3),('B3',-.2),('D4',.2),('G4',.3),('B4',-.3)):yay(2.55,n,.95,.066,at=.10,re=.25,pan=p)
for n,p in(('D4',-.4),('G4',.4),('B4',0)):koro(2.55,n,.98,.070,at=.15,pan=p)
for n,p in(('A1',0),('A2',0),('E3',-.3),('A3',.3),('Cs4',-.2),('E4',.2),('A4',.3),('Cs5',-.3)):yay(3.35,n,1.45,.068,at=.12,re=.22,pan=p)
for n in('E4','A4','Cs5'):koro(3.35,n,1.45,.065,at=.2)
timpani(2.55,98.,.30);timpani(3.35,55.,.30)
# kornolar: özgün ezgi
for t0,n,d in((1.62,'D4',.42),(2.02,'A4',.55),(2.55,'B4',.36),(2.89,'A4',.24),(3.11,'G4',.26),(3.35,'A4',.62),(3.95,'Cs5',.36),(4.28,'E5',.56)):boru(t0,n,d,.17,-.25);boru(t0,{'D4':'D3','A4':'A3','B4':'B3','G4':'G3','Cs5':'Cs4','E5':'E4'}[n],d,.15,.3)
# yazılar belirirken arp
for i,n in enumerate(('D4','Fs4','A4','D5','Fs5','A5','D6','Fs6')):s.add(2.05+i*.075,tel(N_[n],1.5,.5),.050,-.6+i*.17)
for i,n in enumerate(('B3','D4','G4','B4','D5','B5','D6')):s.add(2.62+i*.075,tel(N_[n],1.4,.5),.040,.6-i*.17)
for t0,x in((.10,-.7),(.48,.7),(.86,-.6),(1.22,.6),(1.55,.8),(1.86,-.8),(2.2,.6),(2.5,-.7)):patla(G0+t0,.30 if t0<2 else .20,x)
# ışığa giriş
nef(s,D0,.95,.34,240,5600);vur(s,D0+.82,36.7,2.,2.4,.70,60)
for n,p in(('D2',0),('D3',-.2),('A3',.3),('D4',-.3),('Fs4',.3),('A4',-.2),('D5',.2)):yay(D0+.78,n,2.0,.075,at=.05,re=1.4,pan=p)
for n in('D4','Fs4','A4'):koro(D0+.78,n,2.0,.06,at=.10)
can2(D0+.80,587.33,.10,2.6)
for i,n in enumerate(('D5','A5','D6','Fs6','A6')):s.add(D0+.80+i*.06,tel(N_[n],1.8,.5),.045,.5-i*.25)
print('tepe',np.abs(s.o).max(),np.abs(s.o[int(1.5*sr):int(1.8*sr)]).max(),np.abs(s.o[int(2.6*sr):int(3.8*sr)]).max());s.o*=.85/np.percentile(np.abs(s.o),99.7)*.9
s.out('film',.020,2.5,2.4,5200)
