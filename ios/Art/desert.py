from common import *
s=reset()
m,n=material('sand')
geo=n('ShaderNodeNewGeometry');pos=n('ShaderNodeTexCoord').outputs['Object']
# Wind ripples, only as relief.
warp=n('ShaderNodeTexNoise',{'Vector':pos,'Scale':0.12,'Detail':3.0})
w=n('ShaderNodeTexWave',{'Vector':pos,'Scale':1.25,'Distortion':7.0,'Detail':2.0,'Detail Scale':0.5,'Detail Roughness':0.5},wave_type='BANDS',bands_direction='DIAGONAL',wave_profile='SIN')
fine=n('ShaderNodeTexNoise',{'Vector':pos,'Scale':60.0,'Detail':2.0})
h=n.math('ADD',n.math('MULTIPLY',w.outputs[1],n.maprange(warp.outputs[0],0.35,0.65,0.3,1.0)),n.math('MULTIPLY',fine.outputs[0],0.10))
bump=n('ShaderNodeBump',{'Strength':0.55,'Distance':0.10,'Height':h})
tone=n.ramp(n('ShaderNodeTexNoise',{'Vector':pos,'Scale':0.03,'Detail':5.0}).outputs[0],[(0.3,(0.42,0.17,0.062)),(0.7,(0.60,0.28,0.115))])
principled(n,Base_Color=tone,Roughness=0.85,Normal=bump.outputs[0],Specular_IOR_Level=0.15)
def crest(u):
    # A dune: a long climb, then a sharp fall.
    u=u%1.0;k=0.70
    return (0.5-0.5*math.cos(math.pi*u/k))**1.25 if u<k else (1-(u-k)/(1-k))**1.35
def f(x,y):
    b=noise.noise(Vector((x/150,y/170,1.3)));c=noise.noise(Vector((x/62,y/80,4.0)))
    big=crest((y*0.0060+x*0.0030)+b*0.95+0.18)*(17+9*b)
    mid=crest((y*0.013-x*0.0075)+c*0.55+b)*5.5
    far=max(0,(y-230)/300)*20
    return big+mid+far*(0.5+0.5*noise.noise(Vector((x/200,3,1))))-min(1,max(0,(60-y)/60))*6
q=1400 if BIG else 700
dunes=grid(q,q,-260,260,-10,700,f,m,power=1.7)
# The sand lies just above a copy that casts the shadows, or a low sun would draw every edge of the mesh.
caster=dunes.copy();bpy.context.collection.objects.link(caster);caster.location.z=-0.35
dunes.visible_shadow=False
caster.visible_camera=caster.visible_diffuse=caster.visible_glossy=False
camera((0,-6,21),(4,120,12.5),lens=30)
wn=world()
if DAY:
    k=sky(wn,17,-28,sun_disc=False,dust_density=2.0) if False else sky(wn,17,-28,sun_disc=False)
    background(wn,k,0.13);sun((math.sin(math.radians(-62)),math.cos(math.radians(-62)),0.17),(1.0,0.76,0.52),6.0,0.6);exposure(0.75,'AgX - Medium High Contrast')
else:
    k=sky(wn,1.6,14,sun_disc=True,sun_size=math.radians(1.7),sun_intensity=0.10)
    background(wn,wn.mix(1.0,k,wn.ramp(wn('ShaderNodeSeparateXYZ',{0:wn('ShaderNodeTexCoord').outputs['Generated']}).outputs[2],[(0.0,(1.0,0.50,0.24)),(0.16,(0.92,0.44,0.36)),(0.45,(0.46,0.34,0.62)),(1,(0.25,0.25,0.60))]),'MULTIPLY'),0.42);sun((math.sin(math.radians(38)),math.cos(math.radians(38)),0.13),(1.0,0.38,0.13),7.0,1.0);exposure(-1.0,'AgX - High Contrast')
render('desert')
