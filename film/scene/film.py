"""The film's 3D scene. Reads the plan, builds the pages, light, steam and dust around the desk, and renders frames.
Blender -b --factory-startup -P film.py -- out=<folder> frames=0-1223 [step=1 w=2560 h=1440 spp=48 engine=cycles|eevee png=0]
Frames that exist are skipped, so a stopped render can go on where it was."""
import os, sys, time
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE); sys.dont_write_bytecode = True
exec(compile(open(HERE + '/desk.py').read(), HERE + '/desk.py', 'exec'))
import geo
NF = json.load(open(HERE + '/../timing.json'))['frames']
o_ = dict(out='', frames=f'0-{NF - 1}', step='1', w='2560', h='1440', spp='48', engine='cycles', png='0', blur='1', thr='.02', plan=_C + '/plan.npz')
o_.update(a.split('=', 1) for a in sys.argv[sys.argv.index('--') + 1:]); Z = dict(np.load(o_['plan'])); CUE = json.load(open(HERE + '/../timing.json'))['cues']
SPEC = [p.split('-') for p in o_['frames'].split(',')]; FRAMES = [k for p in SPEC for k in range(int(p[0]), int(p[-1]) + 1, int(o_['step']))]
EEVEE = o_['engine'] == 'eevee'; ext = 'png' if o_['png'] == '1' else 'exr'; name = lambda k: f"{o_['out']}/{k:04d}.{ext}"
TODO = [k for k in FRAMES if not os.path.exists(name(k))]; os.makedirs(o_['out'], exist_ok=True)
if not TODO: print('POINTS nothing to do'); sys.exit()
B = lambda q: Vector((q[0] * U, -q[1] * U, q[2] * U)); flipv = lambda q: Vector((q[0], -q[1], q[2]))

# ---------------------------------------------------------------- the camera
cam = bpy.data.cameras.new('cam'); co = bpy.data.objects.new('cam', cam); sc.collection.objects.link(co); sc.camera = co
cam.sensor_fit = 'HORIZONTAL'; cam.sensor_width = 36; cam.clip_start = .02; cam.clip_end = 1000; cam.dof.use_dof = True; cam.dof.aperture_blades = 9; co.rotation_mode = 'QUATERNION'
AX = geo.look(Z['eye'], Z['tgt'], Z['roll'])

# ---------------------------------------------------------------- the opening newspaper is printed much finer where the camera flies over it
def fine():
    m = bpy.data.materials['print a']; t = m.node_tree; b = next(n for n in t.nodes if n.type == 'TEX_IMAGE'); u = b.inputs[0].links[0].from_socket; s = t.nodes.new('ShaderNodeSeparateXYZ'); t.links.new(u, s.inputs[0])
    def mr(v, a, z): n = t.nodes.new('ShaderNodeMapRange'); n.clamp = False; t.links.new(v, n.inputs[0]); n.inputs[1].default_value = a; n.inputs[2].default_value = z; return n.outputs[0]
    x, y = mr(s.outputs[0], 20 / 900, 700 / 900), mr(s.outputs[1], 1 - 660 / 1240, 1 - 120 / 1240); c = t.nodes.new('ShaderNodeCombineXYZ'); t.links.new(x, c.inputs[0]); t.links.new(y, c.inputs[1])
    i = t.nodes.new('ShaderNodeTexImage'); i.image = bpy.data.images.load(ART + '/macro.png'); i.extension = 'CLIP'; i.interpolation = 'Cubic'; t.links.new(c.outputs[0], i.inputs[0])
    mx = t.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; outs = [l.to_socket for l in b.outputs[0].links]; t.links.new(i.outputs[1], mx.inputs[0]); t.links.new(b.outputs[0], mx.inputs[6]); t.links.new(i.outputs[0], mx.inputs[7])
    for q in outs: t.links.new(mx.outputs[2], q)
    # Up close, ink sits on the fibres: it is a little proud of the paper and a little shinier
    bw = t.nodes.new('ShaderNodeRGBToBW'); t.links.new(mx.outputs[2], bw.inputs[0]); bs = next(n for n in t.nodes if n.type == 'BSDF_PRINCIPLED'); old = bs.inputs['Normal'].links[0].from_node
    k = Mat.__new__(Mat); k.m, k.t, k.b = m, t, bs; k.pos = t.nodes.new('ShaderNodeTexCoord').outputs['Object']
    grain = k.noise(190, 5, rough=.75); strands = k.noise(1, 3, k.vec(*(k.math('MULTIPLY', q, r) for q, r in zip(k.xyz(), (90, 260, 1)))), .7)
    k.set(Normal=k.bump(k.math('ADD', k.math('MULTIPLY', bw.outputs[0], -.0016), k.math('ADD', k.math('MULTIPLY', grain, .0035), k.math('MULTIPLY', strands, .0022))), 1., .55, old.outputs[0]), Roughness=k.ramp(bw.outputs[0], .02, .5, .42, .82))
