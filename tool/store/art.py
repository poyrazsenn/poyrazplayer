"""App Store ekran görüntüleri için uydurma yapımların görselleri: telifsiz, tamamen kodla çizilir.
Kullanım: python3 tool/store/art.py <yazı tipi klasörü> <çıktı klasörü>"""
import numpy as np, cv2, sys
def noise(h,w,scale,seed,oct=5,ax=(1,1)):
    r=np.random.default_rng(seed); o=np.zeros((h,w),np.float32); a=1;t=0
    for i in range(oct):
        gh=max(2,int(h/scale*2**i*ax[0])+2); gw=max(2,int(w/scale*2**i*ax[1])+2)
        o+=a*cv2.resize(r.random((gh,gw)).astype(np.float32),(w,h),interpolation=cv2.INTER_CUBIC); t+=a; a*=.5
    return o/t
def hexc(s): s=s.lstrip('#'); return np.array([int(s[i:i+2],16) for i in (0,2,4)],np.float32)/255
def vgrad(h,w,st):
    y=np.linspace(0,1,h); xs=[a for a,_ in st]; c=np.stack([np.interp(y,xs,[hexc(k)[i] for _,k in st]) for i in range(3)],-1)
    return np.repeat(c[:,None,:],w,1).astype(np.float32)
def mix(im,c,m): return im*(1-m[...,None])+(hexc(c) if isinstance(c,str) else c)*m[...,None]
def glow(im,x,y,r,c,s=1.):
    h,w=im.shape[:2]; Y,X=np.mgrid[0:h,0:w].astype(np.float32); d=np.hypot(X-x*w,Y-y*h)/(r*min(h,w)); return im+hexc(c)*(np.exp(-d*d)*s)[...,None]
def ridge(h,w,base,amp,seed,rough=5,scale=.8):
    r=np.random.default_rng(seed); x=np.zeros(w,np.float32);a=1
    for i in range(rough+3):
        n=int(2+w/(h*scale)*2**i*2)+2; x+=a*cv2.resize(r.random((1,n)).astype(np.float32),(w,1),interpolation=cv2.INTER_CUBIC if i<3 else cv2.INTER_LINEAR)[0]; a*=.5
    x=(x-x.mean())/x.std(); y=(base-amp*x)*h
    return np.clip((np.arange(h)[:,None]-y[None])/1.6+.5,0,1).astype(np.float32),y
def person(im,x,foot,H,c='#050507',soft=1.2,back=True):
    h,w=im.shape[:2]; m=np.zeros((h,w),np.float32); cx=x*w; fy=foot*h; s=H*h
    P=lambda pts:np.array([[cx+a*s,fy-b*s] for a,b in pts],np.int32)
    cv2.ellipse(m,(int(cx),int(fy-.925*s)),(int(.052*s),int(.068*s)),0,0,360,1,-1,cv2.LINE_AA)
    cv2.fillPoly(m,[P([(-.025,.87),(.025,.87),(.035,.83),(.115,.8),(.14,.74),(.15,.5),(.135,.4),(.11,.42),(.1,.6),(.115,.3),(.085,.28),(.075,0),(.02,0),(.008,.27),(-.008,.27),(-.03,0),(-.085,0),(-.09,.28),(-.12,.3),(-.1,.6),(-.115,.42),(-.14,.4),(-.15,.5),(-.14,.74),(-.115,.8),(-.035,.83)])],1,cv2.LINE_AA)
    return mix(im,c,cv2.GaussianBlur(m,(0,0),soft))
def fin(im,seed,vig=.45,grain=.022,blur=0):
    h,w=im.shape[:2]; Y,X=np.mgrid[-1:1:h*1j,-1:1:w*1j]; im=im*(1-vig*np.clip(np.hypot(X*.85,Y*.8)-.35,0,1))[...,None].astype(np.float32)
    b=cv2.GaussianBlur(np.clip(im-.6,0,2).astype(np.float32),(0,0),w*.025); im=im+b*.7
    g=np.random.default_rng(seed).normal(0,grain,(h,w)).astype(np.float32); g=cv2.GaussianBlur(g,(0,0),.7)*1.6; im=im+g[...,None]
    im=np.clip(im,0,1); im=im*im*(3-2*im)*.35+im*.65
    return np.clip(im*255,0,255).astype(np.uint8)
