# 2. geçiş: bulut katmanları + yüksek çözünürlükte katılar + son renk
import sys,time
from hacim import *
from sahne import _dt,_dm
W,H=1080,2338
EV={l:cv2.resize(cv2.imread(D+f'ev/{l}.png')[...,::-1],(W,H),interpolation=cv2.INTER_AREA).astype(f32) for l in('tr','en','de')}
_dis=cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_FAST)
def ayikla(o):
    """ince bulut tüylerinde kalan benek: yalnız yerel oynaklığın yüksek olduğu yerde ortanca süzgeci"""
    l=o[...,:3].mean(2);d=cv2.GaussianBlur(np.abs(l-cv2.medianBlur(l,3)),(0,0),2.2)/(cv2.GaussianBlur(l,(0,0),2.2)+.02);k=np.clip((d-.035)/.07,0,1)[...,None];return o*(1-k)+cv2.GaussianBlur(cv2.medianBlur(o,5),(0,0),.8)*k
class Katman:
    """Bulut katmanları. Komşu kareler hareketleri izlenerek üst üste toplanır, sonra gürültü giderilir:
    böylece hem titreme kalkar hem ayrıntı korunur."""
    def __init__(s,dz,temiz=None):s.dz=dz;s.c={};s.tz=temiz;temiz and os.makedirs(temiz,exist_ok=True)
    def al(s,n):
        if n not in s.c:
            y=f'{s.dz}/{n:04d}.npz'
            if n<0 or not os.path.exists(y):return None
            d=np.load(y);c=d['c'].astype(f32);l=cv2.resize(c,(270,584),interpolation=cv2.INTER_AREA);m_=l[...,:3].mean(2);g=cv2.GaussianBlur((np.clip(m_/(m_+.35),0,1)**.6*.75+l[...,3]*.25)*255,(0,0),.8);s.c[n]=(c,d['on'].astype(f32),cv2.GaussianBlur(l,(0,0),1.2),g.astype(np.uint8))
            for k in[k for k in s.c if abs(k-n)>5]:del s.c[k]
        return s.c[n]
    def __call__(s,n,yay=2):
        y=s.tz and f'{s.tz}/{n:04d}.npz'
        if y and os.path.exists(y):d=np.load(y);return d['c'].astype(f32),d['on'].astype(f32)
        c,on,l,g=s.al(n);h,w=c.shape[:2];oh,ow=on.shape[:2];o=c.copy();ag=np.ones((h,w,1),f32);oo=on.copy();oa=np.ones((oh,ow,1),f32);G_=lambda w,h:np.mgrid[0:h,0:w].astype(f32)
        Y,X=G_(w,h);y2,x2=G_(270,584);y3,x3=G_(ow,oh);lm=l[...,:3].mean(2)
        for d in range(-yay,yay+1):
            k=d and s.al(n+d)
            if not k or k[0].shape!=c.shape:continue
            fl=cv2.GaussianBlur(_dis.calc(g,k[3],None),(0,0),5)
            if np.abs(fl).max()*w/270>24:continue                      # hızlı dalışta karıştırma
            v=cv2.remap(k[2],x2+fl[...,0],y2+fl[...,1],cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE);q=np.abs(v-l);q=np.exp(-.5*((q[...,:3].max(2)/(.07*lm+.012))**2+(q[...,3]/.10)**2));q=cv2.GaussianBlur(q,(0,0),1.5) # ışık değiştiyse eskiyi alma
            F_=cv2.resize(fl*np.array([w/270,h/584],f32),(w,h),interpolation=cv2.INTER_LINEAR);Q=cv2.resize(q,(w,h),interpolation=cv2.INTER_LINEAR)[...,None];o+=cv2.remap(k[0],X+F_[...,0],Y+F_[...,1],cv2.INTER_NEAREST,borderMode=cv2.BORDER_REPLICATE)*Q;ag+=Q
            F_=cv2.resize(fl*np.array([ow/270,oh/584],f32),(ow,oh),interpolation=cv2.INTER_LINEAR);Q=cv2.resize(q,(ow,oh),interpolation=cv2.INTER_LINEAR)[...,None];a,b=x3+F_[...,0],y3+F_[...,1];oo+=np.concatenate([cv2.remap(np.ascontiguousarray(k[1][...,i:i+4]),a,b,cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE) for i in(0,4,8)],2)*Q;oa+=Q
        o/=ag;oo/=oa;o=ayikla(o);o=np.concatenate([arit(o[...,:3]),np.clip(arit(np.repeat(o[...,3:],3,2),False)[...,:1],0,1)],2)
        if y:np.savez(y+'.tmp.npz',c=o.astype(np.float16),on=oo.astype(np.float16));os.replace(y+'.tmp.npz',y)
        return o,oo