fine()

# ---------------------------------------------------------------- the pages
G0, G1 = 18, 25; PW, PH = Z['paper']; pages = []
def page_mat(k):
    m = Mat(f'news {k}'); u = m.xyz(m.n('ShaderNodeUVMap', uv_map='uv').outputs[0]); back = m.n('ShaderNodeNewGeometry').outputs['Backfacing']
    x = m.math('ADD', m.math('MULTIPLY', u[0], m.math('SUBTRACT', 1, back)), m.math('MULTIPLY', m.math('SUBTRACT', 1, u[0]), back))
    i = m.img(ART + f'/page_{k:02d}.png', m.vec(x, u[1], 0), ext='EXTEND').outputs[0]; c = m.mix(1, m.mix(1, i, (.93, .93, .91), 'MULTIPLY'), m.math('ADD', .94, m.math('MULTIPLY', m.noise(1.4, 4), .08)), 'MULTIPLY')
    m.set(Base_Color=c, Roughness=.78, Specular_IOR_Level=.25, Normal=m.bump(m.math('ADD', m.noise(20, 4), m.math('MULTIPLY', m.noise(1.1, 3), 5)), .0035))
    tr = m.n('ShaderNodeBsdfTranslucent'); m.put(tr.inputs[0], c); mx = m.n('ShaderNodeMixShader'); mx.inputs[0].default_value = .24; m.t.links.new(m.b.outputs[0], mx.inputs[1]); m.t.links.new(tr.outputs[0], mx.inputs[2]); m.t.links.new(mx.outputs[0], m.out.inputs[0]); return m.m
PM = [page_mat(k) for k in range(12)]
S_, T_ = np.meshgrid(np.linspace(-1, 1, G0 + 1), np.linspace(-1, 1, G1 + 1)); s_, t_ = S_.ravel(), T_.ravel(); flat = np.stack([s_ * PW / 2 * U, t_ * PH / 2 * U, np.zeros_like(s_)], 1)
SHAPES = [s_ ** 2 - .33, t_ ** 2 - .33, s_ * t_, np.sin(np.pi * 1.2 * t_ + .6 * s_)]
faces = [(j * (G0 + 1) + i, j * (G0 + 1) + i + 1, (j + 1) * (G0 + 1) + i + 1, (j + 1) * (G0 + 1) + i) for j in range(G1) for i in range(G0)]
for i in range(Z['pos'].shape[1]):
    me = bpy.data.meshes.new(f'sheet {i}'); me.from_pydata(flat.tolist(), [], faces); me.materials.append(PM[0 if i in (29, 59) else (i % 30) % 11 + 1]); me.uv_layers.new(name='uv')
    li = np.empty(len(me.loops), int); me.loops.foreach_get('vertex_index', li); me.uv_layers['uv'].data.foreach_set('uv', np.stack([(s_[li] + 1) / 2, (t_[li] + 1) / 2], 1).ravel().astype('f')); me.shade_smooth()
    o = bpy.data.objects.new(f'sheet {i}', me); sc.collection.objects.link(o); o.rotation_mode = 'QUATERNION'; o.shape_key_add(name='flat')
    for n_, h in enumerate(SHAPES):
        k = o.shape_key_add(name=f'b{n_}'); q = flat.copy(); q[:, 2] += h * U; k.data.foreach_set('co', q.ravel().astype('f')); k.slider_min, k.slider_max = -10, 10; k.value = 0
    o.pass_index = 1; pages.append(o)

