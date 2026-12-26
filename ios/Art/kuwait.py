from common import *
s=reset();random.seed(11)
def lathe(profile,mat,x,y,seg=72):
    v=[];f=[];k=len(profile)
    for r,z in profile: v+=[(r*math.cos(2*math.pi*i/seg),r*math.sin(2*math.pi*i/seg),z) for i in range(seg)]
    f=[(j*seg+i,j*seg+(i+1)%seg,(j+1)*seg+(i+1)%seg,(j+1)*seg+i) for j in range(k-1) for i in range(seg)]
    m=bpy.data.meshes.new('l');m.from_pydata(v,[],f);m.materials.append(mat);m.shade_smooth();o=bpy.data.objects.new('l',m);bpy.context.collection.objects.link(o);o.location=(x,y,0);return o
con,n=material('concrete');ns=n('ShaderNodeTexNoise',{'Vector':n('ShaderNodeTexCoord').outputs['Object'],'Scale':0.3,'Detail':6.0}).outputs[0]
principled(n,Base_Color=n.ramp(ns,[(0.3,(0.62,0.62,0.62)),(0.7,(0.78,0.77,0.75))]),Roughness=0.7)
disc,n=material('disc');c=n('ShaderNodeAttribute',attribute_name='tone').outputs['Color']
principled(n,Base_Color=c,Metallic=0.55,Roughness=0.24,Coat_Weight=0.6)
shell,n=material('shell');principled(n,Base_Color=(0.05,0.10,0.13),Metallic=0.6,Roughness=0.4)
def lamp(color,power):
    m,n=material('lamp');e=n('ShaderNodeEmission',{'Color':color,'Strength':power});n.t.links.new(e.outputs[0],n.out.inputs['Surface']);return m
glass=lamp((1.0,0.72,0.42),1.6 if not DAY else 0.5)
def ball(x,y,z,r,count,band=True):
    lathe([(r*math.cos(t),z+r*math.sin(t)) for t in [math.pi*(i/48-0.5) for i in range(49)]],shell,x,y)
    if band: lathe([(r*1.004*math.cos(t),z+r*1.004*math.sin(t)) for t in (-0.10,-0.03,0.04)],glass,x,y,96)
    # Thousands of enamelled steel discs, in a spiral, as on the real ones.
    v=[];f=[];tones=[];rad=r*math.sqrt(4/count)*0.93;g=math.pi*(3-math.sqrt(5));K=10
    cols=[(0.02,0.16,0.30),(0.03,0.30,0.42),(0.04,0.42,0.40),(0.30,0.42,0.50),(0.02,0.10,0.22),(0.05,0.34,0.30)]
    for i in range(count):
        zz=1-2*(i+.5)/count;a=g*i
        if band and -0.115<math.asin(zz)<0.055: continue
        q=math.sqrt(1-zz*zz);nr=Vector((q*math.cos(a),q*math.sin(a),zz));t=nr.orthogonal().normalized();b=nr.cross(t);p=nr*r*1.006;s0=len(v)
        v.append(p+nr*rad*0.22);v+=[p+(t*math.cos(6.2832*j/K)+b*math.sin(6.2832*j/K))*rad for j in range(K)]
        f+=[(s0,s0+1+j,s0+1+(j+1)%K) for j in range(K)];tones+=[random.choice(cols)]*K
    m=bpy.data.meshes.new('d');m.from_pydata(v,[],f);m.materials.append(disc);a=m.attributes.new('tone','FLOAT_COLOR','FACE')
    for i,t in enumerate(tones): a.data[i].color=(*t,1)
    m.shade_smooth();o=bpy.data.objects.new('d',m);bpy.context.collection.objects.link(o);o.location=(x,y,z)
def shaft(x,y,H,r0,r1):
    lathe([(r0*(1-u)**1.55+r1*(1-u)+0.35+(0.0 if u<.985 else -0.3),H*u) for u in [i/60 for i in range(61)]],con,x,y)
