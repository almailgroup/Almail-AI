from common import *
s=reset()
def f(x,y):
    r=ridged(x/420+3.1,y/420+1.7,0.5,9);b=fbm(x/900,y/900,7,3)
    far=max(0,min(1,(y-250)/700))
    lake=max(0,min(1,(y-330-60*b)/420))
    side=min(1,abs(x+40)/420)**1.4
    return (r*150*(0.25+far*1.15)*(0.55+0.65*side)+b*50*far)*lake-6+side*lake*60
m,n=material('rock')
g=n('ShaderNodeNewGeometry');pos=g.outputs['Position']
nz=n('ShaderNodeSeparateXYZ',{0:g.outputs['Normal']}).outputs[2];z=n('ShaderNodeSeparateXYZ',{0:pos}).outputs[2]
ns=n('ShaderNodeTexNoise',{'Vector':pos,'Scale':0.02,'Detail':12.0,'Roughness':0.65}).outputs[0]
snow=n.math('MULTIPLY',n.maprange(n.math('ADD',nz,n.math('MULTIPLY',ns,0.35)),0.72,0.92),n.maprange(n.math('ADD',z,n.math('MULTIPLY',ns,120.0)),70.0,170.0))
rock=n.ramp(ns,[(0.35,(0.018,0.017,0.022)),(0.7,(0.085,0.078,0.082))])
bump=n('ShaderNodeBump',{'Strength':0.9,'Distance':5.0,'Height':ns})
principled(n,Base_Color=n.mix(snow,rock,(0.80,0.84,0.92)),Roughness=n.maprange(snow,0,1,0.9,0.55),Normal=bump.outputs[0])
q=1500 if BIG else 700
grid(q,q,-1300,1300,60,2300,f,m,power=1.35)
# A still lake.
w,n=material('lake');p=n('ShaderNodeTexCoord').outputs['Object']
mp=n('ShaderNodeMapping',{'Vector':p,'Scale':(0.35,1.0,1.0)})
b=n('ShaderNodeBump',{'Strength':0.10,'Distance':0.3,'Height':n('ShaderNodeTexNoise',{'Vector':mp.outputs[0],'Scale':0.35,'Detail':4.0}).outputs[0]})
principled(n,Base_Color=(0.004,0.007,0.014),Roughness=0.03,IOR=1.33,Normal=b.outputs[0],Specular_IOR_Level=0.8)
grid(2,2,-3000,3000,-100,2400,lambda x,y:0,w)
camera((0,0,16),(0,600,150),lens=24)
n=world();d=n('ShaderNodeTexCoord').outputs['Generated']
sx=n('ShaderNodeSeparateXYZ',{0:d});up=sx.outputs[2]
if DAY:
    background(n,sky(n,5,-115,sun_disc=False),0.20);sun((-0.92,0.25,0.16),(1.0,0.68,0.55),3.4,0.6);exposure(0.6,'AgX - Base Contrast')
else:
    base=n.ramp(up,[(0.0,(0.020,0.026,0.060)),(0.10,(0.012,0.016,0.044)),(0.55,(0.0028,0.0042,0.014)),(1.0,(0.0015,0.002,0.008))])
    # The Milky Way: a bright band with dark lanes of dust.
    rot=n('ShaderNodeVectorRotate',{'Vector':d,'Angle':math.radians(24)},rotation_type='Y_AXIS').outputs[0]
    r=n('ShaderNodeSeparateXYZ',{0:rot});across=n.math('ADD',r.outputs[0],-0.02)
    wob=n('ShaderNodeTexNoise',{'Vector':rot,'Scale':2.2,'Detail':9.0,'Roughness':0.62}).outputs[0]
    fine=n('ShaderNodeTexNoise',{'Vector':rot,'Scale':6.5,'Detail':12.0,'Roughness':0.66,'Distortion':0.4}).outputs[0]
    a=n.math('ABSOLUTE',n.math('ADD',across,n.math('MULTIPLY',n.math('SUBTRACT',wob,0.5),0.35)))
    core=n.math('POWER',n.maprange(a,0.24,0.0),1.5);wide=n.math('POWER',n.maprange(a,0.62,0.0),2.0)
    lane=n.math('MULTIPLY',n.maprange(fine,0.47,0.62),n.maprange(a,0.20,0.02))
    lum=n.math('MULTIPLY',n.math('ADD',n.math('MULTIPLY',core,0.95),n.math('MULTIPLY',wide,0.30)),n.math('SUBTRACT',1.0,n.math('MULTIPLY',lane,0.88)))
    lum=n.math('MULTIPLY',lum,n.maprange(fine,0.25,0.75,0.010,0.085))
    tint=n.mix(core,(0.13,0.17,0.50),(0.74,0.58,0.66))
    col=n.mix(1.0,base,n.mix(1.0,tint,n('ShaderNodeCombineColor',{0:lum,1:lum,2:lum}).outputs[0],'MULTIPLY'),'ADD')
    def stars(scale,size,power,gain):
        v=n('ShaderNodeTexVoronoi',{'Vector':d,'Scale':scale});h=n('ShaderNodeSeparateColor',{0:v.outputs['Color']})
        disc=n.maprange(v.outputs['Distance'],size,0.0);l=n.math('MULTIPLY',n.math('MULTIPLY',disc,n.math('POWER',h.outputs[0],power)),gain)
        t=n.ramp(h.outputs[1],[(0,(1.0,0.72,0.52)),(0.5,(1,0.97,0.95)),(1,(0.62,0.76,1.0))])
        return n('ShaderNodeVectorMath',{0:t,'Scale':l},operation='SCALE').outputs[0]
    for st in (stars(210,0.10,5.0,1.1),stars(95,0.055,9.0,4.5),stars(34,0.026,7.0,9.0)): col=n.mix(1.0,col,st,'ADD')
    # A last light over the mountains.
    gl=n.math('MULTIPLY',n.maprange(up,0.34,0.02),n.maprange(sx.outputs[0],-0.9,0.5));col=n.mix(n.math('MULTIPLY',gl,0.55),col,(0.13,0.060,0.115))
    background(n,col,1.0);sun((-0.6,-0.35,0.42),(0.60,0.72,1.0),0.16,1.0);exposure(2.0)
render('stars')
