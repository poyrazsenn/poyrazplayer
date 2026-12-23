// YILBAŞI 2028 — film şeridi geri sayımı: 3, 2, 1 → P, konfeti
const float DUR=4.6,H3=.12,H22=.62,H1=1.12,H2=1.62,GO=3.66,EN=4.50;
const float MW8=627.06;
const vec3 KR=vec3(1.,.945,.84);
float rr(vec2 p,vec2 h,float r){vec2 d=abs(p)-h+r;return length(max(d,0.))+min(max(d.x,d.y),0.)-r;}
float sg(vec2 p,vec2 a,vec2 b){p-=a;b-=a;return length(p-b*clamp(dot(p,b)/dot(b,b),0.,1.));}
// rakamlar P ile aynı ölçüde: 14–86 arası yükseklik
float r3(vec2 p){float u=abs(rr(p-vec2(49.,35.75),vec2(19.,14.25),14.25))-7.5,a=abs(rr(p-vec2(49.,64.25),vec2(20.5,14.25),14.25))-7.5;
 u=max(u,min(p.y-33.,45.-p.x));a=max(a,min(67.-p.y,45.-p.x));return min(u,a);}
float r2(vec2 p){float u=abs(rr(p-vec2(50.,37.),vec2(19.5,15.5),15.5))-7.5;u=max(u,p.y-37.);u=max(u,min(p.y-33.,50.-p.x));
 float k=max(dot(p-vec2(70.,36.),vec2(.80,.60))-7.2,-dot(p-vec2(69.,36.),vec2(.80,.60))-7.8);
 vec2 A=vec2(69.5,37.),B=vec2(34.,77.);float d=max(sg(p,A,B)-7.7,p.y-86.);d=max(d,23.-p.x);return min(min(u,d),box(p,vec2(50.,78.5),vec2(27.,7.5)));}
float r1(vec2 p,float f){p.x-=19.;float g=box(p,vec2(31.,50.),vec2(9.,36.));vec2 q=p-vec2(31.,14.);float b=max(max(dot(q,vec2(-.52,-.854)),dot(q,vec2(.52,.854))-15.5),max(-q.x-9.-17.*f,q.x));return f>.01?min(g,b):g;}
vec3 lev(float k){return k>2.5?vec3(.86,.15,.13):k>1.5?vec3(.02,.42,.45):vec3(.98,.68,.13);}
float rak(float k,vec2 p,float f){return k>2.5?r3(p):k>1.5?r2(p):r1(p,f);}
vec3 kc(float h){return h<.24?vec3(.93,.20,.17):h<.46?vec3(.05,.60,.61):h<.70?vec3(1.,.72,.20):h<.87?KR:vec3(.98,.47,.56);}
vec3 kare(float k,vec2 s,float a,float f,float dx,float ac){ // tek renkli kare ve üstündeki rakam
 vec3 c=lev(k);c*=1.05-.34*dot(s/vec2(330.,520.),s/vec2(330.,520.));
 float l=min(abs(s.x),abs(s.y));c=mix(c,KR,.30*(1.-smoothstep(.4,1.2,l)));
 float z=4.7*(1.+.085*exp(-a*9.)*cos(a*24.))*(1.+.05*ac);vec2 p=(s-vec2(dx,0.))/z+50.;float w=.8/(pt*z);
 float sh=rak(k,p-vec2(3.2,3.6),f);c=mix(c,lev(k)*vec3(.46,.42,.50),1.-smoothstep(-w,w,sh));
 float d=rak(k,p,f);vec3 r=k>1.5?KR:mix(mix(vec3(.30,.035,.09),vec3(.95,.24,.10),smoothstep(0.,.45,ac)),vec3(1.,.98,.92),smoothstep(.30,.85,ac));return mix(c,r,1.-smoothstep(-w,w,d));}
