from r1 import *
from mathutils import Matrix,Vector
def hiza(x,rest,w):
    m=1/w;c0=(rest*m[:,None]).sum(0)/m.sum();c1=(x*m[:,None]).sum(0)/m.sum();H=((x-c1)*m[:,None]).T@(rest-c0);U,S,Vt=np.linalg.svd(H);d=np.sign(np.linalg.det(Vt.T@U.T));R=Vt.T@np.diag([1,1,d])@U.T;return (x-c1)@R.T+c0
_c={}
def yuk(k):
    if k not in _c:
        d=dict(np.load(f'm_{k}.npz'));d['x']=hiza(d['x'].astype(float),d['rest'],d['w']);d['T']=np.concatenate([d['F'],d['FF']]);r=d['rest'];d['mid']=np.array([(r[:,0].min()+r[:,0].max())/2,36.,0]);_c[k]=d
    return _c[k]
ADV={'Pl':62.5,'oa':58.1,'ya':60,'ra':45,'aa':58,'za':56.8,'Pa':62,'la':32.4,'ab':58,'yb':60,'ea':55.7,'rb':45}
def satir(ks,tr):
    x=0;o=[]
    for k in ks:o.append(x);x+=ADV[k]+tr
    return o,x-tr
def rot(rx,ry,rz):
    a,b,c=np.radians([rx,ry,rz]);X=np.array([[1,0,0],[0,np.cos(a),-np.sin(a)],[0,np.sin(a),np.cos(a)]]);Y=np.array([[np.cos(b),0,np.sin(b)],[0,1,0],[-np.sin(b),0,np.cos(b)]]);Z=np.array([[np.cos(c),-np.sin(c),0],[np.sin(c),np.cos(c),0],[0,0,1]]);return Z@Y@X
PAL={'gok':dict(duvar=(.045,.27,.62),harf=(.80,.012,.02),rakam=(.90,.88,.86),yeni=(1.,.50,.07),uc=(1.,.52,.08)),
'gok2':dict(duvar=(.045,.32,.68),harf=(.95,.015,.03),rakam=(.97,.96,.95),yeni=(1.,.47,.07),uc=(1.,.60,.10)),
'camgobegi':dict(duvar=(.02,.36,.42),harf=(.90,.05,.03),rakam=(.92,.89,.85),yeni=(1.,.50,.07),uc=(1.,.52,.08)),
'mercan':dict(duvar=(.80,.17,.12),harf=(.90,.88,.86),rakam=(.90,.88,.86),yeni=(1.,.50,.07),uc=(1.,.52,.08)),
'pembe':dict(duvar=(.80,.24,.30),harf=(.62,.004,.03),rakam=(.90,.88,.86),yeni=(1.,.50,.07),uc=(1.,.52,.08))}
DZ=-.52
def isik(p,gobo=True):
    s=bpy.context.scene
    bg=bpy.data.materials.new('duvar');bg.use_nodes=True;b=bg.node_tree.nodes['Principled BSDF'];b.inputs['Base Color'].default_value=(*p['duvar'],1);b.inputs['Roughness'].default_value=.9;b.inputs['Specular IOR Level'].default_value=.15
    bpy.ops.mesh.primitive_plane_add(size=40,location=(0,0,DZ));o=bpy.context.object;o.data.materials.append(bg)
    # sabah güneşi: soldan yukarıdan, pencereden
    d=Vector((-.62,.70,1.)).normalized();l=bpy.data.lights.new('gunes','SUN');l.energy=4.2;l.angle=math.radians(1.1);l.color=(1.,.86,.66);o=bpy.data.objects.new('gunes',l);o.rotation_euler=d.to_track_quat('Z','Y').to_euler();bpy.context.collection.objects.link(o)
    if gobo:
        k=bpy.data.materials.new('siyah');k.use_nodes=True;k.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(0,0,0,1);k.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=1
        h=6.;cx,cy=(np.array([d.x,d.y])/d.z*(h-DZ)) # duvardaki (0,0) noktasına düşen pencere merkezi
        Q=lambda x,y:(x+cx+.20*y,y+cy,h)
        def pano(ad,ks):
            V=[];F=[]
            for x0,y0,x1,y1 in ks:n=len(V);V.extend([Q(x0,y0),Q(x1,y0),Q(x1,y1),Q(x0,y1)]);F.append((n,n+1,n+2,n+3))
            m=bpy.data.meshes.new(ad);m.from_pydata(V,[],F);o=bpy.data.objects.new(ad,m);m.materials.append(k);bpy.context.collection.objects.link(o)
            o.visible_camera=o.visible_glossy=o.visible_diffuse=o.visible_transmission=False;return o
        W,H,b_=1.62,3.75,.075
        pano('pencere',[(-60,-60,-W,60),(W,-60,60,60),(-W,H,W,60),(-W,-60,W,-H),(-b_,-H,b_,H)]+[(-W,y-b_,W,y+b_) for y in(-1.55,.45,2.35)])
        pano('perde_l',[(-W-.1,-60,0.,60)]);pano('perde_r',[(0.,-60,W+.1,60)])
    alan('ana',(-3.6,5.2,6.),(0,0,0),2.6,2.6,170,(1,.95,.88));alan('sag',(5.4,.5,3.4),(0,0,0),.7,7,105,(1,.90,.80));alan('sol',(-5.2,-3.,2.6),(0,-1,0),.8,5,80,(.75,.88,1));alan('alt',(0,-7.,3.),(0,0,0),5,.7,60,(1,.92,.85))
    w=bpy.data.worlds.new('w');s.world=w;w.use_nodes=True;n=w.node_tree;bgn=n.nodes['Background'];tc=n.nodes.new('ShaderNodeTexCoord');sx=n.nodes.new('ShaderNodeSeparateXYZ');rp=n.nodes.new('ShaderNodeValToRGB');n.links.new(tc.outputs['Generated'],sx.inputs[0]);mr=n.nodes.new('ShaderNodeMapRange');mr.inputs['From Min'].default_value=-1;n.links.new(sx.outputs['Y'],mr.inputs['Value']);n.links.new(mr.outputs[0],rp.inputs[0]);n.links.new(rp.outputs[0],bgn.inputs[0])
    e=rp.color_ramp;e.elements[0].color=(.95,.74,.62,1);e.elements[1].color=(.28,.52,1.,1)
    for ps,c in((.40,(.52,.42,.44,1)),(.485,(.07,.075,.11,1)),(.53,(1.25,1.18,1.10,1)),(.66,(.80,.92,1.10,1))):q=e.elements.new(ps);q.color=c
    bgn.inputs[1].default_value=.95
    s.view_settings.exposure=-.15
