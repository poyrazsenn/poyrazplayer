# koreografi: her balon için kare başına konum/dönüş/ölçek (pt), 30 kare/sn
import numpy as np
from sahne import son_yer,rot
FPS=30;SUR=4.4;NK=int(FPS*SUR);T7=1.02;T3=3.42;D0=1.96
HZ=240
def yumus(x):x=np.clip(x,0,1);return x*x*(3-2*x)
IZ={'2a':(-90,130),'0a':(92,126),'2b':(-91,-126),'7a':(90,-124),'8a':(91,-124)}
SB=3.35
Y=son_yer()
AD=['2a','0a','2b','7a','8a','Pl','oa','ya','ra','aa','za','Pa','la','ab','yb','ea','rb']
def hareket():
    rg=np.random.default_rng(5);out={}
    dt=1/HZ;n=int(SUR*HZ)+HZ//FPS*2
    S={}
    for i,k in enumerate(AD):
        dg=k[0].isdigit();ph=rg.uniform(0,6.28,3)
        if dg:bas=.10+[0,.07,.05,.12,0][i] if k!='8a' else T7+.03
        else:
            j=i-5;bas=D0+.10+.045*(j%6)+(.13 if j>=6 else 0)
        S[k]=dict(dg=dg,bas=bas,ph=ph,sw=rg.uniform(.8,1.2))
        px,py=(IZ[k] if dg else Y[k][0][:2]);S[k]['x']=np.array([px*(1. if dg else 1.05)+rg.uniform(-14,14),(-640.-rg.uniform(0,60)) if k!='8a' else py,(30. if dg else 26.)]);S[k]['v']=np.zeros(3);S[k]['a']=np.array([rg.uniform(-14,14),rg.uniform(-22,22),rg.uniform(-26,26)]) if k!='8a' else np.array([0,0,-10.]);S[k]['w']=np.zeros(3);S[k]['s']=SB if dg else Y[k][1];S[k]['vs']=0.
        out[k]=[]
    for q in range(n):
        t=q*dt
        for k,o in S.items():
            dg=o['dg'];b=t-o['bas']
            if dg:
                son=k!='7a' and t>D0+.05*[0,1,2,0,3][AD.index(k)]
                if son:hed=np.array(Y[k][0],float);ha=np.array(Y[k][2],float);hs=Y[k][1]
                else:hed=np.array([*IZ[k],18.]);ha=np.array([0,0,{'2a':5,'0a':-4,'2b':-4,'7a':5,'8a':-3}[k]],float);hs=SB
                kx,cx=(95,11.5) if son else (118,12.)
            else:hed=np.array(Y[k][0],float);ha=np.array(Y[k][2],float);hs=Y[k][1];kx,cx=130,14.
            hed=hed+np.array([2.2*np.sin(t*2.1*o['sw']+o['ph'][0]),3.4*np.sin(t*2.6*o['sw']+o['ph'][1]),0]);ha=ha+np.array([3.0*np.sin(t*2.3+o['ph'][2]),6.*np.sin(t*2.0*o['sw']+o['ph'][0]),1.6*np.sin(t*2.4+o['ph'][1])])
            if b<0:
                if q%(HZ//FPS)==0:out[k].append((o['x'].copy(),o['a'].copy(),0. if k=='8a' else o['s']))
                continue
            o['v']+=dt*(kx*(hed-o['x'])-cx*o['v']);o['x']+=dt*o['v']
            o['w']+=dt*(110*(ha-o['a'])-8.5*o['w'])+dt*np.array([-.10*o['v'][1],.35*o['v'][0],-.22*o['v'][0]]);o['a']+=dt*o['w']
            o['vs']+=dt*(150*(hs-o['s'])-17*o['vs']);o['s']+=dt*o['vs']
            # patlama itmesi ve 8'in şişerken komşuları itmesi
            if k in('2a','0a','2b'):
                y=o['x'][:2]-np.array(IZ['7a']);u=y/np.linalg.norm(y)
                if abs(t-T7)<dt/2:o['v'][:2]+=u*430;o['w']+=np.array([0,u[0]*140,-u[0]*70+30])
                if T7+.12<t<T7+.34:o['v'][:2]+=dt*u*1500
            if k=='Pl' and abs(t-T3)<dt/2:o['v']+=np.array([0,0,-60.]);o['w']+=np.array([0,60.,0])
            s=o['s']
            if k=='7a':sw=yumus((t-(T7-.30))/.30);s=s*(1+.10*sw);
            if k=='8a':
                u=np.clip(b/.52,0,1);s=s*(1-(1-u)**2.2*.78)
            if q%(HZ//FPS)==0:
                a=o['a'].copy();x=o['x'].copy()
                if k=='7a' and t>T7-.26:a[2]+=2.6*np.sin(t*95);x[0]+=1.6*np.sin(t*110)
                out[k].append((x,a,s))
    return {k:v[:NK+2] for k,v in out.items()}
def sisme(k,t):
    """şişme karesi (60 kare/sn'lik diziden); None = tam şişmiş"""
    if k=='8a':b=(t-T7-.03)*60*.92
    elif k[0].isdigit():return None
    else:
        j=AD.index(k)-5;b=(t-(D0+.10+.045*(j%6)+(.13 if j>=6 else 0))-.06)*60*.95
    return None if b>=49 else max(0,int(round(b)))
def kam(t):
    z=15.4-.5*yumus(t/3.4);u=np.clip((t-T3-.02)/.86,0,1);e=u*u*(2-u)
    return z,e