# ---------------------------------------------------------------- the screen: the interface is added later in full 4K; here it only lights the room
sm.t.nodes.clear(); s2 = Mat.__new__(Mat); s2.m, s2.t = sm.m, sm.t; s2.b = s2.n('ShaderNodeBsdfPrincipled'); s2.out = s2.n('ShaderNodeOutputMaterial'); s2.t.links.new(s2.b.outputs[0], s2.out.inputs[0]); s2.pos = s2.n('ShaderNodeTexCoord').outputs['Object']
q = s2.xyz(); ux, uy = s2.math('DIVIDE', s2.math('SUBTRACT', q[0], .15), 9.7), s2.math('ADD', s2.math('DIVIDE', s2.math('ADD', q[1], .15), 6.0625), 1); glow = s2.img(_C + '/glow/0000.png', s2.vec(ux, uy, 0), ext='CLIP') if os.path.exists(_C + '/glow/0000.png') else None
cam_ray = s2.n('ShaderNodeLightPath').outputs['Is Camera Ray']; s2.set(Base_Color=(.004, .004, .005), Roughness=.05, Specular_IOR_Level=.07)  # with the Mac's anti-reflective coating
if glow: s2.set(Emission_Color=glow.outputs[0], Emission_Strength=s2.math('MULTIPLY', s2.math('SUBTRACT', 1, cam_ray), 1.6))
aov = s2.n('ShaderNodeOutputAOV'); aov.aov_name = 'screen'; aov.inputs[1].default_value = 1.
a_ = sc.view_layers[0].aovs.add(); a_.name = 'screen'; a_.type = 'VALUE'

for o in sc.objects:
    if o.name.startswith(('paper right', 'note')): o.visible_glossy = False  # these would sit as a grey patch on the screen
# ---------------------------------------------------------------- light
sd = geo.rad(0); D0 = np.array([-2010., 940., 1390.]); D0 /= np.linalg.norm(D0); AZ0, EL0 = math.atan2(D0[1], D0[0]), math.asin(D0[2])
def towards(k): a, e = AZ0 + rad(float(Z['azim'][k])), rad(float(Z['elev'][k])); return Vector((math.cos(e) * math.cos(a), -math.cos(e) * math.sin(a), math.sin(e)))  # Blender axes
sl = bpy.data.lights.new('sun', 'SUN'); sun = bpy.data.objects.new('sun', sl); sc.collection.objects.link(sun); sl.angle = rad(1.1)
# The window it comes through stays where it is, so its shadow moves as the sun climbs. Only the sun sees these shapes.
S1 = P(60, 20, -60); DF = Vector((D0[0], -D0[1], D0[2])); C0 = S1 + DF * 62; sr = Vector((0, 0, 1)).cross(DF).normalized(); su = DF.cross(sr); bars = bpy.data.collections.new('window'); sc.collection.children.link(bars); dark_ = bpy.data.materials.new('window dark'); dark_.use_nodes = True; t = dark_.node_tree; t.nodes.clear()
# These shapes stop only light that arrives from the sun's own direction; to every other light they are clear. (Light linking did the same at more than twice the render time.)
inc, sd_, dt, gt, trn, ot = (t.nodes.new('ShaderNode' + n) for n in ('NewGeometry', 'CombineXYZ', 'VectorMath', 'Math', 'BsdfTransparent', 'OutputMaterial')); dt.operation = 'DOT_PRODUCT'; t.links.new(inc.outputs['Incoming'], dt.inputs[0]); t.links.new(sd_.outputs[0], dt.inputs[1])
ab = t.nodes.new('ShaderNodeMath'); ab.operation = 'ABSOLUTE'; t.links.new(dt.outputs['Value'], ab.inputs[0]); gt.operation = 'LESS_THAN'; gt.inputs[1].default_value = math.cos(rad(1.2)); t.links.new(ab.outputs[0], gt.inputs[0]); t.links.new(gt.outputs[0], trn.inputs[0]); t.links.new(trn.outputs[0], ot.inputs[0])
def on_window(p):  # a room point, followed along the resting sun direction to the window
    q = Vector(p) - C0; q = q - DF * q.dot(DF); return np.array([q.dot(sr), q.dot(su)])
