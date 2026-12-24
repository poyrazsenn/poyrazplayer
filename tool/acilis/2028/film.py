import sys,os
from kare import *
AL,KI,GO,YE=(1.,.60,.18),(1.,.16,.16),(.35,.75,1.),(.30,1.,.55)
FPS=30;SUR=5.0;NK=int(SUR*FPS);G0=1.50;D0=4.02;ev=cv2.imread('/home/claude/acilis/home.jpg')[...,::-1]
yu=lambda x:float((lambda q:q*q*(3-2*q))(np.clip(x,0,1)));y5=lambda x:float((lambda q:q**3*(q*(q*6-15)+10))(np.clip(x,0,1)))
FS=((G0+.10,-2.15,.85,-6.5,1.45,AL,1),(G0+.48,2.15,1.55,-7,1.6,KI,2),(G0+.86,-1.95,2.75,-8,1.15,GO,3),(G0+1.22,1.80,.60,-5.8,1.0,YE,4),(G0+1.55,2.35,3.0,-9,1.3,AL,5),(G0+1.86,-2.45,1.35,-7.5,1.45,KI,6),(G0+2.2,1.95,1.75,-7,1.35,GO,7),(G0+2.5,-2.1,2.9,-8.5,1.2,AL,8))
DELIK=np.array([[43.2,25.2],[43.2,54.8],[71.6,40.]]);DELIK=np.stack([(DELIK[:,0]-52)/72,.10+(50-DELIK[:,1])/72,np.full(3,.085)],1);HM=DELIK.mean(0)
def an(t):
    z={};m=t-G0
    # saat: her tikte bir dakika
    dk=56.
    for k in range(4):
        q=t-(G0-1.17+.39*k)
        if q>0:dk+=1-np.exp(-q*38)*np.cos(q*60)
    z['dk']=float(dk) if m<.5 else 60.;z['sicak']=yu(m/.45);w=yu(m/.9);z['ayrenk']=tuple(np.array([.62,.80,1.])*(1-w)+np.array([.72,.82,.96])*w)
    # ışık
    z['lg']=0. if m<0 else 3.4*yu(m/.16)*(1+1.5*np.exp(-m*3.4))+5.*yu((t-D0+.25)/.7);z['mg']=1.9-.55*w;z['puslu']=.075-.025*w;z['L']=(-.05,.17+.03*w,-.55-.07*w)
    # kamera: tek, ağır geri çekiliş
    e=y5((t+.35)/3.75);c=np.array([-.46,.02,3.55])*(1-e)+np.array([0,.12,4.75])*e;h=np.array([.02,.30,0])*(1-e)+np.array([0,.32,0])*e
    c[2]-=.10*yu((t-3.0)/1.4);u=np.clip((t-D0)/.86,0,1);d=u*u*(2.2-1.2*u)
    if d>0:
        zz=HM[2]+(c[2]-HM[2])*np.exp(np.log(.24/(c[2]-HM[2]))*d);k=1-yu(1.5*d);o=(HM[:2]-(c[:2]+(h[:2]-c[:2])*(c[2]-HM[2])/c[2]))/(c[2]-HM[2])*k  # deliğin ekrandaki kayması
        yon=(h-c)/np.linalg.norm(h-c);y2=np.array([0,yon[1]*k,-1.]);y2/=np.linalg.norm(y2);dz=zz-HM[2];mer=HM[:2]-o*dz;c=np.array([mer[0]-y2[0]/-y2[2]*dz,mer[1]-y2[1]/-y2[2]*dz,zz]);h=c+y2
    z['cam']=tuple(c);z['hed']=tuple(h);z['ruz']=(-.075+.016*t,0.,.004*t);z['ust']=-.42+.20*(1-yu((t+.1)/1.7))
    z['fis']=[(x,y,zz_,t-t0,R,cc,sd) for t0,x,y,zz_,R,cc,sd in FS if -.42<t-t0<1.62]
    z['b_dil']=y5((t-(G0+.55))/.85);z['b_yil']=y5((t-(G0+.80))/.95);z['b_ad']=y5((t-(G0+1.15))/.95);z['t']=t+3.;z['karisik']=tuple(np.array([.12,.08,.03])*w)
    return z
def kare(f,w,h,adim):
    t=f/FPS;z=an(t);o=ciz(w,h,z,adim,seed=f);u=(t-D0)/.86;o=o*yu((t+.05)/.42)
    im=isle(o,1.+.35*np.exp(-max(t-G0,0)*5)*(t>=G0)+.6*yu((u-.35)/.5),.006,f).astype(np.float32)
    # üçgenin içinde ana sayfa
    q=yu((u-.45)/.25)
    if q>0:
        x,y,zz=izdus({**Z0,**z},DELIK,w*2,h*2);m=np.zeros((h*2,w*2),np.float32)
        if (zz>.02).all():cv2.fillPoly(m,[np.stack([np.clip(x,-9e4,9e4),np.clip(y,-9e4,9e4)],1).astype(np.int32)],1.)
        else:m[:]=1
        m=cv2.GaussianBlur(cv2.resize(m,(w,h),interpolation=cv2.INTER_AREA),(0,0),w/720*1.6);b=1-(1-np.clip(u,0,1))**2.5;s=.80+.20*b;W,H=round(w/s),round(h/s) if 0 else 0
        g=cv2.resize(ev,(w,h),interpolation=cv2.INTER_AREA).astype(np.float32);k=1/(s) ;M=cv2.getRotationMatrix2D((w/2,h/2),0,k);g=cv2.warpAffine(g,M,(w,h),flags=cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE)
        g=g+(1-q)*np.array([255,205,140])*.9;a=(m*q)[...,None];im=im*(1-a)+np.minimum(g,255)*a
    if u>=1.0:
        g=cv2.resize(ev,(w,h),interpolation=cv2.INTER_AREA).astype(np.float32);im=g
    return np.clip(im,0,255).astype(np.uint8)
if __name__=='__main__':
    w,h,ad,dz=int(sys.argv[1]),int(sys.argv[2]),int(sys.argv[3]),sys.argv[4];os.makedirs(dz,exist_ok=True)
    for f in eval(sys.argv[5]):
        y=f'{dz}/{f:04d}.jpg'
        if os.path.exists(y):continue
        t=time.time();cv2.imwrite(y+'.tmp.jpg',kare(f,w,h,ad)[...,::-1],[1,97]);os.replace(y+'.tmp.jpg',y);print('kare',f,round(time.time()-t,1),flush=True)