def kuzey(h,w):
    im=vgrad(h,w,[(0,'#1b3448'),(.45,'#6f94a6'),(.62,'#c3d2d3'),(1,'#93aab3')]); c=noise(h,w,h*.5,3,6,(1,.5)); im=mix(im,'#dfe8e8',np.clip((c-.5)*2.6,0,.75)); im=im*.8; im=glow(im,.68,.4,.4,'#ffe2b8',.16)
    for i,(b,a,col,f) in enumerate([(.56,.045,'#8fa9b4',.55),(.62,.055,'#5f7f8e',.5),(.71,.045,'#35505e',.45),(.84,.035,'#142530',.2)]):
        m,y=ridge(h,w,b,a,20+i); tx=noise(h,w,h*.09,40+i,5,(1,1.6)); sn=np.clip((tx-.5)*7,0,1)*np.clip(1-(np.arange(h)[:,None]-y[None])/(h*.13),0,1)*(.85 if i<3 else .25)
        L=mix(np.broadcast_to(hexc(col),(h,w,3)).copy(),'#eef4f5',sn.astype(np.float32)); im=im*(1-m[...,None])+L*m[...,None]
        fog=np.clip((np.arange(h)[:,None]-y[None])/(h*.12),0,1)*m*f*noise(h,w,h*.3,60+i); im=mix(im,'#c9d6d9',np.clip(fog*1.5,0,.8).astype(np.float32))
    return person(im,.44,.875,.13,'#0b1319')
def tuz(h,w):
    im=vgrad(h,w,[(0,'#5b2a2c'),(.4,'#c8653c'),(.6,'#f3b26a'),(1,'#e2935a')]); im=glow(im,.62,.45,.55,'#ffcf86',.5); Y,X=np.mgrid[0:h,0:w]; d=np.hypot(X-.62*w,Y-.44*h)/min(h,w); im=mix(im,'#fff0cc',np.clip((.13-d)*60,0,1).astype(np.float32))
    for i,(b,a,col) in enumerate([(.6,.012,'#c97a48'),(.68,.03,'#a4532f'),(.8,.045,'#5d2a1d')]):
        r=np.random.default_rng(80+i); x=np.arange(w)/h; y=(b+a*np.sin(x*3.1+i*2.2)+a*.5*np.sin(x*6.7+i))*h; m=np.clip((np.arange(h)[:,None]-y[None])/1.6+.5,0,1).astype(np.float32); sh=np.clip(.5+.5*np.sin(X/h*3.1+Y/h*6+i*1.4),0,1); rp=noise(h,w,h*.05,90+i,4,(3.5,.5)); L=np.broadcast_to(hexc(col),(h,w,3))*(.62+.55*sh[...,None]+.28*(rp[...,None]-.5)); im=im*(1-m[...,None])+L.astype(np.float32)*m[...,None]
    return person(im,.4,.79,.17,'#1c0b08')
