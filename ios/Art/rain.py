from common import *
s=reset();random.seed(7)
# The street outside, far out of focus.
def lamp(color,power):
    m,n=material('lamp');e=n('ShaderNodeEmission',{'Color':color,'Strength':power});n.t.links.new(e.outputs[0],n.out.inputs['Surface']);return m
cols=[((1.0,0.50,0.17),1.0),((1.0,0.42,0.12),1.0),((1.0,0.10,0.06),0.9),((0.20,0.75,0.95),0.7),((1.0,0.74,0.42),0.7),((0.10,0.85,0.55),0.5),((1.0,0.22,0.42),0.5)]
ms=[lamp(c,(9.0 if not DAY else 13.0)*p) for c,p in cols]
for i in range(75):
    y=random.uniform(9,30);x=random.uniform(-.36,.36)*y;z=(-0.44+0.60*random.random()**1.3)*y*0.8
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.035*y/12*random.uniform(.7,1.5),location=(x,y,z),segments=8,ring_count=6);bpy.context.object.data.materials.append(random.choices(ms,[5,5,3,2,4,1.2,1.2])[0])
# Drops on the glass: flattened beads, some joined, some with a tail.
g,n=material('water');b=n('ShaderNodeBsdfGlass',{'IOR':1.33,'Roughness':0.0});n.t.links.new(b.outputs[0],n.out.inputs['Surface'])
V=[];F=[]
def drop(x,z,r,sx=1.0,sz=1.0,tail=0.0,flat=0.42):
    s0=len(V);A=22;B=7;e=[random.uniform(-.09,.09) for _ in range(3)]
    for j in range(B):
        t=j/(B-1)*math.pi/2
        for i in range(A):
            a=2*math.pi*i/A;q=1+e[0]*math.sin(2*a)+e[1]*math.cos(3*a)+e[2]*math.sin(3*a);cx=math.cos(a)*math.cos(t)*q;cz=math.sin(a)*math.cos(t)*q
            zz=cz*sz*(1+tail*max(0,cz));xx=cx*sx*(1-0.45*min(1,tail)*max(0,cz))
            V.append((x+xx*r,-math.sin(t)*r*flat,z+zz*r))
    for j in range(B-1):
        F.extend((s0+j*A+i,s0+j*A+(i+1)%A,s0+(j+1)*A+(i+1)%A,s0+(j+1)*A+i) for i in range(A))
    F.append(tuple(s0+i for i in range(A)))
used=[]
def free(x,z,r):
    return all((x-a)**2+(z-b)**2>(r+c)**2*0.80 for a,b,c in used)
W,H=0.42,0.55
for k in range(52): 
    for _ in range(40):
        r=random.uniform(.0085,.0165);x,z=random.uniform(-W,W),random.uniform(-H,H)
        if free(x,z,r*1.2): used.append((x,z,r*1.15));drop(x,z,r,1,random.uniform(1.0,1.35),random.choice((0,0,.35,.8)));break
for k in range(420):
    for _ in range(12):
        r=random.uniform(.0035,.0080);x,z=random.uniform(-W,W),random.uniform(-H,H)
        if free(x,z,r): used.append((x,z,r));drop(x,z,r,1,random.uniform(.95,1.2));break
for k in range(3600):
    r=.0009+.0024*random.random()**2.2;x,z=random.uniform(-W,W),random.uniform(-H,H)
    if free(x,z,r): used.append((x,z,r)) if r>.002 else None;drop(x,z,r)
m=bpy.data.meshes.new('d');m.from_pydata(V,[],F);m.materials.append(g);m.shade_smooth();o=bpy.data.objects.new('d',m);bpy.context.collection.objects.link(o)
camera((0,-1.05,0),(0,0,0),lens=54,fstop=0.95,focus=1.047);bpy.context.scene.camera.data.dof.aperture_blades=0
n=world();z=n('ShaderNodeSeparateXYZ',{0:n('ShaderNodeTexCoord').outputs['Generated']}).outputs[2]
if DAY: background(n,n.ramp(n.maprange(z,-0.45,0.5,0,1,False),[(0,(0.42,0.44,0.50)),(0.40,(0.52,0.64,0.76)),(0.60,(0.80,0.84,0.86)),(1,(0.36,0.56,0.78))]),0.9);exposure(0.0,'AgX - Base Contrast')
else: background(n,n.ramp(n.maprange(z,-0.45,0.5,0,1,False),[(0,(0.030,0.024,0.030)),(0.42,(0.050,0.055,0.085)),(0.62,(0.022,0.034,0.066)),(1,(0.006,0.011,0.026))]),0.9);exposure(0.1)
render('rain')
