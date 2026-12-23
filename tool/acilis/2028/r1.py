# hızlı deneme çizimi
import bpy,sys,numpy as np,math,time
def temiz():
    bpy.ops.wm.read_factory_settings(use_empty=True)
def mesh(ad,x,F,mat,sub=1):
    m=bpy.data.meshes.new(ad);m.from_pydata((x/100).tolist(),[],F.tolist());m.polygons.foreach_set('use_smooth',np.ones(len(F),bool));m.update();o=bpy.data.objects.new(ad,m);bpy.context.collection.objects.link(o);m.materials.append(mat)
    if sub:q=o.modifiers.new('s','SUBSURF');q.levels=q.render_levels=sub
    return o
def folyo(ad,c,r=.12,met=1.):
    m=bpy.data.materials.new(ad);m.use_nodes=True;b=m.node_tree.nodes['Principled BSDF'];b.inputs['Base Color'].default_value=(*c,1);b.inputs['Metallic'].default_value=met;b.inputs['Roughness'].default_value=r;return m
def alan(ad,loc,hed,sx,sy,g,c=(1,1,1)):
    l=bpy.data.lights.new(ad,'AREA');l.shape='RECTANGLE';l.size=sx;l.size_y=sy;l.energy=g;l.color=c;o=bpy.data.objects.new(ad,l);o.location=loc;bpy.context.collection.objects.link(o)
    from mathutils import Vector
    o.rotation_euler=(Vector(hed)-Vector(loc)).to_track_quat('-Z','Y').to_euler();return o
def kur(w,h,sp):
    s=bpy.context.scene;s.render.engine='CYCLES';s.cycles.samples=sp;s.cycles.use_adaptive_sampling=True;s.cycles.adaptive_threshold=.03;s.cycles.use_denoising=True
    try:s.cycles.denoiser='OPENIMAGEDENOISE'
    except Exception as e:print(e)
    s.render.resolution_x=w;s.render.resolution_y=h;s.render.resolution_percentage=100;s.cycles.max_bounces=5;s.cycles.diffuse_bounces=2;s.cycles.glossy_bounces=4;s.cycles.caustics_reflective=False
    s.view_settings.view_transform='Khronos PBR Neutral';s.render.threads_mode='AUTO';return s
