import sys,os
_k=os.path.dirname(os.path.abspath(__file__))
t=open(_k+'/../ses.py').read();i=t.index('# ── NEON');exec(t[:i])
src=open(_k+'/ses.py').read();a=src.index("N_=dict(");b=src.index("# gece: rüzgâr, uzak pedal");G0,VUR=1.50,.39
import re
def yap(ad,ezgi,akor,tohum):
    global s
    s=S(7.0,tohum);globals()['s']=s
    exec(src[a:b],globals());N=N_;N.update(D7=2349.32,Cs6=1108.73*1.0,B6=1975.53,G5=783.99,G6=1567.98,E6=1318.51,A6=1760.,E3=164.81,Fs2=92.5,E2=82.41,Cs3=138.59,Fs3=185.)
    U=VUR/2
    def ceng(t0,g,vur=False):   # kızak zilleri: çok sayıda küçük çan
        for _ in range(11 if vur else 7):
            f=s.r.uniform(4200,9800);u=T(.16);s.add(t0+abs(s.r.normal(0,.009)),np.sin(2*np.pi*f*u)*np.exp(-u*s.r.uniform(26,48)),g*s.r.uniform(.10,.22),s.r.uniform(-.6,.6))
        u=T(.09);s.add(t0,F(s.noi(len(u)),5200,'high')*np.exp(-u*52),g*(.42 if vur else .24),s.r.uniform(-.3,.3))
    def glok(t0,n,g,d=1.3):     # glockenspiel + çelesta
        f=N[n];u=T(d);x=np.sin(2*np.pi*f*u)*np.exp(-u*3.6)+.42*np.sin(2*np.pi*2.756*f*u)*np.exp(-u*9)+.16*np.sin(2*np.pi*5.40*f*u)*np.exp(-u*20)
        s.add(t0,x*np.minimum(u/.0015,1)+F(s.noi(len(u)),[3000,9000],'band')*np.exp(-u*300)*.12,g,.18);x=np.sin(2*np.pi*f/2*u+.9*np.sin(2*np.pi*f*2*u)*np.exp(-u*14))*np.exp(-u*5.2);s.add(t0,x*np.minimum(u/.002,1),g*.62,-.22)
    def pizz(t0,n,g,p=0.):
        f=N[n];u=T(.42);x=sum(np.sin(2*np.pi*f*k*u*(1+.0004*k*k))*np.exp(-u*(8+4.2*k))/k**.9 for k in range(1,9));s.add(t0,x*np.minimum(u/.002,1),g,p)
    def pirinc(t0,n,d,g,p=0.):  # sordinolu trompet / trombon vuruşu
        f=N[n];u=T(d);e=np.minimum(u/.018,1)*np.clip((d-u)/.07,0,1)*(.72+.28*np.exp(-u*9));vb=1+.004*np.sin(2*np.pi*5.8*u)*np.clip((u-.18)/.2,0,1)-.02*np.exp(-u*60)
        for dt in(-.0018,.0014):ph=2*np.pi*np.cumsum(f*(1+dt)*vb)/sr;x=sum(np.sin(k*ph)*e**(1+.22*k)*np.exp(-((k*f-1500)/1500)**2*.55)/k**.35 for k in range(1,15) if k*f<9000);s.add(t0,x,g*.30,p)
    def flut(t0,n,d,g):         # ıslık/flüt: ezgiyi öne çıkarır
        f=N[n];u=T(d);vb=1+.0045*np.sin(2*np.pi*5.6*u)*np.clip((u-.12)/.15,0,1);ph=2*np.pi*np.cumsum(f*vb)/sr;e=np.minimum(u/.022,1)*np.clip((d-u)/.06,0,1);s.add(t0,(np.sin(ph)+.30*np.sin(2*ph)+.12*np.sin(3*ph))*e+F(s.noi(len(u)),[f*.9,f*3],'band')*e*.05,g,.05)
    def bas(t0,n,g):
        f=N[n];u=T(.36);s.add(t0,(np.sin(2*np.pi*f*u)+.45*np.sin(4*np.pi*f*u)*np.exp(-u*7)+.2*np.sin(6*np.pi*f*u)*np.exp(-u*12))*np.exp(-u*6.5)*np.minimum(u/.004,1),g)
    def trampet(t0,g):u=T(.13);s.add(t0,F(s.noi(len(u)),[1500,7800],'band')*np.exp(-u*34)+np.sin(2*np.pi*205*u)*np.exp(-u*42)*.5,g,.1)
    def zilcam(t0,g,d=2.2):u=T(d);s.add(t0,F(s.noi(len(u)),3800,'high')*np.exp(-u*2.6)*np.minimum(u/.003,1),g,.2)
    # sayım: rüzgâr, saat, usul çıngırak
    ruzgar(0.,1.9,.10);[tiktak(G0-1.17+.39*k,.80+.10*k,k%2) for k in range(3)];[ceng(G0-1.17+U*k,.10+.035*k,k%2==0) for k in range(6)]
    for i_,n in enumerate(('A4','B4','Cs5','D5','E5','Fs5')):glok(G0-U*1.15+i_*U*.19,n,.030+.006*i_,.5)
    nef(s,.95,.56,.12,600,7000,True)
    # 12: çan ve vuruş
    can2(G0,293.66,.20,3.0);can2(G0,587.33,.05,2.2);vur(s,G0,49,1.2,4.6,.55,85);zilcam(G0,.10)
    # ritim
    SON=5.01
    for k in range(int(round((SON-G0)/U))):
        q=G0+k*U;ceng(q,.40 if k%2==0 else .24,k%2==0)
        if k%4==2:trampet(q,.10)
    for q,bs,ak in akor:
        bas(q,bs[0],.34);bas(q+VUR,bs[1],.28)
        for o in(U,3*U):
            for n,p in zip(ak,(-.5,0,.5)):pizz(q+o,n,.070,p)
        for n,p in zip(ak,(-.6,.1,.6)):yay(q,n,2*VUR+.06,.030,at=.05,re=.12,lp=(900,3000),pan=p)
        for n in ak:koro(q,n,2*VUR+.10,.030,at=.08)
    # ezgi
    for q,n,d in ezgi:
        u={'D':'D','E':'E'}
        glok(q,n,.21);flut(q,n,d*U*.92,.105);up=n[:-1]+str(int(n[-1])+1)
        if up in N:glok(q,up,.060,.9)
        al=n[:-1]+str(int(n[-1])-1)
        if al in N:pizz(q,al,.090,-.2)
    # pirinç vuruşları
    for q,ns,d in((G0,('D4','Fs4','A4','D5'),.17),(G0+2*VUR,('D4','Fs4','B4'),.13),(G0+4*VUR+U,('D4','G4','B4'),.12),(G0+5*VUR+U,('E4','A4','Cs5'),.14),(G0+7*VUR,('E4','A4','Cs5'),.11),(G0+7*VUR+U,('E4','A4','Cs5'),.11)):
        for j,n in enumerate(ns):pirinc(q,n,d,.062,(-.5,.5,-.2,.3)[j])
    for q,x in((1.60,-.7),(1.98,.7),(2.36,-.6),(2.72,.6),(3.05,.8),(3.36,-.8),(3.70,.6),(4.0,-.7)):patla(q,.13,x)
    # ışığa giriş: parıltılı yükseliş, son vuruş
    nef(s,4.02,.98,.20,500,8200,True);L_=('D5','E5','Fs5','A5','B5','D6','E6','Fs6','A6','B6')
    for i_,n in enumerate(L_):glok(4.56+i_*.044,n,.030+.003*i_,.8)
    vur(s,SON,49,1.6,3.6,.62,80);zilcam(SON,.13,2.4);timpani(SON,73.42,.34);bas(SON,'D2',.45);can2(SON,587.33,.14,2.4);ceng(SON,.55,True);[ceng(SON+.06*k,.30*np.exp(-k*.22)) for k in range(1,12)]
    for n,p in(('D3',0),('A3',-.4),('D4',.4),('Fs4',-.3),('A4',.3),('D5',0)):pirinc(SON,n,.46,.085,p);yay(SON,n,1.35,.050,at=.03,re=1.0,pan=p)
    for n in('Fs4','A4','D5','Fs5'):koro(SON,n,1.4,.045,at=.05)
    glok(SON,'D6',.17,2.);glok(SON,'Fs6',.10,2.);glok(SON,'D7',.06,2.);glok(SON+.39,'A5',.05,1.4);glok(SON+.39,'D6',.07,1.6)
    s.o*=.80/np.percentile(np.abs(s.o),99.75);s.out(ad,.012,4.0,1.5,6500)