def kamera(z=15.):
    s=bpy.context.scene;c=bpy.data.cameras.new('c');c.sensor_fit='VERTICAL';c.sensor_height=24;c.lens=24*z/8.44;o=bpy.data.objects.new('c',c);o.location=(0,0,z);bpy.context.collection.objects.link(o);s.camera=o;return o
def son_yer():
    """son karedeki yerleşim: ad -> (konum pt, ölçek, dönüş)"""
    Y={};sc=1.72;x=0;xs=[]
    W={'2a':54,'0a':54,'2b':54,'8a':53}
    tot=sum(W.values())-3*1
    x=-tot/2
    for k,(rz,dy) in zip(('2a','0a','2b','8a'),((5,2),(-3,-3),(3,3),(-6,-1))):Y[k]=((( x+W[k]/2)*sc,168+dy,4),sc,(0,0,rz));x+=W[k]-1
    for ks,yy,sc,js in((('Pl','oa','ya','ra','aa','za'),-14,1.30,((2,2),(-4,-2),(3,1),(-3,-1),(4,2),(-4,0))),(('Pa','la','ab','yb','ea','rb'),-136,1.40,((-3,0),(3,2),(-4,-2),(4,1),(-3,1),(4,-1)))):
        o,w=satir(ks,-12.5 if yy>-50 else -11.)
        for k,x0,(rz,dy) in zip(ks,o,js):Y[k]=(((x0-w/2)*sc,yy+dy,0),sc,(0,0,rz))
    return Y
def yerlestir(k,x,yer):
    d=yuk(k);(px,py,pz),sc,r=yer;R=rot(*r)
    if k[0].isdigit():return (x-d['mid'])*sc@R.T+[px,py,pz]
    if k=='tri':m=np.array([0,0,0.])
    c=np.array([(d['rest'][:,0].min()+d['rest'][:,0].max())/2,26.,0]);return (x-c)*sc@R.T+[px+c[0]*sc,py+0*26,pz]
import scipy.sparse as sp
def altbol(nv,F):
    """Loop alt bölme matrisi; dikiş ve kenarlar kıvrım sayılır"""
    e=np.concatenate([F[:,[0,1]],F[:,[1,2]],F[:,[2,0]]]);opp=np.concatenate([F[:,2],F[:,0],F[:,1]]);s=np.sort(e,1);E,inv,ct=np.unique(s,axis=0,return_inverse=True,return_counts=True);inv=inv.ravel();ne=len(E);ic=ct==2
    r=[];c=[];v=[]
    def ek(a,b,d):r.append(a);c.append(b);v.append(np.broadcast_to(d,np.shape(a)).astype(float))
    ei=np.arange(ne);w=np.where(ic,.375,.5);ek(nv+ei,E[:,0],w);ek(nv+ei,E[:,1],w);m=ic[inv];ek(nv+inv[m],opp[m],.125)
    cr=E[~ic];nc=np.bincount(cr.ravel(),minlength=nv);cv=nc>0;two=nc==2;val=np.bincount(E.ravel(),minlength=nv)
    b=3/(8*np.maximum(val,3))*1.;b=np.where(val==3,3/16,3/(8*np.maximum(val,1)))
    vi=np.arange(nv);d=np.where(~cv,1-b*val,np.where(two,.75,1.));ek(vi,vi,d)
    for i,j in((0,1),(1,0)):
        q=~cv[E[:,i]];ek(E[q,i],E[q,j],b[E[q,i]]);q=two[cr[:,i]];ek(cr[q,i],cr[q,j],.125)
    M=sp.csr_matrix((np.concatenate(v),(np.concatenate(r),np.concatenate(c))),shape=(nv+ne,nv));nf=len(F);a,b_,c_=nv+inv[:nf],nv+inv[nf:2*nf],nv+inv[2*nf:]
    G=np.concatenate([np.stack(q,1) for q in((F[:,0],a,c_),(F[:,1],b_,a),(F[:,2],c_,b_),(a,b_,c_))]);return M,G
_yuk=yuk
def yuk(k):
    d=_yuk(k)
    if 'M' not in d:d['M'],d['G']=altbol(len(d['rest']),d['T'])
    return d