Y=560
shaft(-42,Y,187,7.5,4.6);ball(-42,Y,78,16,2600);ball(-42,Y,121,9.6,1300)
shaft(-122,Y+40,147,7.5,4.6);ball(-122,Y+40,74,15.6,2600)
shaft(10,Y+66,113,5,3.0)
# Floodlights at their feet.
for x,y,h in((-42,Y,187),(-122,Y+40,147),(10,Y+66,113)):
    for dx in(-34,30):
        l=bpy.data.lights.new('f','SPOT');l.energy=(0.62e6 if not DAY else 0);l.color=(1.0,0.80,0.62);l.spot_size=math.radians(56);l.spot_blend=0.8;l.shadow_soft_size=1.0
        o=bpy.data.objects.new('f',l);bpy.context.collection.objects.link(o);o.location=(x+dx,y-46,3);o.rotation_euler=(Vector((x,y,h*0.52))-o.location).to_track_quat('-Z','Y').to_euler()
# Buildings, with lit rooms behind glass, fading into the haze.
def facade(seed,fl=3.7,wd=3.0,lit=0.36,tint=(0.03,0.045,0.07),stripe=0.0):
    m,n=material('b');p=n('ShaderNodeTexCoord').outputs['Object'];x=n('ShaderNodeSeparateXYZ',{0:p});g=n('ShaderNodeNewGeometry')
    u=n.math('ADD',x.outputs[0],x.outputs[1]);iu=n.math('FLOOR',n.math('DIVIDE',u,wd));iv=n.math('FLOOR',n.math('DIVIDE',x.outputs[2],fl))
    fu=n.math('FRACT',n.math('DIVIDE',u,wd));fv=n.math('FRACT',n.math('DIVIDE',x.outputs[2],fl))
    rnd=n('ShaderNodeObjectInfo').outputs['Random']
    w=n('ShaderNodeTexWhiteNoise',{'Vector':n('ShaderNodeCombineXYZ',{0:iu,1:iv,2:n.math('ADD',n.math('MULTIPLY',rnd,90.0),seed)}).outputs[0]},noise_dimensions='3D')
    fw=n('ShaderNodeTexWhiteNoise',{'Vector':n('ShaderNodeCombineXYZ',{0:iv,1:rnd,2:seed}).outputs[0]},noise_dimensions='3D').outputs[0]
    hc=n('ShaderNodeSeparateColor',{0:w.outputs['Color']})
    on=n.math('GREATER_THAN',n.math('ADD',w.outputs[0],n.math('MULTIPLY',n.math('GREATER_THAN',fw,0.86),0.45)),1-lit)
    pane=n.math('MULTIPLY',n.math('MULTIPLY',n.math('GREATER_THAN',fu,0.10),n.math('LESS_THAN',fu,0.92)),n.math('MULTIPLY',n.math('GREATER_THAN',fv,0.20),n.math('LESS_THAN',fv,0.90)))
    top=n.math('LESS_THAN',n.math('ABSOLUTE',n('ShaderNodeSeparateXYZ',{0:g.outputs['Normal']}).outputs[2]),0.5)
    glow=n.math('MULTIPLY',n.math('MULTIPLY',on,pane),n.math('MULTIPLY',top,n.math('ADD',0.12,n.math('POWER',hc.outputs[1],2.2))))
    col=n.ramp(hc.outputs[2],[(0,(1.0,0.56,0.24)),(0.62,(1.0,0.76,0.50)),(0.8,(0.92,0.95,1.0)),(1,(0.62,0.82,1.0))])
    b=principled(n,Base_Color=n.mix(pane,(0.10,0.10,0.11) if not DAY else (0.50,0.50,0.49),tint if not DAY else (0.10,0.17,0.22)),Roughness=n.maprange(pane,0,1,0.6,0.10),Metallic=n.math('MULTIPLY',pane,0.35),Emission_Color=col,Emission_Strength=n.math('MULTIPLY',glow,1.05 if not DAY else 0.0))
    z=n('ShaderNodeCameraData').outputs['View Distance'];hz=n.math('MULTIPLY',n.maprange(z,700,3600,0.0,0.62),n.maprange(x.outputs[2],420,0,0.55,1.0))
    e=n('ShaderNodeEmission',{'Color':(0.30,0.150,0.165) if not DAY else (0.66,0.74,0.80),'Strength':0.42 if not DAY else 1.0});mx=n('ShaderNodeMixShader',{0:hz,1:b,2:e});n.t.links.new(mx.outputs[0],n.out.inputs['Surface']);return m
