#include <math.h>
#include <stdlib.h>
#include <string.h>
#include <omp.h>
typedef float F;typedef struct{F x,y,z;}V;
#define N 128
static F *NB=0,*ND=0;           // taban ve ayrıntı gürültüsü
static inline V v3(F x,F y,F z){V r={x,y,z};return r;}
static inline V ad(V a,V b){return v3(a.x+b.x,a.y+b.y,a.z+b.z);}static inline V sb(V a,V b){return v3(a.x-b.x,a.y-b.y,a.z-b.z);}
static inline V ml(V a,F s){return v3(a.x*s,a.y*s,a.z*s);}static inline V mv(V a,V b){return v3(a.x*b.x,a.y*b.y,a.z*b.z);}static inline F dt(V a,V b){return a.x*b.x+a.y*b.y+a.z*b.z;}
static inline V nr(V a){return ml(a,1.f/sqrtf(dt(a,a)+1e-20f));}static inline F cl(F x,F a,F b){return x<a?a:x>b?b:x;}static inline F ss(F a,F b,F x){x=cl((x-a)/(b-a),0,1);return x*x*(3-2*x);}
static inline F mx(F a,F b,F t){return a+(b-a)*t;}static inline V mxv(V a,V b,F t){return ad(ml(a,1-t),ml(b,t));}
static unsigned hs(int x,int y,int z,int s){unsigned h=x*374761393u+y*668265263u+z*2147483647u+s*1274126177u;h=(h^(h>>13))*1274126177u;h^=h>>16;h*=2246822519u;return h^(h>>13);}
static F r1(int x,int y,int z,int s){return (hs(x,y,z,s)&0xffffff)/16777215.f;}
static int md(int a,int n){a%=n;return a<0?a+n:a;}
static F worley(F x,F y,F z,int f,int s){int X=floorf(x*f),Y=floorf(y*f),Z=floorf(z*f);F m=9;for(int k=-1;k<2;k++)for(int j=-1;j<2;j++)for(int i=-1;i<2;i++){int a=md(X+i,f),b=md(Y+j,f),c=md(Z+k,f);F dx=X+i+r1(a,b,c,s)-x*f,dy=Y+j+r1(a,b,c,s+1)-y*f,dz=Z+k+r1(a,b,c,s+2)-z*f,d=dx*dx+dy*dy+dz*dz;if(d<m)m=d;}return 1-cl(sqrtf(m),0,1);}
static F gr(int a,int b,int c,int s,F x,F y,F z){unsigned h=hs(a,b,c,s);F u=((h&1023)/511.5f-1),v=(((h>>10)&1023)/511.5f-1),w=(((h>>20)&1023)/511.5f-1);return u*x+v*y+w*z;}
static F perlin(F x,F y,F z,int f,int s){x*=f;y*=f;z*=f;int X=floorf(x),Y=floorf(y),Z=floorf(z);x-=X;y-=Y;z-=Z;F u=x*x*x*(x*(x*6-15)+10),v=y*y*y*(y*(y*6-15)+10),w=z*z*z*(z*(z*6-15)+10),r=0;
 for(int k=0;k<2;k++)for(int j=0;j<2;j++)for(int i=0;i<2;i++)r+=gr(md(X+i,f),md(Y+j,f),md(Z+k,f),s,x-i,y-j,z-k)*(i?u:1-u)*(j?v:1-v)*(k?w:1-w);return r;}
void hazirla(void){if(NB)return;NB=malloc(N*N*N*4);ND=malloc(N*N*N*4);
 #pragma omp parallel for schedule(dynamic)
 for(int k=0;k<N;k++)for(int j=0;j<N;j++)for(int i=0;i<N;i++){F x=(i+.5f)/N,y=(j+.5f)/N,z=(k+.5f)/N;
  F p=0,a=1;for(int o=0;o<5;o++){p+=a*perlin(x,y,z,4<<o,7+o);a*=.52f;}p=cl(p*.75f+.5f,0,1);
  F w=worley(x,y,z,5,20)*.60f+worley(x,y,z,11,30)*.27f+worley(x,y,z,23,40)*.13f;
  F b=(p-(1-w)*-0.f);b=cl((p*.55f+w*.75f-.28f)/.86f,0,1);NB[(k*N+j)*N+i]=b;
  ND[(k*N+j)*N+i]=worley(x,y,z,7,50)*.55f+worley(x,y,z,15,60)*.29f+worley(x,y,z,31,70)*.16f;}}
