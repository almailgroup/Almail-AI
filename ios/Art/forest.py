from trees import *
s=reset();random.seed(4)
nm=needles(0,(0.020,0.050,0.022) if not DAY else (0.030,0.075,0.030));bk=bark()
kinds=[fir(i,16.0,nm,bk,1.0) for i in range(4)]
def h(x,y): return fbm(x/90,y/90,2,4)*7+ (y*0.10 if y>0 else 0)+ max(0,y-140)*0.16+abs(x)**1.35*0.022
gm,n=material('floor');ns=n('ShaderNodeTexNoise',{'Vector':n('ShaderNodeTexCoord').outputs['Object'],'Scale':1.2,'Detail':8.0}).outputs[0]
principled(n,Base_Color=n.ramp(ns,[(0.35,(0.010,0.016,0.007)),(0.7,(0.040,0.050,0.018))]),Roughness=0.95,Normal=n('ShaderNodeBump',{'Strength':1.0,'Distance':0.5,'Height':ns}).outputs[0])
grid(260,260,-220,220,-10,460,h,gm,power=1.5)
pts=[]
while len(pts)<(1500):
    y=random.uniform(0,1)**0.8*430+14;x=random.uniform(-0.62,0.62)*(y+40)
    if abs(x-4-0.03*y)<3.5+y*0.035 and y<150: continue
    if any((x-a)**2+(y-b)**2<(2.6+y*0.010)**2 for a,b in pts[-400:]): continue
    pts.append((x,y));plant(random.choice(kinds),x,y,h(x,y)-0.3,random.uniform(.75,1.55),random.uniform(0,6.3),0.03)
# Air that catches the light.
bpy.ops.mesh.primitive_cube_add(size=1,location=(0,220,70));c=bpy.context.object;c.scale=(700,560,220)
v,n=material('air');n.t.links.new(n('ShaderNodeVolumePrincipled',{'Color':(0.80,0.92,0.84) if not DAY else (1,0.97,0.9),'Density':0.0052 if not DAY else 0.0060,'Anisotropy':0.55}).outputs[0],n.out.inputs['Volume']);c.data.materials.append(v)
camera((3,-9,h(3,-9)+5.5),(5,100,33),lens=27)
wn=world()
if DAY:
    background(wn,wn.ramp(wn('ShaderNodeSeparateXYZ',{0:wn('ShaderNodeTexCoord').outputs['Generated']}).outputs[2],[(0,(0.95,0.95,0.86)),(0.6,(0.62,0.80,0.92))]),0.9);sun((0.22,0.90,0.50),(1.0,0.90,0.70),9.0,0.8);exposure(0.0,'AgX - Base Contrast')
else:
    background(wn,wn.ramp(wn('ShaderNodeSeparateXYZ',{0:wn('ShaderNodeTexCoord').outputs['Generated']}).outputs[2],[(0,(0.030,0.075,0.060)),(0.6,(0.006,0.017,0.020))]),0.5);sun((0.14,0.90,0.52),(0.72,1.0,0.86),2.0,0.7);exposure(0.35)
render('forest')
