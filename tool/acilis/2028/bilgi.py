# uygulamanın film için bilmesi gerekenler: süre, vuruş, dalış ve pencerenin şekli ile yolu → yayin/2028/film.json
from son import *
import json
T0=round((TEP-.15)*FPS)/FPS;N0=int(round((DE+.02-T0)*FPS))+1;yol=[];hata=0
X=ACIK[:,0];Y=ACIK[:,1];A=np.zeros((2*len(X),3));A[0::2,0]=X;A[0::2,1]=1;A[1::2,0]=-Y;A[1::2,2]=1
for i in range(N0):
    t=T0+i/FPS;P=sekli(t,W,H);b=P.reshape(-1);s,*_=np.linalg.lstsq(A,b,rcond=None);e=np.abs(A@s-b).max()/s[0]*100;hata=max(hata,e) if t<DE else hata;yol.append([round(float(s[0]),2),round(float(s[1]),2),round(float(s[2]),2)])
print('kare',N0,'en büyük sapma (şeklin birimine göre %)',round(hata,3))
J=dict(yil=2028,ms=int(SUR*1000),vurus=G0,dalis=D0,isik=TEP,en=W,boy=H,pencere=dict(sekil=[[round(float(a),4),round(float(b),4)] for a,b in ACIK[:,:2]],orta=[float(OR[0]),float(OR[1])],yaricap=IR,t0=round(T0,4),kare=FPS,yol=yol))
os.makedirs('yayin/2028',exist_ok=True);json.dump(J,open('yayin/2028/film.json','w'),separators=(',',':'),ensure_ascii=False);print(os.path.getsize('yayin/2028/film.json'),'bayt');print(yol[0],yol[20],yol[-3:])