static inline F tx(const F*T,F x,F y,F z){x=x*N;y=y*N;z=z*N;F fx=floorf(x),fy=floorf(y),fz=floorf(z);int X=((int)fx)&127,Y=((int)fy)&127,Z=((int)fz)&127,X1=(X+1)&127,Y1=(Y+1)&127,Z1=(Z+1)&127;x-=fx;y-=fy;z-=fz;
 const F*a=T+(Z*N+Y)*N,*b=T+(Z*N+Y1)*N,*c=T+(Z1*N+Y)*N,*d=T+(Z1*N+Y1)*N;F p=a[X]+(a[X1]-a[X])*x,q=b[X]+(b[X1]-b[X])*x,r=c[X]+(c[X1]-c[X])*x,s=d[X]+(d[X1]-d[X])*x;p+=(q-p)*y;r+=(s-r)*y;return p+(r-p)*z;}
// ── şekiller ──
typedef struct{const F*d;int w,h;F px,ox,oy,s;V c;F ht,bv,kar,oy_,eg,al,x0,x1;}SH; // s: ölçek, c: merkez
static inline F s2(const SH*o,F x,F y){F u=((x-o->c.x)/o->s+o->ox)/o->px-.5f,v=(-(y-o->c.y)/o->s+o->oy)/o->px-.5f;u=cl(u,0,o->w-1.01f);v=cl(v,0,o->h-1.01f);int X=u,Y=v;u-=X;v-=Y;const F*p=o->d+Y*o->w+X;F a=p[0]+(p[1]-p[0])*u,b=p[o->w]+(p[o->w+1]-p[o->w])*u;return (a+(b-a)*v)*o->s;}
static inline F s4(const SH*o,V p);static inline F kars(const SH*o,V p){if(o->kar<=0)return 1e9f;F k=o->kar,n=tx(NB,p.x*.42f+o->c.y,.21f,p.z*.35f),m=tx(ND,p.x*1.3f,.4f+o->c.y,p.z*1.1f);F dl=k*(.35f+1.3f*n+.35f*m);F a=s2(o,p.x,p.y-dl),ic=-s2(o,p.x,p.y)-k*.22f;if(ic>a)a=ic;a+=k*.55f;F b=fabsf(p.z-o->c.z)-o->ht-k*.18f+k*.55f;F u=a>b?a:b;if(a>0&&b>0)u=sqrtf(a*a+b*b);u-=k*.55f;return u*.8f;}
static inline F s3(const SH*o,V p){F a=s4(o,p),b=kars(o,p);return a<b?a:b;}
static inline F s4(const SH*o,V p){if(o->oy_>0){F a=s2(o,p.x,p.y),i=a<0?-a:0;i=i>o->oy_?o->oy_:i;F g=1.f/sqrtf(1+o->eg*o->eg),b=(p.z-o->c.z-o->ht-i*o->eg)*g,c=-(p.z-o->c.z)-o->ht;F m=a>b?a:b;m=m>c?m:c;return m*.85f;}F a=s2(o,p.x,p.y)+o->bv,b=fabsf(p.z-o->c.z)-o->ht+o->bv;F m=a>b?a:b;if(a>0&&b>0)m=sqrtf(a*a+b*b);return m-o->bv;}
// ── sahne ──
typedef struct{F cam[3],sag[3],yuk[3],ile[3],tan_,lpos[3],lg,mg,ruz[3],puslu,yildiz,kule,ust,nsh,isim,odak;}P;
static SH O[8];static int nO;
void sekil(int i,const F*d,int w,int h,F px,F ox,F oy,F s,F cx,F cy,F cz,F ht,F bv,F kar,F oy_,F eg,F al,F x0,F x1){O[i]=(SH){d,w,h,px,ox,oy,s,{cx,cy,cz},ht,bv,kar,oy_,eg,al,x0,x1};}
static inline F alf(const SH*o,F x){if(o->al>=1)return 1;F u=(x-o->x0)/(o->x1-o->x0);return ss(0,.42f,o->al*1.42f-u);}
void adet(int n){nO=n;}
static P G;
static const F*AY;static int AN;static F AC[3],AR,AG,AW[3];static F FI[8][6];static int nF;
void ay(const F*t,int n,F x,F y,F z,F rr,F g,F r_,F g_,F b_){AY=t;AN=n;AC[0]=x;AC[1]=y;AC[2]=z;AR=rr;AG=g;AW[0]=r_;AW[1]=g_;AW[2]=b_;}
void fisek(const F*f,int n){nF=n;memcpy(FI,f,sizeof(F)*6*n);}
static inline F ust(V p){F n=tx(NB,p.x*.055f+.1f+G.ruz[0]*.4f,.37f,p.z*.055f+G.ruz[2]*.4f),m=tx(NB,p.x*.12f+.6f+G.ruz[0]*.4f,.71f,p.z*.12f);
 F ax=fabsf(p.x+.15f*p.z*.2f);F yan=ss(.75f,2.6f,ax)*(.25f+1.5f*n)*ss(3.2f,.2f,p.z);F ark=ss(-1.2f,-7.f,p.z)*(.10f+1.25f*m*n*2.f);return G.ust+(m-.5f)*.55f*ss(.3f,1.4f,sqrtf(p.x*p.x+p.z*p.z))+0.f+G.kule*(yan*1.15f+ark*.8f);}
