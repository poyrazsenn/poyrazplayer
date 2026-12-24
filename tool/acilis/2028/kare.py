import numpy as np,ctypes,time,cv2,sys
lib=ctypes.CDLL('/home/claude/s28/bulut.so');fp=lambda a:a.ctypes.data_as(ctypes.c_void_p);f=ctypes.c_float
lib.hazirla();D=np.load('/home/claude/s28/sdf.npz');La,Aa,Ba=[np.ascontiguousarray(D[k]) for k in'lab'];m=D['m']
from aysaat import kadran
Z0=dict(cam=(0,.12,4.75),hed=(0,.32,0),fov=40,L=(-.04,.20,-.62),lg=5.2,mg=1.5,ruz=(0,0,0),puslu=.075,yildiz=1.,kule=1.,ust=-.42,golge=.80,isim=1.75,ad=1.,font='limelight',b_ad=1.,b_yil=1.,b_dil=1.,isim_='POYRAZ PLAYER',dilek='MUTLU YILLAR',ady=-.564,yily=1.262,dily=1.478,ay=(0.,2.26,-14.),ayr=2.52,ayg=.95,ayrenk=(.62,.80,1.),dk=60.,sicak=1.,kar=.042,fis=[],yag=1.)
rn=np.random.default_rng
def goz(p):
    c=np.array(p['cam'],float);i=np.array(p['hed'],float)-c;i/=np.linalg.norm(i);r=np.cross(i,[0,1,0]);r/=np.linalg.norm(r);return c,r,np.cross(r,i),i
def izdus(p,X,w,h):
    c,r,u,i=goz(p);q=X-c;z=q@i;t=np.tan(np.radians(p['fov']/2));return (q@r/z/(t*w/h)*.5+.5)*w,(.5-q@u/z/t*.5)*h,z
def benek(b,x,y,sg,ren):
    a=[np.ascontiguousarray(q,np.float32) for q in(x,y,np.broadcast_to(sg,np.shape(x)),np.broadcast_to(ren,(len(x),3)))];lib.benekler(fp(b),b.shape[1],b.shape[0],len(a[0]),*[fp(q) for q in a])
import os
_o=ctypes.CDLL('/usr/local/lib/python3.13/dist-packages/bpy/lib/libOpenImageDenoise.so.2');_v=ctypes.c_void_p
for n_ in('oidnNewDevice','oidnNewFilter'):getattr(_o,n_).restype=_v
_dv=_v(_o.oidnNewDevice(0));_o.oidnCommitDevice(_dv)
def arit(o):
    """gürültü gider (HDR)"""
    h,w=o.shape[:2];o=np.ascontiguousarray(o,np.float32);q=np.zeros_like(o);F_=_v(_o.oidnNewFilter(_dv,b'RT'));z=ctypes.c_size_t
    for ad_,a in((b'color',o),(b'output',q)):_o.oidnSetSharedFilterImage(F_,ad_,fp(a),3,z(w),z(h),z(0),z(0),z(0))
    _o.oidnSetFilterBool(F_,b'hdr',ctypes.c_bool(True));_o.oidnCommitFilter(F_);_o.oidnExecuteFilter(F_);e=ctypes.c_char_p();c=_o.oidnGetDeviceError(_dv,ctypes.byref(e))
    if c:print('oidn',c,e.value)
    _o.oidnReleaseFilter(F_);return q
