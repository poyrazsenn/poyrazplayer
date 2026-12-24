import sys,os
from kare import *
AL,KI,GO,YE=(1.,.60,.18),(1.,.16,.16),(.35,.75,1.),(.30,1.,.55)
FPS=30;SUR=5.2;NK=int(SUR*FPS);G0=1.50;D0=3.55;GEC=4.40;ev=cv2.imread('/home/claude/acilis/home.jpg')[...,::-1]
yu=lambda x:float((lambda q:q*q*(3-2*q))(np.clip(x,0,1)));y5=lambda x:float((lambda q:q**3*(q*(q*6-15)+10))(np.clip(x,0,1)))
FS=((G0+.10,-2.15,.85,-6.5,1.45,AL,1),(G0+.48,2.15,1.55,-7,1.6,KI,2),(G0+.86,-1.95,2.75,-8,1.15,GO,3),(G0+1.22,1.80,.60,-5.8,1.0,YE,4),(G0+1.55,2.35,3.0,-9,1.3,AL,5),(G0+1.86,-2.45,1.35,-7.5,1.45,KI,6),(G0+2.2,1.95,1.75,-7,1.35,GO,7),(G0+2.5,-2.1,2.9,-8.5,1.2,AL,8))
DELIK=np.array([[43.2,25.2],[43.2,54.8],[71.6,40.]]);DELIK=np.stack([(DELIK[:,0]-52)/72,.10+(50-DELIK[:,1])/72,np.full(3,.085)],1);HM=DELIK.mean(0)
def _dalis():
    n=2000;dt=2.2/n;d=4.57;o=[]
    for i in range(n):
        t=i*dt;o.append(d);d-=dt*yu(t/.75)*(3.55*max(d,0)+.62)
    return np.arange(n)*dt,np.array(o)
_dt,_dm=_dalis()
def an(t):
    z={};m=t-G0
    # saat: her tikte bir dakika
    dk=56.
    for k in range(4):
        q=t-(G0-1.17+.39*k)
        if q>0:dk+=1-np.exp(-q*38)*np.cos(q*60)
    z['dk']=float(dk) if m<.5 else 60.;z['sicak']=yu(m/.45);w=yu(m/.9);z['ayrenk']=tuple(np.array([.62,.80,1.])*(1-w)+np.array([.72,.82,.96])*w)
    # ışık
    z['lg']=0. if m<0 else 3.4*yu(m/.26)*(1+1.2*np.exp(-max(m-.12,0)*3.0))+2.6*yu((t-D0+.1)/.7);z['mg']=1.9-.55*w;z['puslu']=.075-.025*w;z['L']=(-.05,.17+.03*w,-.55-.07*w)
    # kamera: tek, ağır geri çekiliş
    e=y5((t+.35)/3.75);c=np.array([-.46,.02,3.55])*(1-e)+np.array([0,.12,4.75])*e;h=np.array([.02,.30,0])*(1-e)+np.array([0,.32,0])*e
    c[2]-=.10*yu((t-3.0)/1.4);td=t-D0
    if td>0:
        ref=c[2]-HM[2];d0=float(np.interp(td,_dt,_dm))/_dm[0]*ref;zz=HM[2]+d0;pr=1-d0/ref;k=(1-yu(pr*1.12))
        o=(HM[:2]-(c[:2]+(h[:2]-c[:2])*(c[2]-HM[2])/c[2]))/(c[2]-HM[2])*k;yon=(h-c)/np.linalg.norm(h-c);y2=np.array([0,yon[1]*k,-1.]);y2/=np.linalg.norm(y2);mer=HM[:2]-o*max(d0,0);c=np.array([mer[0]-y2[0]/-y2[2]*max(d0,0),mer[1]-y2[1]/-y2[2]*max(d0,0),zz]);h=c+y2
        q=yu((.55-d0)/.6);z['lg']=z['lg']*(1-.74*q);z['mg']*=1-.35*q;z['ayduz']=yu((.95-d0)/.75);z['ayrenk']=tuple(np.array(z['ayrenk'])*(1-q)+np.array([1.,.80,.56])*q);z['ayg']=.95+.25*q
        z['L']=tuple(np.array(z['L'])+np.array([0,.02,-1.5])*q)   # ışık önümüzde kalsın
    z['d']=float(np.interp(max(td,0),_dt,_dm)) if td>0 else 9.
    z['cam']=tuple(c);z['hed']=tuple(h);z['ruz']=(-.075+.016*t,0.,.004*t);z['ust']=-.42+.20*(1-yu((t+.1)/1.7))
    z['fis']=[(x,y,zz_,t-t0,R,cc,sd) for t0,x,y,zz_,R,cc,sd in FS if -.42<t-t0<1.62]
    z['b_dil']=y5((t-(G0+.55))/.85);z['b_yil']=y5((t-(G0+.80))/.95);z['b_ad']=y5((t-(G0+.72))/.90);z['t']=t+3.;z['karisik']=tuple(np.array([.12,.08,.03])*w)
    return z