static inline F yog(V p,int ay,F U){F c=(U-p.y)/.62f;if(c<=0)return 0;c=c>1?1:c;c=c*(2-c);F yum=ss(0,.42f,c);
 F b=tx(NB,p.x*.21f+G.ruz[0],p.y*.25f+G.ruz[1],p.z*.21f+G.ruz[2]);F d=(b-(1-c*.86f))/(c*.86f+.02f);if(d<=0)return 0;
 if(ay){F e=tx(ND,p.x*.46f+G.ruz[0]*2.2f,p.y*.46f,p.z*.46f+G.ruz[2]*2.2f);F e2=tx(ND,p.x*1.55f+.3f,p.y*1.55f+G.ruz[0],p.z*1.55f);F k=(1-e)*.70f+(1-e2)*.42f;d=(d-k*(1-d*.8f)*.62f)*1.5f;if(d<=0)return 0;}
 return cl(d*2.4f,0,1)*yum;}
static inline F hg(F c,F g){F g2=g*g;return (1-g2)/(4*M_PI*powf(1+g2-2*g*c,1.5f));}
// ışıktan örneğe: levhanın gölgesi
static inline F gol(V p,V L){F g=1;for(int i=0;i<nO;i++){const SH*o=O+i;if(o->al<=0)continue;F z0=o->c.z-o->ht,z1=o->c.z+o->ht;if((L.z<z0)&&(p.z>z0)){F k=(z0-L.z)/(p.z-L.z);F w=.004f+.05f*(1-k)*.6f;F a=s2(o,L.x+(p.x-L.x)*k,L.y+(p.y-L.y)*k);F q=ss(-w,w,a);if(p.z>z1){k=(z1-L.z)/(p.z-L.z);a=s2(o,L.x+(p.x-L.x)*k,L.y+(p.y-L.y)*k);F r=ss(-w,w,a);if(r<q)q=r;}g*=1-(1-q)*(o->al<1?o->al:1);}}return g;}
static V gok(V d){F y=d.y;V a=v3(.0022f,.0070f,.0165f),b=v3(.010f,.032f,.062f);V c=mxv(b,a,ss(-.05f,.55f,y));F h=expf(-fabsf(y+.02f)*9);c=ad(c,ml(v3(.030f,.040f,.052f),h));return c;}
static V MOON,LC={1.f,.50f,.17f},MC={.40f,.68f,1.f};
static V cevre(V d){ // metalin yansıttığı stüdyo
 F a=ss(.80f,.99f,dt(d,nr(v3(-.42f,.52f,.74f)))),b=ss(.66f,1.f,dt(d,nr(v3(.80f,.10f,.58f))));F y=d.y;
 V c=mxv(v3(.018f,.022f,.030f),v3(.10f,.14f,.20f),ss(-.2f,.8f,y));c=ad(c,ml(v3(.62f,.86f,1.15f),a*a*.62f));c=ad(c,ml(v3(.20f,.26f,.36f),b));c=ad(c,ml(v3(.55f,.30f,.12f),ss(-.05f,-.55f,y)*.22f*G.lg));return c;}
