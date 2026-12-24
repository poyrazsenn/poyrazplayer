import subprocess,cv2,numpy as np,os,sys
w,h=720,1558;out=sys.argv[1];tmp=out.replace('.mp4','.tmp.mp4')
p=subprocess.Popen(['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','bgr24','-s',f'{w}x{h}','-r','30','-i','-','-i','film.wav','-map','0:v','-map','1:a','-vf','scale=out_color_matrix=bt709:out_range=tv,format=yuv420p','-c:v','libx264','-preset','slow','-crf','19','-profile:v','high','-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-color_range','tv','-c:a','aac','-b:a','192k','-movflags','+faststart','-t','6.6',tmp],stdin=subprocess.PIPE)
for i in range(198):
    if i<150:b=cv2.imread(f'son/{i:04d}.jpg').tobytes()
    p.stdin.write(b)
p.stdin.close();assert p.wait()==0;os.replace(tmp,out);print(out,os.path.getsize(out)//1024,'KB')
