# balonu parçalara ayırıp patlat: her parça kendi kumaş benzetimiyle savrulur
import sys
from balon import *
from sahne import hiza
def patla(k,N,hiz,kare,seed,rng_up=0.,sub=16,yc=0.):
    d=dict(np.load(f'm_{k}.npz'));x=hiza(d['x'].astype(float),d['rest'],d['w']);F=d['F'];r=np.random.default_rng(seed);c=x[F].mean(1);nf=len(F)//2
    lab=np.zeros(len(F),int)
    for s,(a,b) in enumerate(((0,nf),(nf,len(F)))):
        q=c[a:b];s0=q[r.choice(len(q),N,replace=False)];w=r.uniform(.6,1.5,N);lab[a:b]=s*N+np.argmin(np.linalg.norm(q[:,None]-s0[None],axis=2)/w,1)
    P=[];off=0;X=[];R=[];FF=[];E=[];L=[];B=[];LB=[];W=[];pid=[]
    from balon import kisit
    for l in range(2*N):
        f=F[lab==l]
        if len(f)<6:continue
        u,i=np.unique(f,return_inverse=True);f=i.reshape(-1,3);e,le,b,lb=kisit(d['rest'][u],f)
        X.append(x[u]);R.append(d['rest'][u]);FF.append(f+off);E.append(e+off);L.append(le);B.append(b+off);LB.append(lb);W.append(d['w'][u]);pid.append((off,off+len(u)));off+=len(u)
    b=Balon.__new__(Balon);b.x=np.concatenate(X);b.rest=np.concatenate(R);b.F=np.concatenate(FF);b.E=np.concatenate(E);b.L=np.concatenate(L);b.B=np.concatenate(B);b.LB=np.concatenate(LB);b.w=np.concatenate(W)
    o=r.permutation(len(b.E));b.E,b.L=b.E[o],b.L[o]
    m=b.x.mean(0);b.v=np.zeros_like(b.x)
    for a,z in pid:
        q=b.x[a:z].mean(0)-m;n=q/(np.linalg.norm(q)+1e-6);n[2]*=1.7;h=hiz*r.uniform(.55,1.25);sp=r.normal(0,9,3);b.v[a:z]=n*h+np.r_[r.normal(0,hiz*.18,2),0]+[0,rng_up,0]+np.cross(sp,b.x[a:z]-b.x[a:z].mean(0))
    out=b.kos(np.zeros(kare*2),G=np.full(kare*2,-1500.),sub=sub,ab=2e-3,damp=2.6,drag=.0065)[::1]
    np.savez(f'p_{k}.npz',o=out,F=b.F,pid=np.array(pid));print(k,len(pid),out.shape,np.ptp(out[4],axis=0).round(),np.ptp(out[20],axis=0).round(),np.isfinite(out).all())
patla('7a',14,520,34,4,60);patla('tri',7,420,30,2,40)
