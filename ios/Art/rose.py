from common import *
import numpy as np
s=reset();random.seed(3)
m,n=material('petal');uv=n('ShaderNodeTexCoord').outputs['UV'];sp=n('ShaderNodeSeparateXYZ',{0:uv})
# Veins from the base, and a paler foot.
an=n.math('DIVIDE',n.math('SUBTRACT',sp.outputs[0],0.5),n.math('ADD',sp.outputs[1],0.25))
ve=n('ShaderNodeTexNoise',{'Vector':n('ShaderNodeCombineXYZ',{0:n.math('MULTIPLY',an,22.0),1:n.math('MULTIPLY',sp.outputs[1],1.4),2:0.0}).outputs[0],'Scale':1.6,'Detail':6.0}).outputs[0]
r=n('ShaderNodeObjectInfo').outputs['Random']
deep,edge=((0.30,0.006,0.028),(0.56,0.030,0.070)) if not DAY else ((0.80,0.22,0.28),(0.92,0.50,0.52))
col=n.mix(n.math('ADD',n.math('MULTIPLY',sp.outputs[1],0.7),n.math('MULTIPLY',ve,0.35)),deep,edge);col=n.mix(n.maprange(sp.outputs[1],0.16,0.0),col,(0.75,0.45,0.25))
b=principled(n,Base_Color=col,Roughness=0.72,Specular_IOR_Level=0.25,Sheen_Weight=0.5,Sheen_Roughness=0.35,Sheen_Tint=(1,0.45,0.5),Subsurface_Weight=0.25,Subsurface_Radius=(0.5,0.08,0.06),Subsurface_Scale=0.10,Normal=n('ShaderNodeBump',{'Strength':0.22,'Distance':0.02,'Height':ve}).outputs[0])
t=n('ShaderNodeBsdfTranslucent',{'Color':col});x=n('ShaderNodeMixShader',{0:0.22,1:b,2:t});n.t.links.new(x.outputs[0],n.out.inputs['Surface'])
def petal(w,l,cup,curl,seed,wrap=0.0,ruffle=.05):
    """A petal standing on its base, facing the middle. Cups inwards and curls out at the rim."""
    A,B=34,30;V=[];U=[]
    for j in range(B):
        v=j/(B-1)
        for i in range(A):
            u=i/(A-1)*2-1;half=w*(0.20+0.80*math.sin(min(1,v*1.12)**0.72*math.pi/2))*math.sqrt(max(0,1-max(0,(v-.62)/.38)**2.6*0.80))
            y=v*l*(1-0.09*abs(u)**2.2*v)+(0.035*l*math.exp(-(u*5)**2)*-1*(v>.98))
            th=u*half/max(.05,(1.15-wrap))/1.0;x=math.sin(th/ (w*1.25))*(w*1.25);d=(1-math.cos(th/(w*1.25)))*(w*1.25)
            bow=cup*math.sin(v*math.pi*.92)*.42*l;out=curl*max(0,v-.62)**2*4.2*l*(.6+.7*abs(u))
            rf=ruffle*l*v**4*noise.noise(Vector((u*2.6,seed,v*1.2)))+.02*l*noise.noise(Vector((u*2,v*2.4,seed+9)))
            V.append((x,-d+bow+out+rf,y-out*.42));U.append((i/(A-1),v))
    F=[(j*A+i,j*A+i+1,(j+1)*A+i+1,(j+1)*A+i) for j in range(B-1) for i in range(A-1)]
    me=bpy.data.meshes.new('p');me.from_pydata(V,[],F);ul=me.uv_layers.new()
    for lp in me.loops: ul.data[lp.index].uv=U[lp.vertex_index]
    me.materials.append(m);me.shade_smooth();o=bpy.data.objects.new('p',me);bpy.context.collection.objects.link(o);q=o.modifiers.new('s','SOLIDIFY');q.thickness=.007;q=o.modifiers.new('u','SUBSURF');q.levels=q.render_levels=1;return o
def rose(at,scale,tilt,turn,seed,N=46):
    random.seed(seed);root=bpy.data.objects.new('r',None);bpy.context.collection.objects.link(root);root.location=at;root.scale=(scale,)*3;root.rotation_euler=(tilt[0],tilt[1],turn)
    for i in range(N):
        u=i/(N-1);a=i*2.39996+random.uniform(-.16,.16)
        w=.26+.52*u**.8;l=.95+.42*math.sin(min(1,u*1.3)*math.pi/2)-.10*u;o=petal(w,l,.30+.25*u,(.02+.55*u**2.0),seed*50+i,0,.03+.07*u)
        lean=math.radians(-3+74*u**1.45+random.uniform(-3,3));rad=.025+.24*u**.9
        o.parent=root;o.location=(rad*math.cos(a),rad*math.sin(a),-.30*u**1.6);o.rotation_mode='ZXY' if 0 else 'XYZ'
        from mathutils import Matrix
        o.rotation_euler=(Matrix.Rotation(a-math.pi/2,3,'Z')@Matrix.Rotation(-lean,3,'X')).to_euler()
    return root
rose((0.10,0,-1.55),1.42,(math.radians(48),math.radians(-7)),.6,1)
rose((-1.95,1.9,-2.15),1.25,(math.radians(40),math.radians(16)),2.1,2);rose((2.25,2.3,-2.25),1.25,(math.radians(42),math.radians(-18)),4.0,3)
rose((-.9,3.6,-1.45),1.1,(math.radians(50),math.radians(4)),1.0,4,34);rose((1.2,-1.5,-3.1),1.2,(math.radians(36),math.radians(-10)),3.0,5,40);rose((-1.6,-1.2,-3.2),1.2,(math.radians(36),math.radians(12)),5.0,6,40)
def area(at,to,size,energy,color):
    l=bpy.data.lights.new('a','AREA');l.size=size;l.energy=energy;l.color=color;o=bpy.data.objects.new('a',l);bpy.context.collection.objects.link(o);o.location=at;o.rotation_euler=(Vector(to)-Vector(at)).to_track_quat('-Z','Y').to_euler()
k=1.0 if not DAY else 1.1
area((-3.2,-2.2,3.6),(0,0,-1.4),1.6,330*k,(1.0,0.86,0.78));area((3.6,3.2,1.8),(0,0,-1.4),1.4,240*k,(1.0,0.50,0.50));area((0,-6,1),(0,0,-1.5),4,26 if not DAY else 160,(1.0,0.7,0.75))
camera((0,-8.2,1.9),(0,0,-.32),lens=47,fstop=1.1,focus=8.15)
n=world();z=n('ShaderNodeSeparateXYZ',{0:n('ShaderNodeTexCoord').outputs['Generated']}).outputs[2]
lp=n('ShaderNodeLightPath').outputs[0]
if DAY: background(n,n.ramp(n.maprange(z,-.5,.35,0,1,False),[(0,(0.90,0.62,0.62)),(1,(0.98,0.90,0.88))]),0.75);exposure(0.0,'AgX - Base Contrast')
else: background(n,n.ramp(n.maprange(z,-.5,.30,0,1,False),[(0,(0.030,0.004,0.010)),(0.55,(0.050,0.008,0.020)),(1,(0.010,0.003,0.008))]),0.8);exposure(-0.15)
render('rose')
