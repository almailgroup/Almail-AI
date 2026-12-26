from common import *
import numpy as np
def fir(seed,height=14.0,mat=None,trunk=None,dense=1.0,name='fir'):
    """A fir with real needles. Branches droop, and are longest near the ground."""
    R=np.random.default_rng(seed);V=[];F=[];cnt=0
    whorls=int(46*dense);tris=[]
    for w in range(whorls):
        u=(w+R.uniform(-.3,.3))/whorls;z=height*(0.07+0.92*u**0.93);L=height*0.215*max(0.0,1-u)**0.85*R.uniform(.78,1.12)+0.04
        nb=int(R.integers(6,9))
        for b in range(nb):
            a=2*math.pi*(b+R.uniform(-.35,.35))/nb+w*0.7;l=L*R.uniform(.72,1.1);rise=0.30-0.62*(1-u)
            d=np.array([math.cos(a),math.sin(a),0]);side=np.array([-d[1],d[0],0]);n=max(4,int(l/0.115*dense**.5))
            t=np.linspace(0.06,1,n)
            spine=np.outer(t*l,d)+np.array([0,0,z]);spine[:,2]+=rise*l*t-0.20*l*t*t+0.16*l*t**4
            # Twigs on both sides of the branch, each covered in needles.
            for s in(-1,1):
                tl=(0.34*l*np.clip(1-t,0,1)**0.75+0.10)*R.uniform(.65,1.15,n)
                td=(d*0.62+s*side*0.78)[None,:]+np.array([0,0,-0.22])+R.normal(0,.09,(n,3));td/=np.linalg.norm(td,axis=1)[:,None]
                k=9;q=np.linspace(0,1,k)[None,:,None]
                base=spine[:,None,:]+td[:,None,:]*tl[:,None,None]*q
                base=base.reshape(-1,3);dr=np.repeat(td,k,0);m=len(base)
                for _ in range(3):
                    nd=dr*0.75+R.normal(0,.62,(m,3));nd/=np.linalg.norm(nd,axis=1)[:,None];ln=R.uniform(.07,.125,m)[:,None]
                    wv=np.cross(nd,R.normal(0,1,(m,3)));wv/=np.linalg.norm(wv,axis=1)[:,None]+1e-6
                    tris.append(np.stack([base-wv*0.012,base+wv*0.012,base+nd*ln],1))
    # The leader: the young shoot at the very top.
    m=260;q=R.uniform(0,1,m)**1.3;base=np.stack([R.normal(0,.008,m),R.normal(0,.008,m),height*(0.93+0.115*q)],1);nd=R.normal(0,.55,(m,3))*(1-.6*q[:,None]);nd[:,2]=np.abs(nd[:,2])+.55;nd/=np.linalg.norm(nd,axis=1)[:,None];wv=np.cross(nd,R.normal(0,1,(m,3)));wv/=np.linalg.norm(wv,axis=1)[:,None]+1e-6
    tris.append(np.stack([base-wv*.012,base+wv*.012,base+nd*R.uniform(.07,.14,m)[:,None]],1))
    T=np.concatenate(tris).reshape(-1,3).astype(np.float32);nt=len(T)//3
    me=bpy.data.meshes.new(name);me.vertices.add(len(T));me.vertices.foreach_set('co',T.ravel())
    me.loops.add(len(T));me.loops.foreach_set('vertex_index',np.arange(len(T),dtype=np.int32));me.polygons.add(nt);me.polygons.foreach_set('loop_start',np.arange(0,len(T),3,dtype=np.int32))
    me.update();me.materials.append(mat);o=bpy.data.objects.new(name,me)
    v=[];f=[];s=7
    for j in range(9):
        r=height*0.013*(1-j/8)+0.012;v+=[(r*math.cos(2*math.pi*i/s),r*math.sin(2*math.pi*i/s),height*j/8) for i in range(s)]
    f=[(j*s+i,j*s+(i+1)%s,(j+1)*s+(i+1)%s,(j+1)*s+i) for j in range(8) for i in range(s)]
    tm=bpy.data.meshes.new('trunk');tm.from_pydata(v,[],f);tm.materials.append(trunk);to=bpy.data.objects.new('trunk',tm)
    return me,tm
def plant(kinds,x,y,z,scale,rot,tilt=0.0):
    a,b=kinds
    for m in(a,b):
        o=bpy.data.objects.new('t',m);bpy.context.collection.objects.link(o);o.location=(x,y,z);o.scale=(scale*random.uniform(.92,1.08),)*2+(scale,);o.rotation_euler=(tilt*random.uniform(-1,1),tilt*random.uniform(-1,1),rot)
        o.scale=(scale,scale,scale)
def needles(snow=0.0,color=(0.018,0.045,0.022)):
    m,n=material('needles');r=n('ShaderNodeObjectInfo').outputs['Random']
    base=n.mix(r,color,tuple(c*1.7 for c in color))
    if snow:
        g=n('ShaderNodeNewGeometry');p=n('ShaderNodeTexCoord').outputs['Object']
        ns=n('ShaderNodeTexNoise',{'Vector':p,'Scale':1.6,'Detail':4.0}).outputs[0]
        base=n.mix(n.maprange(ns,0.62-snow*0.32,0.70-snow*0.22),base,(0.86,0.90,0.95))
    d=n('ShaderNodeBsdfDiffuse',{'Color':base});t=n('ShaderNodeBsdfTranslucent',{'Color':base});x=n('ShaderNodeMixShader',{0:0.35,1:d,2:t});n.t.links.new(x.outputs[0],n.out.inputs['Surface']);return m
def bark():
    m,n=material('bark');principled(n,Base_Color=(0.030,0.020,0.014),Roughness=0.95);return m
