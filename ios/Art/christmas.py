from trees import *
s=reset();random.seed(21)
nm=needles(1.0,(0.012,0.034,0.022));near=needles(0.70,(0.012,0.038,0.024));bk=bark()
kinds=[fir(i+20,15.0,nm,bk,1.0) for i in range(3)];closer=[fir(i+40,11.0,near,bk,1.25) for i in range(2)]
CX,CY=-3.2,34.0
def h(x,y):
    b=fbm(x/26,y/26,5,4)*0.9+max(0,y-46)*0.085+max(0,abs(x)-9)**1.3*0.035
    k=min(1,max(0,(math.hypot(x-CX,(y-CY))-6)/8));return b*k+0.05
snow,n=material('snow');p=n('ShaderNodeTexCoord').outputs['Object']
ns=n('ShaderNodeTexNoise',{'Vector':p,'Scale':0.9,'Detail':8.0,'Roughness':0.5}).outputs[0];gr=n('ShaderNodeTexNoise',{'Vector':p,'Scale':70.0,'Detail':2.0}).outputs[0]
principled(n,Base_Color=(0.86,0.90,0.95),Roughness=0.62,Subsurface_Weight=0.35,Subsurface_Radius=(0.10,0.13,0.18),Subsurface_Scale=0.6,Normal=n('ShaderNodeBump',{'Strength':0.5,'Distance':0.22,'Height':n.math('ADD',ns,n.math('MULTIPLY',gr,0.10))}).outputs[0])
grid(420,420,-150,150,-14,330,h,snow,power=1.8)
wood,n=material('wood');p=n('ShaderNodeTexCoord').outputs['Object'];g=n('ShaderNodeTexNoise',{'Vector':n('ShaderNodeMapping',{'Vector':p,'Scale':(0.5,6,6)}).outputs[0],'Scale':3.0,'Detail':8.0}).outputs[0]
principled(n,Base_Color=n.ramp(g,[(0.3,(0.050,0.022,0.010)),(0.7,(0.150,0.070,0.032))]),Roughness=0.75)
def lamp(color,power):
    m,n=material('lamp');e=n('ShaderNodeEmission',{'Color':color,'Strength':power});n.t.links.new(e.outputs[0],n.out.inputs['Surface']);return m
win,n=material('window');p=n('ShaderNodeTexCoord').outputs['Object'];nn=n('ShaderNodeTexNoise',{'Vector':p,'Scale':1.3,'Detail':3.0}).outputs[0]
e=n('ShaderNodeEmission',{'Color':n.ramp(nn,[(0.3,(1.0,0.34,0.08)),(0.7,(1.0,0.60,0.24))]),'Strength':n.maprange(nn,0.25,0.75,3.0,9.0) if not DAY else 2.2});n.t.links.new(e.outputs[0],n.out.inputs['Surface'])
def put(o,parent): o.parent=parent;return o
root=bpy.data.objects.new('cabin',None);bpy.context.collection.objects.link(root);root.location=(CX,CY,0.0);root.rotation_euler=(0,0,math.radians(24))
def cube(x,y,z,a,b,c,m,rot=(0,0,0),bev=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1);o=bpy.context.object;o.location=(x,y,z);o.scale=(a,b,c);o.rotation_euler=rot;o.data.materials.append(m)
    if bev: bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);q=o.modifiers.new('b','BEVEL');q.width=bev;q.segments=4;o.data.shade_smooth()
    return put(o,root)
W,D,Hh=7.2,5.6,2.7
def log(x,y,z,l,ax):
    bpy.ops.mesh.primitive_cylinder_add(radius=0.15,depth=l,vertices=16);o=bpy.context.object;o.location=(x,y,z);o.rotation_euler=(0,math.pi/2,0) if ax=='x' else (math.pi/2,0,0);o.data.materials.append(wood);o.data.shade_smooth();return put(o,root)
for i in range(10):
    z=0.15+i*0.275
    for y in(-D/2,D/2): log(0,y,z,W+0.7,'x')
    for x in(-W/2,W/2): log(x,0,z+0.13,D+0.7,'y')
cube(0,0,Hh/2,W-.1,D-.1,Hh,wood)
pitch=math.radians(38);run=D/2+0.85;L=run/math.cos(pitch);top=Hh+D/2*math.tan(pitch)
for sg in(-1,1):   # The roof, under deep snow. Its ridge runs along x.
    cube(0,sg*run/2,top-run/2*math.tan(pitch)+0.12,W+1.7,L,0.14,wood,(-sg*pitch,0,0))
    cube(0,sg*(run/2+0.02),top-run/2*math.tan(pitch)+0.40,W+1.9,L+0.22,0.44,snow,(-sg*pitch,0,0),0.19)
for x in(-W/2,W/2):
    me=bpy.data.meshes.new('g');me.from_pydata([(x,-D/2,Hh),(x,D/2,Hh),(x,0,top)],[],[(0,1,2)]);me.materials.append(wood);o=bpy.data.objects.new('g',me);bpy.context.collection.objects.link(o);put(o,root)