wall_v = lambda x: wv + (x - wx0) * math.tan(wa) * -1
quads = []
def quad(name):
    bm = bmesh.new(); bm.faces.new([bm.verts.new((i, j, 0)) for i, j in ((0, 0), (1, 0), (1, 1), (0, 1))]); o = add(name, bm, dark_); sc.collection.objects.unlink(o); bars.objects.link(o); o.visible_camera = o.visible_glossy = o.visible_diffuse = o.visible_transmission = o.visible_volume_scatter = False; quads.append(o); return o
def put(o, c): o.data.vertices.foreach_set('co', np.array([C0 + sr * float(a) + su * float(b) for a, b in c], 'f').ravel()); o.data.update()
rect = lambda a0, b0, a1, b1: np.array([(a0, b0), (a1, b0), (a1, b1), (a0, b1)], float)
mid_, top_ = on_window(P(58, 60, -1.8)), on_window(P(60, wv, 175))[1]
# Eosyn's E, measured on the app icon (256 px) and laid on the wall
EH, EX, EZ = 92., -52., 62.; ek = EH / 129.; W_ = lambda x, y: on_window(P(EX + (x - 77) * ek, wall_v(EX + (x - 77) * ek), EZ + (193 - y) * ek))
E4 = [np.array([W_(*p) for p in c]) for c in (((77, 193), (117, 193), (117, 64), (77, 64)), ((77, 98), (180, 98), (153, 64), (77, 64)), ((77, 145), (156, 145), (156, 111), (77, 111)), ((77, 193), (180, 193), (180, 158), (77, 158)))]
FLAP = np.array([W_(*p) for p in ((155, 91), (180, 91), (180, 90.6), (153, 64))])
LAT = [rect(mid_[0] - 13 - .45, -200, mid_[0] - 13 + .45, top_)] + [rect(-200, top_ - k * 12.5 - .45, 200, top_ - k * 12.5 + .45) for k in (1, 2, 3)]
REST = [rect(mid_[0] + k * 13 - .45, -200, mid_[0] + k * 13 + .45, top_) for k in (-3, -2, 0, 1, 2, 3)] + [rect(-200, top_ - 50 - .45, 200, top_ - 50 + .45)]
main = [quad(f'pane {i}') for i in range(4)]; extra = [quad(f'pane x{i}') for i in range(len(REST))]; frame_top = quad('frame top'); roof = quad('roof'); quads_ = None
def area(name, at, to, size, size2):
    l = bpy.data.lights.new(name, 'AREA'); l.shape = 'RECTANGLE'; l.size = size * U; l.size_y = size2 * U; o = bpy.data.objects.new(name, l); sc.collection.objects.link(o); o.location = P(*at); o.rotation_euler = (P(*to) - P(*at)).to_track_quat('-Z', 'Y').to_euler(); o.visible_camera = False; return l