static V golgele(V p,V n,V d,int oi,V L){V c=v3(0,0,0);if(kars(O+oi,p)<s4(O+oi,p)){V l=sb(L,p);F r2=dt(l,l);F w=dt(n,MOON);w=cl(w*.6f+.4f,0,1);V k=ml(MC,G.mg*w*.30f);F u=cl(dt(n,ml(l,1/sqrtf(r2)))*.7f+.3f,0,1);k=ad(k,ml(LC,G.lg*u*.10f/(r2+.08f)));k=ad(k,ml(v3(.74f,.86f,1.02f),.40f+.62f*cl(n.y,0,1)));for(int q=0;q<nF;q++){V fl=sb(v3(FI[q][0],FI[q][1],FI[q][2]),p);F a=.5f/(dt(fl,fl)+.5f);k=ad(k,ml(v3(FI[q][3],FI[q][4],FI[q][5]),a));}F pr=tx(ND,p.x*7,p.y*7,p.z*7);return ml(k,.80f+.35f*pr);}
 // sıcak iç ışık
 V l=sb(L,p);F r2=dt(l,l);l=ml(l,1/sqrtf(r2));F nl=dt(n,l);if(nl>0){F g=1; // aynı levhanın kendi gölgesi: ışık arkada, ön yüz zaten karanlık
   F s=powf(cl(dt(nr(sb(l,d)),n),0,1),40);c=ad(c,ml(LC,G.lg*g*(nl*.50f+s*2.2f)/(r2+.02f)*.55f));}
 F ml_=dt(n,MOON);if(ml_>0)c=ad(c,ml(MC,G.mg*ml_*.20f));
 F nz=tx(ND,p.x*3.f,p.y*.12f,p.z*3.f)-.5f;V m=nr(ad(n,v3(nz*.05f,nz*.02f,0)));V r=sb(d,ml(m,2*dt(d,m)));F fr=powf(1-cl(-dt(d,n),0,1),5);if(oi>0){ // oyma metal: sol üstten serin anahtar ışık, sağdan dolgu, alttan bulutların sıcak yansıması
   V k=ad(ml(v3(1.05f,1.04f,1.0f),3.4f*powf(cl(dt(r,nr(v3(-.46f,.66f,.60f))),0,1),4)),ml(v3(.75f,.88f,1.1f),1.0f*powf(cl(dt(r,nr(v3(.80f,.30f,.52f))),0,1),4)));k=ad(k,ml(v3(1.f,.50f,.20f),.50f*powf(cl(dt(r,nr(v3(.15f,-.75f,.64f))),0,1),2.5f)));k=ad(k,v3(.060f,.055f,.060f));
   V al=oi!=2?v3(1.f,.88f,.70f):v3(1.f,.76f,.42f);for(int q=0;q<nF;q++){V fl=nr(sb(v3(FI[q][0],FI[q][1],FI[q][2]+9.f),p));k=ad(k,ml(v3(FI[q][3],FI[q][4],FI[q][5]),.05f*powf(cl(dt(r,fl),0,1),4)));}
   return ad(c,ml(mv(k,mxv(al,v3(1,1,1),fr)),G.isim));}
 V al=oi==0?v3(.80f,.84f,.92f):oi==1?v3(1.f,.95f,.87f):v3(1.f,.80f,.52f);F gz=oi==0?1.f:G.isim;V e=cevre(r);c=ad(c,ml(mv(e,mxv(al,v3(1,1,1),fr)),gz));
 return c;}
