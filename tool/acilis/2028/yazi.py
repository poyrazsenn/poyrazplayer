import numpy as np,base64,io
from PIL import Image,ImageDraw,ImageFont
from scipy.ndimage import distance_transform_edt as edt
S=1.7;K=4;Y0,Y1=2.,116.;SP=12.;PAD=13.
f=ImageFont.truetype('/usr/share/fonts/opentype/inter/InterDisplay-ExtraBold.otf',1000)
cap=-(f.getbbox('P',anchor='ls')[1]);em=72/cap*1000;u=em/1000  # birim/fontbirimi
word='Poyraz Player';track=-1.2
P_adv=f.getlength('Po')-f.getlength('o');Pr=f.getbbox('P',anchor='ls')[2]
gap=(P_adv-Pr)*u   # P'nin sağ kenarından o'nun başlangıcına
pre=lambda i:f.getlength(word[:i+1])-f.getlength(word[i])
base=pre(1);items=[]
for i in range(1,len(word)):
    if word[i]==' ':continue
    b=f.getbbox(word[i],anchor='ls');x=82+gap+(pre(i)-base)*u+track*(i-1)
    items.append((word[i],x+b[0]*u,(b[2]-b[0])*u,b))
ff=ImageFont.truetype(f.path,em*S*K);ax=0;tiles=[];code=[]
H=int((Y1-Y0)*S)
for n,(c,x,w,b) in enumerate(items):
    W=int(np.ceil((w+2*PAD)*S));im=Image.new('L',(W*K,H*K));ImageDraw.Draw(im).text((PAD*S*K-b[0]*u*S*K,(86-Y0)*S*K),c,font=ff,fill=255,anchor='ls')
    m=np.asarray(im)>127;d=(edt(~m)-edt(m))/(S*K)
    d=d.reshape(H,K,W,K).mean((1,3));tiles.append(np.clip(127.5+d/SP*127.5,0,255).astype('uint8'));code.append((n,x,w,ax));ax+=W
A=np.concatenate(tiles,1)
# ikinci satır: yılbaşı yazısı
import glob,os
fp='/usr/share/fonts/opentype/inter/InterDisplay-Medium.otf'
def satir(txt,emu,tr):
    g=ImageFont.truetype(fp,emu*S*K);W=int(sum(g.getlength(c)+tr*S*K for c in txt)+2*PAD*S*K);W+=(-W)%K
    im=Image.new('L',(W,H*K));dr=ImageDraw.Draw(im);x=PAD*S*K
    for c in txt: dr.text((x,(86-Y0)*S*K),c,font=g,fill=255,anchor='ls');x+=g.getlength(c)+tr*S*K
    m=np.asarray(im)>127;d=(edt(~m)-edt(m))/(S*K);d=d.reshape(H,K,W//K,K).mean((1,3));return np.clip(127.5+d/SP*127.5,0,255).astype('uint8')
B=satir('Mutlu yıllar 2028',74,3.);B2=np.full((H,A.shape[1]),255,'uint8');B2[:,:B.shape[1]]=B;MW=B.shape[1]/S
A=np.concatenate([A,B2],0);Image.fromarray(A).save('y28/yazi.png');right=items[-1][1]+items[-1][2]
print(A.shape,right,len(open('y28/yazi.png','rb').read()))
W=A.shape[1]
g=f"const float XR={right:.2f};\n#define HARFLER "+' '.join(f"H({n}.,{x:.2f},{w:.2f},{a/W:.5f})" for n,x,w,a in code)+f"\nconst float TW={W/S:.2f},TH={2*H/S:.2f},TR={H/S:.2f},MW={MW:.2f};\n"
open('y28/harfler.glsl','w').write(g);open('y28/yazi.js','w').write("const YAZI=mk('data:image/png;base64,"+base64.b64encode(open('y28/yazi.png','rb').read()).decode()+"');")
