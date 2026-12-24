# 2. geçiş: bulut katmanları + yüksek çözünürlükte katılar + son renk
import sys,time
from hacim import *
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
def derin(t):return an(t)['cam'][2]
def kare(n,kat,dil='tr',yil='2028',w=W,h=H):
    t=n/FPS;o,p=sahne(n,kat,dil,yil,w,h);mm=t-G0
    o*=yu((t+.05)/.42)*(1.+.35*yu(mm/.12)*np.exp(-max(mm-.10,0)*4.5))
    a=np.log(derin(t-.010)/derin(t+.010)) if t>D0-.01 else 0.
    if a>.004:x,y,_=izdus(p,TC[None],w,h);o=yakinlas(o,(float(x[0]),float(y[0])),min(a,.12))
    return np.clip(isle(o,1.,.0055,n),0,255)
# ── oynat üçgeni: ortada yanar, dalışta uygulamaya açılan pencere olur (shaders/acilis_pencere.frag ile aynı hesap)
RENK=np.array([1.,.827,.603],f32)
sst=lambda a,b,x:(lambda q:q*q*(3-2*q))(np.clip((x-a)/(b-a),0,1))
ACIK=np.load(D+'acik.npy');ACIK=np.concatenate([ACIK,np.full((len(ACIK),1),-.085)],1);AO=ACIK[:,:2].mean(0) # pencerenin şekli: P'nin açıklığı, arka düzlemde
OR=np.array([-.020,.258,-.085]);IR=.1035           # pencerenin ortası ve iç yarıçapı
def sekli(t,w,h):x,y,_=izdus(an(t),ACIK,w,h);return np.stack([x,y],1)
def cizgi(w,h,q,kal,bul):
    """bulanık çizgi (Flutter: stroke + MaskFilter.blur)"""
    kl=np.zeros((h,w),np.uint8);cv2.polylines(kl,[q],True,255,max(1,int(round(kal))),cv2.LINE_AA,4);K=max(1,int(bul/3));return cv2.resize(cv2.GaussianBlur(cv2.resize(kl.astype(f32)/255,(w//K,h//K),interpolation=cv2.INTER_AREA),(0,0),bul/K),(w,h),interpolation=cv2.INTER_LINEAR)[...,None]
def pencere(film,uyg,t):
    """film: kare, uyg: uygulamanın o anki görüntüsü (0-255). Işık açıklığı doldurur, sonra içinden uygulama görünür.
    Uygulamadaki karşılığı: lib/splash.dart, _WindowPainter."""
    dol=float(sst(TEP-.13,TEP+.03,t))
    if dol<=0:return film
    h,w=film.shape[:2];P=sekli(t,w,h);v=dal(t);p=an(t);ox,oy=[float(q[0]) for q in izdus(p,OR[None],w,h)[:2]];r=float(izdus(p,(OR+[IR,0,0])[None],w,h)[0][0])-ox;e=w/390
    q=np.round(np.clip(P,-w*20,w*20)*16).astype(np.int32);ic=np.zeros((h,w),np.uint8);cv2.fillPoly(ic,[q],255,cv2.LINE_AA,4);ic=ic.astype(f32)[...,None]/255
    g=float(np.exp(-max(t-TEP,0)*4.5));o=float(sst(.20,.56,v));sn=1-float(sst(.62,.98,v));dolu=dol*(1-o)**.6
    y,x=np.mgrid[0:h,0:w].astype(f32);m=np.clip(np.hypot(x+.5-ox,y+.5-oy)/(r*1.9),0,1)[...,None]
    a_=min(1.,o*1.7);c0=(np.array([1.,.965,.86],f32)*(1-g*.6)+g*.6)*(1-a_)+np.array([1.,.68,.32],f32)*a_;c1=np.array([1.,.80,.50],f32)*(1-a_)+np.array([1.,.47,.15],f32)*a_;k=c0*(1-m)+c1*m
    isik=RENK*255*o*sn*(.40*cizgi(w,h,q,min(r*.045,5*e),min(r*.035,4*e))+.44*cizgi(w,h,q,min(r*.17,22*e),min(r*.12,16*e)))
    return np.clip(film*(1-ic*max(dolu,1. if o>0 else 0.))+ic*np.asarray(uyg,f32)*(1-dolu if o>0 else 0)+ic*k*255*dolu+isik,0,255)
def ana(t,dil='tr',w=W,h=H):
    v=dal(t);s=.9+.1*(1-(1-v)**3);g=EV[dil] if (w,h)==(W,H) else cv2.resize(EV[dil],(w,h),interpolation=cv2.INTER_AREA);return cv2.warpAffine(g,cv2.getRotationMatrix2D((w/2,h/2),0,s),(w,h),flags=cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE)
def acilis(im,n,dil='tr',w=W,h=H):
    """tanıtım videosu: örnek ana sayfa pencerenin içinde"""
    t=n/FPS;return pencere(im,ana(t,dil,w,h),t) if t<DE else ana(9.,dil,w,h)
def yaz(y,im):cv2.imwrite(y+'.tmp.jpg',(im[...,::-1]+.5).astype(np.uint8),[cv2.IMWRITE_JPEG_QUALITY,97,cv2.IMWRITE_JPEG_SAMPLING_FACTOR,cv2.IMWRITE_JPEG_SAMPLING_FACTOR_444]);os.replace(y+'.tmp.jpg',y)