pane = area('pane', (-1750, 1150, 1750), (120, 0, -60), 600, 780); skyl = area('sky', (100, 300, 1000), (60, 0, -100), 900, 700); wash = area('wash', (1150, 520, 760), (760, -115, -60), 800, 700); rim = area('dawn rim', (-520, -60, 170), (40, 40, 0), 90, 150)
for n_ in ('sky', 'wash', 'dawn rim'): bpy.data.objects[n_].visible_glossy = False
rc = bpy.data.collections.new('not on the screen'); sc.collection.children.link(rc); so = next(o for o in sc.objects if o.name == 'screen'); rc.objects.link(so)
for n_ in ('pane', 'dawn rim'): bpy.data.objects[n_].light_linking.receiver_collection = rc
rc.collection_objects[0].light_linking.link_state = 'EXCLUDE'
w_ = bpy.data.worlds.new('room'); sc.world = w_; w_.use_nodes = True; t = w_.node_tree; bg = t.nodes['Background']; N_ = t.nodes.new; env = N_('ShaderNodeTexEnvironment'); env.image = bpy.data.images.load(MAT + '/photo_studio_loft_hall_2k.hdr'); hs = N_('ShaderNodeHueSaturation'); hs.inputs['Saturation'].default_value = .3; t.links.new(env.outputs[0], hs.inputs['Color']); tint = N_('ShaderNodeMix'); tint.data_type = 'RGBA'; tint.blend_type = 'MULTIPLY'; tint.inputs[0].default_value = 1; t.links.new(hs.outputs[0], tint.inputs[6]); b2 = N_('ShaderNodeBackground'); t.links.new(tint.outputs[2], b2.inputs[0]); lp = N_('ShaderNodeLightPath'); mxs = N_('ShaderNodeMixShader'); t.links.new(lp.outputs['Is Glossy Ray'], mxs.inputs[0]); t.links.new(bg.outputs[0], mxs.inputs[1]); t.links.new(b2.outputs[0], mxs.inputs[2]); t.links.new(mxs.outputs[0], t.nodes['World Output'].inputs[0])

# ---------------------------------------------------------------- steam and dust
st = Mat('steam'); q = st.xyz(st.n('ShaderNodeUVMap', uv_map='uv').outputs[0]); clock = st.n('ShaderNodeValue').outputs[0]; h_ = q[1]; wob = st.n('ShaderNodeTexNoise', noise_dimensions='2D')
st.put(wob.inputs['Vector'], st.vec(st.math('SUBTRACT', st.math('MULTIPLY', h_, 1.9), st.math('MULTIPLY', clock, .42)), 3.3, 0)); wob.inputs['Scale'].default_value = 1; x_ = st.math('ADD', st.math('SUBTRACT', q[0], .5), st.math('MULTIPLY', st.math('MULTIPLY', st.math('SUBTRACT', wob.outputs[0], .5), .9), h_))
body_ = st.math('EXPONENT', st.math('MULTIPLY', st.math('POWER', st.math('DIVIDE', x_, st.math('ADD', .10, st.math('MULTIPLY', h_, .16))), 2), -1)); nz = st.n('ShaderNodeTexNoise', noise_dimensions='3D'); st.put(nz.inputs['Vector'], st.vec(st.math('MULTIPLY', x_, 5.5), st.math('SUBTRACT', st.math('MULTIPLY', h_, 2.3), st.math('MULTIPLY', clock, .5)), st.math('MULTIPLY', clock, .12))); nz.inputs['Scale'].default_value = 1; nz.inputs['Detail'].default_value = 3; nz.inputs['Distortion'].default_value = .9
ridge = st.math('POWER', st.math('SUBTRACT', 1, st.math('ABSOLUTE', st.math('MULTIPLY', st.math('SUBTRACT', nz.outputs[0], .5), 4.2)), None), 3); ridge.node.use_clamp = True
dens = st.math('MULTIPLY', st.math('MULTIPLY', st.math('ADD', st.math('MULTIPLY', ridge, .7), .13), body_), st.math('MULTIPLY', st.ramp(h_, .0, .14), st.math('POWER', st.math('SUBTRACT', 1, h_), 1.25))); steam_k = st.n('ShaderNodeValue').outputs[0]
df = st.n('ShaderNodeBsdfDiffuse'); tl = st.n('ShaderNodeBsdfTranslucent'); df.inputs[0].default_value = tl.inputs[0].default_value = (.95, .95, .95, 1); ad = st.n('ShaderNodeAddShader'); st.t.links.new(df.outputs[0], ad.inputs[0]); st.t.links.new(tl.outputs[0], ad.inputs[1]); tp = st.n('ShaderNodeBsdfTransparent'); ms = st.n('ShaderNodeMixShader'); st.put(ms.inputs[0], st.math('MULTIPLY', dens, steam_k)); st.t.links.new(tp.outputs[0], ms.inputs[1]); st.t.links.new(ad.outputs[0], ms.inputs[2]); st.t.links.new(ms.outputs[0], st.out.inputs[0])
bm = bmesh.new(); L_ = bm.loops.layers.uv.new('uv'); fc = bm.faces.new([bm.verts.new(c) for c in ((-1.3, 0, 0), (1.3, 0, 0), (1.3, 0, 3.6), (-1.3, 0, 3.6))]); [setattr(l[L_], 'uv', c) for l, c in zip(fc.loops, ((0, 0), (1, 0), (1, 1), (0, 1)))]; steam = add('steam', bm, st.m); steam.location = P(mx_, mv, 11.6); steam.visible_shadow = False
mote = paint('mote', (.9, .88, .84), .9); clouds = []; rd = random.Random(3)
for c in range(2):
    bm = bmesh.new()
    for _ in range(420):
        z = rd.uniform(.007, .018); x, y, h = rd.uniform(-13, 25), rd.uniform(-22, 9), rd.uniform(.4, 18)
        if -3 < x < 15 and h < 13: continue  # never between the lens and the screen
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=z, matrix=Matrix.Translation((x, y, h)))
    o = add(f'dust {c}', bm, mote); o.visible_shadow = False; clouds.append(o)

