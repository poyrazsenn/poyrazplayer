# kareler + ana sayfa -> film (son kare sesin kuyruğu için tutulur)
import sys,glob,subprocess
from PIL import Image
import numpy as np
D,out,w,h=sys.argv[1],sys.argv[2],int(sys.argv[3]),int(sys.argv[4]);home=Image.open('/home/claude/acilis/home.jpg').convert('RGB').resize((w,h),Image.LANCZOS)
fs=sorted(glob.glob(D+'/????.png'));tmp=out.replace('.mp4','.tmp.mp4')
p=subprocess.Popen(['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{w}x{h}','-r','30','-i','-','-i','balon.wav','-map','0:v','-map','1:a','-vf','scale=out_color_matrix=bt709:out_range=tv,format=yuv420p','-c:v','libx264','-preset','slow','-crf','18','-profile:v','high','-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-color_range','tv','-c:a','aac','-b:a','192k','-movflags','+faststart','-t','5.7',tmp],stdin=subprocess.PIPE)
fc=None
for i in range(171):
    if i<len(fs):
        m=Image.open(fs[i]).convert('RGBA')
        if m.size!=(w,h):m=m.resize((w,h))
        z=1.;t=i/30-3.44
        if 0<=t<.9:z=1/(.78+.22*(1-(1-t/.9)**2.5))
        b=home
        if z>1:W,H=round(w*z),round(h*z);b=home.resize((W,H),Image.BILINEAR).crop(((W-w)//2,(H-h)//2,(W-w)//2+w,(H-h)//2+h))
        b=b.copy();b.paste(m,(0,0),m);fc=b.tobytes()
    p.stdin.write(fc)
p.stdin.close();assert p.wait()==0
import os;os.replace(tmp,out);print(out,os.path.getsize(out)//1024,'KB')
