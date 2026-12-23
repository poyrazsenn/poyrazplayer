import numpy as np,ctypes
from fontTools.ttLib import TTFont
from fontTools.pens.recordingPen import DecomposingRecordingPen
from shapely.geometry import Polygon,Point,box
from shapely.ops import unary_union
from shapely import affinity,contains_xy
from scipy.spatial import Delaunay,cKDTree
lib=ctypes.CDLL('/home/claude/b28/sim.so')
FN='/home/claude/b28/font/fredoka-b.ttf'
ft=TTFont(FN);gs=ft.getGlyphSet();cm=ft.getBestCmap();from fontTools.pens.boundsPen import BoundsPen
_b=BoundsPen(gs);gs['P'].draw(_b);CAP=_b.bounds[3];U=72/CAP
def cubic(p0,p1,p2,p3,n=14):
    t=np.linspace(0,1,n+1)[1:,None];return (1-t)**3*p0+3*(1-t)**2*t*p1+3*(1-t)*t*t*p2+t**3*p3
def glyph(c):
    pen=DecomposingRecordingPen(gs);gs[cm[ord(c)]].draw(pen);rings=[];cur=None
    for op,a in pen.value:
        a=[np.array(p,float) for p in a if p is not None]
        if op=='moveTo':cur=[a[0]]
        elif op=='lineTo':cur.append(a[0])
        elif op=='qCurveTo':
            pts=a[:-1];end=a[-1]
            for i,q in enumerate(pts):
                e=end if i==len(pts)-1 else (q+pts[i+1])/2;p0=cur[-1];t=np.linspace(0,1,9)[1:,None];cur.extend((1-t)**2*p0+2*(1-t)*t*q+t*t*e)
        elif op=='curveTo':cur.extend(cubic(cur[-1],*a))
        elif op in('closePath','endPath'):rings.append(np.array(cur)*U)
    ar=lambda r:.5*np.sum(r[:,0]*np.roll(r[:,1],-1)-np.roll(r[:,0],-1)*r[:,1]);A=[ar(r) for r in rings];sg=np.sign(A[int(np.argmax(np.abs(A)))])
    sh=unary_union([Polygon(r).buffer(0) for r,a_ in zip(rings,A) if np.sign(a_)==sg])
    for r,a_ in zip(rings,A):
        if np.sign(a_)!=sg:sh=sh.difference(Polygon(r).buffer(0))
    return sh,gs[cm[ord(c)]].width*U
def logoP():
    s=unary_union([box(22,14,40,86),box(30,14,56,66),Point(56,40).buffer(26,64)])
    hole=Polygon([(43.2,25.2),(43.2,54.8),(71.6,40)]);s=affinity.scale(s,1,-1,origin=(0,86));tri=affinity.scale(hole,1,-1,origin=(0,86))
    f=lambda g:affinity.translate(g,-22,-86)
    return f(s),f(tri)
def yumusat(s,r):return s.buffer(-r).buffer(2*r).buffer(-r)
def ornekle(ring,h):
    L=ring.length;n=max(8,int(round(L/h)));return np.array([ring.interpolate(i*L/n).coords[0] for i in range(n)])
def ag(sh,h,fl,seed=0):
    """ön+arka yaprak, dikişte birleşik, dışında ince kaynak payı"""
    inn=sh.buffer(-fl);inn=max(inn.geoms,key=lambda g:g.area) if inn.geom_type!='Polygon' else inn
    rings=[inn.exterior,*inn.interiors];bp=np.concatenate([ornekle(r,h) for r in rings]);nb=len(bp)
    x0,y0,x1,y1=inn.bounds;gx,gy=np.meshgrid(np.arange(x0,x1,h),np.arange(y0,y1,h*.866));gx=gx+(np.arange(gx.shape[0])%2)[:,None]*h/2
    g=np.stack([gx.ravel(),gy.ravel()],1);g+=np.random.default_rng(seed).uniform(-.12,.12,g.shape)*h
    core=inn.buffer(-h*.55);g=g[contains_xy(core,g[:,0],g[:,1])]
    p=np.concatenate([bp,g]);tr=Delaunay(p).simplices;c=p[tr].mean(1);tr=tr[contains_xy(inn,c[:,0],c[:,1])]
    a=p[tr];d1=a[:,1]-a[:,0];d2=a[:,2]-a[:,0];cr=d1[:,0]*d2[:,1]-d1[:,1]*d2[:,0];tr[cr<0]=tr[cr<0][:,::-1];tr=tr[np.abs(cr)>1e-4*h*h]
    n=len(p);m=np.arange(n);m[nb:]=np.arange(n,2*n-nb) # arka: dikiş ortak
    # kaynak payı şeridi
    V=[p,p[nb:]];F=[tr,m[tr][:,::-1]];tot=2*n-nb;k=0;flg=[]
    for r in rings:
        q=ornekle(r,h);cnt=len(q);idx=np.arange(k,k+cnt);k+=cnt
        nx=np.roll(q,-1,0)-np.roll(q,1,0);nr=np.stack([nx[:,1],-nx[:,0]],1);nr/=np.linalg.norm(nr,axis=1)[:,None]+1e-9
        t=q+nr*.05
        if contains_xy(inn,t[:,0],t[:,1]).mean()>.5:nr=-nr
        o=q+nr*fl;oi=np.arange(tot,tot+cnt);tot+=cnt;V.append(o);j=np.roll(np.arange(cnt),-1)
        flg+=[np.stack([idx,idx[j],oi],1),np.stack([idx[j],oi[j],oi],1)]
    P=np.concatenate(V);F2=np.concatenate(flg);return P,np.concatenate(F),F2,n,nb
