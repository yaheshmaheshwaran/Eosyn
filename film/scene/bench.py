"""Which settings cost time? One Blender, one frame, one change after another. Blender -b --factory-startup -P bench.py -- out=<folder> frames=330 w=960 h=540 spp=24"""
import os
s = open(os.path.dirname(os.path.abspath(__file__)) + '/film.py').read(); exec(compile(s[:s.index('t0 = time.time()\nfor n_')], __file__, 'exec'))
import time
cy = sc.cycles
def bounce(n): cy.max_bounces = n; cy.diffuse_bounces = min(n, 3); cy.glossy_bounces = min(n, 3); cy.transmission_bounces = min(n, 4)
def dust(v): [setattr(o, 'hide_render', v) for o in clouds]
def rc_(v): [setattr(bpy.data.objects[n].light_linking, 'receiver_collection', rc if v else None) for n in ('pane', 'dawn rim')]
TESTS = [('first', lambda: None, lambda: None), ('as is', lambda: None, lambda: None), ('no receiver link', lambda: rc_(False), lambda: rc_(True)), ('no light tree', lambda: setattr(cy, 'use_light_tree', False), lambda: setattr(cy, 'use_light_tree', True))]
for k in FRAMES:
    keys(k); state(k); sc.frame_set(k)
    for n_, on, off in TESTS:
        on(); t1 = time.time(); sc.render.filepath = f"{o_['out']}/{k:04d}_{n_.replace(' ', '_')}"; bpy.ops.render.render(write_still=False); print(f'FRAME {k} {n_}: {time.time() - t1:.1f}s', flush=True); off()
