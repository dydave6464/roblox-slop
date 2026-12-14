"""blender -b --factory-startup --python robots/build/sculpt_look.py -- OUT id

Pictures of one sculpted robot to check it: its head close up, front, back and side, and its texture."""
import sys; import pathlib; B=str(pathlib.Path(__file__).resolve().parent); sys.path.insert(0,B)
import bpy, json, designs_sculpt, giants_preview as G, motion as M, motion_giants as MG, designs_giants
from mathutils import Vector as V
from parts import Robot
import remake
M.rollalog=remake.by_name(M.rollalog)
out,i=sys.argv[sys.argv.index('--')+1:][:2]
info=next(x for x in json.load(open(B+'/../robots.json'))+designs_giants.ROSTER if x['id']==i)
cam=G.stage(900,700); r=Robot(info['colors']); getattr(designs_sculpt,i)(r); m=getattr(M,i,None) or getattr(MG,i); m=m(r)
root,t,size=r.finish(i,10,10,m); bpy.context.scene.frame_set(8); bpy.context.view_layer.update()
obs=[o for o in root.children_recursive if o.type=='MESH']
head=[o.matrix_world@v.co for o in obs if o.parent['part'] in('head','jaw') for v in o.data.vertices] 
every=[o.matrix_world@v.co for o in obs for v in o.data.vertices]
mid=lambda p:V([(min(q[a] for q in p)+max(q[a] for q in p))/2 for a in range(3)]); sz=lambda p:max(max(q[a] for q in p)-min(q[a] for q in p) for a in range(3))
for n,p,d in (('a-head',head or every,(-.9,-.7,.2)),('b-front',every,(-.35,-1,.15)),('c-back',every,(.8,.9,.45)),('d-side',every,(-1,0,.05))):
    d=V(d).normalized(); cam.rotation_euler=(-d).to_track_quat('-Z','Y').to_euler(); cam.location=mid(p)+d*sz(p)*2.35; bpy.context.scene.render.filepath=f'{out}/{i}-{n}.png'; bpy.ops.render.render(write_still=True)
r.pictures['colour'].save_render(f'{out}/{i}-tex.png')
