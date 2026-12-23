// XPBD folyo balon: kenar uzunluğu + bükülme + basınç
#include <math.h>
#include <string.h>
typedef double D;
static inline void dist(D*x,const D*w,int a,int b,D L,D ac,D at){
  D d0=x[3*a]-x[3*b],d1=x[3*a+1]-x[3*b+1],d2=x[3*a+2]-x[3*b+2];D l=sqrt(d0*d0+d1*d1+d2*d2)+1e-12,C=l-L;D W=w[a]+w[b];if(W<=0)return;
  D s=-C/(W+(C>0?at:ac))/l;x[3*a]+=w[a]*s*d0;x[3*a+1]+=w[a]*s*d1;x[3*a+2]+=w[a]*s*d2;x[3*b]-=w[b]*s*d0;x[3*b+1]-=w[b]*s*d1;x[3*b+2]-=w[b]*s*d2;}
// P: kare başına basınç; G: kare başına yerçekimi (y); out: kare sayısı*nv*3
void sim(int nv,D*x,D*v,const D*w,int nt,const int*T,int ne,const int*E,const D*L,int nb,const int*B,const D*LB,int nf,const D*P,const D*G,
 int sub,D dt,D at,D ac,D ab,D damp,D drag,D kz,float*out){
 static D px[600000],f[600000];D h=dt/sub,h2=h*h;at/=h2;ac/=h2;ab/=h2;D dm=exp(-damp*h);
 for(int k=0;k<nf;k++){for(int s=0;s<sub;s++){
  memset(f,0,sizeof(D)*3*nv);
  for(int t=0;t<nt;t++){int a=T[3*t],b=T[3*t+1],c=T[3*t+2];D e1[3],e2[3],n[3];for(int j=0;j<3;j++){e1[j]=x[3*b+j]-x[3*a+j];e2[j]=x[3*c+j]-x[3*a+j];}
   n[0]=e1[1]*e2[2]-e1[2]*e2[1];n[1]=e1[2]*e2[0]-e1[0]*e2[2];n[2]=e1[0]*e2[1]-e1[1]*e2[0];
   D q=P[k]/6.;
   if(drag>0){D A=sqrt(n[0]*n[0]+n[1]*n[1]+n[2]*n[2])+1e-9;D vn=0;for(int j=0;j<3;j++)vn+=(v[3*a+j]+v[3*b+j]+v[3*c+j])/3.*n[j]/A;q-=drag*vn/6.;}
   for(int j=0;j<3;j++){f[3*a+j]+=q*n[j];f[3*b+j]+=q*n[j];f[3*c+j]+=q*n[j];}}
  for(int i=0;i<nv;i++){for(int j=0;j<3;j++){int m=3*i+j;v[m]+=h*w[i]*f[m];if(j==1)v[m]+=h*G[k];if(j==2)v[m]-=h*kz*x[m];v[m]*=dm;px[m]=x[m];x[m]+=h*v[m];}}
  if(s&1){for(int e=0;e<ne;e++)dist(x,w,E[2*e],E[2*e+1],L[e],ac,at);for(int e=0;e<nb;e++)dist(x,w,B[2*e],B[2*e+1],LB[e],ab,ab);}
  else{for(int e=nb-1;e>=0;e--)dist(x,w,B[2*e],B[2*e+1],LB[e],ab,ab);for(int e=ne-1;e>=0;e--)dist(x,w,E[2*e],E[2*e+1],L[e],ac,at);}
  for(int m=0;m<3*nv;m++)v[m]=(x[m]-px[m])/h;}
  for(int m=0;m<3*nv;m++)out[(long)k*3*nv+m]=(float)x[m];}
}
