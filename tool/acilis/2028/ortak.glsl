precision highp float;
uniform vec2 R; uniform float T; uniform vec3 ACC; uniform sampler2D HOME; uniform sampler2D YAZI;
const vec3 INK=vec3(.961,.961,.969), BG=vec3(.043,.043,.051);
//HARFLER
float seg(float a,float b,float t){return clamp((t-a)/(b-a),0.,1.);}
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
float yz(vec2 q,float A){return (texture2D(YAZI,vec2(A+q.x/TW,q.y/TH)).r-.5)*24.;}
vec2 fc,uv,s,ps,p;float pt,zoom,aa,dv,ZF;
void hazir(){fc=vec2(gl_FragCoord.x,R.y-gl_FragCoord.y);uv=fc/R;pt=R.x/390.;s=(fc-.5*R)/pt;ZF=326./(XR-22.);}
// e: 0 = P tek başına, 1 = yazı açılmış; sonra üçgene dalış
void kamera(float t,float z1,float e,float GO,float EN,float yy){
 zoom=exp(mix(log(z1),log(ZF),e));dv=seg(GO,EN,t);float dz=dv*dv*(2.6-1.6*dv);
 ps=vec2(mix(0.,(52.-.5*(22.+XR))*ZF,e),yy)+(C-vec2(52.,50.))*zoom;
 zoom*=exp(5.45*dz);ps*=1.-ss(clamp(dv*1.55,0.,1.));p=(s-ps)/zoom+C;aa=.75/(pt*zoom);}
// üçgen: önce c rengi, dalışta ana sayfaya açılan pencere
vec3 pencere(vec3 col,float pop,vec3 c){float m=tk(p),w=aa/4.56;
 if(dv>0.){vec2 hu=(uv-.5)*mix(.74,1.,1.-pow(1.-dv,2.5))+.5;float o=smoothstep(.22,.55,dv);vec3 r=c;c=mix(c,texture2D(HOME,hu).rgb,o);
  c+=r*(1.-smoothstep(0.,.10,(pop-m)/max(pop,.01)))*(1.-smoothstep(.55,.95,dv))*o*.7;}
 return mix(c,col,smoothstep(-w,w,m-pop));}
vec3 son(vec3 col,float t,float EN){col=mix(col,texture2D(HOME,uv).rgb,seg(EN,EN+.09,t));return col;}