# ---------------------------------------------------------------- how it is photographed
vs = sc.view_settings; sc.frame_start, sc.frame_end = 0, NF - 1; sc.render.fps = 24; sc.render.resolution_x, sc.render.resolution_y = int(o_['w']), int(o_['h']); sc.render.resolution_percentage = 100; sc.render.use_persistent_data = True
if EEVEE:
    sc.render.engine = 'BLENDER_EEVEE' if 'BLENDER_EEVEE' in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties['engine'].enum_items] or True else ''; ev = sc.eevee; ev.taa_render_samples = int(o_['spp']); ev.use_shadows = True; ev.use_raytracing = False
else:
    sc.render.engine = 'CYCLES'; cy = sc.cycles; pr = bpy.context.preferences.addons['cycles'].preferences; pr.compute_device_type = 'METAL'; pr.get_devices(); [setattr(d, 'use', d.type == 'METAL') for d in pr.devices]; cy.device = 'GPU'
    try: pr.metalrt = 'ON'
    except Exception as e: print('POINTS metalrt', e)
    cy.samples = int(o_['spp']); cy.use_adaptive_sampling = True; cy.adaptive_threshold = float(o_['thr']); cy.adaptive_min_samples = 16; cy.use_denoising = True; cy.denoiser = 'OPENIMAGEDENOISE'; cy.denoising_input_passes = 'RGB_ALBEDO_NORMAL'; cy.denoising_prefilter = 'ACCURATE'
    try: cy.denoising_use_gpu = True
    except Exception: pass
    cy.max_bounces = 6; cy.diffuse_bounces = 3; cy.glossy_bounces = 3; cy.transmission_bounces = 4; cy.transparent_max_bounces = 6; cy.caustics_reflective = cy.caustics_refractive = False; cy.sample_clamp_indirect = 5; cy.sample_clamp_direct = 0; cy.use_light_tree = True
sc.render.use_motion_blur = o_['blur'] == '1'; sc.render.motion_blur_shutter = .5; im = sc.render.image_settings
if ext == 'exr':
    try: im.media_type = 'MULTI_LAYER_IMAGE'
    except Exception: pass
    im.file_format = 'OPEN_EXR_MULTILAYER'; im.color_depth = '16'; im.exr_codec = 'DWAA'; vs.view_transform = 'Standard'
