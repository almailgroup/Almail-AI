from common import *
s=reset()
import numpy as np
m,n=material('sea');p=n('ShaderNodeTexCoord').outputs['Object']
far=n('ShaderNodeCameraData').outputs['View Z Depth']
ns=n('ShaderNodeTexNoise',{'Vector':n('ShaderNodeMapping',{'Vector':p,'Scale':(0.6,1.0,1.0)}).outputs[0],'Scale':1.4,'Detail':8.0,'Roughness':0.62}).outputs[0]
bump=n('ShaderNodeBump',{'Strength':n.maprange(far,20,900,0.40,0.16),'Distance':0.5,'Height':ns})
foam=n('ShaderNodeAttribute',attribute_name='foam').outputs['Fac']
fn=n('ShaderNodeTexNoise',{'Vector':p,'Scale':2.2,'Detail':10.0,'Roughness':0.7}).outputs[0]
fm=n.math('MULTIPLY',n.maprange(foam,0.05,0.8),n.maprange(fn,0.46,0.62))
b=principled(n,Base_Color=n.mix(fm,(0.002,0.012,0.020) if not DAY else (0.004,0.040,0.052),(0.75,0.82,0.86)),Roughness=n.maprange(fm,0,1,0.055,0.8),IOR=1.33,Normal=bump.outputs[0])
bpy.ops.mesh.primitive_plane_add();o=bpy.context.object;o.data.materials.append(m)
q=o.modifiers.new('o','OCEAN');q.geometry_mode='GENERATE';q.resolution=q.viewport_resolution=20 if BIG else 14;q.spatial_size=90;q.size=1.0;q.repeat_x=9;q.repeat_y=14
q.wave_scale=2.3;q.choppiness=1.25;q.wind_velocity=11;q.wave_alignment=0.35;q.wave_direction=math.radians(80);q.random_seed=3;q.time=2;q.use_foam=True;q.foam_layer_name='foam';q.foam_coverage=0.12;q.wave_scale_min=0.02
o.location=(-405,-40,0)
camera((0,0,7.0),(0,120,3.5),lens=30)
n=world();d=n('ShaderNodeTexCoord').outputs['Generated'];x=n('ShaderNodeSeparateXYZ',{0:d});up=x.outputs[2]
base=sky(n,1.2 if not DAY else 14,16,sun_disc=False)
# Clouds on a ceiling high above.
inv=n.math('DIVIDE',1.0,n.math('MAXIMUM',n.math('ADD',up,0.05),0.03))
pl=n('ShaderNodeCombineXYZ',{0:n.math('MULTIPLY',x.outputs[0],inv),1:n.math('MULTIPLY',x.outputs[1],inv),2:0.0}).outputs[0]
c1=n('ShaderNodeTexNoise',{'Vector':n('ShaderNodeMapping',{'Vector':pl,'Scale':(0.55,0.9,1),'Location':(1.7,0.6,0)}).outputs[0],'Scale':0.75,'Detail':14.0,'Roughness':0.60,'Distortion':0.35}).outputs[0]
c2=n('ShaderNodeTexNoise',{'Vector':n('ShaderNodeMapping',{'Vector':pl,'Scale':(0.55,0.9,1),'Location':(1.7,0.72,0)}).outputs[0],'Scale':0.75,'Detail':14.0,'Roughness':0.60,'Distortion':0.35}).outputs[0]
cover=n.math('MULTIPLY',n.maprange(c1,0.47,0.70),n.maprange(up,0.0,0.10))
lit=n.maprange(n.math('SUBTRACT',c2,c1),-0.05,0.06)
sd=n('ShaderNodeVectorMath',{0:d,1:(0.27,0.95,0.06)},operation='DOT_PRODUCT').outputs['Value'];near=n.math('POWER',n.maprange(sd,0.4,1.0),2.0)
if DAY:
    cl=n.mix(lit,(2.6,3.0,3.5),(6.5,6.4,6.2));k=0.13
else:
    cl=n.mix(lit,(0.10,0.15,0.28),n.mix(near,(0.55,0.42,0.62),(5.0,1.9,0.95)));k=0.30
background(n,n.mix(cover,base,cl),k)
if DAY: sun((0.30,0.85,0.30),(1.0,0.92,0.80),3.0,0.6);exposure(0.3,'AgX - Base Contrast')
else: exposure(-0.35)
render('ocean')
