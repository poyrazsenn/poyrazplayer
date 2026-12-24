// hacim() işlevinin 16 ışını birlikte yürüten hali (AVX-512). bulut.c içinden dahil edilir.
#include <immintrin.h>
typedef __m512 M;typedef __m512i I;typedef __mmask16 K;
#define S1(a) _mm512_set1_ps(a)
#define SI(a) _mm512_set1_epi32(a)
#define MIN(a,b) _mm512_min_ps(a,b)
#define MAX(a,b) _mm512_max_ps(a,b)
#define SEL(k,a,b) _mm512_mask_blend_ps(k,b,a)
#define GT(a,b) _mm512_cmp_ps_mask(a,b,_CMP_GT_OQ)
static unsigned *QB=0,*QD=0; // her hücrede (x,x+1)×(y,y+1) köşeleri, 8 bit
static void paketle(void){if(QB)return;hazirla();QB=aligned_alloc(64,N*N*N*4);QD=aligned_alloc(64,N*N*N*4);
 for(int q=0;q<2;q++){const F*T=q?ND:NB;unsigned*Q=q?QD:QB;
  #pragma omp parallel for
  for(int k=0;k<N;k++)for(int j=0;j<N;j++)for(int i=0;i<N;i++){unsigned v=0;for(int b=0;b<4;b++){F a=T[(k*N+((j+(b>>1))&127))*N+((i+(b&1))&127)];v|=(unsigned)(cl(a,0,1)*255.f+.5f)<<(8*b);}Q[(k*N+j)*N+i]=v;}}}
static inline M ex(M x){x=MAX(MIN(x*S1(1.44269504f),S1(60)),S1(-80));M r=_mm512_roundscale_ps(x,0),u=x-r;M p=S1(1.8775767e-3f);p=p*u+S1(8.9893397e-3f);p=p*u+S1(5.5826318e-2f);p=p*u+S1(2.4015361e-1f);p=p*u+S1(6.9315308e-1f);p=p*u+S1(9.9999994e-1f);return _mm512_scalef_ps(p,r);}
static inline M clm(M x,F a,F b){return MIN(MAX(x,S1(a)),S1(b));}
static inline M sss(F a,F b,M x){x=clm((x-S1(a))*S1(1.f/(b-a)),0,1);return x*x*(S1(3)-S1(2)*x);}
static inline M tx6(const unsigned*T,M x,M y,M z){const M n=S1(128);x*=n;y*=n;z*=n;M fx=_mm512_floor_ps(x),fy=_mm512_floor_ps(y),fz=_mm512_floor_ps(z);const I m=SI(127);
 I X=_mm512_and_epi32(_mm512_cvtps_epi32(fx),m),Y=_mm512_and_epi32(_mm512_cvtps_epi32(fy),m),Z=_mm512_and_epi32(_mm512_cvtps_epi32(fz),m),Z1=_mm512_and_epi32(_mm512_add_epi32(Z,SI(1)),m);x-=fx;y-=fy;z-=fz;
 I xy=_mm512_add_epi32(_mm512_slli_epi32(Y,7),X);I a=_mm512_i32gather_epi32(_mm512_add_epi32(_mm512_slli_epi32(Z,14),xy),T,4),b=_mm512_i32gather_epi32(_mm512_add_epi32(_mm512_slli_epi32(Z1,14),xy),T,4);const I f=SI(255);
 #define AC_(v,s) _mm512_cvtepi32_ps(_mm512_and_epi32(_mm512_srli_epi32(v,s),f))
 M iz=S1(1)-z;M c0=AC_(a,0)*iz+AC_(b,0)*z,c1=AC_(a,8)*iz+AC_(b,8)*z,c2=AC_(a,16)*iz+AC_(b,16)*z,c3=AC_(a,24)*iz+AC_(b,24)*z;c0+=(c1-c0)*x;c2+=(c3-c2)*x;return (c0+(c2-c0)*y)*S1(1/255.f);}
static inline M ust6(M x,M y,M z){(void)y;M n=tx6(QB,x*S1(.055f)+S1(.1f+G.ruz[0]*.4f),S1(.37f),z*S1(.055f)+S1(G.ruz[2]*.4f)),m=tx6(QB,x*S1(.12f)+S1(.6f+G.ruz[0]*.4f),S1(.71f),z*S1(.12f));
 M ax=_mm512_abs_ps(x+z*S1(.03f));M yan=sss(.75f,2.6f,ax)*(S1(.25f)+S1(1.5f)*n)*sss(3.2f,.2f,z);M ark=sss(-1.2f,-7.f,z)*(S1(.10f)+S1(2.5f)*m*n);return S1(G.ust)+(m-S1(.5f))*S1(.55f)*sss(.3f,1.4f,_mm512_sqrt_ps(x*x+z*z))+S1(G.kule)*(yan*S1(1.15f)+ark*S1(.8f));}