def liman(h,w):
    H=.6; im=vgrad(h,w,[(0,'#232a4a'),(.3,'#7b4a62'),(.5,'#dd8757'),(H,'#ffd08d'),(1,'#ffd08d')]); c=noise(h,w,h*.45,7,6,(2.2,.6)); im=mix(im,'#4a3350',np.clip((c-.5)*3,0,.7)); im=glow(im,.35,H-.02,.5,'#ffc27a',.55)
    refl=im[:int(h*H)][::-1]; hh=h-int(h*H); refl=cv2.resize(refl,(w,hh)); Y=np.arange(hh)[:,None]/hh; n=noise(hh,w,h*.07,11,5,(7,.7)); mx=(np.arange(w)[None]+ (n-.5)*w*.35*(Y+.15)).astype(np.float32); my=(np.arange(hh)[:,None]+(n-.5)*hh*.5*Y).astype(np.float32); sea=cv2.remap(refl.astype(np.float32),mx,my,cv2.INTER_LINEAR,borderMode=cv2.BORDER_REFLECT); sea=sea*(.72-.45*Y[...,None])*(0.65+.8*n[...,None]); im[int(h*H):]=sea.astype(np.float32)
    m,y=ridge(h,w,.72,.02,33,4,.6); X=np.arange(w)/w; m,_=m,0; yy=(.6+.42*np.clip(1.02-X-.12,0,1)**.8)*h+ (y-y.mean())*.5; m=np.clip((np.arange(h)[:,None]-yy[None])/1.6+.5,0,1).astype(np.float32)
    im=mix(im,'#120d16',m); lx=.8*w; b=(.6+.42*max(0,1.02-.8-.12)**.8)*h+6; k=h*.24; q=np.zeros((h,w),np.float32); cv2.fillPoly(q,[np.array([[lx-k*.085,b],[lx-k*.05,b-k*.8],[lx+k*.05,b-k*.8],[lx+k*.085,b]],np.int32),np.array([[lx-k*.075,b-k*.8],[lx-k*.075,b-k*.835],[lx+k*.075,b-k*.835],[lx+k*.075,b-k*.8]],np.int32),np.array([[lx-k*.055,b-k*.93],[lx,b-k*1.02],[lx+k*.055,b-k*.93]],np.int32)],1,cv2.LINE_AA); im=mix(im,'#120d16',cv2.GaussianBlur(q,(0,0),.8)); im=glow(im,.8,(b-k*.88)/h,.055,'#fff1c4',1.6)
    return im
def tren(h,w):
    im=vgrad(h,w,[(0,'#04100f'),(.5,'#0f2f30'),(1,'#050d0d')]); vx,vy=.5,.56; im=glow(im,vx,vy,.62,'#3f8f84',.4)
    for i in range(5):
        r=np.random.default_rng(100+i); m=np.zeros((h,w),np.float32); f=(i+1)/5
        for _ in range(int(34-4*i)):
            x=r.random()*1.2-.1; 
            if abs(x-vx)<.07+.13*f*f: continue
            H=h*(.3+.5*f)*(.8+.4*r.random()); W=H*.02; by=h*(.58+.2*f); X=x*w; cv2.rectangle(m,(int(X-W*.5),int(by-H)),(int(X+W*.5),int(by)),1,-1,cv2.LINE_AA)
            for k in range(26):
                t=k/26; yy=by-H*(1.02-.86*t); ww=H*.17*t*(.7+.6*r.random()); cv2.fillPoly(m,[np.array([[X,yy-H*.05],[X-ww,yy+H*.025],[X+ww,yy+H*.025]],np.int32)],1,cv2.LINE_AA)
        im=mix(im,hexc('#2a5b57')*(1-f)+hexc('#020606')*f,cv2.GaussianBlur(m,(0,0),max(.8,(1-f)*3))); im=mix(im,'#4f9489',np.clip(noise(h,w,h*.4,120+i)-.42,0,1)*.5*(1-f))
    Y,X=np.mgrid[0:h,0:w].astype(np.float32); g=np.clip((Y/h-.6)*8,0,1); im=mix(im,'#050b0b',g*.85); 
    for s in(-1,1):
        p=(Y/h-vy)/(1-vy); xr=vx*w+s*np.clip(p,0,2)*w*.2; t=np.clip(1.6*(1+p*3)-np.abs(X-xr),0,1)*(p>.05); im=mix(im,'#ffdca0',(t*np.clip(1.1-p,0,1)*.9).astype(np.float32))
    bm=np.exp(-((X/w-vx)/(.03+.35*np.clip((Y/h-vy)/(1-vy),0,1)))**2)*(Y/h>vy); im+=hexc('#ffcf8a')*(bm*.22*noise(h,w,h*.3,9))[...,None]
    im=glow(im,vx,vy,.16,'#ffd693',.8); im=glow(im,vx,vy,.035,'#fff6de',2.4); return glow(im,vx,vy-.035*h/h,.012,'#ffffff',2)
