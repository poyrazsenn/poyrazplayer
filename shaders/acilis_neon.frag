#version 460 core
#include "acilis_ortak.glsl"
// NEON — duvarda yanan tabela
const float DUR=3.1,H1=.30,H2=.66,GO=2.20,EN=2.99;
const vec3 PEM=vec3(1.,.16,.46),BUZ=vec3(.22,.74,1.),SAR=vec3(1.,.66,.24);
const float K=.262;
float yak(float t,float t0,float sd){float a=t-t0;if(a<0.)return 0.;if(a<.17)return step(.45,h1(floor(a*42.)+sd))*.9;return 1.+.35*exp(-(a-.17)*7.);}
vec3 tup(float d,float w,vec3 c,float on){d=abs(d);float k=exp(-d*d/(w*w)),k2=exp(-d*d/(w*w*.22));
 return on*(c*k*1.15+vec3(1.,.95,.92)*k2*.95+c*exp(-d/(w*2.6))*.42)+vec3(.075,.08,.095)*exp(-q2((d-w*.55)/(w*.35)))*(1.-min(on,1.));}
void main(){HAZIR float t=T*DUR;
 float a2=max(t-H2,0.);
 kamera(s,pt,t,2.12*(1.+.05*ss(seg(0.,2.2,t))),0.,GO,EN,-34.,p,ps,zoom,aa,dv);
 float oT=yak(t,H1,3.),oP=yak(t,H2-.12,11.);oP*=1.-.55*step(1.62,t)*step(t,1.66);
 // tuğla duvar
 vec2 b=p/vec2(17.,6.6);float row=floor(b.y);b.x+=mod(row,2.)*.5;vec2 id=floor(b),f=fract(b);
 float ed=min(min(f.x,1.-f.x)*17.,min(f.y,1.-f.y)*6.6);float br=hash(id+7.);float gr=hash(floor(p*2.6))*.5+hash(floor(p*1.1)+9.)*.5;
 float al=mix(.30,.62+.38*br,smoothstep(.12,.62,ed))*(.80+.32*gr);
 float hi=smoothstep(.9,.35,abs(f.y*6.6-.9))*smoothstep(.2,.8,ed)*.25;
 // harfler
 vec2 tp=(p-vec2(52.,118.))/K+vec2(.5*(22.+XR),50.);
 vec3 yl=vec3(0.);float lit=0.;
 #define H(I,X,W,A) {float on=yak(t,H2+.14+I*.066,I*5.+2.);if(I>6.5&&I<7.5)on*=1.-.8*step(1.78,t)*step(t,1.81)-.8*step(1.85,t)*step(t,1.87);lit+=on/12.;vec2 q=vec2(tp.x-X+13.,tp.y-2.);if(q.x>0.&&q.x<W+26.&&q.y>0.&&q.y<TR){float g=yz(q,A);yl+=tup(g+2.6,2.5,BUZ,on)*smoothstep(11.5,6.,g);}}
 HARFLER
 {float on=yak(t,H2+.08,29.);lit+=on/12.;yl+=tup(pf(tp)+2.6,2.5,BUZ,on);}
 float d=dis(p),fu=pf(p);
 // duvara vuran ışık
 float tb=box(p,vec2(52.,118.),vec2(72.,5.));
 vec3 L=PEM*oP*(.62*exp(-max(d,0.)/15.)+.20*exp(-max(d,0.)/55.))+SAR*oT*(.50*exp(-length(p-C)/13.)+.10*exp(-length(p-C)/50.))+BUZ*lit*(.50*exp(-max(tb,0.)/11.)+.16*exp(-max(tb,0.)/45.));
 vec3 col=vec3(.020,.021,.032)*al+L*al*.95+L*hi*.8;
 // tabelanın duvardaki gölgesi
 float sh=smoothstep(3.5,0.,abs(pf(p-vec2(1.6,2.6))+3.));col*=1.-.45*sh;
 col+=tup(fu+3.,2.1,PEM,oP)+yl;
 col+=tup((tk(p)-1.)*4.56+.2,1.15,SAR,oT)*(1.-smoothstep(0.,.25,dv));
 // vuruşta kısa parlama
 col+=PEM*exp(-a2*8.)*step(H2,t)*.35*exp(-length(p-C)/60.);
 float vg=1.-.35*dot(uv-.5,uv-.5)*2.;col=1.-exp(-col*1.35*vg);
 if(dv>0.){float o=smoothstep(.05,.3,dv),w=aa/4.56,m=tk(p);vec3 k=col;float A2=1.;pencere(k,A2,p,aa,dv,1.,mix(col,SAR,.6));
  col=mix(col,k,o);A=mix(1.,A2,o);col+=SAR*o*exp(-abs(m-1.)*9.)*(1.-smoothstep(.6,.95,dv))*.8;}
 fragColor=son(col,A,(hash(fc+t*91.)-.5)*.014,t,EN);}
