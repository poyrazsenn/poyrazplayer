import subprocess,cv2,os,sys
w,h=720,1558;N=156
for k in'ab':
    out=f'sayfa/yilbasi-2028-{k}.mp4';tmp=f'sayfa/{k}.tmp.mp4'
    if k=='a':
        p=subprocess.Popen(['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','bgr24','-s',f'{w}x{h}','-r','30','-i','-','-vf','scale=out_color_matrix=bt709:out_range=tv,format=yuv420p','-c:v','libx264','-preset','slow','-crf','19','-profile:v','high','-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-color_range','tv','v.mp4'],stdin=subprocess.PIPE)
        for i in range(204):
            if i<N:b=cv2.imread(f'son/{i:04d}.jpg').tobytes()
            p.stdin.write(b)
        p.stdin.close();assert p.wait()==0
    subprocess.run(['ffmpeg','-v','error','-y','-i','v.mp4','-i',f'jingle_{k}.wav','-map','0:v','-map','1:a','-c:v','copy','-c:a','aac','-b:a','192k','-movflags','+faststart','-t','6.8',tmp],check=True);os.replace(tmp,out);print(out,os.path.getsize(out)//1024,'KB')