def mavi(h,w):
    im=vgrad(h,w,[(0,'#050b20'),(.6,'#0d2a5a'),(1,'#060c1c')]); r=np.random.default_rng(5); L=np.zeros((h,w,3),np.float32); u=min(h,w)
    for _ in range(150):
        x,y=int(r.random()*w),int(np.clip(r.normal(.48,.13),0,1)*h); R=int(u*(.012+.05*r.random()**2)); c=hexc(r.choice(['#ffb45e','#ff7d4a','#58a6ff','#ffe1a8','#8fd0ff','#ff5f6d'],p=[.33,.12,.22,.18,.1,.05])); t=np.zeros((h,w),np.float32); cv2.circle(t,(x,y),R,1,-1,cv2.LINE_AA); cv2.circle(t,(x,y),R,1.5,max(1,R//12),cv2.LINE_AA); L+=c*(t*(.16+.4*r.random()))[...,None]
    im+=L; rf=cv2.GaussianBlur(im[::-1],(0,0),sigmaX=u*.012,sigmaY=u*.09); k=np.clip((np.arange(h)/h-.68)*9,0,1)[:,None,None]; im=im*(1-k)+rf*.8*k
    return person(im,.5 if h>w else .36,1.04,.5 if h>w else .72,'#03060d',1.8)
def vagon(h,w):
    Y,X=np.mgrid[0:h,0:w].astype(np.float32); u=min(h,w); d=np.maximum(np.abs(X-w*.5)/(.5*u*.62),np.abs(Y-h*.52)/(.5*u*.92)); im=np.zeros((h,w,3),np.float32)+hexc('#12030a'); z=1/np.maximum(d,.06); ring=(np.sin(z*9)>.55)*np.exp(-np.abs(d-.7)*1.1); im+=hexc('#c21f33')*cv2.GaussianBlur((ring*.55).astype(np.float32),(0,0),u*.004)[...,None]; im+=hexc('#6d0f22')*(np.exp(-d*.9)*.75)[...,None]; im*= (.6+.8*noise(h,w,u*.3,4))[...,None]; im=glow(im,.5,.5,.2,'#ffcaa0',.95); return person(im,.5,.52+.21*u/h,.3*u/h,'#0a0206',1.6)
def kar(h,w):
    im=vgrad(h,w,[(0,'#8fa3ab'),(.55,'#d9e1e3'),(1,'#eef2f3')])
    for i in range(5):
        r=np.random.default_rng(200+i); m=np.zeros((h,w),np.float32); f=(i+1)/5
        for _ in range(int(40-5*i)):
            x=r.random()*1.1-.05
            if i>2 and abs(x-.5)<.17: continue
            H=h*(.2+.42*f)*(.7+.5*r.random()); by=h*(.6+.18*f)+r.normal(0,.01)*h; X=x*w
            for k in range(24):
                t=k/24; yy=by-H*(1-.95*t); ww=H*.19*t*(.65+.6*r.random()); cv2.fillPoly(m,[np.array([[X,yy-H*.06],[X-ww,yy+H*.03],[X+ww,yy+H*.03]],np.int32)],1,cv2.LINE_AA)
        sn=noise(h,w,h*.04,210+i,3); im=mix(im,hexc('#a9bac0')*(1-f)+hexc('#1c2b30')*f,cv2.GaussianBlur(m,(0,0),max(.7,(1-f)*2.5))*(.72+.28*(sn<.56))); im=mix(im,'#dfe6e8',np.clip(noise(h,w,h*.4,220+i)-.35,0,1)*.7*(1-f*.8))
    g=np.clip((np.arange(h)[:,None]/h-.76-.02*noise(h,w,h*.5,8))*14,0,1).astype(np.float32); im=im*(1-g[...,None])+(hexc('#e9eef0')*(.8+.35*noise(h,w,h*.2,12,5,(3,.7)))[...,None])*g[...,None]; im=person(im,.5,.84,.2,'#3b0f12'); r=np.random.default_rng(1); s=np.zeros((h,w),np.float32); 
    for _ in range(500): cv2.circle(s,(int(r.random()*w),int(r.random()*h)),1+int(r.random()**3*4*min(h,w)/800),float(.4+.6*r.random()),-1,cv2.LINE_AA)
    return mix(im,'#ffffff',cv2.GaussianBlur(s,(0,0),1.2)*.8)
def fener(h,w):
    im=vgrad(h,w,[(0,'#101a20'),(.5,'#3f5a60'),(.62,'#8aa09c'),(1,'#1a2a2e')]); c=noise(h,w,h*.5,17,7,(1.3,.6)); im=im*(.35+1.35*c[...,None]); im=glow(im,.3,.5,.4,'#e8d9a8',.3); Y=np.arange(h)[:,None]/h
    n=noise(h,w,h*.16,21,7,(3,.8)); g=np.clip((Y-.62+.05*(n-.5))*40,0,1).astype(np.float32); sea=hexc('#23393d')*(.25+1.5*n[...,None]); sea=sea+hexc('#dfe9e6')*np.clip((n-.66)*2.6,0,.35)[...,None]; im=im*(1-g[...,None])+sea.astype(np.float32)*g[...,None]; u=min(h,w); b=.65*h; x=.62*w; q=np.zeros((h,w),np.float32); s=u*.5; cv2.fillPoly(q,[np.array([[x-s*.42,b+s*.08],[x-s*.1,b-s*.06],[x+s*.13,b-s*.07],[x+s*.45,b+s*.08]],np.int32),np.array([[x-s*.05,b-s*.05],[x-s*.034,b-s*.5],[x+s*.034,b-s*.5],[x+s*.05,b-s*.05]],np.int32),np.array([[x-s*.035,b-s*.57],[x,b-s*.63],[x+s*.035,b-s*.57]],np.int32)],1,cv2.LINE_AA); im=mix(im,'#0a1113',cv2.GaussianBlur(q,(0,0),1)); Yy,X=np.mgrid[0:h,0:w].astype(np.float32); dx=x-X; bm=np.clip(1-np.abs(Yy-(b-s*.54))/(8+np.abs(dx)*.13),0,1)*(dx>0)*np.exp(-np.abs(dx)/w*1.6); im+=hexc('#ffe9b0')*(bm*.42)[...,None]; return glow(im,.62,(b-s*.54)/h,.03,'#fff3cc',2)

from PIL import Image, ImageDraw, ImageFont
FONTS, OUT = sys.argv[1], sys.argv[2]
NAMES = {
 'kuzey': ('North Ridge', 'Kuzey Hattı', 'Nordgrat', 'BebasNeue-Regular', 'u'),
 'tuz': ('Salt and Stone', 'Tuz ve Taş', 'Salz und Stein', 'DMSerifDisplay-Regular', ''),
 'liman': ('Quiet Harbor', 'Sessiz Liman', 'Stiller Hafen', 'DMSerifDisplay-Italic', ''),
 'tren': ('The 2:40 Train', '02.40 Treni', 'Der Zug um 2:40', 'Anton-Regular', 'u'),
 'mavi': ('Blue Hour Radio', 'Mavi Saat Radyosu', 'Radio Blaue Stunde', 'Righteous-Regular', ''),
 'vagon': ('The Red Corridor', 'Kırmızı Koridor', 'Der rote Gang', 'Anton-Regular', 'u'),
 'kar': ('Snowbound Road', 'Karlı Yol', 'Verschneite Straße', 'PlayfairDisplaySC-Bold', ''),
 'fener': ('The Lantern Keeper', 'Fener Bekçisi', 'Der Lichtwärter', 'AbrilFatface-Regular', ''),
 'gecit': ('Above the Pass', 'Geçidin Üstü', 'Über dem Pass', 'PlayfairDisplaySC-Bold', ''),
 'orman': ('Violet Woods', 'Mor Orman', 'Violetter Wald', 'DMSerifDisplay-Italic', ''),
 'oda': ('The Green Room', 'Yeşil Oda', 'Das grüne Zimmer', 'BebasNeue-Regular', 'u'),
 'kor': ('Ember Coast', 'Kor Kıyısı', 'Küste aus Glut', 'AbrilFatface-Regular', ''),
}
# son dördü: aynı çizimlerin aynalanmış ve rengi değiştirilmiş hâlleri
VAR = {'gecit': ('kuzey', 118), 'orman': ('tren', 48), 'oda': ('mavi', 75), 'kor': ('fener', 105)}


def still(k, h, w):
    if k not in VAR:
        return fin(globals()[k](h, w).astype(np.float32), 1)
    b, dh = VAR[k]
    hsv = cv2.cvtColor(fin(globals()[b](h, w).astype(np.float32), 1)[:, ::-1].copy(), cv2.COLOR_RGB2HSV)
    hsv[..., 0] = (hsv[..., 0].astype(int) + dh) % 180
    hsv[..., 1] = np.clip(hsv[..., 1].astype(int) * 1.15, 0, 255)
    return cv2.cvtColor(hsv, cv2.COLOR_HSV2RGB)


def title(k, li, width, maxh, lines=True):
    """Yapımın adı: verilen genişliğe sığan beyaz yazı (saydam)"""
    name = NAMES[k][li]
    if NAMES[k][4]:
        name = name.replace('i', 'İ').replace('ı', 'I').upper() if li == 1 else name.upper()
    w = name.split()
    cut = min(range(1, len(w)), key=lambda c: abs(len(' '.join(w[:c])) - len(' '.join(w[c:])))) if lines and len(w) > 1 else 0
    rows = [' '.join(w[:cut]), ' '.join(w[cut:])] if cut else [name]
    size = 260
    while True:
        f = ImageFont.truetype(f'{FONTS}/{NAMES[k][3]}.ttf', size)
        bw, lh = max(f.getlength(r) for r in rows), size * 1.02
        if (bw <= width and lh * len(rows) <= maxh) or size < 20:
            break
        size -= 4
    im = Image.new('RGBA', (int(bw) + 24, int(lh * len(rows) + size * .3)), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for i, r in enumerate(rows):
        d.text((im.width / 2, i * lh), r, font=f, fill='white', anchor='ma')
    return im.crop(im.getbbox())


import os
for li, lang in enumerate(('en', 'tr', 'de')):
    os.makedirs(f'{OUT}/{lang}', exist_ok=True)
for k in NAMES:
    Image.fromarray(still(k, 1080, 1920)).save(f'{OUT}/{k}-l.jpg', quality=90)
    base = Image.fromarray(still(k, 900, 600)).convert('RGBA')
    sh = np.zeros((900, 600, 4), np.uint8); sh[..., 3] = (np.clip((np.arange(900) / 900 - .5) * 2, 0, 1) ** 1.2 * 190)[:, None]
    base.alpha_composite(Image.fromarray(sh))
    for li, lang in enumerate(('en', 'tr', 'de')):
        p, t = base.copy(), title(k, li, 500, 230)
        p.alpha_composite(t, ((600 - t.width) // 2, 850 - t.height))
        p.convert('RGB').save(f'{OUT}/{lang}/{k}-p.jpg', quality=90)
        if k == 'tuz':  # adı üstte duran afiş: "Kim izliyor?" görselinde alttaki "Yeni eklendi" etiketi adı örtmesin
            p = Image.fromarray(still(k, 900, 600)).convert('RGBA')
            p.alpha_composite(t, ((600 - t.width) // 2, 74))
            p.convert('RGB').save(f'{OUT}/{lang}/{k}ust-p.jpg', quality=90)
        title(k, li, 900, 300, lines=False).save(f'{OUT}/{lang}/{k}-logo.png')
