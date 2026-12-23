import sys,os
from sahne import *
from hareket import *
from uret import logoP
from mathutils import Quaternion
from shapely import affinity
def kq(R,q0=None):
    q=Matrix(R.tolist()).to_quaternion()
    if q0 is not None and q.dot(q0)<0:q.negate()
    return q
def merkez(k):
    d=yuk(k if k!='tri' else 'Pl')
    if k[0].isdigit():return d['mid']
    r=d['rest'];return np.array([(r[:,0].min()+r[:,0].max())/2,26.,0])
def kur_film(pal,w,h,sp):
    temiz();bpy.context.preferences.edit.keyframe_new_interpolation_type='LINEAR'
    s=kur(w,h,sp);s.render.fps=FPS;s.frame_start=0;s.frame_end=NK;p=PAL[pal];isik(p);cam=kamera();s.render.film_transparent=True;s.render.use_persistent_data=True
    s.render.use_motion_blur=True;s.render.motion_blur_shutter=.5;s.render.motion_blur_position='CENTER'
    s.cycles.max_bounces=4;s.cycles.diffuse_bounces=1;s.cycles.denoising_quality='BALANCED';s.cycles.adaptive_threshold=.05;s.render.image_settings.file_format='PNG';s.render.image_settings.color_mode='RGBA';s.render.image_settings.compression=15
    M={k:folyo(k,p[k],r) for k,r in(('harf',.16),('rakam',.15),('yeni',.17),('uc',.15))}
    h_=hareket();O={};Z={}
    def anahtar(o,f,loc,q,sc):
        o.location=loc;o.rotation_quaternion=q;o.scale=(sc,)*3
        for c in('location','rotation_quaternion','scale'):o.keyframe_insert(c,frame=f)
    for k in AD+['tri']:
        d=yuk(k);c=merkez(k);src=h_['Pl' if k=='tri' else k]
        o=mesh(k,d['M']@(d['x']-c),d['G'],M['uc' if k=='tri' else 'yeni' if k=='8a' else 'rakam' if k[0].isdigit() else 'harf'],0);o.rotation_mode='QUATERNION';O[k]=o;q=None
        for f,(x,a,sc) in enumerate(src):
            R=rot(*a);q=kq(R,q);x=np.array(x)+[c[0]*0,0,0]
            if not k[0].isdigit():x=x+np.array([c[0]*Y['Pl' if k=='tri' else k][1],0,0])
            if k=='tri':t=f/FPS;x=x+R@np.array([0,0,1.2*sc]);sc=sc*(1+.13*yumus((t-(T3-.24))/.24)+(.02*np.sin(t*100) if t>T3-.2 else 0))
            anahtar(o,f,(x/100).tolist(),q,max(sc,1e-4));Z[k,f]=(x/100,R,sc)
    # parçalar
    Pc={}
    for k,T0,mt in(('7a',T7,'rakam'),('tri',T3,'uc')):
        D=np.load(f'p_{k}.npz');o_=D['o'];F=D['F'];c=merkez(k);f0=int(round(T0*FPS));x0,R0,s0=Z[k,f0];L=[]
        for a,z in D['pid']:
            Fp=F[(F[:,0]>=a)&(F[:,0]<z)]-a;Mx,G=altbol(z-a,Fp);X=o_[:,a:z]-c;b0=X[0]-X[0].mean(0);o=mesh(f'{k}{a}',Mx@X[0],G,M[mt],0);o.rotation_mode='QUATERNION';fr={};q=None
            for j in range(0,len(X)//2):
                f=f0+j;x=X[min(2*j,len(X)-1)];cc=x.mean(0);H=(x-cc).T@b0;U,S_,Vt=np.linalg.svd(H);dd=np.sign(np.linalg.det(Vt.T@U.T));R=(Vt.T@np.diag([1,1,dd])@U.T).T
                fr[f]=Mx@((x-cc)@R);q=kq(R0@R,q);anahtar(o,f,(x0+R0@(cc*s0)/100).tolist(),q,s0)
            L.append((o,fr))
        Pc[k]=(f0,L)
    # P'nin deliğindeki uygulama penceresi
    hm=bpy.data.materials.new('delik');hm.use_nodes=True;n=hm.node_tree;n.nodes.clear();ho=n.nodes.new('ShaderNodeHoldout');ot=n.nodes.new('ShaderNodeOutputMaterial');n.links.new(ho.outputs[0],ot.inputs[0])
    dg=logoP()[1].buffer(3.4);tr=np.array(dg.union(affinity.translate(dg,-6.5)).convex_hull.exterior.coords)[:-1];c=merkez('Pl');me=bpy.data.meshes.new('delik');me.from_pydata([((x-c[0])/100,(y-c[1])/100,0.) for x,y in tr],[],[tuple(range(len(tr)))]);dl=bpy.data.objects.new('delik',me);me.materials.append(hm);bpy.context.collection.objects.link(dl);dl.rotation_mode='QUATERNION'
    dl.visible_shadow=dl.visible_glossy=dl.visible_diffuse=False
    g=np.array(logoP()[1].centroid.coords[0]);q=None
    for f in range(NK+2):
        x,R,sc=Z['Pl',f];q=kq(R,q);anahtar(dl,f,x.tolist(),q,sc)
        H=x+R@np.array([(g[0]-c[0])*sc,(g[1]-c[1])*sc,0])/100;z0,e=kam(f/FPS);z=z0*np.exp(np.log(.30/z0)*e);k_=1-yumus(1.5*e);cam.location=(H[0]-z/z0*H[0]*k_,H[1]-z/z0*H[1]*k_,H[2]*min(1,e*1.5)+z);cam.keyframe_insert('location',frame=f)
    cam.data.clip_start=.01
    # ışık: perde açılır
    ls={o.name:o.data.energy for o in bpy.data.objects if o.type=='LIGHT'}
    L_={'d':bpy.data.objects['perde_l'],'r':bpy.data.objects['perde_r']}
    for f in range(NK+2):
        t=f/FPS;u=1-(1-np.clip(t/.62,0,1))**2.6
        for nme,s_ in(('perde_l',-1),('perde_r',1)):o=bpy.data.objects[nme];o.location=(s_*u*1.75,0,0);o.keyframe_insert('location',frame=f)
    bgn=s.world.node_tree.nodes['Background'];wb=bgn.inputs[1].default_value
    def kare(f,yol):
        t=f/FPS;g=.035+.965*yumus(t/.55)
        for nme,e in ls.items():bpy.data.objects[nme].data.energy=e*(g if nme!='gunes' else min(1.,.25+g))
        bgn.inputs[1].default_value=wb*g
        for k in AD+['tri']:
            o=O[k];f1={'7a':Pc['7a'][0],'tri':Pc['tri'][0]}.get(k,10**6);gz=f<f1 and Z[k,f][2]>1e-3 and Z[k,f][0][1]>-5.3
            if k=='tri':gz=gz and t>D0+.2
            o.hide_render=not gz
            j=sisme('Pl' if k=='tri' else k,t)
            if gz and (j is not None or (k,'s') in O):
                d=yuk(k);x=d['x'] if j is None else hiza(d['sis'][j].astype(float),d['rest'],d['w']);o.data.vertices.foreach_set('co',((d['M']@(x-merkez(k)))/100).ravel());o.data.update()
                if j is None:O.pop((k,'s'),None)
                else:O[k,'s']=1
        for k,(f0,L) in Pc.items():
            for o,fr in L:
                v=f in fr and f-f0<27;o.hide_render=not v
                if v:o.data.vertices.foreach_set('co',(fr[f]/100).ravel());o.data.update()
        dl.hide_render=f<Pc['tri'][0]
        s.frame_set(f);s.render.filepath=yol;bpy.ops.render.render(write_still=True)
    return kare
if __name__=='__main__':
    pal,w,h,sp,dz=sys.argv[1],int(sys.argv[2]),int(sys.argv[3]),int(sys.argv[4]),sys.argv[5];fs=eval(sys.argv[6]);os.makedirs(dz,exist_ok=True)
    kare=kur_film(pal,w,h,sp);print('hazir',flush=True)
    for f in fs:
        y=f'{dz}/{f:04d}.png'
        if os.path.exists(y):continue
        t=time.time();kare(f,y+'.tmp.png');os.replace(y+'.tmp.png',y);print('kare',f,round(time.time()-t,1),flush=True)