kinds=[facade(1),facade(2,4.2,5.5,0.30),facade(3,3.5,2.2,0.42),facade(4,4.0,9.0,0.46),facade(5,3.4,1.6,0.26)]
crown=lamp((0.65,0.85,1.0),2.2 if not DAY else 0)
red=lamp((1.0,0.05,0.03),60.0 if not DAY else 0)
def box(x,y,w,d,h,m,rot=0.0,taper=1.0,z=0,twist=0.0,steps=1):
    v=[];f=[]
    for j in range(steps+1):
        u=j/steps;k=1+(taper-1)*u;a=rot+twist*u
        for sx,sy in((-1,-1),(1,-1),(1,1),(-1,1)):
            px,py=sx*w/2*k,sy*d/2*k;v.append((px*math.cos(a)-py*math.sin(a),px*math.sin(a)+py*math.cos(a),z+h*u))
    for j in range(steps): f+=[(j*4+i,j*4+(i+1)%4,(j+1)*4+(i+1)%4,(j+1)*4+i) for i in range(4)]
    f.append(tuple(steps*4+i for i in range(4)));me=bpy.data.meshes.new('b');me.from_pydata(v,[],f);me.materials.append(m);o=bpy.data.objects.new('b',me);bpy.context.collection.objects.link(o);o.location=(x,y,0);return o
def tower(x,y,w,h,m):
    r=random.uniform(-.5,.5);d=w*random.uniform(.7,1.2);t=random.random()
    if t<0.35: box(x,y,w,d,h,m,r)
    elif t<0.6: box(x,y,w,d,h*.72,m,r);box(x,y,w*.72,d*.72,h*.28,m,r,z=h*.72)
    elif t<0.8: box(x,y,w,d,h,m,r,taper=random.uniform(.6,.85))
    else: box(x,y,w,d,h*.9,m,r);box(x-w*.18,y,w*.5,d*.9,h*.1,m,r,z=h*.9)
    if h>150:
        box(x,y,1.4,1.4,h*.13,con,z=h*.98)
        bpy.ops.mesh.primitive_uv_sphere_add(radius=1.3,location=(x,y,h*1.11),segments=8,ring_count=6);bpy.context.object.data.materials.append(red)
        if random.random()<.45: box(x,y,w*1.02,d*1.02,2.2,crown,r,z=h*.97)
for _ in range(330):
    y=random.uniform(1150,3000);x=random.uniform(-0.75,0.80)*y;c=math.exp(-((x/y-0.26)/0.17)**2)
    h=random.uniform(16,60)+c*random.random()**1.6*270;tower(x,y,random.uniform(24,46),h,random.choice(kinds))
for x,y,w,h in((330,1500,44,300),(455,1620,40,262),(560,1750,46,225),(250,1700,38,215),(395,1950,50,330),(690,1900,44,240)): tower(x,y,w,h,random.choice(kinds))
box(505,1950,62,54,412,kinds[2],0.3,0.80,twist=0.75,steps=24)   # The twisting one.
box(196,1900,16,16,300,con,0,0.55);ball(196,1900,262,17,200,False);box(196,1900,3,3,372,con,0,0.4)
# The shore, with its lamps.
land,n=material('land');principled(n,Base_Color=(0.035,0.030,0.028) if not DAY else (0.40,0.34,0.27),Roughness=0.9)
def isl(x,y): return 3.2 if y>Y-58+18*noise.noise(Vector((x/90,1,1)))+max(0,x-60)*1.6+max(0,-x-190)*1.2 else -4
grid(420,120,-420,420,Y-90,Y+620,isl,land,smooth=False)
box(0,2300,9000,1100*2-60,3.0,land)
warm=lamp((1.0,0.62,0.28),95.0 if not DAY else 0);green,n=material('palm');principled(n,Base_Color=(0.020,0.045,0.018),Roughness=0.8)
def dot(x,y,z,r,m): bpy.ops.mesh.primitive_uv_sphere_add(radius=r,location=(x,y,z),segments=8,ring_count=6);bpy.context.object.data.materials.append(m)
for i in range(26): dot(-205+i*10.5,Y-34+18*noise.noise(Vector(((-205+i*10.5)/90,1,1))),8.5,0.55,warm)
for i in range(110): dot(-1500+i*30,1205,9,1.1,warm)
random.seed(5)
for i in range(70):
    x=random.uniform(-200,70);y=random.uniform(Y-28,Y+30);r=random.uniform(2.2,4.4);bpy.ops.mesh.primitive_ico_sphere_add(radius=r,location=(x,y,3+r*.7),subdivisions=2);o=bpy.context.object;o.scale=(1,1,.8);o.data.materials.append(green)
    for v in o.data.vertices: v.co*=1+0.35*noise.noise(v.co*1.3+Vector((i,0,0)))
