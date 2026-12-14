"""blender -b --factory-startup --python robots/build/sculpt_preview.py -- still|film OUT ids"""
import sys; import pathlib; B=str(pathlib.Path(__file__).resolve().parent); sys.path.insert(0,B)
import designs as D, motion as M, designs_sculpt, giants_preview, traceback, time
import remake, designs_giants as DG
M.rollalog=remake.by_name(M.rollalog)
ids=sys.argv[sys.argv.index('--')+3:]
for i in ids:
    setattr(DG if hasattr(DG,i) and not hasattr(D,i) else D,i,getattr(designs_sculpt,i))
t=time.time(); giants_preview.main(); print('TIME',time.time()-t)
