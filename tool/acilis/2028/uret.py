import sys,time
from balon import *
from multiprocessing import Pool
def kal(s,ex,ic):
    dis=Polygon(s.exterior).buffer(ex,64)
    for h in s.interiors:dis=dis.difference(Polygon(h).buffer(-ic,64))
    return yumusat(dis,1.2)
def tombul(t):
    # kenarları dışa bombeli üçgen: şişince kenarları düzleşir
    v=np.array(t.exterior.coords)[:3];c=np.array(t.centroid.coords[0]);v=c+(v-c)*1.16;P=[]
    for i in range(3):
        a,b=v[i],v[(i+1)%3];m=(a+b)/2;n=m-c;n/=np.linalg.norm(n);L=np.linalg.norm(b-a)
        for u in np.linspace(0,1,24,endpoint=False):P.append(a+(b-a)*u+n*L*.19*4*u*(1-u))
    return Polygon(P).buffer(-4.5).buffer(4.5)
def sekil(k):
    if k=='Pl':s,t=logoP();return kal(yumusat(s,8.2).difference(t.buffer(-3.6).buffer(6.4)),2.2,.2)
    if k=='tri':return tombul(logoP()[1])
    s,_=glyph(k[0]);return kal(s,2.6 if k[0].isdigit() else {'e':.7}.get(k[0],2.4),.2 if k[0]=='e' else .8)
AD=['2a','0a','2b','7a','8a','Pl','tri','oa','ya','ra','aa','za','Pa','la','ab','yb','ea','rb']
def yap(i):
    k=AD[i];sh=sekil(k);big=k[0].isdigit();h={'tri':.55}.get(k,.85 if big else 1.0)
    b=Balon(sh,h,.9 if k!='tri' else .5,seed=i+3);p=1000 if k!='tri' else 2600
    o=b.kos(np.r_[np.linspace(0,p*1.25,16)**1.0,np.linspace(p*1.25,p,10),np.full(24,p)],damp=3.5)
    s=b.kos(np.full(90,p),damp=9.)
    np.savez(f'm_{k}.npz',x=s[-1],sis=o,F=b.F,FF=b.FF,rest=b.rest,E=b.E,L=b.L,B=b.B,LB=b.LB,w=b.w,h=h);return k,len(b.x),s[-1][:,2].max(),np.abs(s[-1]-s[-2]).max()
if __name__=='__main__':
    t=time.time()
    with Pool(2) as p:
        for r in p.imap_unordered(yap,[AD.index(k) for k in sys.argv[1:]] or range(len(AD))):print(r)
    print(time.time()-t)