def parilti(o,poz):
    h,w=o.shape[:2];bl=np.zeros_like(o);b=np.minimum(o*poz,30.) if poz!=1 else np.minimum(o,30.)
    for s,g in((.006,.10),(.02,.07),(.06,.055),(.16,.04)):
        k=max(1,int(s*h/6));q=cv2.resize(b,(max(4,w//k),max(4,h//k)),interpolation=cv2.INTER_AREA);q=cv2.GaussianBlur(q,(0,0),s*h/k);bl+=g*cv2.resize(q,(w,h),interpolation=cv2.INTER_LINEAR)
    return bl
def isle(o,poz=1.,gren=.006,seed=0):
    h,w=o.shape[:2];o=np.ascontiguousarray(o,f32);bl=np.ascontiguousarray(parilti(o,poz),f32);im=np.zeros((h,w,3),f32);lib.ton(w,h,fp(o),fp(bl),f(poz),f(gren),seed,fp(im));return im
def yakinlas(o,m_,a):
    """merkezden dışa hareket bulanıklığı: iki turda N1×N2 ara konum, basamak görünmez"""
    h,w=o.shape[:2];px=a*np.hypot(max(m_[0],w-m_[0]),max(m_[1],h-m_[1]));N_=int(np.clip(np.ceil(np.sqrt(px/1.5)),3,11));o=np.ascontiguousarray(o,f32)
    for ad in(a/N_,a):                                    # ince tur, sonra kaba tur
        s0=np.zeros_like(o)
        for k in range(N_):cv2.accumulate(cv2.warpAffine(o,cv2.getRotationMatrix2D(m_,0,float(np.exp(ad*((k+.5)/N_-.5)))),(w,h),flags=cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE),s0)
        o=s0/N_
    return o
def sis(w,h,t):
    y,x=np.mgrid[0:h,0:w].astype(f32);u=(x/w-.5);v=(y/h-.5)*h/w;r=np.hypot(u,v*.62)
    n=np.zeros((h,w),f32);g=rn(77);m_=1-.22*t
    for k,a in((3,.62),(6,.30),(12,.10)):
        q=g.normal(0,1,(k*3+4,k*2+4)).astype(f32);q=cv2.resize(q,(int(w*1.6),int(h*1.6)),interpolation=cv2.INTER_CUBIC);ox=int((q.shape[1]-w*m_)/2+w*.06*t*(1 if k%4 else -1));oy=int((q.shape[0]-h*m_)/2-h*.03*t);n+=a*cv2.resize(q[oy:oy+int(h*m_),ox:ox+int(w*m_)],(w,h),interpolation=cv2.INTER_LINEAR)
    return r,n
def sahne(n,kat,dil='tr',yil='2028',w=W,h=H):
    """HDR kare (parıltı ve renkten önce)"""
    t=n/FPS;p=an(t);d=p['d'];pr=kur(p,dil if d>.75 else None,yil);c,on=kat(n)
    ct=np.maximum(cv2.resize(c,(w,h),interpolation=cv2.INTER_CUBIC),0);on=np.concatenate([cv2.resize(on[...,i:i+4],(w,h),interpolation=cv2.INTER_LINEAR) for i in(0,4,8)],2)
    kt=np.zeros((h,w,12),f32);lib.kati(fp(pr),w,h,fp(kt));zm=np.zeros((h,w,3),f32);ar=p['ayrenk'];lib.zemin(fp(pr),w,h,fp(zm),f(p['dolu']),*[f(a*b*p['ayg']) for a,b in zip((1.05,.93,.74),ar)])
    o=np.zeros((h,w,3),f32);T=np.zeros((h,w),f32);lib.birlestir(w,h,fp(ct),fp(zm),fp(on),fp(kt),fp(o),fp(T));lib.yildizlar(fp(pr),w,h,fp(T),fp(o))
    if p['fis']:o+=fisek(p,w,h)*T[...,None]
    karyag(p,w,h,o,1. if d>.8 else 0.);return o,p
def kare(n,kat,dil='tr',yil='2028',w=W,h=H):
    t=n/FPS;o,p=sahne(n,kat,dil,yil,w,h);d=p['d'];mm=t-G0;u=float(np.clip((t-GEC)/.72,0,1))
    o*=yu((t+.05)/.42)*(1.+.35*yu(mm/.12)*np.exp(-max(mm-.10,0)*4.5))
    q=yu((.75-d)/.9);o=o*(1+.12*q)+q*np.array([1.,.70,.36],f32)*(.10+.12*q)
    B=.0115;hiz=0. if t<D0 else abs(np.interp(t-D0+B,_dt,_dm)-np.interp(max(t-D0-B,0),_dt,_dm))/max(d,.28)
    if hiz>.004:
        x,y,_=izdus(p,HM[None],w,h) if d>.05 else ([w/2],[h/2],0);o=yakinlas(o,(float(np.clip(x[0],0,w)),float(np.clip(y[0],0,h))),min(hiz,.30)*.8)
    im=isle(o,1.,.0055*(1-.6*u),n)
    if u>0:im=cv2.warpAffine(im,cv2.getRotationMatrix2D((w/2,h*.47),0,1+.55*u*u),(w,h),flags=cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE)
    return np.clip(im,0,255)
def acilis(im,n,dil='tr',w=W,h=H):
    """filmin üstüne örnek ana sayfa: sis dağılır, uygulama netleşir (yalnız tanıtım videosu için)"""
    t=n/FPS;u=float(np.clip((t-GEC)/.72,0,1))
    if u<=0:return im
    e=1-(1-np.clip((t-GEC-.06)/.84,0,1))**3;k=1.13-.13*e;g=EV[dil] if (w,h)==(W,H) else cv2.resize(EV[dil],(w,h),interpolation=cv2.INTER_AREA);g=cv2.warpAffine(g,cv2.getRotationMatrix2D((w/2,h/2),0,k),(w,h),flags=cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE)
    bl=(1-e)**2*w*.022
    if bl>.6:g=cv2.GaussianBlur(g,(0,0),bl)
    if u>=1:return np.clip(g,0,255)
    r_,n_=sis(w,h,u);s_=u*2.35-.62;a=np.clip((s_-(r_*.95+n_*.10))/1.0,0,1);a=(a*a*(3-2*a))[...,None];L=lambda q:(np.clip(q,0,255)/255.)**2.2
    x=L(g)*(a**.85)+L(im)*(1-a)*(1+.35*u);x=x+np.array([1.,.66,.32],f32)*(.16*(1-u)**2*a);return np.clip(x,0,1)**(1/2.2)*255
def yaz(y,im):cv2.imwrite(y+'.tmp.jpg',(im[...,::-1]+.5).astype(np.uint8),[cv2.IMWRITE_JPEG_QUALITY,97,cv2.IMWRITE_JPEG_SAMPLING_FACTOR,cv2.IMWRITE_JPEG_SAMPLING_FACTOR_444]);os.replace(y+'.tmp.jpg',y)