else: im.file_format = 'PNG'; im.color_mode = 'RGB'; vs.view_transform = 'Khronos PBR Neutral'
bpy.context.preferences.edit.keyframe_new_interpolation_type = 'LINEAR'
mix = lambda a, b, k: tuple(p * (1 - k) + q * k for p, q in zip(a, b)); smooth = lambda x: (lambda q: q * q * (3 - 2 * q))(min(max(x, 0), 1))
KEYED = set()
def keys(k):
    """Positions one frame before and after too, for true motion blur."""
    for f in (k - 1, k, k + 1):
        if f in KEYED: continue
        KEYED.add(f); j = min(max(f, 0), NF - 1); M = Matrix.Identity(3)
        for a, d in enumerate((AX[0][j], AX[1][j], AX[2][j])): M[0][a], M[1][a], M[2][a] = d[0], -d[1], d[2]
        q = M.to_quaternion()
        if co.animation_data and q.dot(co.rotation_quaternion) < 0: q.negate()
        co.location = B(Z['eye'][j]); co.rotation_quaternion = q; cam.lens = float(Z['lens'][j]); d = float((Z['eye'][j] - Z['foc'][j]) @ AX[2][j]); cam.dof.focus_distance = max(d, 1) * U; cam.dof.aperture_fstop = cam.lens * .001 / (float(Z['ap'][j]) * U)
        co.keyframe_insert('location', frame=f); co.keyframe_insert('rotation_quaternion', frame=f); cam.keyframe_insert('lens', frame=f); cam.dof.keyframe_insert('focus_distance', frame=f)
        a = float(Z['lid'][j]); v0, h0 = geo.hinge(a); hinge.matrix_world = Matrix.Translation(P(0, v0, h0)) @ Matrix.Rotation(rad(90 - a), 4, 'X') @ Matrix.Translation(Vector((0, LIDH * U, 0))); hinge.keyframe_insert('location', frame=f); hinge.keyframe_insert('rotation_euler', frame=f)
        for i, o in enumerate(pages):
            if not (Z['show'][j, i] or Z['show'][min(j + 1, NF - 1), i] or Z['show'][max(j - 1, 0), i]): continue
            o.location = B(Z['pos'][j, i]); x, y, z, w = Z['quat'][j, i]; o.rotation_quaternion = (w, x, y, z); s = float(Z['size'][j, i]); o.scale = (s, s, s)
            for p in ('location', 'rotation_quaternion', 'scale'): o.keyframe_insert(p, frame=f)
            for n_, b in enumerate(o.data.shape_keys.key_blocks[1:]): b.value = float(np.clip(Z['bend'][j, i, n_], -10, 10)); b.keyframe_insert('value', frame=f)
