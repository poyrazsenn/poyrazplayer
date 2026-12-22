#version 460 core
#include "acilis_ortak.glsl"
// BLOK — düz renk, büyük harf, hız
const float DUR=2.75,H1=.30,H2=.66,GO=1.92,EN=2.64;
const vec3 TUR=vec3(1.,.40,.13),KOY=vec3(.055,.045,.050);
void main(){HAZIR float t=T*DUR,a2=max(t-H2,0.),a1=max(t-H1,0.),hit=step(H2,t);
 float e=seg(H2+.26,1.36,t);e=e<.5?8.*e*e*e*e:1.-pow(-2.*e+2.,4.)*.5;
 float z1=mix(6.2,3.5,1.-exp(-a2*13.))*(1.-.05*seg(H2+.05,H2+.4,t));
 kamera(s,pt,t,t<H2?3.5:z1,e,GO,EN,0.,p,ps,zoom,aa,dv);
 vec3 col=BG;
 if(t<H2){ // üçgen önce sıçrar, sonra ekranı turuncuya boyar
  float g=seg(.47,H2,t);float k=smoothstep(.0,.13,t-.18);k=k*(1.+.35*exp(-a1*12.)*sin(min(a1*28.,3.1416)));
  k=max(k*1.35-.18*sin(3.1416*seg(.40,.52,t)),0.)*exp(4.4*g*g*g);
  vec2 q=p-C;float an=(1.-seg(.18,.40,t));an=an*an*an*-2.1;q=mat2(cos(an),-sin(an),sin(an),cos(an))*q;float m=tk(q+C),w=aa/4.56;
  col=mix(mix(ACC,TUR,seg(.44,.60,t)),col,smoothstep(-w,w,m-k));
 }else{
  col=TUR;
  // arkada akan dev yazı satırları
  float fo=1.-smoothstep(1.05,1.5,t);
  if(fo>0.){float ca=.978,sa=-.208;vec2 q=mat2(ca,-sa,sa,ca)*s;q/=1.+.10*a2;float rh=74.,r=floor(q.y/rh+.5);float dir=mod(r,2.)*2.-1.;
   float per=XR+70.;vec2 u=vec2(q.x/.74+dir*(1300.*(1.-exp(-a2*2.6))+60.*a2)+r*173.,(q.y-r*rh)/.74+50.);u.x=mod(u.x,per)+10.;float g=pf(u);
   #define H(I,X,W,A) {vec2 z=vec2(u.x-X+13.,u.y-2.);if(z.x>0.&&z.x<W+26.&&z.y>0.&&z.y<TR)g=min(g,yz(z,A));}
   HARFLER
   #undef H
   float ap=smoothstep(0.,.12,a2-abs(r)*.018);float w=1./(pt*.74);col=mix(col,vec3(.93,.31,.075),(1.-smoothstep(-w,w,g))*fo*ap);}
  col*=1.-.10*dot(uv-.5,uv-.5)*2.;
  // harfler satırın altından yukarı fırlar
  #define H(I,X,W,A) {float st=H2+.34+I*.036,u=seg(st,st+.40,t);if(u>0.){float o=1.-pow(1.-u,4.);o+=.10*sin(u*3.1416)*(1.-u);vec2 q=vec2(p.x-X+13.,p.y-2.-(1.-o)*104.);if(q.x>0.&&q.x<W+26.&&q.y>0.&&q.y<TR){\
   float g=yz(q,A);float ms=1.-smoothstep(-aa,aa,p.y-108.);col=mix(col,KOY,(1.-smoothstep(-aa,aa,g))*mix(ms,1.,step(1.,u)));}}}
  HARFLER
  col=mix(col,vec3(1.,.95,.88),exp(-a2*16.)*.8);
  float g=pf(p);col=mix(col,KOY,1.-smoothstep(-aa,aa,g));
  float h=hole(p);col=mix(col,TUR,(1.-smoothstep(-aa,aa,h)));
  float pop=smoothstep(0.,.10,a2)*(1.+.5*exp(-a2*8.)*sin(min(a2*22.,3.1416)));
  pencere(col,A,p,aa,dv,pop-.0001,vec3(1.,.95,.86));
 }
 fragColor=son(col,A,0.,t,EN);}
