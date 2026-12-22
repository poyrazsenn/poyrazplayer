#version 460 core
#include "acilis_ortak.glsl"
// PARLAMA — varsayılan: ışık P'nin kenarını dolaşır, vuruşta huzmeler, harf harf yazı
const float DUR=2.95,H1=.30,H2=.66,GO=2.05,EN=2.84;
void main(){HAZIR float t=T*DUR,a1=max(t-H1,0.),a2=max(t-H2,0.),hit=step(H2,t),s0=seg(H1,H2,t);
 // ── kamera: P tek başına → yazı açılırken geri çekilir → üçgenin içine dalar
 float e=seg(H2+.05,1.42,t);e=1.-pow(1.-e,4.);e*=smoothstep(0.,.10,t-H2-.03);
 float z1=2.45*(1.-.10*ss(seg(0.,H2,t)))*(1.+.07*exp(-a2*9.)*cos(a2*24.)*hit);
 kamera(s,pt,t,z1,e,GO,EN,0.,p,ps,zoom,aa,dv);
 float d=dis(p),h=hole(p),full=max(d,-h),m=tk(p),in_=1.-smoothstep(-aa,aa,full);
 float n=hash(fc+floor(t*60.)*3.7);
 vec3 col=BG;
 // ── arkadaki ışık: üçgenden, vuruşta bütün harften saçılan huzmeler
 float pre=pow(s0,2.2)*(1.-hit),post=hit*exp(-a2*2.3);float pw=pre*.75+post*1.9;
 if(pw>.004){float sum=0.;float reach=mix(.72,.93,max(s0*s0,hit));
  for(int i=0;i<30;i++){float k=(float(i)+n)/30.;vec2 q=C+(p-C)*(1.-reach*k);
   float src=hit>.5?1.-smoothstep(-.4,.4,dis(q)):1.-smoothstep(.85,1.15,tk(q));sum+=src*(1.-k*.80);}
  sum/=30.;float ln=length(p-C)*zoom/320.;float an=atan(p.y-C.y,p.x-C.x);
  float str=.62+.38*sin(an*7.+1.3)*sin(an*13.-.6);
  vec3 tint=mix(vec3(1.,.70,.36),vec3(1.,.27,.16),smoothstep(.02,.50,ln));tint=mix(tint,vec3(.72,.10,.52),smoothstep(.40,1.15,ln));
  vec3 ry=tint*sum*str*pw*1.5+tint*sum*sum*pw*.35;col+=(1.-exp(-ry*1.25))*vec3(.96,.88,.86);}
 // yazının arkasında kalan ılık ışık
 {vec2 q=(s-vec2(0.,4.))/vec2(230.,120.);float w=hit*(.55+.45*exp(-a2*2.))*(1.-dv);
  col+=(vec3(.34,.075,.10)*exp(-dot(q,q)*1.6)+vec3(.13,.03,.13)*exp(-dot(q,q)*.45))*w;}
 // yatay mercek parlaması
 {float y=abs(s.y-ps.y),x=abs(s.x-ps.x),w=hit*exp(-a2*4.6);col+=vec3(1.,.50,.26)*w*exp(-y/1.6)*exp(-x/210.)*.9+vec3(.9,.20,.34)*w*exp(-y/16.)*exp(-x/260.)*.42;}
 // ── harfler: P'nin arkasından çıkar, sıcak gelir, yerine oturunca beyazlaşır
 if(hit>.5){
  #define H(I,X,W,A) {float st=I<4.5?H2+.03+I*.07:H2+.05+I*.058;float u=seg(st,st+.42,t);if(u>0.){float o=1.-pow(1.-u,4.);\
   float xx=X-(1.-o)*(46.+I*7.);vec2 q=vec2(p.x-xx+13.,p.y-2.);if(q.x>0.&&q.x<W+26.&&q.y>0.&&q.y<TR){\
   float g=(texture(YAZI,vec2(A+q.x/TW,q.y/TH)).r-.5)*24.;float hot=pow(1.-u,1.6),bl=(1.-o)*5.;\
   float al=smoothstep(0.,.30,u);vec3 c=mix(INK,vec3(1.,.62,.30)*1.15,hot);\
   col+=vec3(1.,.36,.16)*exp(-max(g,0.)/3.4)*hot*.75*al*smoothstep(12.,7.,g);\
   col=mix(col,c,(1.-smoothstep(-aa-bl*.4,aa+bl,g))*al);}}}
  HARFLER
 }
 // ── P
 if(t<H2){ // karanlıkta duran harfin kenarını ışık dolaşır
  float an=atan(p.y-46.,p.x-48.),df=abs(mod(an-2.2+3.14159,6.28318)-3.14159)/3.14159;
  float head=s0*s0*1.12,lit=smoothstep(head+.01,head-.10,df),tip=exp(-abs(df-head)*16.)*smoothstep(0.,.1,s0)*(1.-smoothstep(.9,1.,s0));
  float ed=exp(-abs(full)/.55),gl=exp(-abs(full)/3.6);
  col=mix(col,BG*.55,in_*smoothstep(0.,.3,s0));
  col+=(vec3(1.,.52,.25)*(ed*1.0+gl*.22)*lit*(.35+.65*s0)+vec3(1.,.86,.66)*(ed*1.6+gl*.75)*tip);
  col+=in_*vec3(1.,.40,.20)*pow(s0,5.)*.8*exp(full/7.);
 }else{
  float hot=exp(-a2*5.);
  col+=vec3(1.,.62,.36)*exp(-a2*6.5)*exp(-max(d,0.)/3.2)*(1.-in_)*.55;
  // üstten gelen yumuşak ışık, harfe hacim verir
  vec3 c=INK*(1.-.10*smoothstep(20.,86.,p.y)*(1.-e));c=mix(c,vec3(1.),hot);
  col=mix(col,c,in_);
  col=mix(col,mix(BG*.8,ACC,.5*hot),(1.-smoothstep(-aa,aa,h)));
 }
 // yazının üzerinden geçen tek bir ışık
 {float x=p.x+p.y*.45,c=mix(-40.,XR+90.,seg(1.40,2.0,t));float g=exp(-q2((x-c)/16.))*step(1.40,t)*step(t,2.);
  float lum=min(col.r,min(col.g,col.b));col=mix(col,vec3(1.,.80,.56),g*.75*smoothstep(.5,.9,lum));}
 // ── oynat üçgeni: ilk o yanar, sonunda ana sayfaya açılan pencere olur
 {float on=smoothstep(0.,.06,t-H1+.05);if(on>0.){float w=aa/4.56,g=max(exp(-a2*3.4)*hit,exp(-a1*5.));
  float pop=on*(1.+.26*exp(-a2*8.)*sin(min(a2*30.,3.1416))+.45*exp(-a1*9.)*sin(min(a1*24.,3.1416)))-.0001;
  col+=ACC*(g*.55+.25*(1.-hit))*exp(-max(m-pop,0.)*.9)*step(pop,m)*(1.-in_);
  pencere(col,A,p,aa,dv,pop,mix(ACC,vec3(1.),g*.7));}}
 fragColor=son(col,A,(n-.5)*.018,t,EN);}
