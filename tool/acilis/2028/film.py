# filmin kareleri: python3 film.py <dil> "<kare listesi>" [yıl]
from son import *
dil=sys.argv[1];L=list(eval(sys.argv[2]));yil=sys.argv[3] if len(sys.argv)>3 else '2028';hd=D+f'kare/{dil}'+('' if yil=='2028' else yil);os.makedirs(hd,exist_ok=True)
class K2(Katman):
    # metnin değiştiği kareler: temizlenmiş bulutlar öteki diller için saklanır
    def __call__(s,n):s.tz=D+'temiz' if 122<=n<=246 else None;return Katman.__call__(s,n)
os.makedirs(D+'temiz',exist_ok=True);kat=K2(D+'ham')
for n in L:
    y=f'{hd}/{n:04d}.jpg'
    if os.path.exists(y):continue
    t=time.time();yaz(y,kare(n,kat,dil,yil));print(dil,n,round(time.time()-t,1),flush=True)
