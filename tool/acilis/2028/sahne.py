# sahne: ölçüler, renkler, kamera ve zamanlama (bkz. OKU.md)
import numpy as np,ctypes,cv2,os
D=os.path.dirname(os.path.abspath(__file__))+'/'
lib=ctypes.CDLL(D+os.environ.get('BULUT','bulut.so'));fp=lambda a:a.ctypes.data_as(ctypes.c_void_p);f=ctypes.c_float
lib.hazirla();_s=np.load(D+'sdf.npz');La=np.ascontiguousarray(_s['l']);m=_s['m']
from aysaat import kadran
from sdf import yazi2
rn=np.random.default_rng;f32=np.float32
yu=lambda x:float((lambda q:q*q*(3-2*q))(np.clip(x,0,1)));y5=lambda x:float((lambda q:q**3*(q*(q*6-15)+10))(np.clip(x,0,1)))
SUR=5.2;G0=1.50;D0=3.55;GEC=4.40
FOV=40;TAN=np.tan(np.radians(FOV/2))
AL,KI,GO,YE=(1.,.60,.18),(1.,.16,.16),(.35,.75,1.),(.30,1.,.55)
FS=((G0+.10,-2.15,.85,-6.5,1.45,AL,1),(G0+.48,2.15,1.55,-7,1.6,KI,2),(G0+.86,-1.95,2.75,-8,1.15,GO,3),(G0+1.22,1.80,.60,-5.8,1.0,YE,4),(G0+1.55,2.35,3.0,-9,1.3,AL,5),(G0+1.86,-2.45,1.35,-7.5,1.45,KI,6),(G0+2.2,1.95,1.75,-7,1.35,GO,7),(G0+2.5,-2.1,2.9,-8.5,1.2,AL,8))
DELIK=np.array([[43.2,25.2],[43.2,54.8],[71.6,40.]]);DELIK=np.stack([(DELIK[:,0]-52)/72,.10+(50-DELIK[:,1])/72,np.full(3,.085)],1);HM=DELIK.mean(0)
AY=(0.,2.26,-14.);AYR=2.52;KAR=.042;YB='limelight.ttf'
# dalış: uygulamadaki öteki açılışlarla aynı kural (shaders/acilis_ortak.glsl, kamera ve pencere)
D0=3.98;DE=SUR-.11;L_=3.25                        # dalışın başı, sonu, ln(yakınlaşma)
TEP=3.84                                          # oynat üçgeninin yandığı an (ezginin vuruşu)
TC=np.array([-.045,.260,0.])                      # kameranın gittiği nokta: pencerenin kenarları ekrandan birlikte çıkar
dal=lambda t:float(np.clip((t-D0)/(DE-D0),0,1))
dz=lambda v:v*v*(2.6-1.6*v)
def an(t):
    z=dict(ayg=.95,ayduz=0.,dolu=0.);m_=t-G0
    dk=56.
    for k in range(4):
        q=t-(G0-1.17+.39*k)
        if q>0:dk+=1-np.exp(-q*38)*np.cos(q*60)
    z['dk']=float(dk) if m_<.5 else 60.;z['sicak']=yu(m_/.45);w=yu(m_/.9);z['ayrenk']=tuple(np.array([.62,.80,1.])*(1-w)+np.array([.72,.82,.96])*w)
    z['lg']=0. if m_<0 else 3.4*yu(m_/.26)*(1+1.2*np.exp(-max(m_-.12,0)*3.0));z['mg']=1.9-.55*w;z['puslu']=.075-.025*w;z['L']=(-.05,.17+.03*w,-.55-.07*w)
    e=y5((t+.35)/3.75);c=np.array([-.46,.02,3.55])*(1-e)+np.array([0,.12,4.75])*e;h=np.array([.02,.30,0])*(1-e)+np.array([0,.32,0])*e
    c[2]-=.10*yu((t-3.0)/1.4);v=dal(t)
    if v>0:   # kamera üçgenin ortasına dalar; üçgen ekranın ortasına kayar
        w0=c[2];dw=w0*np.exp(-L_*dz(v));yon=(h-c)/np.linalg.norm(h-c);k=1-yu(v*1.55);o=(TC[:2]-(c[:2]+yon[:2]/-yon[2]*w0))/w0
        y2=np.array([yon[0]/-yon[2]*k,yon[1]/-yon[2]*k,-1.]);m2=TC[:2]-o*k*dw;c=np.array([m2[0]-y2[0]*dw,m2[1]-y2[1]*dw,dw]);h=c+y2
    a_=t-TEP;z['lg']+=(1.6*yu((t-TEP+.10)/.14)+2.2*np.exp(-max(a_,0)*5.)*yu(a_/.095+1) if a_>-.10 else 0.)
    z['d']=float(c[2]-.085)
    z['cam']=tuple(c);z['hed']=tuple(h);z['ruz']=(-.075+.016*t,0.,.004*t);z['ust']=-.42+.20*(1-yu((t+.1)/1.7))
    z['fis']=[(x,y,zz_,t-t0,R,cc,sd) for t0,x,y,zz_,R,cc,sd in FS if -.42<t-t0<1.62]
    z['b_dil']=y5((t-(G0+.55))/.85);z['b_yil']=y5((t-(G0+.80))/.95);z['b_ad']=y5((t-(G0+.72))/.90);z['t']=t+3.;z['karisik']=tuple(np.array([.12,.08,.03])*w)
    return z