void main(){hazir();float t=T*DUR,a2=max(t-H2,0.),hit=step(H2,t),hw=.5*R.x/pt,hh=.5*R.y/pt;vec3 col;vec2 s0=s;
 float e=seg(H2+.20,2.62,t);e=1.-pow(1.-e,3.6);e*=smoothstep(0.,.2,t-H2-.14);float zk=1.-pow(1.-seg(H2,H2+.42,t),3.);
 kamera(t,mix(4.7,2.5,zk)*(1.+.05*exp(-a2*8.)*sin(a2*26.)*hit),e,GO,EN,-26.*e);
 float fr=floor(t*24.),son_=max(max(H3*step(H3,t),H22*step(H22,t)),H1*step(H1,t)),al=t-son_;
 if(t<H2){
  // kapı titremesi ve kare atlaması
  vec2 q=s+vec2(h1(fr)-.5,h1(fr+40.)-.5)*1.6;q.y+=-16.*exp(-al*20.)*step(.1,t);
  float k=t<H22?3.:t<H1?2.:1.,w0=t<H22?H22:H1,w=k<1.5?0.:ss(seg(w0-.30,w0,t));
  float ac=seg(H2-.20,H2,t);ac*=ac;
  col=kare(k,q,al,1.-ac,-98.7*ac*step(k,1.5),ac*step(k,1.5));
  if(w>0.){float an=atan(q.x,-q.y)/6.28318;an=an<0.?an+1.:an;if(an<w)col=kare(k-1.,q,9.,1.,0.,0.);
   vec2 h=vec2(sin(w*6.28318),-cos(w*6.28318));float pr=dot(q,h),pd=q.x*h.y-q.y*h.x;
   col*=1.-.42*step(0.,pr)*step(0.,-pd)*exp(pd/26.)*(1.-smoothstep(.92,1.,w));col=mix(col,KR,(1.-smoothstep(1.4,2.4,abs(pd)))*step(0.,pr));}
  // toz, çizik, titreme
  for(int i=0;i<3;i++){float f=float(i);vec2 c=(vec2(h1(fr+f*7.),h1(fr*1.3+f*11.))-.5)*vec2(2.*hw,2.*hh);vec2 d=q-c;float rd=1.+2.4*h1(fr+f*3.);col=mix(col,vec3(.12,.04,.05),(1.-smoothstep(rd*.6,rd,length(d*vec2(1.,.6+f*.3))+noi(d.y*2.)*.8))*step(.45,h1(fr*2.1+f))*.75);}
  {float g=floor(t*8.),x=(h1(g*3.1)-.5)*2.*hw+sin(s.y*.01+g)*1.5;col+=KR*.22*(1.-smoothstep(.2,1.,abs(s.x-x)))*step(.4,h1(g+.5))*step(.35,noi(s.y*.02+g*5.));}
  col*=(.965+.05*h1(fr+9.));col+=(hash(floor(fc/max(pt*.8,1.))+fr*3.1)-.5)*.075;
  col=mix(col,vec3(1.,.97,.88),ac*ac*.55);
  col=mix(BG,col,smoothstep(0.,.10,t)*(t<.07?.55+.45*step(.035,t):1.));
 }else{
  // gece: sıcak ışık ve uzak ışıklar
  vec2 g=s/vec2(300.,420.);col=mix(vec3(.050,.018,.085),vec3(.022,.012,.045),clamp(length(g),0.,1.));
  col+=vec3(.42,.12,.10)*exp(-dot(s/vec2(250.,190.),s/vec2(250.,190.)))*(.55+1.3*exp(-a2*2.6));
  for(int i=0;i<4;i++){float f=float(i),sc=96.+f*46.;vec2 b=(s+vec2(sin(t*.4+f)*8.,-t*(6.+f*3.)-f*63.))/sc,id=floor(b),c=fract(b)-.5-(vec2(hash(id+f*5.),hash(id+f*9.+20.))-.5)*.5;
   float kk=hash(id+f+3.);col+=mix(vec3(1.,.55,.22),kc(kk*1.6-.6),.45)*exp(-dot(c,c)*(46.+60.*kk))*step(.50,kk)*(.16+.08*sin(t*3.+kk*30.))*smoothstep(0.,.8,a2);}
  float KA=1.-smoothstep(.30,.8,dv);
  // yukarıdan açılan kâğıt şeritler
  for(int i=0;i<6;i++){float f=float(i),x0=(f-2.5)*hw*.37+(h1(f+2.)-.5)*22.,L=hh*(.34+.40*h1(f*3.+1.)),hd=-hh+L*(1.-pow(1.-seg(.10+.05*f,.95+.07*f,a2),3.))*1.0;
   float sw=sin(t*1.7+f*2.)*4.,kq=.052+.014*h1(f),ph=s.y*kq-t*1.5+f*1.9,yk=smoothstep(-hh,-hh+80.,s.y);float x=x0+sw*yk+(6.+5.*yk)*sin(ph),wd=2.4+2.4*abs(cos(ph*.5+f));
   float m=(1.-smoothstep(wd-.6,wd+.6,abs(s.x-x)/sqrt(1.+.35*cos(ph)*cos(ph))))*(1.-smoothstep(hd-1.,hd+1.,s.y))*step(.001,a2-.10);
   vec3 c=kc(fract(f*.37+.1))*(.50+.62*smoothstep(-.7,.7,cos(ph)));col=mix(col,c,m*KA);}
  // uzaktaki konfeti
  for(int i=0;i<3;i++){float f=float(i),sc=40.+f*17.,v=66.+f*30.;vec2 b=(s+vec2(sin(t*1.1+f*2.+s.y*.014)*10.,-t*v-f*71.))/sc,id=floor(b),c=(fract(b)-.5-(vec2(hash(id+f*7.),hash(id+f*3.+50.))-.5)*.55)*sc;
   float kk=hash(id+f+23.),an=kk*20.+t*(2.+kk*3.);c=mat2(cos(an),-sin(an),sin(an),cos(an))*c;vec2 h=vec2(1.7+f*.6,.4+(2.6+f*.9)*abs(cos(t*(4.+kk*4.)+kk*40.)));
   float m=(1.-smoothstep(0.,1.,box(c,vec2(0.),h)))*step(.50,kk)*smoothstep(0.,60.,-hh+(a2-.35)*430.-s.y);col=mix(col,kc(fract(kk*7.3))*(.45+.16*f+.35*step(0.,cos(t*(4.+kk*4.)+kk*40.))),m*KA);}
  // renkli kareler parçalanıp dışarı savrulur
  {float r=length(s),an=atan(s.y,s.x)/6.28318+.5+.012,n=21.,id=floor(an*n),rd=h1(id*3.7+1.),u=clamp(a2/(.34+.30*rd),0.,1.),ri=(1.-pow(1.-u,2.4))*(hh*1.5)*step(.0001,a2)-6.;
   float edge=r-ri-abs(fract(an*n)-.5)*r*.12;vec3 c=lev(mod(id,3.)+1.)*(.80+.34*h1(id+9.));c*=1.-.35*exp(-max(edge,0.)/30.)*0.;
   col*=1.-.55*exp(-max(-edge,0.)/24.)*step(edge,0.)*(1.-u);col=mix(col,c,smoothstep(-1.,1.,edge)*(1.-step(1.,u)));}
  // patlayan konfeti
  float ka=1.-smoothstep(1.2,1.9,a2);if(ka>0.)for(int i=0;i<5;i++){float f=float(i),n=17.+f*6.;vec2 q=s-vec2(0.,(70.+f*24.)*a2*a2);float r=length(q),an=atan(q.y,q.x)/6.28318+.5,x=an*n+f*.37,id=mod(floor(x),n),rd=h1(id*1.7+f*13.),rk=h1(id*4.3+f*29.+2.);
   float R0=(26.+440.*rk*(.55+.45*rk))*(1.-exp(-a2*(2.4+1.8*rd)))*1.15;vec2 d=vec2((fract(x)-.5-(rd-.5)*.5)*6.28318*r/n,r-R0);float q1=rd*30.+a2*(5.+7.*rd);d=mat2(cos(q1),-sin(q1),sin(q1),cos(q1))*d;
   float fl=cos(a2*(9.+8.*rd)+rd*50.);vec2 h=vec2(2.6+1.8*rd,.5+(4.2+2.6*rd)*abs(fl));col=mix(col,kc(h1(id*5.1+f*2.))*(.72+.38*step(0.,fl)),(1.-smoothstep(-.2,.9,box(d,vec2(0.),h)))*ka);}
  // yazının arkası okunur kalsın
  {vec2 q=(s-vec2(0.,-18.))/vec2(225.,64.);float w=e*(1.-dv);col*=1.-.62*w*exp(-dot(q,q)*1.2);col+=vec3(.40,.13,.07)*w*exp(-dot(q,q)*1.1)*.40;}
  col+=vec3(1.,.86,.62)*exp(-a2*9.)*(.16+.62*exp(-length(s)/170.));
  #define H(I,X,W,A) {float st=H2+.26+I*.055,u=seg(st,st+.50,t);if(u>0.){float o=1.+2.4*pow(u-1.,3.)+1.4*pow(u-1.,2.);vec2 q=vec2(p.x-X+13.,p.y-2.-(1.-o)*52.);if(q.x>1.&&q.x<W+25.&&q.y>0.&&q.y<TR-1.){\
   float g=yz(q,A),a=smoothstep(0.,.22,u);vec3 c=mix(vec3(1.,.985,.94),vec3(1.,.80,.46),seg(26.,96.,p.y));c=mix(c,kc(h1(I*3.3+.4)),pow(1.-u,1.3)*.85);\
   col=mix(col,vec3(.07,.015,.05),(1.-smoothstep(-1.,2.4,yz(vec2(max(q.x-1.6,1.),max(q.y-2.6,0.)),A)))*a*.55);\
   col=mix(col,c,(1.-smoothstep(-aa,aa,g))*a);}}}
  HARFLER
  // P: 1'in gövdesi yerinde kalır, karnı dışarı fırlar
  {float bu=seg(0.,.26,a2),bo=1.+2.7*pow(bu-1.,3.)+1.7*pow(bu-1.,2.);vec2 q=p;if(q.x>31.)q.x=31.+(q.x-31.)/max(bo,.30);
   float d=min(box(p,vec2(31.,50.),vec2(9.,36.)),dis(q)),h=hole(q);col+=vec3(1.,.62,.30)*exp(-max(d,0.)/10.)*(.10+.7*exp(-a2*4.))*(1.-dv);
   col=mix(col,vec3(.07,.015,.05),(1.-smoothstep(-1.,2.4,dis(q-vec2(1.6,2.6))))*.45*(1.-dv));
   vec3 c=mix(vec3(1.,.985,.94),vec3(1.,.80,.46),seg(26.,96.,p.y));c=mix(c,vec3(1.),exp(-a2*4.));col=mix(col,c,1.-smoothstep(-aa,aa,d));
   col=mix(col,vec3(.10,.02,.05),(1.-smoothstep(-aa,aa,h))*smoothstep(.05,.14,a2));}
  // Mutlu yıllar 2028
  {float K=.60,cx=.5*(22.+XR);vec2 q=vec2((p.x-cx)/K+MW8*.5,(p.y-158.)/K+60.);float u=seg(H2+.98,H2+1.6,t);if(u>0.&&q.x>0.&&q.x<MW8&&q.y>1.&&q.y<TR-1.){float g=(texture2D(YAZI,vec2(q.x/TW,(q.y+TR)/TH)).r-.5)*24.;
    col=mix(col,vec3(1.,.93,.80),(1.-smoothstep(-aa/K,aa/K,g))*smoothstep(0.,.18,u*1.2-q.x/MW8));}}
  {float a=max(a2-.10,0.),pp=step(.10,a2)*(1.-exp(-a*14.)*cos(a*22.))-.0001;col+=ACC*exp(-max(tk(p)-1.,0.)*1.1)*step(1.,tk(p))*(.10+.5*exp(-a*4.))*step(.10,a2)*(1.-dv);col=pencere(col,pp,mix(ACC,vec3(1.),.6*exp(-a*4.)));}
  // öne düşen iri konfeti
  for(int i=0;i<2;i++){float f=float(i),sc=128.+f*70.,v=150.+f*80.;vec2 b=(s*(1.+dv*1.5)+vec2(sin(t*.9+f*3.)*14.,-t*v-f*177.))/sc,id=floor(b),c=(fract(b)-.5-(vec2(hash(id+f*11.),hash(id+f*5.+70.))-.5)*.5)*sc;
   float kk=hash(id+f+41.),an=kk*30.+t*(1.5+kk*2.);c=mat2(cos(an),-sin(an),sin(an),cos(an))*c;float fl=cos(t*(3.+kk*4.)+kk*40.);vec2 h=vec2(4.2+f*2.4,.8+(6.4+f*3.4)*abs(fl));float bl=1.+f*2.2;
   col=mix(col,kc(fract(kk*9.7))*(.70+.40*step(0.,fl)),(1.-smoothstep(-bl,bl,box(c,vec2(0.),h)))*step(.62,kk)*smoothstep(0.,80.,-hh+(a2-.25)*620.-s.y)*(.94-.16*f)*KA);}
 }
 // film şeridinin kenarları
 {float bw=23.,ot=bw*1.6*ss(seg(H2,H2+.28,t)),x=hw-abs(s.x)+ot;float kay=(1.-exp(-al*16.))*34.*3.+t*20.;float y=mod(s.y+kay,34.)-17.;
  float in_=1.-smoothstep(bw-.6,bw+.6,x);vec3 b=vec3(.055,.022,.045);float h=rr(vec2(x-bw*.5,y),vec2(5.6,8.4),2.8);b=mix(b,vec3(1.,.93,.78)*(.92+.08*h1(fr)),1.-smoothstep(-.5,.5,h));
  col=mix(col,b*smoothstep(0.,.10,t),in_*step(a2,.4));}
 col=min(col,1.15);col+=(hash(fc+t*53.)-.5)*.012;gl_FragColor=vec4(son(col,t,EN),1.);}