static inline M yog6(M x,M y,M z,int ay,M U,K k){M c=(U-y)*S1(1/.62f);k&=GT(c,S1(0));if(!k)return S1(0);c=MIN(c,S1(1));c=c*(S1(2)-c);M yum=sss(0,.42f,c);
 M b=tx6(QB,x*S1(.21f)+S1(G.ruz[0]),y*S1(.25f)+S1(G.ruz[1]),z*S1(.21f)+S1(G.ruz[2]));M d=(b-(S1(1)-c*S1(.86f)))/(c*S1(.86f)+S1(.02f));k&=GT(d,S1(0));if(!k)return S1(0);
 if(ay){M e=tx6(QD,x*S1(.46f)+S1(G.ruz[0]*2.2f),y*S1(.46f),z*S1(.46f)+S1(G.ruz[2]*2.2f)),e2=tx6(QD,x*S1(1.55f)+S1(.3f),y*S1(1.55f)+S1(G.ruz[0]),z*S1(1.55f));M q=(S1(1)-e)*S1(.70f)+(S1(1)-e2)*S1(.42f);d=(d-q*(S1(1)-d*S1(.8f))*S1(.62f))*S1(1.5f);}
 return _mm512_maskz_mul_ps(k,clm(d*S1(2.4f),0,1),yum);}
static inline M s26(const SH*o,M x,M y){M u=((x-S1(o->c.x))*S1(1/o->s)+S1(o->ox))*S1(1/o->px)-S1(.5f),v=(S1(o->oy)-(y-S1(o->c.y))*S1(1/o->s))*S1(1/o->px)-S1(.5f);u=clm(u,0,o->w-1.01f);v=clm(v,0,o->h-1.01f);I X=_mm512_cvttps_epi32(u),Y=_mm512_cvttps_epi32(v);u-=_mm512_cvtepi32_ps(X);v-=_mm512_cvtepi32_ps(Y);I a=_mm512_add_epi32(_mm512_mullo_epi32(Y,SI(o->w)),X);
 M p0=_mm512_i32gather_ps(a,o->d,4),p1=_mm512_i32gather_ps(a,o->d+1,4),p2=_mm512_i32gather_ps(a,o->d+o->w,4),p3=_mm512_i32gather_ps(a,o->d+o->w+1,4);p0+=(p1-p0)*u;p2+=(p3-p2)*u;return (p0+(p2-p0)*v)*S1(o->s);}
static inline M ssw(M w,M a){M x=clm((a+w)/(w+w),0,1);return x*x*(S1(3)-S1(2)*x);}
static inline M gol6(M x,M y,M z,V L){const SH*o=O;F z0=o->c.z-o->ht,z1=o->c.z+o->ht;K k0=GT(z,S1(z0));if(!(L.z<z0)||!k0)return S1(1);M k=S1(z0-L.z)/(z-S1(L.z));M w=S1(.004f)+S1(.03f)*(S1(1)-k);M a=s26(o,S1(L.x)+(x-S1(L.x))*k,S1(L.y)+(y-S1(L.y))*k);M q=ssw(w,a);K k1=k0&GT(z,S1(z1));
 if(k1){k=S1(z1-L.z)/(z-S1(L.z));a=s26(o,S1(L.x)+(x-S1(L.x))*k,S1(L.y)+(y-S1(L.y))*k);q=_mm512_mask_min_ps(q,k1,q,ssw(w,a));}return SEL(k0,q,S1(1));}