void ciz(const F*pr,int W,int H,int y0,int y1,F*out,F*dep,F*ek,int seed,int adim){
 memcpy(&G,pr,sizeof(P));MOON=nr(v3(AC[0],AC[1]+2.f,AC[2]));MC=v3(AW[0],AW[1],AW[2]);V C=v3(G.cam[0],G.cam[1],G.cam[2]),R=v3(G.sag[0],G.sag[1],G.sag[2]),Uu=v3(G.yuk[0],G.yuk[1],G.yuk[2]),Fw=v3(G.ile[0],G.ile[1],G.ile[2]),L=v3(G.lpos[0],G.lpos[1],G.lpos[2]);
 #pragma omp parallel for schedule(dynamic,4)
 for(int y=y0;y<y1;y++)for(int x=0;x<W;x++){
  F sx=((x+.5f)/W*2-1)*G.tan_*W/H,sy=(1-(y+.5f)/H*2)*G.tan_;V d=nr(ad(Fw,ad(ml(R,sx),ml(Uu,sy))));
  // katılar: 4 alt örnek
  F cov=0,th=1e9f;V S=v3(0,0,0);static const F jx[4]={-.375f,.125f,-.125f,.375f},jy[4]={-.125f,-.375f,.375f,.125f};
  for(int q=0;q<4;q++){F ax=((x+.5f+jx[q])/W*2-1)*G.tan_*W/H,ay=(1-(y+.5f+jy[q])/H*2)*G.tan_;V e=nr(ad(Fw,ad(ml(R,ax),ml(Uu,ay))));F best=1e9f;int bi=-1;
   for(int i=0;i<nO;i++){const SH*o=O+i;if(o->al<=0||fabsf(e.z)<1e-5f)continue;F t0=(o->c.z+o->ht+o->oy_*o->eg+.001f-C.z)/e.z,t1=(o->c.z-o->ht-C.z)/e.z;if(t0>t1){F t=t0;t0=t1;t1=t;}if(t1<0)continue;F t=t0<.002f?.002f:t0;
    for(int k=0;k<90&&t<t1+.01f;k++){F s=s3(o,ad(C,ml(e,t)));if(s<.0006f*(t<1?t+.2f:1)){if(t<best){best=t;bi=i;}break;}t+=s*.92f+.0002f;}}
   if(bi>=0){V p=ad(C,ml(e,best));const SH*o=O+bi;F h=.0025f;V n=nr(v3(s3(o,ad(p,v3(h,0,0)))-s3(o,ad(p,v3(-h,0,0))),s3(o,ad(p,v3(0,h,0)))-s3(o,ad(p,v3(0,-h,0))),s3(o,ad(p,v3(0,0,h)))-s3(o,ad(p,v3(0,0,-h)))));F A=alf(o,p.x);if(A>.004f){V q_=golgele(p,n,e,bi,L);if(o->al<1){F u=(p.x-o->x0)/(o->x1-o->x0)-(o->al*1.42f-.20f);q_=ml(q_,1+2.6f*expf(-u*u*70));}S=ad(S,ml(q_,A));cov+=.25f*A;if(best<th)th=best;}}}
  if(cov>0)S=ml(S,.25f/cov);
  // hacim
  F tay_=cov>0?th:(d.z<-1e-4f?(.10f-C.z)/d.z:1e9f);if(tay_<0)tay_=0;
  F jit=r1(x,y,seed,77);
  F t=.15f,T=1;V c=v3(0,0,0),cF=c;F TF=1;int fr=0;F cm=dt(d,MOON),pm=hg(cm,.72f)*.62f+hg(cm,-.15f)*.55f;F tk=.15f;int bas=1;
  while(t<30&&T>.012f){F ds=cl(t*(2.6f/adim),.012f,.42f);F tm=t+ds*(jit);if(!fr&&t>=tay_){cF=c;TF=T;fr=1;}
   V p=ad(C,ml(d,tm));F Uy=ust(p);F s=yog(p,1,Uy)*11.f;F hz=G.puslu*(expf(-cl(p.y+.7f,0,9)*1.55f)+.05f)*(.55f+.9f*tx(ND,p.x*.35f+G.ruz[0]*3,p.y*.35f,p.z*.35f+G.ruz[2]));
   F sg=s+hz;if(sg>1e-5f){V l=sb(L,p);F r2=dt(l,l),r=sqrtf(r2);l=ml(l,1/r);F cp=dt(d,l);F pl=hg(cp,.55f)*.6f+.07f;F gp=(G.lg>0&&(s>0||hz*G.lg/(r2+.05f)>.0012f))?gol(p,L):0;V E=v3(0,0,0);
     if(gp>0.002f){F tau=0;int nk=s>0?4:2;{F dd=(r<2.2f?r:2.2f)/nk;for(int k=0;k<nk;k++){V q=ad(p,ml(l,dd*(k+.5f)));tau+=yog(q,0,Uy)*11.f*dd;}}F a=expf(-tau)*.75f+expf(-tau*.28f)*.25f;E=ad(E,ml(LC,G.lg*gp*a*pl*3.2f/(r2+.05f)));}
     if(s>0){F tau=0,dd=.05f,q=0;for(int k=0;k<5;k++){V w=ad(p,ml(MOON,q+dd*.5f));tau+=yog(w,k<2,k<3?Uy:ust(w))*11.f*dd;q+=dd;dd*=1.75f;}F a=expf(-tau)+.42f*expf(-tau*.25f);E=ad(E,ml(MC,G.mg*a*pm*3.f));
       F am=ss(-1.6f,.9f,p.y-Uy*.4f);E=ad(E,ml(v3(.012f,.030f,.052f),.25f+1.2f*am));}
     else E=ad(E,ml(MC,G.mg*.05f));
     for(int q=0;q<nF;q++){V fl=sb(v3(FI[q][0],FI[q][1],FI[q][2]),p);F fr2=dt(fl,fl),ft=0;if(s>0){F dd=sqrtf(fr2);for(int k=0;k<2;k++){V w=ad(p,ml(fl,(.12f+.38f*k)/dd));ft+=yog(w,0,Uy)*11.f*(.16f+.34f*k);}}F a=(expf(-ft)*.8f+.2f*expf(-ft*.25f))*(s>0?1.f:.35f)/(fr2+.35f);E=ad(E,ml(v3(FI[q][3],FI[q][4],FI[q][5]),a));}
     if(G.odak>0&&p.y<.4f){F yy=(p.y-G.nsh)/.17f,zz=(p.z-.40f)/.80f;E=ml(E,1-G.odak*expf(-yy*yy-zz*zz));}
     F at=expf(-sg*ds);c=ad(c,ml(E,T*(1-at)));T*=at;}
   t+=ds;}
  if(!fr){cF=c;TF=T;}
  F tay=1e9f;V ayr=v3(0,0,0);if(AY&&d.z<-1e-4f){F k=(AC[2]-C.z)/d.z;F u=(C.x+d.x*k-AC[0])/AR,v=(C.y+d.y*k-AC[1])/AR,rr=sqrtf(u*u+v*v);F al=1-ss(1.f-2.2f/(AR/(k*G.tan_)*H*.5f),1.f,rr);if(al>0){F X=(u*.5f+.5f)*(AN-1),Y=(.5f-v*.5f)*(AN-1);int xi=cl(X,0,AN-2),yi=cl(Y,0,AN-2);X-=xi;Y-=yi;const F*q=AY+3*(yi*AN+xi);F z[3];for(int j=0;j<3;j++)z[j]=(q[j]*(1-X)+q[j+3]*X)*(1-Y)+(q[j+3*AN]*(1-X)+q[j+3*AN+3]*X)*Y;ayr=ml(v3(z[0]*AW[0],z[1]*AW[1],z[2]*AW[2]),AG);tay=al;}else tay=0;F hl=rr>1?rr-1:0;ayr=ad(ml(ayr,tay),ml(v3(AW[0],AW[1],AW[2]),AG*(.055f*expf(-hl*3.2f)+.10f*expf(-hl*14.f))*(1-tay)));}else tay=0;
  V bg=gok(d);bg=ad(ml(bg,1-tay),ayr);if(G.yildiz>0&&d.y>-.02f&&tay<.5f){F u=atan2f(d.x,-d.z)*420,v=asinf(cl(d.y,-1,1))*420;int X=floorf(u),Y=floorf(v);F k=r1(X,Y,3,9);if(k>.988f){F a=u-X-.2f-.6f*r1(X,Y,4,9),b=v-Y-.2f-.6f*r1(X,Y,5,9);bg=ad(bg,ml(mxv(v3(.7f,.85f,1),v3(1,.85f,.7f),r1(X,Y,6,9)),G.yildiz*expf(-(a*a+b*b)*26)*powf((k-.988f)/.012f,3)*ss(.0f,.22f,d.y)));}}
  // ışığın kendisi (delikten görünür)
  {V l=sb(L,C);F tl=dt(l,d);V q=sb(ad(C,ml(d,tl)),L);F r=sqrtf(dt(q,q));if(tl>0)bg=ad(bg,ml(ad(LC,v3(.0f,.18f,.30f)),G.lg*(.55f*expf(-r*r/.012f)+.05f*expf(-r/.12f))));}
  V full=ad(c,ml(bg,T)),fg=ad(cF,ml(S,TF));V o=mxv(full,fg,cov);F*k=out+3*(y*W+x);k[0]=o.x;k[1]=o.y;k[2]=o.z;if(ek){F*e=ek+11*(y*W+x);e[0]=full.x;e[1]=full.y;e[2]=full.z;e[3]=cF.x;e[4]=cF.y;e[5]=cF.z;e[6]=TF;e[7]=S.x;e[8]=S.y;e[9]=S.z;e[10]=cov;}if(dep)dep[y*W+x]=T*(1-cov);}}