def goz(p):
    c=np.array(p['cam'],float);i=np.array(p['hed'],float)-c;i/=np.linalg.norm(i);r=np.cross(i,[0,1,0]);r/=np.linalg.norm(r);return c,r,np.cross(r,i),i
def izdus(p,X,w,h):
    c,r,u,i=goz(p);q=X-c;z=q@i;return (q@r/z/(TAN*w/h)*.5+.5)*w,(.5-q@u/z/TAN*.5)*h,z
def benek(b,x,y,sg,ren):
    a=[np.ascontiguousarray(q,f32) for q in(x,y,np.broadcast_to(sg,np.shape(x)),np.broadcast_to(ren,(len(x),3)))];lib.benekler(fp(b),b.shape[1],b.shape[0],len(a[0]),*[fp(q) for q in a])
def fisek_isik(p):return [(X,Y,Z,*(np.array(c,float)*(9.*R*np.exp(-a*1.9)*min(1,a*14)))) for X,Y,Z,a,R,c,sd in p['fis'] if a>=0]
def fisek(p,w,h):
    """fis: (x,y,z, yaş 0-1.6 sn, yarıçap, renk, tohum)"""
    b=np.zeros((h,w,3),f32);N=84;s=w/720
    for X,Y,Z,a,R,c,sd in p['fis']:
        if a<0:
            if a>-.42:
                k=np.linspace(0,1,64);tt=np.clip(a-k*.13,-.42,0)/.42;yy=Y-2.4*R*(tt*tt);x,y,z=izdus(p,np.stack([X+.03*np.sin(tt*19+sd),yy,np.full(64,Z)],1),w,h);benek(b,x,y,np.full(64,s*1.1),((1-k)**2*1.3*40/64)[:,None]*np.array([1.,.72,.38])*1.4)
            continue
        g=rn(sd);n=190;v=g.normal(0,1,(n,3));v/=np.linalg.norm(v,axis=1)[:,None];v*=(R*g.uniform(.82,1.06,n)*np.where(g.random(n)<.25,.55,1))[:,None];c=np.array(c,float);pr=lambda t:v*(1-np.exp(-3.0*t))+np.array([0,-.42*R,0])*t*t
        sol=np.clip(1.25-a/1.35,0,1)**1.3;g2=rn(sd*97+int(round(a*60)));xs=[];ys=[];ss=[];cs=[]
        for k in range(N):
            q=k/N;t=a-q*.324*(1+a)
            if t<=0:break
            x,y,z=izdus(p,np.array([X,Y,Z])+pr(t),w,h);par=(1-q)**1.8*sol*(.5+.5*g2.random(n))*60/N;cc=c*(1-.55*np.exp(-q*9))+np.array([1.,.93,.80])*.8*np.exp(-q*9);xs.append(x);ys.append(y);ss.append(np.full(n,s*(1.15-.4*q)*.92));cs.append(par[:,None]*cc*2.5*1.1)
        if xs:benek(b,np.concatenate(xs),np.concatenate(ys),np.concatenate(ss),np.concatenate(cs))
    return b
def karyag(p,w,h,o,yag):
    if yag<=0:return
    g=rn(3);n=620;t=p['t'];X=np.stack([g.uniform(-1.7,1.7,n),(g.uniform(-2.2,2.6,n)-t*g.uniform(.16,.30,n)+2.2)%4.8-2.2,g.uniform(-.4,4.35,n)],1);X[:,0]+=.07*np.sin(t*1.3+g.uniform(0,6,n))+t*.10
    x,y,z=izdus(p,X,w,h);ok=z>.28;x,y,z=x[ok],y[ok],z[ok];sz=g.uniform(.0035,.0080,n)[ok];s=w/1.1*sz/z*.62+w*.0045*np.abs(1/z-1/4.2);A=np.minimum(1,(w*.0021/s)**1.2)*g.uniform(.25,.9,n)[ok];ort=np.array([.62,.74,.90])+np.array(p['karisik']);benek(o,x,y,np.maximum(s,.5),A[:,None]*ort*yag)
