import bpy,math,random,sys,os
from mathutils import Vector,noise
OUT=os.path.join(os.path.dirname(os.path.abspath(__file__)),'out/')
args=dict(a.split('=') for a in sys.argv[1:] if '=' in a)
BIG='big' in sys.argv; DAY='day' in sys.argv
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s=bpy.context.scene;s.render.engine='CYCLES';c=s.cycles
    c.device='CPU';c.samples=int(args.get('spp',36 if BIG else 16));c.use_denoising=True;c.denoiser='OPENIMAGEDENOISE'
    c.max_bounces=5;c.diffuse_bounces=2;c.glossy_bounces=4;c.transmission_bounces=6;c.volume_bounces=1;c.sample_clamp_indirect=4;c.use_adaptive_sampling=True;c.adaptive_threshold=0.07 if BIG else 0.1
    c.caustics_reflective=False;c.caustics_refractive=False
    s.render.threads_mode='AUTO'
    w,h=(1536,2048) if BIG else (360,480)
    s.render.resolution_x,s.render.resolution_y=w,h;s.render.resolution_percentage=100
    s.view_settings.view_transform='AgX';s.view_settings.look='AgX - Medium High Contrast'
    s.render.image_settings.file_format='PNG'
    s.world=bpy.data.worlds.new('w');s.world.use_nodes=True
    return s
def exposure(v,look='AgX - Medium High Contrast'):
    s=bpy.context.scene;s.view_settings.exposure=v;s.view_settings.look=look
def camera(at,to,lens=35,fstop=None,focus=None):
    c=bpy.data.cameras.new('c');o=bpy.data.objects.new('c',c);bpy.context.collection.objects.link(o)
    o.location=at;o.rotation_euler=(Vector(to)-Vector(at)).to_track_quat('-Z','Y').to_euler();c.lens=lens;c.sensor_fit='HORIZONTAL';c.sensor_width=36;c.clip_end=20000
    if fstop: c.dof.use_dof=True;c.dof.aperture_fstop=fstop;c.dof.focus_distance=focus
    bpy.context.scene.camera=o;return o
class N:
    """Short way to write a material's nodes."""
    def __init__(s,tree): s.t=tree
    def __call__(s,kind,inputs={},**kw):
        n=s.t.nodes.new(kind)
        for k,v in kw.items(): setattr(n,k,v)
        for k,v in inputs.items(): s.set(n,k,v)
        return n
    def set(s,n,k,v):
        i=n.inputs[k]
        if hasattr(v,'is_output') or isinstance(v,bpy.types.NodeSocket): s.t.links.new(v,i)
        elif isinstance(v,bpy.types.Node): s.t.links.new(v.outputs[0],i)
        else:
            if isinstance(v,(tuple,list)) and len(v)==3 and i.type=='RGBA': v=(*v,1)
            i.default_value=v
    def math(s,op,a,b=0.0,c=None,clamp=False):
        n=s('ShaderNodeMath',operation=op,use_clamp=clamp);s.set(n,0,a);s.set(n,1,b)
        if c is not None: s.set(n,2,c)
        return n.outputs[0]
    def ramp(s,fac,stops,mode='LINEAR'):
        n=s('ShaderNodeValToRGB');s.set(n,'Fac',fac);e=n.color_ramp.elements;n.color_ramp.interpolation=mode
        while len(e)<len(stops): e.new(0.5)
        for el,(p,c) in zip(e,stops): el.position=p;el.color=(*c,1) if len(c)==3 else c
        return n.outputs[0]
    def mix(s,f,a,b,mode='MIX'):
        n=s('ShaderNodeMix',data_type='RGBA',blend_type=mode);s.set(n,0,f);s.set(n,6,a);s.set(n,7,b);return n.outputs[2]
    def maprange(s,v,a,b,c=0.0,d=1.0,smooth=True):
        n=s('ShaderNodeMapRange',interpolation_type='SMOOTHSTEP' if smooth else 'LINEAR');[s.set(n,i,x) for i,x in enumerate((v,a,b,c,d))];return n.outputs[0]
def material(name='m'):
    m=bpy.data.materials.new(name);m.use_nodes=True;m.node_tree.nodes.clear();n=N(m.node_tree);n.out=n('ShaderNodeOutputMaterial');return m,n
def principled(n,**kw):
    b=n('ShaderNodeBsdfPrincipled',{k.replace('_',' '):v for k,v in kw.items()});n.t.links.new(b.outputs[0],n.out.inputs['Surface']);return b
def world():
    t=bpy.context.scene.world.node_tree;t.nodes.clear();n=N(t);n.out=n('ShaderNodeOutputWorld');return n
def sky(n,elev,rot,strength=1.0,**kw):
    k=n('ShaderNodeTexSky');k.sky_type='MULTIPLE_SCATTERING' if 'MULTIPLE_SCATTERING' in [i.identifier for i in k.bl_rna.properties['sky_type'].enum_items] else 'NISHITA'
    k.sun_elevation=math.radians(elev);k.sun_rotation=math.radians(rot)
    for a,b in kw.items(): setattr(k,a,b)
    return k.outputs[0]
def background(n,color,strength=1.0):
    b=n('ShaderNodeBackground',{'Color':color,'Strength':strength});n.t.links.new(b.outputs[0],n.out.inputs['Surface']);return b
def sun(rot,color,strength,angle=0.5):
    l=bpy.data.lights.new('s','SUN');l.color=color;l.energy=strength;l.angle=math.radians(angle);o=bpy.data.objects.new('s',l);bpy.context.collection.objects.link(o);o.rotation_euler=Vector(rot).to_track_quat('Z','Y').to_euler();return o
def grid(nx,ny,x0,x1,y0,y1,f,mat,smooth=True,power=1.0):
    """A sheet whose height is f(x,y). Rows get closer together near the camera."""
    ys=[y0+(y1-y0)*(j/(ny-1))**power for j in range(ny)]
    v=[(x0+(x1-x0)*i/(nx-1),y,0) for y in ys for i in range(nx)]
    v=[(x,y,f(x,y)) for x,y,_ in v]
    q=[(j*nx+i,j*nx+i+1,(j+1)*nx+i+1,(j+1)*nx+i) for j in range(ny-1) for i in range(nx-1)]
    m=bpy.data.meshes.new('g');m.from_pydata(v,[],q);m.materials.append(mat);o=bpy.data.objects.new('g',m);bpy.context.collection.objects.link(o)
    if smooth: m.shade_smooth()
    return o
def fbm(x,y,z=0,oct=6,h=1.0,lac=2.0): return noise.fractal(Vector((x,y,z)),h,lac,oct)
def ridged(x,y,z=0,oct=8,h=0.9,off=1.0,gain=2.0): return noise.ridged_multi_fractal(Vector((x,y,z)),h,2.1,oct,off,gain)
def render(name):
    s=bpy.context.scene;s.render.filepath=OUT+name+('_day' if DAY else '')+('_big' if BIG else '')+'.png';bpy.ops.render.render(write_still=True);print('saved',s.render.filepath)