box(-60,Y-8,120,26,7,facade(9,3.5,3.0,0.85),0)
# The bay.
w,n=material('sea');p=n('ShaderNodeTexCoord').outputs['Object'];mp=n('ShaderNodeMapping',{'Vector':p,'Scale':(0.45,1.0,1.0)}).outputs[0]
a=n('ShaderNodeTexNoise',{'Vector':mp,'Scale':0.10,'Detail':6.0,'Roughness':0.55}).outputs[0]
b=n('ShaderNodeBump',{'Strength':0.34,'Distance':1.0,'Height':a})
principled(n,Base_Color=(0.004,0.012,0.022) if not DAY else (0.010,0.075,0.095),Roughness=0.06,IOR=1.33,Normal=b.outputs[0],Specular_IOR_Level=0.7)
grid(2,2,-9000,9000,-60,9000,lambda x,y:0,w)
camera((0,-40,13),(26,560,92),lens=41)
n=world();d=n('ShaderNodeTexCoord').outputs['Generated'];x=n('ShaderNodeSeparateXYZ',{0:d});up=x.outputs[2]
inv=n.math('DIVIDE',1.0,n.math('MAXIMUM',n.math('ADD',up,0.06),0.03));pl=n('ShaderNodeCombineXYZ',{0:n.math('MULTIPLY',x.outputs[0],inv),1:n.math('MULTIPLY',x.outputs[1],inv),2:0.0}).outputs[0]
def cl(o): return n('ShaderNodeTexNoise',{'Vector':n('ShaderNodeMapping',{'Vector':pl,'Scale':(0.35,1.1,1),'Location':(4.3,o,0)}).outputs[0],'Scale':0.8,'Detail':14.0,'Roughness':0.58,'Distortion':0.3}).outputs[0]
c1,c2=cl(0.0),cl(0.10);cover=n.math('MULTIPLY',n.maprange(c1,0.46,0.72),n.maprange(up,0.02,0.14));lit=n.maprange(n.math('SUBTRACT',c2,c1),-0.05,0.06)
if DAY:
    background(n,n.mix(n.math('MULTIPLY',cover,0.75),sky(n,24,-120,sun_disc=False),n.mix(lit,(5.4,5.9,6.4),(8.0,7.8,7.5))),0.12);sun((-0.75,-0.52,0.45),(1.0,0.90,0.78),3.6,0.6);exposure(0.15,'AgX - Base Contrast')
else:
    g=n.ramp(up,[(0.0,(0.95,0.33,0.115)),(0.055,(0.62,0.215,0.150)),(0.15,(0.215,0.120,0.205)),(0.32,(0.052,0.062,0.160)),(0.70,(0.011,0.019,0.066)),(1,(0.006,0.011,0.040))],'EASE')
    side=n.maprange(x.outputs[0],-0.8,0.7,0.55,1.15);g=n('ShaderNodeVectorMath',{0:g,'Scale':side},operation='SCALE').outputs[0]
    cc=n.mix(lit,(0.050,0.040,0.080),n.ramp(up,[(0.02,(1.0,0.36,0.17)),(0.3,(0.40,0.16,0.22)),(0.7,(0.06,0.05,0.12))]))
    v=n('ShaderNodeTexVoronoi',{'Vector':d,'Scale':120});h=n('ShaderNodeSeparateColor',{0:v.outputs['Color']});st=n.math('MULTIPLY',n.math('MULTIPLY',n.maprange(v.outputs['Distance'],0.05,0),n.math('POWER',h.outputs[0],7.0)),n.maprange(up,0.30,0.6,0,1.0))
    background(n,n.mix(1.0,n.mix(n.math('MULTIPLY',cover,0.8),g,cc),n('ShaderNodeCombineColor',{0:st,1:st,2:st}).outputs[0],'ADD'),0.75);exposure(0.55)
render('kuwait')