_yz={}
def yz(t,en=None,cap=None,tr=None):
    a=(t,en,cap,tr)
    if a not in _yz:A,pa,ka,wa,C=yazi2(t,YB,None,tr if tr is not None else .10,en,cap);_yz[a]=(np.ascontiguousarray(A-C*.016),pa,ka,wa,C)
    return _yz[a]
# üst satır: dile göre metin ve genişlik (dünya birimi)
DIL=dict(tr=('MUTLU YILLAR',.98,.16),en=('HAPPY NEW YEAR',1.10,.13),de=('FROHES NEUES JAHR',1.22,.10))
def kur(p,yazilar=None,yil='2028',yansi=.009):
    """C tarafının ortak durumunu hazırlar; yazilar: dil kodu ya da None (yalnız P)"""
    c,r,u,i=goz(p);pr=np.array([*c,*r,*u,*i,TAN,*p['L'],p['lg'],p['mg'],*p['ruz'],p['puslu'],yansi,1.,p['ust'],-.564,1.75,.80],f32)
    K=kadran(p['dk'],p['sicak'])
    if p['ayduz']>0:K=np.ascontiguousarray(K*(1-p['ayduz'])+np.array([1.05,.93,.74],f32)*p['ayduz'],f32)
    p['_K']=K;lib.ay(fp(K),K.shape[0],*[f(q) for q in AY],f(AYR),f(p['ayg']),*[f(q) for q in p['ayrenk']])
    L=np.ascontiguousarray(np.array(fisek_isik(p),f32).reshape(-1,6));lib.fisek(fp(L),len(L))
    lib.sekil(0,fp(La),La.shape[1],La.shape[0],f(m[0]),f(m[1]+30/72),f(m[1]+.5),f(1.),f(0),f(.10),f(0),f(.085),f(.010),f(KAR),f(0),f(0),f(1),f(0),f(1));lib.kutu(0,f(-.43),f(-.42),f(.43),f(.72));n=1
    if yazilar:
        ad=DIL[yazilar]
        for t,en,cap,tr,yy,oy,kr,al in(('POYRAZ PLAYER',1.16,None,None,-.564,.017,0.,p['b_ad']),(yil,None,.200,.20,1.262,.030,KAR*.34,p['b_yil']),(ad[0],ad[1],None,ad[2],1.478,.014,0.,p['b_dil'])):
            if al<=0:continue
            A,pa,ka,wa,C=yz(t,en,cap,tr);k=1 if t.startswith('POYRAZ') else 2 if t==yil else 3
            lib.sekil(k,fp(A),A.shape[1],A.shape[0],f(pa),f(ka+wa/2),f(ka+C/2),f(1.),f(0),f(yy),f(.75),f(.016),f(0),f(kr),f(oy),f(1.15),f(al),f(-wa/2),f(wa/2));lib.kutu(k,f(-wa/2-.02),f(yy-C/2-.03),f(wa/2+.02),f(yy+C/2+.04));n=max(n,k+1)
        for k,al in((1,p['b_ad']),(2,p['b_yil']),(3,p['b_dil'])):
            if al<=0 and k<n:lib.sekil(k,fp(La),La.shape[1],La.shape[0],f(1),f(0),f(0),f(1),f(0),f(0),f(0),f(.1),f(0),f(0),f(0),f(0),f(0),f(0),f(1))
    lib.adet(n);p['_pr']=pr;return pr
# gürültü giderici (Open Image Denoise, Blender paketinden)
_o=ctypes.CDLL('/usr/local/lib/python3.13/dist-packages/bpy/lib/libOpenImageDenoise.so.2');_v=ctypes.c_void_p
for n_ in('oidnNewDevice','oidnNewFilter'):getattr(_o,n_).restype=_v
_dv=_v(_o.oidnNewDevice(0));_o.oidnCommitDevice(_dv)
def arit(o,hdr=True):
    h,w=o.shape[:2];o=np.ascontiguousarray(o,f32);q=np.zeros_like(o);F_=_v(_o.oidnNewFilter(_dv,b'RT'));z=ctypes.c_size_t
    for ad_,a in((b'color',o),(b'output',q)):_o.oidnSetSharedFilterImage(F_,ad_,fp(a),3,z(w),z(h),z(0),z(0),z(0))
    _o.oidnSetFilterBool(F_,b'hdr',ctypes.c_bool(hdr));_o.oidnSetFilterInt(F_,b'quality',ctypes.c_int(4));_o.oidnCommitFilter(F_);_o.oidnExecuteFilter(F_);e=ctypes.c_char_p();c=_o.oidnGetDeviceError(_dv,ctypes.byref(e))
    if c:print('oidn',c,e.value)
    _o.oidnReleaseFilter(F_);return q