def fisek(p,w,h):
    """fis: (x,y,z, yaş 0-1.6 sn, yarıçap, renk, tohum)"""
    b=np.zeros((h,w,3),np.float32);L=[]
    for X,Y,Z,a,R,c,sd in p['fis']:
        if a<0:
            if a>-.42:
                k=np.linspace(0,1,40);tt=np.clip(a-k*.13,-.42,0)/.42;yy=Y-2.4*R*(tt*tt);x,y,z=izdus(p,np.stack([X+.03*np.sin(tt*19+sd),yy,np.full(40,Z)],1),w,h);benek(b,x,y,np.full(40,w/720*1.1),((1-k)**2*1.3)[:,None]*np.array([1.,.72,.38]))
            continue
        g=rn(sd);n=190;v=g.normal(0,1,(n,3));v/=np.linalg.norm(v,axis=1)[:,None];v*=(R*g.uniform(.82,1.06,n)*np.where(g.random(n)<.25,.55,1))[:,None];c=np.array(c,float);pr=lambda t:v*(1-np.exp(-3.0*t))+np.array([0,-.42*R,0])*t*t
        sol=np.clip(1.25-a/1.35,0,1)**1.3
        for k in range(60):
            t=a-k*.0054*(1+a);
            if t<=0:break
            q=k/60;x,y,z=izdus(p,np.array([X,Y,Z])+pr(t),w,h);par=(1-q)**1.8*sol*(.5+.5*g.random(n));cc=c*(1-.55*np.exp(-q*9))+np.array([1.,.93,.80])*.8*np.exp(-q*9)
            benek(b,x,y,np.full(n,w/720*(1.15-.4*q)),par[:,None]*cc*2.5)
        L.append((X,Y,Z,*(c*(9.*R*np.exp(-a*1.9)*min(1,a*14)))))
    return b,L
def karyag(p,w,h,o):
    if p['yag']<=0:return o
    g=rn(3);n=620;t=p.get('t',0.);X=np.stack([g.uniform(-1.7,1.7,n),(g.uniform(-2.2,2.6,n)-t*g.uniform(.16,.30,n)+2.2)%4.8-2.2,g.uniform(-.4,4.35,n)],1);X[:,0]+=.07*np.sin(t*1.3+g.uniform(0,6,n))+t*.10
    x,y,z=izdus(p,X,w,h);ok=z>.28;x,y,z=x[ok],y[ok],z[ok];sz=g.uniform(.0035,.0080,n)[ok];odak=4.2;s=w/1.1*sz/z*.62+w*.0045*np.abs(1/z-1/odak);A=np.minimum(1,(w*.0021/s)**1.2)*g.uniform(.25,.9,n)[ok];ort=np.array([.62,.74,.90])*1.0+np.array(p.get('karisik',(.12,.08,.03)));benek(o,x,y,np.maximum(s,.5),A[:,None]*ort*p['yag']);return o
from sdf import yazi2
FT=dict(cinzel=('cinzel.ttf',[900],.075,.30),marcellus=('marcellus.ttf',None,.12,.40),bodoni=('bodoni.ttf',[28,800],.10,.34),playfair=('playfair.ttf',None,.10,.34),cormorant=('cormorant.ttf',None,.12,.38),limelight=('limelight.ttf',None,.10,.30))
_yz={}
def yz(t,k,en=None,cap=None,tr=None):
    a=(t,k,en,cap,tr)
    if a not in _yz:fn,ax,t0,_=FT[k];A,pa,ka,wa,C=yazi2(t,fn,ax,tr if tr is not None else t0,en,cap);_yz[a]=(np.ascontiguousarray(A-C*.016),pa,ka,wa,C)
    return _yz[a]
