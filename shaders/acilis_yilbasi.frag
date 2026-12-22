#version 460 core
#include "acilis_ortak.glsl"
// YILBAŞI — karlı gece, sıcak pencere, havai fişek
const float DUR=4.5,H1=.30,H2=.86,GO=3.46,EN=4.36;
vec3 fis(vec2 q,float a,float sd,vec3 c1,vec3 c2,float bo,float t){ // havai fişek: q patlama merkezine göre
 if(a<0.||a>1.9)return vec3(0.);q.y-=34.*a*a;float r=length(q);if(r>bo*1.5)return vec3(0.);float an=atan(q.y,q.x)/6.28318+.5;vec3 o=vec3(0.);
 for(int i=0;i<3;i++){float f=float(i),n=22.+f*7.,x=an*n+h1(sd+f)*9.,id=mod(floor(x),n);float rd=h1(id*1.7+sd+f*13.);
  float R0=bo*(.26+.24*f+.52*rd*rd+.10*h1(id+sd*2.))*(1.-exp(-a*3.4));float dy=(fract(x)-.5-(rd-.5)*.55)*6.28318*r/n,len=R0*(.10+.55*exp(-a*2.6));
  float w=.75+.6*exp(-a*3.);float ln=smoothstep(R0-len,R0,r)*step(r,R0+.5);float hd=exp(-(dy*dy+(r-R0)*(r-R0))/(w*w*5.));
  float tw=mix(1.,.45+.9*step(.45,h1(floor(t*26.)+id*3.1+f*7.)),smoothstep(.45,.9,a));
  float fd=exp(-a*1.55)*(1.-smoothstep(1.3,1.9,a));
  o+=(mix(c2,c1,ln)*ln*ln*exp(-dy*dy/(w*w))*.95+(c1*.5+.5)*hd*1.5)*fd*tw;}
 o+=c1*exp(-a*11.)*(exp(-r/9.)*2.2+exp(-r/60.)*.6)*smoothstep(1.5,1.,r/bo);o+=c2*exp(-a*2.4)*exp(-r/(bo*.8))*.10*smoothstep(1.5,1.,r/bo);return o;}
float cam_(float x,float base,float cw,float hh,float sd,float y,out float sn){ // çam silüeti: içerideyse 1
 float in_=0.;sn=0.;for(int j=-1;j<2;j++){float c=floor(x/cw)+float(j),h=hh*(.62+.38*h1(c+sd)),cx=(c+.5+(h1(c*2.3+sd)-.5)*.55)*cw,k=(y-(base-h))/h;if(k>0.&&k<1.2){float tr=fract(k*6.5),wd=cw*.62*(.10+k*.9)*(.36+.64*tr)*step(.012,k);
   float e=1.-smoothstep(-.9,.9,abs(x-cx)-wd-1.2*noi(y*.5+c*9.));if(e>in_){in_=e;}sn=max(sn,e*(1.-smoothstep(.0,.42,tr))*(.55+.45*h1(floor(k*6.5)+c)));}}return in_;}
