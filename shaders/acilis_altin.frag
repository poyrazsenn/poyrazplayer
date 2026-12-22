#version 460 core
#include "acilis_ortak.glsl"
// ALTIN — film stüdyosu havası; harfler dönerek gelir
const float DUR=3.4,H1=.30,H2=.66,GO=2.48,EN=3.29;
vec3 metal(vec2 n,vec2 q,float wx,float LT){ // n: pah eğimi, q: harf içi konum
 vec3 N=normalize(vec3(n*1.25+vec2((q.x-wx)*.0032,(q.y-50.)*.0060),1.));vec3 r=reflect(vec3(0.,0.,-1.),N);
 float v=r.y*.9+.10*sin(q.x*.05+r.x*3.);
 vec3 c=v<0.?mix(vec3(.88,.55,.19),vec3(1.,.90,.62),smoothstep(0.,-.75,v)):mix(vec3(.50,.25,.075),vec3(.96,.62,.24),smoothstep(0.,.75,v));
 c=mix(c,vec3(.38,.18,.055),exp(-q2((v-.03)/.06))*.5);
 float l=r.x*.75-r.y*.55;c+=vec3(1.,.90,.68)*(exp(-q2((l-.52)/.13))*.85+exp(-q2((l+.70)/.10))*.35);
 float x=(q.x+q.y*.5-LT)/15.;c+=vec3(1.,.93,.78)*exp(-x*x)*(.75+1.2*length(n));
 return c*1.08;}
vec4 sahne(vec2 p,float t,float aa,float LT){ // rgb + örtme
 float a2=max(t-H2,0.),hit=step(H2,t),s0=seg(H1,H2,t);vec4 o=vec4(0.);
 if(hit>.5){
  #define H(I,X,W,A) {float st=H2+.10+I*.070,u=seg(st,st+.62,t);if(u>0.){float e=1.-pow(1.-u,3.),an=(1.-e)*1.5708,cs=max(cos(an),.03);\
   vec2 q=vec2((p.x-X-W*.5+(1.-e)*30.)/cs+W*.5+13.,p.y-2.);if(q.x>0.&&q.x<W+26.&&q.y>0.&&q.y<TR){float g=yz(q,A);if(g<1.){\
   vec2 gd=vec2(yz(q+vec2(.9,0.),A)-yz(q-vec2(.9,0.),A),yz(q+vec2(0.,.9),A)-yz(q-vec2(0.,.9),A))/1.8;\
   float b=1.-smoothstep(.3,4.6,-g);vec3 c=metal(gd*b+vec2(sin(an)*.75,0.),vec2(p.x,q.y+2.),320.,LT)*mix(.55,1.,cs);c+=vec3(1.,.85,.55)*exp(-q2((an-.55)/.28))*.55*step(.001,an);\
   float al=(1.-smoothstep(-aa/cs,aa/cs,g))*smoothstep(0.,.15,u);o=mix(o,vec4(c,1.),al);}}}}
  HARFLER
 }
 float g=pf(p);if(g<1.){float E=.35;vec2 gd=vec2(pf(p+vec2(E,0.))-pf(p-vec2(E,0.)),pf(p+vec2(0.,E))-pf(p-vec2(0.,E)))/(2.*E);
  float b=1.-smoothstep(.3,4.6,-g);vec3 c=metal(gd*b,p,52.,LT);
  float dark=mix(.05+.50*s0*s0,1.,hit);
  if(hit<.5){float x=(p.x+p.y*.5-LT)/13.;c=c*dark*(.12+1.5*exp(-x*x*.5));} else c*=1.+.9*exp(-a2*5.);
  o=mix(o,vec4(c,1.),1.-smoothstep(-aa,aa,g));}
 return o;}
void main(){HAZIR float t=T*DUR,a2=max(t-H2,0.),hit=step(H2,t),s0=seg(H1,H2,t);
 float e=seg(H2+.10,1.65,t);e=1.-pow(1.-e,3.5);e*=smoothstep(0.,.18,t-H2-.06);
 kamera(s,pt,t,mix(5.6,2.5,1.-pow(1.-seg(0.,H2+.35,t),2.6))*(1.+.05*exp(-a2*8.)*cos(a2*22.)*hit),e,GO,EN,0.,p,ps,zoom,aa,dv);
 float LT=hit<.5?mix(-60.,190.,ss(seg(.10,H2,t))):mix(-80.,XR+420.,seg(1.55,2.5,t));
 // fon: tepeden inen sıcak ışık
 vec2 q=s/vec2(260.,330.);float key=mix(.10*smoothstep(0.,.3,t),1.,hit)*(1.+.8*exp(-a2*4.));
 vec3 col=vec3(.030,.021,.016)+vec3(.30,.135,.045)*exp(-dot(q-vec2(0.,-.12),q-vec2(0.,-.12))*2.2)*key*.72;
 {float cx=abs(s.x+0.)/(70.+(s.y+422.)*.34);col+=vec3(.42,.23,.09)*exp(-cx*cx*2.)*exp(-(s.y+422.)/330.)*.34*key;}
 // zemin yansıması
 float fl=112.;if(p.y>fl){vec2 m=vec2(p.x+(hash(fc)-.5)*.9*(p.y-fl)*.10,2.*fl-p.y);float fd=exp(-(p.y-fl)/30.)*.30*(1.-smoothstep(0.,.35,dv));if(fd>.01){vec4 r=sahne(m,t,aa,LT);col=mix(col,r.rgb,r.a*fd);}
  col+=vec3(.30,.15,.05)*exp(-(p.y-fl)/2.4)*.22*key*(1.-dv);}
 // harflerin arkasındaki yumuşak gölge ve parıltı
 vec4 o=sahne(p,t,aa,LT);col+=vec3(1.,.55,.20)*exp(-max(dis(p),0.)/12.)*(.16+.30*exp(-a2*4.))*hit*(1.-dv);
 col=mix(col,o.rgb,o.a);
 col=mix(col,vec3(.035,.02,.012),1.-smoothstep(-aa,aa,hole(p)));
 // uçuşan altın tozu
 for(int i=0;i<4;i++){float f=float(i),sc=58.+f*34.;vec2 g=s*(1.+dv*2.)/sc+vec2(t*.10*(1.+f*.4)+f*3.1,-t*.16-f*5.3);vec2 id=floor(g),c=fract(g)-.5-(vec2(hash(id+f),hash(id+f+31.))-.5)*.7;
  float r=.010+.016*hash(id+77.),k=hash(id+13.);col+=vec3(1.,.72,.36)*smoothstep(r,r*.2,length(c))*step(.55,k)*(.35+.65*sin(t*5.+k*40.)*.5+.3)*key*.55*(1.-dv);}
 float on=smoothstep(0.,.06,t-H1+.05);float g=max(exp(-a2*3.)*hit,exp(-max(t-H1,0.)*4.));
 col+=ACC*on*exp(-max(tk(p)-1.,0.)*1.1)*(.18+.5*g)*step(1.,tk(p));
 pencere(col,A,p,aa,dv,on*(1.+.22*exp(-a2*8.)*sin(min(a2*30.,3.1416))*hit)-.0001,mix(ACC,vec3(1.),g*.7));
 fragColor=son(col,A,(hash(fc+t*77.)-.5)*.014,t,EN);}