static inline M hg6(M c,F g){F g2=g*g;M q=S1(1+g2)-S1(2*g)*c;return S1((1-g2)/(4*(F)M_PI))/(q*_mm512_sqrt_ps(q));}
static F INCE=4,KABA=.16f,BOS=5;void incelik(F q,F k,F b){INCE=q;KABA=k;BOS=b;}
void hacim(const F*pr,int W,int H,F*out,F*on,int seed,int adim){paketle();ortak(pr);KUR
 #pragma omp parallel for schedule(dynamic,2)
 for(int y=0;y<H;y++)for(int x0=0;x0<W;x0+=16){F ax[16] __attribute__((aligned(64))),jt[16] __attribute__((aligned(64)));for(int i=0;i<16;i++){int x=x0+i;ax[i]=((x+.5f)/W*2-1)*G.tan_*W/H;jt[i]=r1(x,y,seed,77);}
  F sy=(1-(y+.5f)/H*2)*G.tan_;M sx=_mm512_load_ps(ax),jit=_mm512_load_ps(jt);M dx=S1(Fw.x+Uu.x*sy)+sx*S1(R.x),dy=S1(Fw.y+Uu.y*sy)+sx*S1(R.y),dz=S1(Fw.z+Uu.z*sy)+sx*S1(R.z);M il=S1(1)/_mm512_sqrt_ps(dx*dx+dy*dy+dz*dz);dx*=il;dy*=il;dz*=il;
  M tk[3],E_[3][4];K kay[3]={0,0,0};for(int k=0;k<3;k++)tk[k]=MAX((S1(ZK[k])-S1(C.z))/dz,S1(0));
  M cm=dx*S1(MOON.x)+dy*S1(MOON.y)+dz*S1(MOON.z);M pm=hg6(cm,.72f)*S1(.62f)+hg6(cm,-.15f)*S1(.55f);
  M t=S1(.15f),T=S1(1),cr=S1(0),cg=S1(0),cb=S1(0),hp=S1(0),bos=S1(0);K a=0xffff,ince=0;
  while(1){a&=GT(S1(30),t)&GT(T,S1(.012f));if(!a)break;
   for(int k=0;k<3;k++){K r=a&~kay[k]&_mm512_cmp_ps_mask(t,tk[k],_CMP_GE_OQ);if(r){E_[k][0]=SEL(r,cr,E_[k][0]);E_[k][1]=SEL(r,cg,E_[k][1]);E_[k][2]=SEL(r,cb,E_[k][2]);E_[k][3]=SEL(r,T,E_[k][3]);kay[k]|=r;}}
   M ds=clm(t*S1(2.6f/adim),.012f,.42f);ds=SEL(GT(hp,S1(.45f)),SEL(GT(hp,S1(1.3f)),ds*S1(3),ds*S1(1.6f)),ds);ds=SEL(GT(S1(.30f),hp),MIN(ds,S1(KABA)),ds);ds=SEL(ince,clm(t*S1(2.6f/adim/INCE),.010f,.10f),ds);
   M tm=t+ds*jit,px=S1(C.x)+dx*tm,py=S1(C.y)+dy*tm,pz=S1(C.z)+dz*tm;M Uy=ust6(px,py,pz);hp=py-Uy;
   K kb=a&GT(yog6(px,py,pz,0,Uy,a),S1(0)),ka=a&~ince&~kb&GT(S1(.35f),hp),k2=0;if(ka){M q=jit+S1(.5f);q-=_mm512_floor_ps(q);q=t+ds*q;M wx=S1(C.x)+dx*q,wy=S1(C.y)+dy*q,wz=S1(C.z)+dz*q;k2=ka&GT(yog6(wx,wy,wz,0,ust6(wx,wy,wz),ka),S1(0));}
   K yen=(kb|k2)&~ince;ince|=yen;bos=SEL(kb|yen,S1(0),bos+S1(1));ince&=~GT(bos,S1(BOS));K a0=a;a&=~yen;if(!a){a=a0;continue;}
   M s=yog6(px,py,pz,1,Uy,a&kb)*S1(11.f);K ks=a&GT(s,S1(0));
   M hz=S1(G.puslu)*(ex(clm(py+S1(.7f),0,9)*S1(-1.55f))+S1(.05f))*(S1(.55f)+S1(.9f)*tx6(QD,px*S1(.35f)+S1(G.ruz[0]*3),py*S1(.35f),pz*S1(.35f)+S1(G.ruz[2])));M sg=s+hz;
   M Er=S1(0),Eg=S1(0),Eb=S1(0);
   if(G.lg>0){M lx=S1(L.x)-px,ly=S1(L.y)-py,lz=S1(L.z)-pz,r2=lx*lx+ly*ly+lz*lz,r=_mm512_sqrt_ps(r2),ir=S1(1)/r;lx*=ir;ly*=ir;lz*=ir;M id=S1(1)/(r2+S1(.05f));K kg=a&(ks|GT(hz*S1(G.lg)*id,S1(.0012f)));
    if(kg){M gp=gol6(px,py,pz,L);kg&=GT(gp,S1(.002f));if(kg){M cp=dx*lx+dy*ly+dz*lz,pl=hg6(cp,.55f)*S1(.6f)+S1(.07f),tau=S1(0);int nk=(kg&ks)?4:2;M dd=MIN(r,S1(2.2f))*S1(1.f/nk);for(int k=0;k<nk;k++){M q=dd*S1(k+.5f);tau+=yog6(px+lx*q,py+ly*q,pz+lz*q,0,Uy,kg)*S1(11.f)*dd;}
      M v=(ex(-tau)*S1(.75f)+ex(tau*S1(-.28f))*S1(.25f))*S1(G.lg*3.2f)*gp*pl*id;v=_mm512_maskz_mov_ps(kg,v);Er+=v*S1(LC.x);Eg+=v*S1(LC.y);Eb+=v*S1(LC.z);}}}
   if(ks){M tau=S1(0);F dd=.05f,q=0;for(int k=0;k<5;k++){F u=q+dd*.5f;M wx=px+S1(MOON.x*u),wy=py+S1(MOON.y*u),wz=pz+S1(MOON.z*u);tau+=yog6(wx,wy,wz,k<2,k<3?Uy:ust6(wx,wy,wz),ks)*S1(11.f*dd);q+=dd;dd*=1.75f;}
    M v=(ex(-tau)+S1(.42f)*ex(tau*S1(-.25f)))*S1(G.mg*3.f)*pm;v=_mm512_maskz_mov_ps(ks,v);M am=S1(.25f)+S1(1.2f)*sss(-1.6f,.9f,py-Uy*S1(.4f));am=_mm512_maskz_mov_ps(ks,am);Er+=v*S1(MC.x)+am*S1(.012f);Eg+=v*S1(MC.y)+am*S1(.030f);Eb+=v*S1(MC.z)+am*S1(.052f);}
   {M v=_mm512_maskz_mov_ps(~ks,S1(G.mg*.05f));Er+=v*S1(MC.x);Eg+=v*S1(MC.y);Eb+=v*S1(MC.z);}
   for(int q=0;q<nF;q++){M fx=S1(FI[q][0])-px,fy=S1(FI[q][1])-py,fz=S1(FI[q][2])-pz,f2=fx*fx+fy*fy+fz*fz,ft=S1(0);if(ks){M id=S1(1)/_mm512_sqrt_ps(f2);for(int k=0;k<2;k++){M u=id*S1(.12f+.38f*k);ft+=yog6(px+fx*u,py+fy*u,pz+fz*u,0,Uy,ks)*S1(11.f*(.16f+.34f*k));}}
     M v=(ex(-ft)*S1(.8f)+ex(ft*S1(-.25f))*S1(.2f))*SEL(ks,S1(1),S1(.35f))/(f2+S1(.35f));Er+=v*S1(FI[q][3]);Eg+=v*S1(FI[q][4]);Eb+=v*S1(FI[q][5]);}
   if(G.odak>0){M yy=(py-S1(G.nsh))*S1(1/.17f),zz=(pz-S1(.40f))*S1(1/.80f);M v=S1(1)-S1(G.odak)*ex(-(yy*yy+zz*zz));Er*=v;Eg*=v;Eb*=v;}
   M at=ex(-(sg*ds)),w=T*(S1(1)-at);cr=_mm512_mask_add_ps(cr,a,cr,Er*w);cg=_mm512_mask_add_ps(cg,a,cg,Eg*w);cb=_mm512_mask_add_ps(cb,a,cb,Eb*w);T=_mm512_mask_mul_ps(T,a,T,at);t=_mm512_mask_add_ps(t,a,t,ds);a=a0;}
  for(int k=0;k<3;k++){K r=~kay[k];E_[k][0]=SEL(r,cr,E_[k][0]);E_[k][1]=SEL(r,cg,E_[k][1]);E_[k][2]=SEL(r,cb,E_[k][2]);E_[k][3]=SEL(r,T,E_[k][3]);}
  F u[16][16] __attribute__((aligned(64)));_mm512_store_ps(u[0],cr);_mm512_store_ps(u[1],cg);_mm512_store_ps(u[2],cb);_mm512_store_ps(u[3],T);for(int k=0;k<12;k++)_mm512_store_ps(u[4+k],E_[k/4][k%4]);
  for(int i=0;i<16&&x0+i<W;i++){F*o=out+4*(y*W+x0+i),*e=on+12*(y*W+x0+i);for(int j=0;j<4;j++)o[j]=u[j][i];for(int j=0;j<12;j++)e[j]=u[4+j][i];}}}
