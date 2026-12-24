# 1. geçiş: bulut ve pus katmanları, 60 kare/sn, gürültüsüyle birlikte diske yazılır
import sys,time
from sahne import *
FPS=60;NK=int(round(SUR*FPS));NH=308   # 308. kareden sonra yalnız uygulama görünür
lib.incelik(f(3.),f(.10),f(6.))
def boy(n):return (540,1169) if n>=278 else (720,1558)
def hacim(n,adim=82,b=None):
    p=an(n/FPS);w,h=b or boy(n);pr=kur(p);o=np.zeros((h,w,4),f32);on=np.zeros((h,w,12),f32);lib.hacim(fp(pr),w,h,fp(o),fp(on),n*7+1,adim)
    k=(w//4,h//4);return o,np.concatenate([cv2.resize(cv2.GaussianBlur(np.ascontiguousarray(on[...,i:i+4]),(0,0),1.8),k,interpolation=cv2.INTER_AREA) for i in(0,4,8)],2)
if __name__=='__main__':
    dz=sys.argv[1];os.makedirs(dz,exist_ok=True)
    for n in eval(sys.argv[2]):
        y=f'{dz}/{n:04d}.npz'
        if os.path.exists(y):continue
        t=time.time();c,on=hacim(n);np.savez(y+'.tmp.npz',c=np.minimum(c,6e4).astype(np.float16),on=np.minimum(on,6e4).astype(np.float16));os.replace(y+'.tmp.npz',y);print('hacim',n,round(time.time()-t,1),flush=True)