void main(){HAZIR float t=T*DUR,a1=max(t-H1,0.),a2=max(t-H2,0.),hit=step(H2,t),s0=seg(H1,H2,t);
 float e=seg(H2+.12,2.0,t);e=1.-pow(1.-e,3.6);e*=smoothstep(0.,.2,t-H2-.06);
 kamera(s,pt,t,2.3*(1.-.06*ss(seg(0.,H2,t)))*(1.+.05*exp(-a2*8.)*cos(a2*22.)*hit),e,GO,EN,-26.,p,ps,zoom,aa,dv);
 vec2 b=s/(1.+1.3*dv*dv);b.y+=6.*sin(min(t,3.)*.5);
 // gökyüzü
 float hz=seg(-422.,250.,b.y);vec3 col=mix(vec3(.010,.018,.060),vec3(.070,.110,.260),hz*hz);col+=vec3(.30,.13,.13)*exp(-q2((b.y-215.)/105.))*.42;
 {vec2 g=b/15.;vec2 id=floor(g),c=fract(g)-.5-(vec2(hash(id),hash(id+9.))-.5)*.8;float k=hash(id+4.);col+=vec3(.8,.87,1.)*exp(-dot(c,c)*420.)*step(.80,k)*(.45+.4*sin(t*4.+k*70.))*(1.-hz*.9);}
 // havai fişekler
 vec3 ALT=vec3(1.,.70,.30),B=vec3(1.,.30,.24),D=vec3(.42,.68,1.),E=vec3(.50,1.,.66),F=vec3(1.,.42,.78);vec3 fw=vec3(0.);
 fw+=fis(b-vec2(0.,-46.),t-H2,1.,vec3(1.,.86,.56),ALT,255.,t);
 fw+=fis(b-vec2(-108.,-232.),t-1.28,5.,F,B,130.,t)+fis(b-vec2(112.,-262.),t-1.60,9.,D,vec3(.45,.35,1.),140.,t);
 fw+=fis(b-vec2(-20.,-300.),t-2.02,14.,ALT,B,150.,t)+fis(b-vec2(128.,-150.),t-2.36,21.,E,vec3(.2,.7,.9),105.,t);
 fw+=fis(b-vec2(-124.,-176.),t-2.68,27.,D,F,120.,t)+fis(b-vec2(46.,-250.),t-3.02,33.,vec3(1.,.86,.56),ALT,165.,t);
 col+=fw;
 float fl=hit*exp(-a2*2.6)+.55*(exp(-max(t-1.28,0.)*3.)*step(1.28,t)+exp(-max(t-1.60,0.)*3.)*step(1.60,t)+exp(-max(t-2.02,0.)*3.)*step(2.02,t)+exp(-max(t-2.68,0.)*3.)*step(2.68,t)+exp(-max(t-3.02,0.)*3.)*step(3.02,t));
 vec3 flc=vec3(1.,.66,.42)*fl;
 // orman ve karlı tepe
 float sn,x1=b.x*1.04+900.;float tr=cam_(x1,262.+8.*sin(x1*.013),34.,120.,3.,b.y,sn);col=mix(col,vec3(.070,.110,.225)+vec3(.13,.17,.27)*sn+flc*.05,tr);
 col=mix(col,vec3(.13,.18,.33)+flc*.07,smoothstep(-1.,1.,b.y-(256.+8.*sin(x1*.013)))*.92);
 float x2=b.x*1.12+500.+t*2.;tr=cam_(x2,338.+10.*sin(x2*.011+1.),62.,205.,17.,b.y,sn)*smoothstep(38.,92.,abs(b.x+8.*sin(t*.3)));
 col=mix(col,vec3(.022,.040,.090)+vec3(.24,.30,.42)*sn+flc*(.05+.24*sn),tr);
 {float hy=322.+13.*sin(b.x*.012+.6)+5.*sin(b.x*.031);float k=smoothstep(-1.2,1.2,b.y-hy);vec3 c=mix(vec3(.50,.60,.82),vec3(.11,.16,.32),seg(0.,105.,b.y-hy));c+=vec3(.95,.52,.24)*exp(-dot((b-vec2(0.,340.))/vec2(150.,52.),(b-vec2(0.,340.))/vec2(150.,52.)))*.26*(.4+.6*hit)+flc*.20;c+=(hash(floor(b*1.4))-.5)*.035;col=mix(col,c,k);}
 // ışık telleri
 for(int i=0;i<2;i++){float f=float(i),sg=f*2.-1.;float y0=-352.+f*26.,sag=44.+f*18.,x=b.x+sg*26.,yy=y0+sag*(1.-q2(x/215.))-sg*x*.10;col=mix(col,vec3(.02,.03,.05),(1.-smoothstep(.4,1.2,abs(b.y-yy)))*.8);
  float cw=31.,id=floor(x/cw+.5),bx=id*cw,by=y0+sag*(1.-q2(bx/215.))-sg*bx*.10+7.;vec2 d=vec2(x-bx,b.y-by);float c=mod(id+f*2.+20.,4.);vec3 lc=c<.5?vec3(1.,.72,.30):c<1.5?vec3(1.,.26,.22):c<2.5?vec3(.36,.95,.55):vec3(.38,.62,1.);
  float on=smoothstep(0.,.10,t-H2-.10-abs(id)*.075-f*.12)*(.78+.22*sin(t*5.+id*2.3));float r=length(d*vec2(1.25,.95));col=mix(col,lc*.16,(1.-smoothstep(3.4,4.4,r))*(1.-on));col+=on*(lc*exp(-r*r/16.)*1.1+vec3(1.,.96,.9)*exp(-r*r/5.)*.7+lc*exp(-r/11.)*.30);}
 // uzaktaki kar
 for(int i=0;i<6;i++){float f=float(i);if(i==4)break;float sc=17.+f*9.;vec2 g=(b+vec2(sin(t*.8+f*2.+b.y*.012)*9.,-t*(34.+f*17.)-f*91.))/sc;vec2 id=floor(g),c=fract(g)-.5-(vec2(hash(id+f*7.),hash(id+f*3.+50.))-.5)*.72;col+=vec3(.80,.88,1.)*smoothstep(.055,.012,length(c))*step(.42,hash(id+f+23.))*(.22+.10*f);}
 // yazı ve P arkasındaki sıcak ışık; okunurluk için fişekleri biraz bastırır
 {vec2 q=(s-vec2(0.,-22.))/vec2(225.,62.);float w=hit*e*(1.-dv);col*=1.-.50*w*exp(-dot(q,q)*1.3);col+=vec3(.50,.22,.07)*w*exp(-dot(q,q)*1.1)*.42;}
 float d=dis(p),fu=pf(p);col+=vec3(1.,.60,.28)*exp(-max(d,0.)/11.)*(hit*(.12+.75*exp(-a2*3.4))+.10*s0)*(1.-dv);
 // harfler
 #define KAR vec3(.93,.96,1.)
 if(hit>.5){
  #define H(I,X,W,A) {float st=H2+.16+I*.075,u=seg(st,st+.55,t);if(u>0.){float o=1.-pow(1.-u,4.);vec2 q=vec2(p.x-X+13.+(1.-o)*(44.+I*5.),p.y-2.+(1.-o)*sin(I*2.)*14.);if(q.x>1.&&q.x<W+25.&&q.y>0.&&q.y<TR-1.){\
   float g=yz(q,A),al=smoothstep(0.,.3,u),bl=(1.-o)*3.;float th=(5.2+3.*noi(q.x*.16+I*7.))*seg(st+.25,st+1.0,t);float cp=yz(vec2(q.x,min(q.y+th,TR-1.)),A);\
   vec3 c=mix(vec3(1.,.93,.74),vec3(1.,.66,.30),seg(30.,92.,p.y));c=mix(c,vec3(1.),pow(1.-u,1.5)*.8);c+=vec3(.35,.20,.08)*exp(-abs(g+1.6)/.9);\
   col+=vec3(1.,.55,.22)*exp(-max(g,0.)/3.6)*.42*al*smoothstep(12.,7.,g);\
   col=mix(col,vec3(.05,.05,.12),(1.-smoothstep(-1.,2.2,yz(vec2(q.x-1.,max(q.y-2.2,0.)),A)))*al*.45);\
   col=mix(col,mix(vec3(.66,.76,.95),KAR,smoothstep(0.,2.6,g)),(1.-smoothstep(-aa,aa+.5,cp))*al*step(.01,th));\
   col=mix(col,c,(1.-smoothstep(-aa-bl*.3,aa+bl,g))*al);}}}
  HARFLER
 }
 // P: karanlıkta karlı, penceresinde ışık yanıyor
 {float th=4.6+2.6*noi(p.x*.17+2.)+1.2*sin(p.x*.5);th*=smoothstep(21.,27.,p.x)*smoothstep(78.,66.,p.x)*.75+.25;float cp=dis(p+vec2(0.,th))-.6;
  float al=smoothstep(0.,.35,t);vec3 lg=mix(vec3(.16,.21,.36),KAR,max(hit,.25*s0));
  vec3 c=mix(vec3(1.,.93,.74),vec3(1.,.66,.30),seg(30.,92.,p.y));c+=vec3(.35,.20,.08)*exp(-abs(fu+1.6)/.9);c=mix(c,vec3(1.,.98,.92),exp(-a2*4.));
  vec3 dk=vec3(.030,.042,.085)+vec3(1.,.50,.18)*exp(-max(hole(p),0.)/(3.+5.*s0))*(.18+.75*s0*s0)*step(H1-.05,t)+vec3(.05,.07,.12)*exp(-abs(fu)/.7);
  float dr=step(d,8.);col=mix(col,mix(lg*vec3(.70,.79,.96),lg,smoothstep(0.,3.,d)),(1.-smoothstep(-aa,aa+.4,cp))*al*dr);
  col=mix(col,mix(dk,c,hit),(1.-smoothstep(-aa,aa,fu))*al);col=mix(col,vec3(.06,.035,.03),(1.-smoothstep(-aa,aa,hole(p)))*al);}
 // pencere
 float on=smoothstep(0.,.10,t-H1+.06),fk=.93+.07*sin(t*23.)*sin(t*9.);
 col+=vec3(1.,.58,.24)*on*exp(-max(tk(p)-1.,0.)*.8)*step(1.,tk(p))*(.30+.4*exp(-a1*4.))*(1.-hit*.6);
 pencere(col,A,p,aa,dv,on-.0001,mix(ACC,vec3(1.,.90,.68),.35)*fk);
 // yakındaki iri kar
 for(int i=0;i<3;i++){float f=float(i),sc=74.+f*52.;vec2 g=(s*(1.+dv*1.5)+vec2(sin(t*.9+f*3.+s.y*.006)*18.,-t*(92.+f*52.)-f*177.))/sc;vec2 id=floor(g),c=fract(g)-.5-(vec2(hash(id+f*11.),hash(id+f*5.+70.))-.5)*.6;float r=.030+.012*f,kr=smoothstep(r*1.5,r*.35,length(c))*step(.52,hash(id+f+41.))*(.62-.13*f)*(1.-smoothstep(.55,.9,dv));col=mix(col,vec3(.90,.95,1.),kr);A=mix(A,1.,kr);}
 col=min(col,1.2);col=col/(1.+max(col-.85,0.)*.6);
 fragColor=son(col,A,(hash(fc+t*53.)-.5)*.012,t,EN);}