def window(x,y,z,a,c,side):
    if side=='y':
        cube(x,y-.10,z,a,.10,c,win)
        for k in(-1,0,1): cube(x+k*a/2,y-.20,z,.09 if k else .05,.12,c+.12,wood)
        for k in(-1,0,1): cube(x,y-.20,z+k*c/2,a+.12,.12,.09 if k else .05,wood)
        cube(x,y-.30,z-c/2-.02,a+.24,.24,.10,snow,bev=.045)
    else:
        cube(x+.10,y,z,.10,a,c,win)
        for k in(-1,0,1): cube(x+.20,y+k*a/2,z,.12,.09 if k else .05,c+.12,wood)
        for k in(-1,0,1): cube(x+.20,y,z+k*c/2,.12,a+.12,.09 if k else .05,wood)
for x in(-2.2,2.2): window(x,-D/2-.1,1.5,1.35,1.2,'y')
cube(0,-D/2-.18,1.05,1.05,.10,2.05,wood);cube(0,-D/2-.25,1.55,.55,.06,.6,win)
window(W/2+.1,0,1.5,1.4,1.2,'x');window(W/2+.1,0,3.6,.8,.8,'x')
stone,n=material('stone');principled(n,Base_Color=(0.10,0.095,0.09),Roughness=0.9)
cube(2.2,0.9,top+.45,.95,.95,2.6,stone);cube(2.2,0.9,top+1.85,1.15,1.15,.30,snow,bev=.12)
warm=[]
if not DAY:
    for x,y,z,e in((-2.2,-D/2-.9,1.4,95),(2.2,-D/2-.9,1.4,95),(W/2+1,0,1.5,80)):
        l=bpy.data.lights.new('w','POINT');l.energy=e;l.color=(1.0,0.48,0.16);l.shadow_soft_size=.5;o=bpy.data.objects.new('w',l);bpy.context.collection.objects.link(o);o.location=(x,y,z);put(o,root)
# Trees round a clearing.
def ok(x,y): return math.hypot(x-CX,(y-CY)*1.0)>8.2 and not(abs(x-CX-(34-y)*0.10)<5.5 and y<36)
pts=[]
while len(pts)<620:
    y=random.uniform(0,1)**0.75*260+24;x=random.uniform(-0.6,0.6)*(y+16)
    if not ok(x,y) or any((x-a)**2+(y-b)**2<(2.7+y*.008)**2 for a,b in pts[-300:]): continue
    pts.append((x,y));plant(random.choice(kinds),x,y,h(x,y)-.35,random.uniform(.65,1.25),random.uniform(0,6.3),.03)
# Two with lights.
bulbs=[lamp(c,p if not DAY else p*.25) for c,p in(((1.0,0.52,0.16),42),((1.0,0.04,0.03),46),((1.0,0.62,0.24),42),((0.08,0.75,0.35),22))]
for (x,y,sc,k) in((6.6,27.0,0.86,0),(-13.2,30.5,0.98,1),(12.6,36,1.05,1)):
    z=h(x,y)-.2;plant(closer[k],x,y,z,sc,1.0+k);Ht=11*sc
    for i in range(170):
        u=(i+.5)/170;a=i*2.39996;zz=Ht*(.10+.86*u);r=Ht*.215*(1-u)**.80*random.uniform(.80,1.0)+.05
        bpy.ops.mesh.primitive_ico_sphere_add(radius=.052,subdivisions=1,location=(x+r*math.cos(a),y+r*math.sin(a),z+zz-.12*r));bpy.context.object.data.materials.append(random.choices(bulbs,[6,3,3,1.2])[0])
    if k==0:
        v=[(math.cos(math.pi*i/5)*(.40 if i%2==0 else .16),0,math.sin(math.pi*i/5)*(.40 if i%2==0 else .16)) for i in range(10)];me=bpy.data.meshes.new('s');me.from_pydata([(a*math.cos(.31)-c*math.sin(.31),-.05,a*math.sin(.31)+c*math.cos(.31)) for a,_,c in v],[],[tuple(range(10))]);me.materials.append(lamp((1,.66,.25),30 if not DAY else 6));o=bpy.data.objects.new('s',me);bpy.context.collection.objects.link(o);o.location=(x,y,z+Ht+.15)
camera((1.2,-6,3.0),(.6,34,7.4),lens=37)
n=world();up=n('ShaderNodeSeparateXYZ',{0:n('ShaderNodeTexCoord').outputs['Generated']}).outputs[2];d=n('ShaderNodeTexCoord').outputs['Generated']
if DAY:
    background(n,n.ramp(up,[(0,(0.90,0.88,0.86)),(0.3,(0.62,0.76,0.90)),(1,(0.30,0.50,0.76))]),0.75);sun((-.72,-.30,.36),(1.0,0.83,0.66),3.0,1.0);exposure(-0.15,'AgX - Base Contrast')
else:
    g=n.ramp(up,[(0.0,(0.030,0.100,0.115)),(0.22,(0.014,0.052,0.070)),(0.6,(0.004,0.016,0.028)),(1,(0.002,0.008,0.016))],'EASE')
    v=n('ShaderNodeTexVoronoi',{'Vector':d,'Scale':95});hc=n('ShaderNodeSeparateColor',{0:v.outputs['Color']});st=n.math('MULTIPLY',n.math('MULTIPLY',n.maprange(v.outputs['Distance'],.05,0),n.math('POWER',hc.outputs[0],7.0)),n.maprange(up,.15,.5,0,.9))
    background(n,n.mix(1.0,g,n('ShaderNodeCombineColor',{0:st,1:st,2:st}).outputs[0],'ADD'),1.0);sun((.55,-.50,.62),(0.50,0.80,1.0),0.22,1.2);exposure(0.75)
render('christmas')
