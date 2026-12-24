# uygulamadaki geçişin (shaders/acilis_sis.frag) aynısı: göz kontrolü için
from son import *
def frac(x):return x-np.floor(x)
def hh(x,y):
    x=frac(x*.1031);y=frac(y*.1030);d=x*(y+33.33)+y*(x+33.33);x=x+d;y=y+d;return frac((x+y)*x)
def nn(x,y):
    i,j=np.floor(x),np.floor(y);a,b=x-i,y-j;a=a*a*(3-2*a);b=b*b*(3-2*b);A=hh(i,j)*(1-a)+hh(i+1,j)*a;B=hh(i,j+1)*(1-a)+hh(i+1,j+1)*a;return A*(1-b)+B*b-.5
def maske(w,h,t):
    y,x=np.mgrid[0:h,0:w].astype(np.float64);x=(x+.5)/w-.5;y=((y+.5)/h-.5)*h/w;r=np.hypot(x,y*.62);k=1-.22*t;qx=x*k+17.3;qy=y*k+41.7-.05*t
    m_=nn(qx*2.6,qy*2.6)*1.1+nn(qx*5.3+7.1,qy*5.3+7.1)*.5+nn(qx*11+3.7,qy*11+3.7)*.18;a=np.clip(t*2.75-.62-r*.95-m_*.22,0,1);a=a*a*(3-2*a);return np.power(1-a,.4545),.30*a*(1-t)
def uyg(im,t,dil='tr',w=W,h=H):
    v=float(np.clip((t-GEC)/(5.2-.11-GEC),0,1));e=1-(1-v)**3;s=1.08-.08*e;g=cv2.resize(EV[dil],(w,h),interpolation=cv2.INTER_AREA);g=cv2.warpAffine(g,cv2.getRotationMatrix2D((w/2,h/2),0,s),(w,h),flags=cv2.INTER_LINEAR)
    if v<=0:return im
    al,gl_=maske(w,h,v);return np.clip(im*al[...,None]+g*(1-al[...,None])+gl_[...,None]*np.array([1.,.66,.32])*255*(v<1),0,255)
if __name__=='__main__':
    w,h=390,844;A=[];B=[]
    for t in(4.42,4.55,4.65,4.75,4.85,4.95,5.05):
        n=min(int(t*60),307);im=cv2.imread(D+f'kare/tr/{n:04d}.jpg')
        if im is None:print('yok',n);continue
        im=im[...,::-1].astype(f32);d=cv2.resize(acilis(im,n),(w,h),interpolation=cv2.INTER_AREA);A.append(d);B.append(uyg(cv2.resize(im,(w,h),interpolation=cv2.INTER_AREA),t,w=w,h=h))
    cv2.imwrite('/tmp/gecis.jpg',np.concatenate([np.concatenate(A,1),np.concatenate(B,1)],0)[...,::-1],[1,90])