U=VUR/2;q=lambda b:G0+b*VUR
AKOR=[(q(0),('D2','A2'),('Fs3','A3','D4')),(q(2),('B2','Fs2'),('Fs3','B3','D4')),(q(4),('G2','A2'),('G3','B3','D4')),(q(6),('D2','A2'),('Fs3','A3','D4')),(q(8),('A2','A2'),('E3','A3','Cs4'))]
# A: özgün ezgi
A=[(q(0),'A5',1),(q(.5),'A5',1),(q(1),'Fs5',1),(q(1.5),'A5',1),(q(2),'B5',2),(q(3),'D6',2),(q(4),'B5',1),(q(4.5),'A5',1),(q(5),'G5',1),(q(5.5),'E5',1),(q(6),'Fs5',2),(q(7),'A5',1),(q(7.5),'A5',1),(q(8),'B5',1),(q(8.5),'Cs6',1)]
# B: Jingle Bells nakaratı (James Pierpont, 1857; kamu malı)
B=[(q(0),'Fs5',1),(q(.5),'Fs5',1),(q(1),'Fs5',2),(q(2),'Fs5',1),(q(2.5),'Fs5',1),(q(3),'Fs5',2),(q(4),'Fs5',1),(q(4.5),'A5',1),(q(5),'D5',1.5),(q(5.75),'E5',.5),(q(6),'Fs5',4)]
AKB=[(q(0),('D2','A2'),('Fs3','A3','D4')),(q(2),('D2','A2'),('Fs3','A3','D4')),(q(4),('D2','A2'),('Fs3','A3','D4')),(q(6),('D2','A2'),('Fs3','A3','D4')),(q(8),('A2','A2'),('E3','A3','Cs4'))]
yap('jingle_a',A,AKOR,11);yap('jingle_b',B,AKB,12)
for ad,ez in(('jingle_a',A),('jingle_b',B)):
    r_,x=wavfile.read(ad+'.wav');x=x.mean(1)/32768;o=[]
    for q_,n,d in ez:
        i=int((q_+.015)*sr);w=x[i:i+int(.16*sr)]*np.hanning(int(.16*sr));P=np.abs(np.fft.rfft(w,1<<16));f=np.fft.rfftfreq(1<<16,1/sr);m=(f>560)&(f<2700);k=f[m][P[m].argmax()];o.append(f'{n}:{k/N_[n]:.2f}')
    print(ad,o)
