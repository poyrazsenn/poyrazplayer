// Açılış animasyonlarının ortak parçaları. Harflerin konumları ve yazi.png tool/acilis/yazi.py ile üretilir.
// Koordinatlar: P simgesi 100×100 birim (y aşağı), harfler aynı ölçekte P'nin sağında.
// Çıktı ön çarpımlı alfa: oynat üçgeni dalışta saydamlaşır, içinden gerçek uygulama görünür.
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec2 R;    // piksel boyutu
uniform float T;   // 0–1
uniform vec3 ACC;  // renk teması
uniform sampler2D YAZI; // harflerin uzaklık alanı
out vec4 fragColor;
const vec3 INK=vec3(.961,.961,.969), BG=vec3(.043,.043,.051);
const float XR=641.21;
#define HARFLER H(0.,79.50,58.65,0.00000) H(1.,135.29,56.47,0.09959) H(2.,190.59,38.97,0.19710) H(3.,227.93,56.08,0.27386) H(4.,282.84,53.51,0.37068) H(5.,353.70,63.20,0.46473) H(6.,415.71,25.91,0.56985) H(7.,440.40,56.08,0.63140) H(8.,493.29,56.47,0.72822) H(9.,546.90,56.57,0.82573) H(10.,602.25,38.97,0.92324)
const float TW=850.59,TH=113.53,TR=113.53;
float seg(float a,float b,float t){return clamp((t-a)/(b-a),0.,1.);}
float q2(float x){return x*x;}
float ss(float x){return x*x*(3.-2.*x);}
float box(vec2 p,vec2 c,vec2 h){vec2 d=abs(p-c)-h;return length(max(d,0.))+min(max(d.x,d.y),0.);}
const vec2 C=vec2(51.56,40.);
float tk(vec2 p){p-=C;p.y=abs(p.y);return max(-p.x/4.56,dot(p,vec2(.4592,.8883))/4.56);}
float hole(vec2 p){p-=vec2(52.2,40.);p.y=abs(p.y);return max(-p.x-8.2,dot(p,vec2(.4613,.8872))-7.75);}
float dis(vec2 p){return min(min(box(p,vec2(31,50),vec2(9,36)),box(p,vec2(43,40),vec2(13,26))),length(p-vec2(56,40))-26.);}
float pf(vec2 p){return max(dis(p),-hole(p));}
float hash(vec2 p){vec3 q=fract(vec3(p.xyx)*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float h1(float n){return fract(sin(n*127.1+3.7)*43758.5453);}
float noi(float x){float i=floor(x),f=fract(x);return mix(h1(i),h1(i+1.),f*f*(3.-2.*f));}
float yz(vec2 q,float A){return (texture(YAZI,vec2(A+q.x/TW,q.y/TH)).r-.5)*24.;}
#define ZF (326./(XR-22.))
#define HAZIR vec2 fc=FlutterFragCoord().xy,uv=fc/R;float pt=min(R.x/390.,R.y/760.);vec2 s=(fc-.5*R)/pt;vec2 p,ps;float zoom,aa,dv,A=1.;
// e: 0 = P tek başına, 1 = yazı açılmış; sonra üçgene dalış
void kamera(vec2 s,float pt,float t,float z1,float e,float GO,float EN,float yy,out vec2 p,out vec2 ps,out float zoom,out float aa,out float dv){
 zoom=exp(mix(log(z1),log(ZF),e));dv=seg(GO,EN,t);float dz=dv*dv*(2.6-1.6*dv);
 ps=vec2(mix(0.,(52.-.5*(22.+XR))*ZF,e),yy)+(C-vec2(52.,50.))*zoom;
 zoom*=exp(5.8*dz);ps*=1.-ss(clamp(dv*1.55,0.,1.));p=(s-ps)/zoom+C;aa=.75/(pt*zoom);}
// üçgen: önce c rengi, dalışta uygulamaya açılan pencere
void pencere(inout vec3 col,inout float A,vec2 p,float aa,float dv,float pop,vec3 c){float m=tk(p),w=aa/4.56,o=0.;vec3 k=c;
 if(dv>0.){o=smoothstep(.22,.55,dv);k=c*(1.-o)+c*(1.-smoothstep(0.,.10,(pop-m)/max(pop,.01)))*(1.-smoothstep(.55,.95,dv))*o*.7;}
 float ic=1.-smoothstep(-w,w,m-pop);col=mix(col,k,ic);A=mix(A,1.-o,ic);}
vec4 son(vec3 col,float A,float n,float t,float EN){float f=1.-seg(EN,EN+.09,t);return vec4(min(max(col+n*A,0.),1.)*f,A*f);}
