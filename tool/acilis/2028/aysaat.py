# ay yüzeyi + kadran: numaralar ayın üstüne kazınmış gibi
import numpy as np,cv2
from PIL import Image,ImageDraw,ImageFont
from scipy.ndimage import gaussian_filter as gf,zoom
N=1500
def gur(rs,k,n=N):
    a=np.random.default_rng(rs).normal(0,1,(k+3,k+3));a=zoom(a,(n/(k+0.)),order=3)[:n,:n];return a/a.std()
def yuzey():
    y,x=np.mgrid[0:N,0:N];u=(x/(N-1)-.5)*2;v=(y/(N-1)-.5)*2;r=np.hypot(u,v)
    h=sum(gur(i,k)*a for i,(k,a) in enumerate(((3,.6),(6,.45),(12,.25),(25,.16),(50,.10),(110,.07),(240,.05))))
    deniz=1/(1+np.exp(-(gur(40,3)*.8+gur(41,7)*.45+gur(42,16)*.22+.25)*2.6));m=1.06-.60*deniz+.085*h
    rg=np.random.default_rng(8)
    for _ in range(520):
        cx,cy=rg.uniform(-1,1,2);R=.006+.055*rg.power(.35)**6 if rg.random()<.9 else rg.uniform(.03,.075)
        X0,X1=[int(np.clip((c+1)/2*N,0,N)) for c in(cx-2.2*R,cx+2.2*R)];Y0,Y1=[int(np.clip((c+1)/2*N,0,N)) for c in(cy-2.2*R,cy+2.2*R)]
        if X1-X0<3 or Y1-Y0<3:continue
        q=np.hypot(u[Y0:Y1,X0:X1]-cx,v[Y0:Y1,X0:X1]-cy)/R;kn=np.exp(-((q-1)/.16)**2);yn=(u[Y0:Y1,X0:X1]-cx-(v[Y0:Y1,X0:X1]-cy))/R
        m[Y0:Y1,X0:X1]+=(.060*np.exp(-((q-1)/.30)**2)*(.25-yn)-.050*np.exp(-(q/.8)**4)*(1+.5*yn)+.045*np.exp(-(q/1.7)**2))*rg.uniform(.3,1)
    m*=np.clip(1-.42*np.clip(r,0,1)**4,0,1);return np.clip(m,.05,1.35),u,v,r
_y=None
_k=None
def _kaz():
    S=2;im=Image.new('L',(N*S,N*S),0);d=ImageDraw.Draw(im);C=N*S/2;f=ImageFont.truetype(__import__('os').path.dirname(__import__('os').path.abspath(__file__))+'/font/cinzel.ttf',int(N*S*.088));f.set_variation_by_axes([700])
    for i,t in enumerate(('XII','I','II','III','IIII','V','VI','VII','VIII','IX','X','XI')):
        a=np.radians(30*i);b=f.getbbox(t);w,h=b[2]-b[0]+40,b[3]-b[1]+40;q=Image.new('L',(w,h),0);ImageDraw.Draw(q).text((20-b[0],20-b[1]),t,font=f,fill=255);ang=-30*i if i not in(4,5,6,7,8) else -30*i+180;q=q.rotate(ang,expand=True,resample=Image.BICUBIC)
        x,y=C+np.sin(a)*C*.775,C-np.cos(a)*C*.775;im.paste(255,(int(x-q.width/2),int(y-q.height/2)),q)
    for i in range(60):
        a=np.radians(6*i);R=C*.945;k=C*(.011 if i%5 else .019);x,y=C+np.sin(a)*R,C-np.cos(a)*R;d.ellipse((x-k,y-k,x+k,y+k),fill=255)
    kaz=np.asarray(im.resize((N,N),Image.LANCZOS),np.float32)/255
    k2=gf(kaz,1.2);return kaz,np.roll(k2,(2,2),(0,1))-np.roll(k2,(-2,-2),(0,1))
def kadran(dk=59.,sicak=0.,parlak=1.):
    """dk: gece yarısına göre dakika (60 = 00.00)"""
    global _y,_k
    if _y is None:_y=yuzey();_k=_kaz()
    m,u,v,r=_y;S=2;C=N*S/2;kaz,kab=_k
    h=Image.new('L',(N*S,N*S),0);d=ImageDraw.Draw(h)
    def ibre(a,L,w,gk):
        a=np.radians(a);s,c=np.sin(a),np.cos(a);p=lambda t,o:(C+(s*t+c*o)*C,C-(c*t-s*o)*C);d.polygon([p(-gk,-w*.5),p(L*.30,-w),p(L,0),p(L*.30,w),p(-gk,w*.5)],fill=255)
    ibre(360*(11+dk/60)/12,.46,.040,.10);ibre(6*dk,.70,.027,.13);k=C*.052;d.ellipse((C-k,C-k,C+k,C+k),fill=255);ib=np.asarray(h.resize((N,N),Image.LANCZOS),np.float32)/255
    gl=gf(ib,N*.006);gl=np.roll(gl,(int(N*.004),int(N*.003)),(0,1));
    o=np.repeat(m[...,None],3,2)*np.array([1.,.985,.95]);alt=np.array([1.,.55,.16])
    o=o*(1-.86*kaz[...,None])+kaz[...,None]*alt*(.05+1.6*sicak);o+=np.clip(kab,-1,1)[...,None]*.16
    o*=1-.45*gl[...,None];o=o*(1-ib[...,None])+ib[...,None]*(np.array([.030,.028,.034])*(1-sicak)+alt*1.5*sicak)
    return np.ascontiguousarray(o.astype(np.float32))
if __name__=='__main__':cv2.imwrite('/tmp/ay.png',np.clip(np.concatenate([kadran(58.),kadran(60.,1.)],1)[::2,::2,::-1]*200,0,255))