void yildizlar(const F*pr,int W,int H,const F*T,F*out){memcpy(&G,pr,sizeof(P));V R=v3(G.sag[0],G.sag[1],G.sag[2]),U=v3(G.yuk[0],G.yuk[1],G.yuk[2]),Fw=v3(G.ile[0],G.ile[1],G.ile[2]),C=v3(G.cam[0],G.cam[1],G.cam[2]);
 #pragma omp parallel for
 for(int y=0;y<H;y++)for(int x=0;x<W;x++){F t=T[y*W+x];if(t<.02f)continue;V s=v3(0,0,0);for(int q=0;q<4;q++){F ax=((x+.25f+.5f*(q&1))/W*2-1)*G.tan_*W/H,ay=(1-(y+.25f+.5f*(q>>1))/H*2)*G.tan_;V d=nr(ad(Fw,ad(ml(R,ax),ml(U,ay))));if(d.y<-.02f)continue;
  if(d.z<0){F k=(AC[2]-C.z)/d.z,u=(C.x+d.x*k-AC[0])/AR,v=(C.y+d.y*k-AC[1])/AR;if(u*u+v*v<1.01f)continue;}
  F u=atan2f(d.x,-d.z)*420,v=asinf(cl(d.y,-1,1))*420;int X=floorf(u),Y=floorf(v);F k=r1(X,Y,3,9);if(k>.988f){F a=u-X-.2f-.6f*r1(X,Y,4,9),b=v-Y-.2f-.6f*r1(X,Y,5,9);s=ad(s,ml(mxv(v3(.7f,.85f,1),v3(1,.85f,.7f),r1(X,Y,6,9)),.25f*G.nsh*0+.25f*expf(-(a*a+b*b)*26)*powf((k-.988f)/.012f,3)*ss(0,.22f,d.y)));}}
  F*o=out+3*(y*W+x);o[0]+=s.x*t;o[1]+=s.y*t;o[2]+=s.z*t;}}
void benekler(F*b,int W,int H,int n,const F*x,const F*y,const F*sg,const F*c){for(int i=0;i<n;i++){F s=sg[i];int k=(int)(3*s)+2,x0=x[i]-k,x1=x[i]+k+1,y0=y[i]-k,y1=y[i]+k+1;if(x1<0||y1<0||x0>=W||y0>=H)continue;x0=x0<0?0:x0;y0=y0<0?0:y0;x1=x1>W?W:x1;y1=y1>H?H:y1;F q=-.5f/(s*s);
 for(int Y=y0;Y<y1;Y++)for(int X=x0;X<x1;X++){F a=expf(q*((X-x[i])*(X-x[i])+(Y-y[i])*(Y-y[i])));F*o=b+3*(Y*W+X);o[0]+=a*c[3*i];o[1]+=a*c[3*i+1];o[2]+=a*c[3*i+2];}}}