def kisit(P3,F):
    e=np.concatenate([F[:,[0,1]],F[:,[1,2]],F[:,[2,0]]]);opp=np.concatenate([F[:,2],F[:,0],F[:,1]]);s=np.sort(e,1);key=s[:,0].astype(np.int64)*10**7+s[:,1]
    o=np.argsort(key,kind='stable');k=key[o];u=np.r_[True,k[1:]!=k[:-1]];E=s[o][u]
    st=np.flatnonzero(u);ct=np.diff(np.r_[st,len(k)]);B=[]
    d=st[ct==2];B=np.stack([opp[o][d],opp[o][d+1]],1)
    L=lambda A:np.linalg.norm(P3[A[:,0]]-P3[A[:,1]],axis=1)
    return E,L(E),B,L(B)
class Balon:
    def __init__(s,sh,h=1.0,fl=.9,seed=0):
        s.P,s.F,s.FF,s.n,s.nb=ag(sh,h,fl,seed);s.h=h;r=np.random.default_rng(seed);nv=len(s.P)
        z=np.zeros(nv);z[s.nb:s.n]=.05*h;z[s.n:2*s.n-s.nb]=-.05*h
        s.rest=np.c_[s.P,np.zeros(nv)];s.x=np.c_[s.P,z+r.normal(0,.01*h,nv)];s.v=np.zeros_like(s.x)
        A=np.zeros(nv);FA=np.concatenate([s.F,s.FF]);a=s.rest[FA];ar=np.abs(np.cross(a[:,1]-a[:,0],a[:,2]-a[:,0])[:,2])/2
        for j in range(3):np.add.at(A,FA[:,j],ar/3)
        s.w=1/np.maximum(A,.05*h*h);s.all=FA
        # ön ve arkanın bükülme kısıtları ayrı: dikişi bükülmeye karşı sertleştirme
        E,L,_,_=kisit(s.rest,FA);nf=len(s.F)//2;b=[kisit(s.rest,q)[2:] for q in(s.F[:nf],s.F[nf:],s.FF)]
        B=np.concatenate([q[0] for q in b]);LB=np.concatenate([q[1] for q in b]);o=r.permutation(len(E));s.E,s.L=E[o],L[o];o=r.permutation(len(B));s.B,s.LB=B[o],LB[o]
    def kos(s,P,G=None,sub=24,dt=1/60,at=1e-7,ac=2e-6,ab=3e-4,damp=3.,drag=0.,kz=0.):
        P=np.asarray(P,float);G=np.zeros(len(P)) if G is None else np.asarray(G,float);nv=len(s.x);out=np.zeros((len(P),nv,3),np.float32)
        c=lambda a,t:np.ascontiguousarray(a,t).ctypes.data_as(ctypes.c_void_p)
        T_,E_,B_=[np.ascontiguousarray(q,np.int32) for q in(s.F,s.E,s.B)];x=np.ascontiguousarray(s.x);v=np.ascontiguousarray(s.v);D=ctypes.c_double
        lib.sim(nv,c(x,float),c(v,float),c(s.w,float),len(T_),c(T_,np.int32),len(E_),c(E_,np.int32),c(s.L,float),len(B_),c(B_,np.int32),c(s.LB,float),len(P),c(P,float),c(G,float),sub,D(dt),D(at),D(ac),D(ab),D(damp),D(drag),D(kz),c(out,np.float32))
        s.x,s.v=x,v;return out