def sis(w,h,t):
    """ortadan dağılan bulut perdesi: 1 = kapalı"""
    y,x=np.mgrid[0:h,0:w].astype(np.float32);u=(x/w-.5);v=(y/h-.5)*h/w;r=np.hypot(u,v*.62)
    n=np.zeros((h,w),np.float32);g=rn(77);m=1-.22*t
    for k,a in((3,.62),(6,.30),(12,.10)):
        q=g.normal(0,1,(k*3+4,k*2+4)).astype(np.float32);q=cv2.resize(q,(int(w*1.6),int(h*1.6)),interpolation=cv2.INTER_CUBIC);ox=int((q.shape[1]-w*m)/2+w*.06*t*(1 if k%4 else -1));oy=int((q.shape[0]-h*m)/2-h*.03*t);n+=a*cv2.resize(q[oy:oy+int(h*m),ox:ox+int(w*m)],(w,h),interpolation=cv2.INTER_LINEAR)
    return r,n
def kare(f,w,h,adim):
    t=f/FPS;z=an(t);d=z.pop('d');u=np.clip((t-GEC)/.72,0,1);im=None
    if u<1:
        o=ciz(w,h,{**z,'yag':z.get('yag',1.)*(1 if d>.8 else 0)},adim,seed=f)*yu((t+.05)/.42);mm=t-G0
        poz=1.+.35*yu(mm/.12)*np.exp(-max(mm-.10,0)*4.5)
        # ışığa girerken altın parıltı
        q=yu((.75-d)/.9);o=o*poz;o=o*(1+.12*q)+q*np.array([1.,.70,.36],np.float32)*(.10+.12*q)
        # yakınlaşırken ışınsal hareket bulanıklığı
        hiz=0. if t<D0 else abs(np.interp(t-D0+.016,_dt,_dm)-np.interp(max(t-D0-.016,0),_dt,_dm))/max(d,.28)
        if hiz>.012:
            x,y,_=izdus({**Z0,**z},HM[None],w,h) if d>.05 else ([w/2],[h/2],0);cx,cy=(float(np.clip(x[0],0,w)),float(np.clip(y[0],0,h)));o=np.ascontiguousarray(o,np.float32);s0=np.zeros_like(o);N=14
            for k in range(N):s0+=cv2.warpAffine(o,cv2.getRotationMatrix2D((cx,cy),0,1+min(hiz,.30)*(k/(N-1)-.5)*.8),(w,h),flags=cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE)
            o=s0/N
        im=isle(o,1.,.006*(1-u),f).astype(np.float32)
    if u<=0:return np.clip(im,0,255).astype(np.uint8)
    # ışık ve sis yumuşakça dağılır, arkasından ana sayfa gelir (karışım doğrusal ışıkta: parlak sis en son incelir)
    e=1-(1-np.clip((t-GEC-.06)/.84,0,1))**3;k=1.13-.13*e;g=cv2.resize(ev,(w,h),interpolation=cv2.INTER_AREA).astype(np.float32);g=cv2.warpAffine(g,cv2.getRotationMatrix2D((w/2,h/2),0,k),(w,h),flags=cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE)
    bl=(1-e)**2*w*.022
    if bl>.6:g=cv2.GaussianBlur(g,(0,0),bl)
    if u<1:
        r_,n=sis(w,h,float(u));zo=1+.55*u*u;fg=cv2.warpAffine(np.minimum(im,255).astype(np.float32),cv2.getRotationMatrix2D((w/2,h*.47),0,zo),(w,h),flags=cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE)
        s_=u*2.35-.62;a=np.clip((s_-(r_*.95+n*.10))/1.0,0,1);a=(a*a*(3-2*a))[...,None];L=lambda q:(q/255.)**2.2
        x=L(g)*(a**.85)+L(fg)*(1-a)*(1+.35*u);x=x+np.array([1.,.66,.32],np.float32)*(.16*(1-u)**2*a)
        im=np.clip(x,0,1)**(1/2.2)*255
    else:im=g
    return np.clip(im,0,255).astype(np.uint8)
if __name__=='__main__':
    w,h,ad,dz=int(sys.argv[1]),int(sys.argv[2]),int(sys.argv[3]),sys.argv[4];os.makedirs(dz,exist_ok=True)
    for f in eval(sys.argv[5]):
        y=f'{dz}/{f:04d}.jpg'
        if os.path.exists(y):continue
        t=time.time();cv2.imwrite(y+'.tmp.jpg',kare(f,w,h,ad)[...,::-1],[1,97]);os.replace(y+'.tmp.jpg',y);print('kare',f,round(time.time()-t,1),flush=True)