NIGHT, DAWN, GOLD, DAY = (.46, .62, 1.), (1., .47, .20), (1., .72, .44), (1., .955, .895)
def state(k):
    """Everything that changes slowly, set once for each frame."""
    for i, o in enumerate(pages): o.hide_render = not bool(Z['show'][k, i])
    day, el, on_ = float(Z['day'][k]), float(Z['elev'][k]), float(Z['sun'][k]); d = towards(k); sun.hide_render = on_ <= 0; [setattr(o, 'hide_render', on_ <= 0) for o in quads]; [setattr(sd_.inputs[i], 'default_value', d[i]) for i in range(3)]; sun.rotation_euler = d.to_track_quat('Z', 'Y').to_euler()
    sl.color = mix(DAWN, GOLD, smooth((el - 5.5) / 8)) if el < 14 else mix(GOLD, DAY, smooth((el - 14) / 16)); sl.energy = 6.6 * on_
    c = mix(NIGHT, (.985, .99, 1.), smooth(day * 1.25)); q = .07 + .93 * day ** 1.35
    pane.energy = 144000 * (.20 + .80 * day ** 1.3); pane.color = c; skyl.energy = 4200 * q; skyl.color = mix(NIGHT, (.94, .97, 1.), smooth(day * 1.2)); wash.energy = 28000 * (.10 + .90 * day ** 1.5); wash.color = c; rim.energy = 30000 * (1 - smooth(day / .5)); rim.color = (.42, .60, 1.)
    bg.inputs[0].default_value = (*mix((.16, .24, .46), (.62, .65, .68), smooth(day * 1.15)), 1); bg.inputs[1].default_value = .06 + .38 * day ** 1.3; tint.inputs[7].default_value = (*mix((.35, .52, 1.), (1, 1, 1), smooth(day * 1.2)), 1); b2.inputs[1].default_value = .22 + .74 * day ** 1.2
    a, b = CUE['shadow']; sl.angle = rad(1.1 - .8 * smooth((k - a + 30) / 80)); e = smooth((k - a) / (b - a)); e = e * e * (3 - 2 * e)
    for o, l, z in zip(main, LAT, E4): put(o, l * (1 - e) + z * e)
    for n_, (o, l) in enumerate(zip(extra, REST)): c_ = l.mean(0); s = np.array([1 - e, 1.]) if n_ < 6 else np.array([1., 1 - e]); put(o, c_ + (l - c_) * s)
    put(frame_top, rect(-200, top_ + 90 * e, 200, top_ + 200)); r = float(Z['roof'][k]); put(roof, rect(-260, -260, 260, -260 + .1) if r <= 0 else rect(-260, -260, 260, -74 + 96 * r))
    clock.node.outputs[0].default_value = k / 24; steam_k.node.outputs[0].default_value = .9 * smooth((day - .1) / .3); e_ = Z['eye'][k]; steam.rotation_euler = (0, 0, math.atan2(-(e_[1] - mv), e_[0] - mx_) + math.pi / 2); steam.hide_render = k < 400
    for n_, o in enumerate(clouds): u_ = k / 24; o.location = (.35 * math.sin(u_ * .21 + n_ * 2), .3 * math.cos(u_ * .17 + n_), .25 * math.sin(u_ * .13 + n_ * 3) - .02 * (u_ - 15) * (n_ - .5)); o.rotation_euler = (0, 0, .015 * math.sin(u_ * .1 + n_)); o.hide_render = k < 356
    if glow:
        p = f'{_C}/glow/{k:04d}.png' if k >= 440 else f'{_C}/glow/0000.png'
        if glow.image.filepath != p: glow.image.filepath = p; glow.image.reload()
    if not EEVEE: cy.seed = k
import OpenImageIO as oiio
def pack(p):
    """Keeps only what the finish needs (the picture and the screen mask): a tenth of the size."""
    got = {}; i = 0; f = oiio.ImageInput.open(p)
    while f.seek_subimage(i, 0):
        q = f.spec(); d = f.read_image(i, 0, 0, q.nchannels, 'float').reshape(q.height, q.width, q.nchannels); i += 1
        for n_, c in enumerate(q.channelnames): got[(str(q.getattribute('name') or '') + '.' + c)] = d[..., n_]
    f.close(); g = lambda *e: next(v for n_, v in got.items() if n_.endswith(e[0]) and all(x in n_ for x in e[1:]))
    out = np.dstack([g('.R', 'Combined'), g('.G', 'Combined'), g('.B', 'Combined'), g('X', 'screen')]).astype(np.float16)
    s = oiio.ImageSpec(out.shape[1], out.shape[0], 4, 'half'); s.channelnames = ('Combined.R', 'Combined.G', 'Combined.B', 'screen.X'); s.attribute('compression', 'dwaa:45'); w = oiio.ImageOutput.create('x.exr')
    if not (w.open(p + 'k', s) and w.write_image(out) and w.close()): raise RuntimeError('could not pack ' + p + ' ' + w.geterror())
    os.replace(p + 'k', p)
hinge.matrix_world = Matrix.Identity(4)
t0 = time.time()
for n_, k in enumerate(TODO):
    st_ = os.statvfs(_C)
    if st_.f_bavail * st_.f_frsize < 3e9: print('Error: less than 3 GB free, stopped'); break
    t1 = time.time(); keys(k); state(k); sc.frame_set(k); tmp = name(k)[:-4] + '.part'; sc.render.filepath = tmp; sc.render.use_file_extension = False; bpy.ops.render.render(write_still=True); pack(tmp) if ext == 'exr' else None; os.replace(tmp, name(k)); print(f'FRAME {k} {time.time() - t1:.1f}s', flush=True)
print(f'POINTS {len(TODO)} frames in {time.time() - t0:.0f}s')
