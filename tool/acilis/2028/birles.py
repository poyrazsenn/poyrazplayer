# kareleri filme çevirir: python3 birles.py <dil> demo|uygulama [yıl]
from son import *
import subprocess
dil,tur=sys.argv[1:3];yil=sys.argv[3] if len(sys.argv)>3 else '2028'
SONK=304   # bundan sonra pencere bütün ekranı kaplar
def oku(n):
    n=min(n,SONK);y=D+f'kare/{dil}'+('' if yil=='2028' else yil)+f'/{n:04d}.jpg'
    if not os.path.exists(y):y=D+f'kare/tr/{n:04d}.jpg'   # yazının görünmediği kareler dillerde ortak
    return cv2.imread(y)[...,::-1]
os.makedirs(D+'cikti',exist_ok=True);out=D+f'cikti/{dil}-{tur}{"" if yil=="2028" else yil}.mp4';v=D+f'cikti/{dil}-{tur}.v.mp4'
kod=['-c:v','libx264','-preset','slow','-crf','18.5','-profile:v','high','-maxrate','26M','-bufsize','40M'] if tur=='demo' else ['-c:v','libx265','-preset','slow','-crf','19.5','-tag:v','hvc1','-x265-params','log-level=error:keyint=60:min-keyint=1:bframes=4:vbv-maxrate=22000:vbv-bufsize=30000:colorprim=bt709:transfer=bt709:colormatrix=bt709:range=limited:aq-mode=3']
p=subprocess.Popen(['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{W}x{H}','-r','60','-i','-','-vf','scale=out_color_matrix=bt709:out_range=tv,format=yuv420p',*kod,'-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-color_range','tv','-movflags','+faststart',v],stdin=subprocess.PIPE)
son_=NK+96 if tur=='demo' else NK
for n in range(son_):
    if tur=='demo' and n/FPS>=DE:b=EV[dil]
    else:
        b=oku(n).astype(f32)
        if tur=='demo':b=acilis(b,n,dil)
    p.stdin.write((np.clip(b,0,255)+.5).astype(np.uint8).tobytes())
p.stdin.close();assert p.wait()==0
if tur=='demo':subprocess.run(['ffmpeg','-v','error','-y','-i',v,'-i','jingle_a.wav','-map','0:v','-map','1:a','-c:v','copy','-c:a','aac','-b:a','192k','-movflags','+faststart','-t',str(son_/60),out],check=True);os.remove(v)
else:os.replace(v,out)
print(out,os.path.getsize(out)//1024,'KB')
