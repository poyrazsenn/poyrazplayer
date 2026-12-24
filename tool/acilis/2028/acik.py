# P'nin üçgen açıklığı (kar dahil) → arka düzlemde sabit çokgen (acik.npy); uygulamaya açılan pencere bu şekildedir
from hacim import *
W,H=1080,2338
ZA=-.085
def geri(p,X,Y,w,h,z0=ZA):
    c,r,u,i=goz(p);a=(X/w*2-1)*TAN*w/h;b=(1-Y/h*2)*TAN;d=i[None]+a[:,None]*r[None]+b[:,None]*u[None];t=(z0-c[2])/d[:,2];return c[None]+d*t[:,None]
def aciklik(n,w=W,h=H):
    p=an(n/FPS);pr=kur(p,None);kt=np.zeros((h,w,12),f32);lib.kati(fp(pr),w,h,fp(kt));K=(kt[...,3]+kt[...,7]+kt[...,11]);b=(K<.5).astype(np.uint8);x,y,_=izdus(p,TC[None],w,h);nl,L=cv2.connectedComponents(b,connectivity=4);k=(L==L[int(y[0]),int(x[0])]).astype(np.uint8);c=max(cv2.findContours(k,cv2.RETR_EXTERNAL,cv2.CHAIN_APPROX_NONE)[0],key=cv2.contourArea)[:,0].astype(float)+.5
    return geri(p,c[:,0],c[:,1],w,h)[:,:2],k
if __name__=='__main__':
    from shapely.geometry import Polygon
    A=[]
    for n in(200,250,262,268):
        c,k=aciklik(n);P=Polygon(c).buffer(0);A.append(P);print(n,'dalış',round(dal(n/FPS),2),'alan',round(P.area,5),'sınır',[round(v,3) for v in P.bounds])
    Q=A[0]
    for a in A[1:3]:Q=Q.intersection(a)
    print('ortak',round(Q.area,5));Q=Q.buffer(-.0075).buffer(-.006).buffer(.006);Q=max(getattr(Q,'geoms',[Q]),key=lambda g:g.area)
    # köşeleri koru: sadeleştir
    c3=np.array(Q.simplify(.0009).exterior.coords)[:-1];print('köşe',len(c3),'alan',Q.area);np.save(D+'acik.npy',c3)
