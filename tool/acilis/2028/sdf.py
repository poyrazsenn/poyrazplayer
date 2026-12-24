# logo, ad ve yıl için uzaklık alanları
import numpy as np,sys
from PIL import Image,ImageDraw,ImageFont
from scipy.ndimage import distance_transform_edt as edt
from shapely.geometry import Polygon,Point,box
from shapely.ops import unary_union
F='/usr/share/fonts/opentype/inter/InterDisplay-%s.otf'
def alan(m,ppu,ss):
    d=(edt(~m)-edt(m))/ppu;h,w=d.shape;h-=h%ss;w-=w%ss;return d[:h,:w].reshape(h//ss,ss,w//ss,ss).mean((1,3)).astype(np.float32)
def logo():
    # 72 birim = 1 dünya birimi yükseklik; pay 40 birim
    ppu=16;W,H=60+80,72+80;im=Image.new('1',(W*ppu,H*ppu));d=ImageDraw.Draw(im);o=lambda p:[((x-22+40)*ppu,(y-14+40)*ppu) for x,y in p]
    s=unary_union([box(22,14,40,86),box(30,14,56,66),Point(56,40).buffer(26,128)]);d.polygon(o(s.exterior.coords),fill=1);d.polygon(o([(43.2,25.2),(43.2,54.8),(71.6,40)]),fill=0)
    return alan(np.array(im),ppu,4)/72
def yazi(t,wt,cap,tr,pay=.35):
    f=ImageFont.truetype(F%wt,1000);C=f.getbbox('H');ch=C[3]-C[1];x=0;ps=[]
    for c in t:ps.append(x);x+=f.getlength(c)+tr*ch
    w=x-tr*ch;P=int(pay*ch);im=Image.new('1',(int(w+2*P),int(ch+2*P+.35*ch)));d=ImageDraw.Draw(im)
    for c,q in zip(t,ps):d.text((P+q,P-C[1]),c,font=f,fill=1)
    return alan(np.array(im),ch,2)*cap,cap/ch*2,P/ch*cap,w/ch*cap
def yazi2(t,fn,ax,tr,en=None,cap=None):
    """en: istenen genişlik ya da cap: harf yüksekliği (dünya birimi). Dönüş: alan, piksel, pay, genişlik, yükseklik"""
    f=ImageFont.truetype(__import__('os').path.dirname(__import__('os').path.abspath(__file__))+'/font/'+fn,1000)
    if ax:f.set_variation_by_axes(ax)
    C=f.getbbox('H' if not t[0].isdigit() else '0');ch=C[3]-C[1];ps=[];x=0
    for i,c in enumerate(t):
        ps.append(x);kn=(f.getlength(t[i:i+2])-f.getlength(t[i])-f.getlength(t[i+1])) if i+1<len(t) else 0;x+=f.getlength(c)+kn+tr*ch
    b0=f.getbbox(t[0])[0];w=x-tr*ch;P=int(.45*ch);im=Image.new('1',(int(w+2*P),int(ch+2*P)));d=ImageDraw.Draw(im)
    for c,q in zip(t,ps):d.text((P+q,P-C[1]),c,font=f,fill=1)
    k=en/w if en else cap/ch;return alan(np.array(im),1.,2)*k,2*k,P*k,w*k,ch*k
if __name__=='__main__':
    l=logo();a,ka,pa,wa=yazi('POYRAZ PLAYER','SemiBold',.150,.30);b,kb,pb,wb=yazi('2028','Medium',.150,.80)
    np.savez('sdf.npz',l=l,a=a,b=b,m=np.array([1/72/4,40/72, ka,pa,wa, kb,pb,wb]));print(l.shape,a.shape,b.shape,wa,wb,l.min(),a.min())