def ciz(w,h,z={},adim=150,seed=0,y0=0,y1=None):
    p={**Z0,**z};c,r,u,i=goz(p)
    pr=np.array([*c,*r,*u,*i,np.tan(np.radians(p['fov']/2)),*p['L'],p['lg'],p['mg'],*p['ruz'],p['puslu'],0.,p['kule'],p['ust'],p['ady'],p['isim'],p['golge']*(p['ad']>0)],np.float32)
    K=kadran(p['dk'],p['sicak'])
    if p.get('ayduz',0)>0:K=np.ascontiguousarray(K*(1-p['ayduz'])+np.array([1.05,.93,.74],np.float32)*p['ayduz'],np.float32)
    lib.ay(fp(K),K.shape[0],*[f(q) for q in p['ay']],f(p['ayr']),f(p['ayg']),*[f(q) for q in p['ayrenk']])
    b,L=fisek(p,w,h);La_=np.array(L,np.float32).reshape(-1,6);lib.fisek(fp(np.ascontiguousarray(La_)),len(La_))
    lib.sekil(0,fp(La),La.shape[1],La.shape[0],f(m[0]),f(m[1]+30/72),f(m[1]+.5),f(1.),f(0),f(.10),f(0),f(.085),f(.010),f(p['kar']),f(0),f(0),f(1),f(0),f(1));n=1
    if p['ad']>0:
        for t,en,cap,tr,yy,oy,kr,al in((p['isim_'],1.16,None,None,p['ady'],.017,0.,p['b_ad']),('2028',None,.200,.20,p['yily'],.030,p['kar']*.34,p['b_yil']),(p['dilek'],.98,None,.16,p['dily'],.014,0.,p['b_dil'])):
            A,pa,ka,wa,C=yz(t,p['font'],en,cap,tr);lib.sekil(n,fp(A),A.shape[1],A.shape[0],f(pa),f(ka+wa/2),f(ka+C/2),f(1.),f(0),f(yy),f(.75),f(.016),f(0),f(kr),f(oy),f(1.15),f(al),f(-wa/2),f(wa/2));n+=1
    lib.adet(n);o=np.zeros((h,w,3),np.float32);T=np.zeros((h,w),np.float32);ek=np.zeros((h,w,11),np.float32);lib.ciz(fp(pr),w,h,y0,y1 or h,fp(o),fp(T),fp(ek),seed,adim)
    if y1 is None:
        tam=arit(ek[...,:3]);g_=lambda q:cv2.GaussianBlur(np.ascontiguousarray(q),(0,0),w/720*2.2);on=g_(ek[...,3:6]);tf=g_(ek[...,6])[...,None];cv_=ek[...,10:11];o=np.ascontiguousarray(tam*(1-cv_)+cv_*(on+tf*ek[...,7:10]),np.float32);T=np.ascontiguousarray(cv2.GaussianBlur(T/np.maximum(1-cv_[...,0],1e-3),(0,0),1.2)*(1-cv_[...,0]),np.float32)
        lib.yildizlar(fp(pr),w,h,fp(T),fp(o))
    return karyag(p,w,h,o+b*T[...,None])
def renk(o):
    # gölgeler petrol mavisi, ışıklar kehribar; karşıtlık
    l=o.mean(2,keepdims=True);o=l+(o-l)*1.34;k=np.clip(l*1.6,0,1);o=o*(np.array([.86,1.0,1.10])*(1-k)+np.array([1.06,1.0,.92])*k);return np.clip(o,0,1)**1.22*1.06
def isle(o,poz=1.,gren=.012,seed=0,flare=.0):
    h,w=o.shape[:2];o=np.nan_to_num(o)*poz;b=np.minimum(o,30.);bl=np.zeros_like(o)
    for s,g in((.006,.10),(.02,.07),(.06,.055),(.16,.04)):
        k=max(1,int(s*h/6));q=cv2.resize(b,(max(4,w//k),max(4,h//k)),interpolation=cv2.INTER_AREA);q=cv2.GaussianBlur(q,(0,0),s*h/k);bl+=g*cv2.resize(q,(w,h),interpolation=cv2.INTER_LINEAR)
    o=o*.86+bl
    a,b_,c,d,e=2.51,.03,2.43,.59,.14;x=o*.72;o=np.clip(x*(a*x+b_)/(x*(c*x+d)+e),0,1)**(1/2.2)
    o=o*np.array([1.02,1.,1.0]);y,x=np.mgrid[0:h,0:w];v=1-.42*(((x/w-.5)*1.15)**2+((y/h-.5)*.95)**2)**1.0*1.6;o=renk(o)*np.clip(v,0,1)[...,None]
    o+=np.random.default_rng(seed).normal(0,gren,(h,w,1))*(.4+.6*(1-o.mean(2,keepdims=True)));return (np.clip(o,0,1)*255+.5).astype(np.uint8)
if __name__=='__main__':
    t=time.time();o=ciz(360,779);print(time.time()-t,o.max(),o.mean());cv2.imwrite('/tmp/s.png',isle(o)[...,::-1])
