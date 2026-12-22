import numpy as np
from scipy.signal import butter,sosfilt
from scipy.io import wavfile
sr=48000;N=int(sr*4.6);o=np.zeros((N,2));rng=np.random.default_rng(4)
def add(t,x,g=1,pan=0.):
    i=int(t*sr);n=min(len(x),N-i);o[i:i+n,0]+=x[:n]*g*np.cos((pan+1)*np.pi/4);o[i:i+n,1]+=x[:n]*g*np.sin((pan+1)*np.pi/4)
def T(d):return np.arange(int(sr*d))/sr
def flt(x,f,k):return sosfilt(butter(2,f,k,fs=sr,output='sos'),x)
def pluck(f,d=1.6,br=.5):  # sıcak, tahta-çan arası
    t=T(d);x=sum(a*np.sin(2*np.pi*f*m*t)*np.exp(-t*k) for m,a,k in((1,1,3.2),(2.0,.32,5.5),(3.01,.16*br,9),(5.4,.07*br,22)))
    return x*np.minimum(t/.003,1)
H1,H2,GO=.30,.66,2.05
# gövde: kısa tahta vuruşu
t=T(.35);add(H1,np.sin(2*np.pi*(92*t+14*(1-np.exp(-t*40))/40*6))*np.exp(-t*17),.5);add(H1,flt(rng.normal(size=len(t)),1800,'low')*np.exp(-t*90),.22)
# vuruşa çeken nefes
t=T(.36);add(H2-.36,flt(rng.normal(size=len(t)),[300,2600],'band')*(t/.36)**3,.34)
# büyük vuruş
t=T(1.7);ph=2*np.pi*np.cumsum(49+88*np.exp(-t*26))/sr;add(H2,np.tanh(1.7*np.sin(ph)*np.exp(-t*3.1)),.92)
add(H2,flt(rng.normal(size=len(t)),900,'low')*np.exp(-t*24),.55)
# sıcak akor (La – Mi – Si – Do#)
t=T(2.3)
for i,f in enumerate((110,164.81,246.94,277.18)):
    for dt in(-.7,.7):add(H2,flt(sum(np.sin(2*np.pi*(f+dt)*k*t)/k**1.6 for k in range(1,7)),1500,'low')*np.minimum(t/.03,1)*np.exp(-t*1.75),.050,dt*.8)
# her renk katmanı bir nota
for i,f in enumerate((440,554.37,659.26,830.61,987.77)):add(H2+.05+i*.07,pluck(f),.115,-.6+i*.3)
for i,f in enumerate((659.26,830.61,1108.73)):add(H2+.40+i*.116,pluck(f),.06,-.2+i*.3)
# içeri dalış
t=T(.95);add(GO-.1,flt(rng.normal(size=len(t)),[250,3800],'band')*np.sin(np.pi*np.clip(t/.95,0,1)**1.7)**2,.26)
for i,f in enumerate((659.26,830.61,987.77,1108.73,1318.51)):add(GO+.12+i*.078,pluck(f,1.5,.35),.085,.6-i*.3)
t=T(1.6);
for f in(110,220,329.63,415.3):add(2.68,np.sin(2*np.pi*f*t)*np.minimum(t/.05,1)*np.exp(-t*2.6),.075)
# küçük oda yankısı
ir=np.stack([rng.normal(size=int(sr*1.3)) for _ in(0,1)],1)*np.exp(-np.arange(int(sr*1.3))/sr*4.6)[:,None]
from scipy.signal import fftconvolve
wet=np.stack([flt(flt(fftconvolve(o[:,c],ir[:,c])[:N],3600,'low'),220,'high') for c in(0,1)],1);o+=wet*.012
o*=np.clip((N-np.arange(N))/(sr*.6),0,1)[:,None];o=np.tanh(o*1.05);o*=.89/np.abs(o).max()
wavfile.write('ad.wav',sr,(o*32767).astype('<i2'))
e=[np.sqrt((o[int(a*sr):int((a+.1)*sr)]**2).mean()) for a in np.arange(0,4.6,.1)];print(' '.join(f'{x:.2f}' for x in e))
