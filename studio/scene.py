"""The homepage desk, rebuilt as a real 3D scene and photographed from the page's own camera.
Every size comes from the scene styles in site/index.html, in its "em" units: the Mac is 100 wide.
Blender -b --factory-startup -P scene.py -- art=<folder> mat=<folder> out=<file> view=mid [turn=5 lid=26 dof=0 px=10 spp=64 clay=0 part=all]"""
import bpy, bmesh, math, json, random, sys, time
import numpy as np
from mathutils import Matrix, Vector
arg = dict(turn='5', lid='26', dof='0', view='mid', px='10', spp='64', clay='0', part='all', box='', rot='0')
arg.update(a.split('=', 1) for a in sys.argv[sys.argv.index('--') + 1:])
ART, MAT, TURN, LID = arg['art'], arg['mat'], float(arg['turn']), float(arg['lid'])
rad, U = math.radians, .1  # 1 Blender unit = 10 em
random.seed(4)
P = lambda x, v, h: Vector((x * U, -v * U, h * U))  # x: right, v: towards the viewer, h: up; 0,0,0 is the Mac's back left corner

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene

# ---------------------------------------------------------------- camera: the same view as the CSS
LIDH = 64.225; ORIGIN = np.array([50, LIDH, 0.]); EYE = np.array([50, 49, 900.])
def rot(axis, a):
    c, s = math.cos(rad(a)), math.sin(rad(a))
    return np.array({'x': [[1, 0, 0], [0, c, -s], [0, s, c]], 'y': [[c, 0, s], [0, 1, 0], [-s, 0, c]], 'z': [[c, -s, 0], [s, c, 0], [0, 0, 1]]}[axis])
R = rot('z', TURN * .24) @ rot('x', -28) @ rot('y', TURN)
def project(x, v, h):
    q = ORIGIN + R @ (np.array([x, LIDH - .2 - h, v]) - ORIGIN); k = 900 / (900 - q[2])
    return 50 + (q[0] - 50) * k, 49 + (q[1] - 49) * k
def ray(px, py):  # through a point of the picture, in x, v, h
    a = ORIGIN + R.T @ (EYE - ORIGIN); b = ORIGIN + R.T @ (np.array([px, py, 0]) - ORIGIN)
    f = lambda q: np.array([q[0], q[2], LIDH - .2 - q[1]])
    return f(a), f(b) - f(a)
def on(px, py, h=None, v=None):  # where that ray meets a height, or a depth
    a, d = ray(px, py); t = (h - a[2]) / d[2] if h is not None else (v - a[1]) / d[1]; return a + d * t
def drop(x, v, size, h=-1.8, low=0):  # the page draws these as upright pictures, a little nearer to the eye; this is where the real thing stands
    a, b = project(x, v, 0); k = size * .62 / (900 - size * .62); return on(a + (a - 50) * k, b + (b - 49) * k + low, h=h)[:2]

VIEWS = {'far': (-440, -90, 1080, 500), 'mid': (-90, -24, 280, 176), 'near': (-46, -14, 200, 104), 'lid': (-22, -8, 144, 120)}
if arg['box']: x0, y0, w, h = map(float, arg['box'].split(','))
else: x0, y0, w, h = VIEWS[arg['view']]
eye, _ = ray(50, 49); cam = bpy.data.cameras.new('cam'); co = bpy.data.objects.new('cam', cam); sc.collection.objects.link(co); sc.camera = co
dirs = [R.T @ np.array(d, float) for d in ([1, 0, 0], [0, -1, 0], [0, 0, 1])]
M = Matrix.Identity(4)
for i, d in enumerate(dirs):
    for j, c in enumerate((d[0], -d[2], -d[1])): M[j][i] = c
M.translation = P(*eye); co.matrix_world = M
cam.sensor_fit = 'HORIZONTAL'; cam.sensor_width = 36; cam.lens = 36 * 900 / w; cam.clip_end = 1000; cam.clip_start = 1
cam.shift_x = (x0 + w / 2 - 50) / w; cam.shift_y = -(y0 + h / 2 - 49) / w
sc.render.resolution_x, sc.render.resolution_y = round(w * float(arg['px'])), round(h * float(arg['px']))
if float(arg['dof']):  # focus on the middle of the Mac; dof = blur in em for something 100 em behind it
    cam.dof.use_dof = True; mid = P(50, 16, 18); f = abs((M.inverted() @ mid).z); cam.dof.focus_distance = f
    cam.dof.aperture_blades = 0; ap = float(arg['dof']) * U * f / (100 * U); cam.dof.aperture_fstop = cam.lens * .001 / ap / 1

# ---------------------------------------------------------------- materials
CLAY = arg['clay'] == '1'; LITE = arg['part'] == 'model'  # LITE: plain shapes, for the page's camera move
group = lambda n: 'room' if n.split()[0] in ('wall', 'floor', 'skirting') else 'desk' if n.split()[0] in ('table', 'apron', 'leg', 'case', 'drawer', 'handle', 'post') else 'things'
class Mat:
    """Small helper to write shader nodes in a line or two."""
    def __init__(s, name):
        s.m = bpy.data.materials.new(name); s.m.use_nodes = True; s.t = s.m.node_tree; s.t.nodes.clear()
        s.b = s.n('ShaderNodeBsdfPrincipled'); o = s.n('ShaderNodeOutputMaterial'); s.t.links.new(s.b.outputs[0], o.inputs[0]); s.out = o
        s.pos = s.n('ShaderNodeTexCoord').outputs['Object']
    def n(s, kind, **k):
        x = s.t.nodes.new(kind)
        for a, v in k.items(): setattr(x, a, v)
        return x
    def put(s, sock, v):
        if isinstance(v, bpy.types.NodeSocket): s.t.links.new(v, sock)
        elif v is not None: sock.default_value = (*v, 1) if isinstance(v, tuple) and len(v) == 3 and sock.type == 'RGBA' else v
    def set(s, **k):
        for a, v in k.items(): s.put(s.b.inputs[a.replace('_', ' ')], v)
        return s
    def math(s, op, a, b=None, c=None):
        x = s.n('ShaderNodeMath', operation=op)
        for i, v in enumerate((a, b, c)): s.put(x.inputs[i], v)
        return x.outputs[0]
    def xyz(s, v=None):
        x = s.n('ShaderNodeSeparateXYZ'); s.put(x.inputs[0], v or s.pos); return x.outputs
    def vec(s, *v):
        x = s.n('ShaderNodeCombineXYZ'); [s.put(x.inputs[i], a) for i, a in enumerate(v)]; return x.outputs[0]
    def mix(s, f, a, b, blend='MIX'):
        x = s.n('ShaderNodeMix', data_type='RGBA', blend_type=blend); s.put(x.inputs[0], f); s.put(x.inputs[6], a); s.put(x.inputs[7], b); return x.outputs[2]
    def img(s, path, uv, colour=True, ext='REPEAT', interp='Cubic'):
        x = s.n('ShaderNodeTexImage', extension=ext, interpolation=interp); x.image = bpy.data.images.load(path, check_existing=True)
        if not colour: x.image.colorspace_settings.name = 'Non-Color'
        s.put(x.inputs[0], uv); return x
    def noise(s, scale, detail=4, v=None, rough=.5):
        x = s.n('ShaderNodeTexNoise'); s.put(x.inputs['Vector'], v or s.pos); x.inputs['Scale'].default_value = scale; x.inputs['Detail'].default_value = detail; x.inputs['Roughness'].default_value = rough; return x.outputs[0]
    def ramp(s, v, a, b, c=0, d=1):
        x = s.n('ShaderNodeMapRange', clamp=True); [s.put(x.inputs[i], q) for i, q in enumerate((v, a, b, c, d))]; return x.outputs[0]
    def bump(s, height, dist, strength=1, normal=None):
        x = s.n('ShaderNodeBump'); x.inputs['Strength'].default_value = strength; x.inputs['Distance'].default_value = dist; s.put(x.inputs['Height'], height); s.put(x.inputs['Normal'], normal); return x.outputs[0]
lin = lambda c: tuple(((v / 255) / 12.92 if v / 255 <= .04045 else ((v / 255 + .055) / 1.055) ** 2.4) for v in c)

def wood(name, along, planks=0., seed=0, tone=1., rough=.0, size=32., shift=0.):
    """Scanned oak. along: 0 = grain runs left to right, 1 = front to back, 2 = up. planks: width of the boards."""
    m = Mat(name); q = m.xyz(); a = q[along]; o = [i for i in range(3) if i != along]; across = m.math('ADD', q[o[0]], q[o[1]])
    var = .5; seam = None
    if planks:
        k = m.math('DIVIDE', m.math('ADD', across, shift), planks); i = m.math('FLOOR', k); fr = m.math('SUBTRACT', k, i)
        w1 = m.n('ShaderNodeTexWhiteNoise', noise_dimensions='1D'); m.put(w1.inputs['W'], m.math('ADD', i, seed + .5)); c = m.n('ShaderNodeSeparateColor'); m.put(c.inputs[0], w1.outputs['Color'])
        a = m.math('ADD', a, m.math('MULTIPLY', c.outputs[0], size)); across = m.math('ADD', across, m.math('MULTIPLY', c.outputs[1], size)); var = c.outputs[2]
        e = m.math('MULTIPLY', m.math('MINIMUM', fr, m.math('SUBTRACT', 1, fr)), planks); seam = m.ramp(e, .003, .013)
    else: a = m.math('ADD', a, seed * 7.3); across = m.math('ADD', across, seed * 3.1)
    uv = m.vec(m.math('DIVIDE', a, size), m.math('DIVIDE', across, size), 0); f = MAT + '/oak_veneer_05_'
    # the scanned grain, its contrast opened up, then the colour the desk already has
    g = m.n('ShaderNodeRGBToBW'); m.put(g.inputs[0], m.img(f + 'diff.jpg', uv).outputs[0]); v = m.ramp(g.outputs[0], .15, .36)
    band = m.noise(1, 3, m.vec(m.math('MULTIPLY', a, .035), m.math('MULTIPLY', across, 1.1), seed), .55)  # slow light and dark figure along each board
    fine = m.noise(1, 5, m.vec(m.math('MULTIPLY', a, .55), m.math('MULTIPLY', across, 9), 0), .62)
    v = m.math('ADD', m.math('ADD', m.math('MULTIPLY', v, .80), m.math('MULTIPLY', fine, .16)), m.math('MULTIPLY', m.math('SUBTRACT', band, .5), .75))
    pore = m.ramp(m.noise(1, 2, m.vec(m.math('MULTIPLY', a, 1.6), m.math('MULTIPLY', across, 42), 3.), .7), .63, .74); pore = m.math('MULTIPLY', pore, m.ramp(band, .35, .65, .35, 1.))
    r = m.n('ShaderNodeValToRGB'); m.put(r.inputs[0], v); e = r.color_ramp.elements
    e[0].position, e[1].position = .08, .92; e[0].color, e[1].color = (*lin((104, 77, 54)), 1), (*lin((211, 185, 157)), 1); n = e.new(.5); n.color = (*lin((174, 145, 117)), 1)
    hsv = m.n('ShaderNodeHueSaturation'); m.put(hsv.inputs['Color'], m.mix(m.math('MULTIPLY', pore, .55), r.outputs[0], lin((92, 66, 46)))); m.put(hsv.inputs['Value'], m.math('ADD', m.math('MULTIPLY', var, .26), .87 * tone)); m.put(hsv.inputs['Saturation'], m.ramp(var, 0, 1, .97, 1.13)); m.put(hsv.inputs['Hue'], m.ramp(var, 0, 1, .503, .497))
    col = hsv.outputs[0]; ro = m.math('ADD', m.math('MULTIPLY', m.img(f + 'rough.jpg', uv, False).outputs[0], .42), .20 + rough)
    ro = m.math('ADD', ro, m.ramp(m.noise(.35, 3), .35, .7, -.05, .09)); ro = m.math('ADD', ro, m.math('MULTIPLY', pore, .2))  # handled for years: uneven sheen
    h = m.math('SUBTRACT', m.math('MULTIPLY', v, .010), m.math('MULTIPLY', pore, .012))
    if seam: col = m.mix(seam, (.04, .022, .012), col); h = m.math('ADD', h, m.math('MULTIPLY', seam, .035))
    wavy = m.noise(.12, 2)  # boards are never perfectly flat, so reflections bend a little
    return m.set(Base_Color=col, Roughness=ro, Normal=m.bump(m.math('ADD', h, m.math('MULTIPLY', wavy, .05)), 1, .6), Specular_IOR_Level=.5, Coat_Weight=.22, Coat_Roughness=m.ramp(m.noise(.5, 4), .3, .7, .16, .34)).m

def paint(name, colour, rough=.6, bump=0., scale=20., **k):
    m = Mat(name).set(Base_Color=colour, Roughness=rough, **k)
    if bump: m.set(Normal=m.bump(m.noise(scale, 5), bump))
    return m.m

def alu(name, tone=1., edge=.012, prints=()):
    """Blasted aluminium: a fine sparkle, a slow change in sheen, and faint fingerprints at the given places (em)."""
    m = Mat(name); g = m.noise(95, 2, rough=.85); soft = m.noise(.55, 4)
    bev = m.n('ShaderNodeBevel', samples=6); bev.inputs[0].default_value = edge
    ro = m.math('ADD', m.ramp(soft, .3, .7, .40, .50), m.math('MULTIPLY', g, .07)); q = m.xyz()
    for x, y, t, amt in prints:
        c, z = math.cos(t), math.sin(t); dx, dy = m.math('SUBTRACT', q[0], x * U), m.math('ADD', q[1], y * U)
        i = m.math('ADD', m.math('MULTIPLY', dx, c / .16), m.math('MULTIPLY', dy, z / .16)); j = m.math('ADD', m.math('MULTIPLY', dx, -z / .23), m.math('MULTIPLY', dy, c / .23)); d = m.math('SQRT', m.math('ADD', m.math('MULTIPLY', i, i), m.math('MULTIPLY', j, j)))
        ridge = m.ramp(m.math('SINE', m.math('MULTIPLY', m.math('ADD', d, m.math('MULTIPLY', m.noise(4 + x * .01, 2), .5)), 46)), -.3, .5)
        ro = m.math('ADD', ro, m.math('MULTIPLY', m.math('MULTIPLY', ridge, m.ramp(d, .65, 1., 1., 0.)), m.math('MULTIPLY', m.ramp(m.noise(9, 3), .35, .6), amt)))
    c = tuple(v * tone for v in (.875, .88, .89))
    return m.set(Base_Color=c, Metallic=.84, Roughness=ro, Normal=m.bump(g, .0016, .55, bev.outputs[0])).m

def printed(name, pic, uv='uv', rough=.75, sheer=.12, bump=.0025):
    m = Mat(name); u = m.n('ShaderNodeUVMap', uv_map=uv).outputs[0]; i = m.img(pic, u, ext='EXTEND')
    fibre = m.noise(26, 6, rough=.7); speck = m.ramp(m.noise(60, 3, rough=.8), .62, .78, 1., .86); c = m.mix(1, i.outputs[0], m.math('MULTIPLY', m.ramp(m.noise(1.6, 5), .3, .7, .93, 1.), speck), 'MULTIPLY'); c = m.mix(1, c, (.975, .975, .965), 'MULTIPLY')
    bw = m.n('ShaderNodeRGBToBW'); m.put(bw.inputs[0], c); lift = m.mix(m.ramp(bw.outputs[0], .02, .6), (.018, .018, .02), m.mix(1, c, (.90, .90, .90), 'MULTIPLY'))
    m.set(Base_Color=lift, Roughness=rough, Normal=m.bump(m.math('ADD', fibre, m.math('MULTIPLY', m.noise(1.3, 3), 6)), bump), Specular_IOR_Level=.25)
    tr = m.n('ShaderNodeBsdfTranslucent'); m.put(tr.inputs[0], lift); mx = m.n('ShaderNodeMixShader'); mx.inputs[0].default_value = sheer
    m.t.links.new(m.b.outputs[0], mx.inputs[1]); m.t.links.new(tr.outputs[0], mx.inputs[2]); m.t.links.new(mx.outputs[0], m.out.inputs[0]); return m.m

# ---------------------------------------------------------------- shapes
grey = paint('clay', (.6, .6, .6)) if CLAY else None
def add(name, bm, mat, smooth=False, parent=None):
    me = bpy.data.meshes.new(name); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free(); o = bpy.data.objects.new(name, me); sc.collection.objects.link(o)
    if CLAY and name not in ('screen',): mat = grey
    me.materials.append(mat); o.parent = parent
    if smooth:
        for p in me.polygons: p.use_smooth = True
    return o
def outline(x, y, w, d, r, seg=10):
    r = r if isinstance(r, tuple) else (r,) * 4; pts = []
    for (cx, cy, a), q in zip(((x + r[0], y + r[0], 180), (x + w - r[1], y + r[1], 270), (x + w - r[2], y + d - r[2], 0), (x + r[3], y + d - r[3], 90)), r):
        pts += [(cx + q * math.cos(rad(a + 90 * i / seg)), cy + q * math.sin(rad(a + 90 * i / seg))) for i in range(seg + 1)] if q > 0 else [(cx, cy)]
    return pts
def slab(name, x, v, w, d, h0, h1, mat, r=0, bevel=0, seg=10, bseg=3, parent=None, flip=False, local=False):
    """A flat block with rounded corners and softened edges, from height h0 to h1."""
    if LITE: bevel = 0; seg = 3; r = r if name in ('body', 'lid back') else 0
    f = (lambda a, b, c: Vector((a * U, -b * U, c * U)))
    bm = bmesh.new(); pts = outline(x, v, w, d, r, seg); lo = [bm.verts.new(f(a, b, h0)) for a, b in pts]; hi = [bm.verts.new(f(a, b, h1)) for a, b in pts]; n = len(pts)
    bm.faces.new(lo); bm.faces.new(hi[::-1]); [bm.faces.new((lo[i], hi[i], hi[(i + 1) % n], lo[(i + 1) % n])) for i in range(n)]
    if bevel:
        e = [e for e in bm.edges if (e.verts[0] in set(lo)) == (e.verts[1] in set(lo))] if r else list(bm.edges)
        bmesh.ops.bevel(bm, geom=e, offset=bevel * U, segments=bseg, profile=.5, affect='EDGES', clamp_overlap=True)
    o = add(name, bm, mat, parent=parent)
    if bevel or r:
        for p in o.data.polygons: p.use_smooth = True
        o.data.set_sharp_from_angle(angle=rad(40))
    return o
def block(name, x, v, w, d, h0, h1, mat, bevel=.35): return slab(name, x, v, w, d, h0, h1, mat, bevel=bevel, bseg=3)
def cut(o, cutters):
    if LITE: [bpy.data.objects.remove(c) for c in cutters]; return
    for c in cutters:
        m = o.modifiers.new('cut', 'BOOLEAN'); m.object = c; m.operation = 'DIFFERENCE'; m.solver = 'EXACT'
    dg = bpy.context.evaluated_depsgraph_get(); me = bpy.data.meshes.new_from_object(o.evaluated_get(dg)); o.modifiers.clear(); o.data = me
    while len(me.materials) > 1: me.materials.pop()
    for p in me.polygons: p.material_index = 0
    for c in cutters: bpy.data.objects.remove(c)
def turned(name, prof, mat, at, scale, tilt=0., spin=0., seg=128, uv=None):
    """A round shape from its profile: (radius, height) pairs."""
    if LITE: seg = 28 if name in ('mug', 'coffee') else 10
    bm = bmesh.new(); rings = []
    for q, y in prof: rings.append([bm.verts.new((q * math.sin(2 * math.pi * i / seg), -q * math.cos(2 * math.pi * i / seg), y)) for i in range(seg)] if q > 1e-6 else [bm.verts.new((0, 0, y))])
    L = bm.loops.layers.uv.new('uv') if uv else None
    for a, b in zip(rings, rings[1:]):
        for i in range(seg):
            j = (i + 1) % seg; f = (a[i], a[j], b[j], b[i]) if len(a) > 1 and len(b) > 1 else (a[0], b[j], b[i]) if len(b) > 1 else (a[i], a[j], b[0])
            f = bm.faces.new(f)
            if L:
                for l in f.loops:
                    k = i if l.vert in (a[i % len(a)], b[i % len(b)]) else i + 1; k = k - seg if k > seg / 2 else k; l[L].uv = uv(2 * math.pi * k / seg, l.vert.co.z)
    o = add(name, bm, mat, True); o.data.set_sharp_from_angle(angle=rad(50)); o.matrix_world = Matrix.Translation(P(*at)) @ Matrix.Rotation(spin, 4, 'Z') @ Matrix.Rotation(tilt, 4, 'Y') @ Matrix.Scale(scale * U, 4); return o
def fillet(pts, r, n=5):  # softens the corners of a profile
    out = [pts[0]]
    for a, b, c in zip(pts, pts[1:], pts[2:]):
        a, b, c = map(np.array, (a, b, c)); da, dc = np.linalg.norm(a - b), np.linalg.norm(c - b); q = min(r, da * .48, dc * .48); s, e = b + (a - b) / da * q, b + (c - b) / dc * q
        out += [tuple((1 - t) ** 2 * s + 2 * t * (1 - t) * b + t * t * e) for t in np.linspace(0, 1, n)]
    return out + [pts[-1]]
def sheet(name, x, v, w, d, turn, mat, lift, centre=False, base=-1.8, n=90):
    """Paper: a fine grid, bent by lift(s, t), where s and t run 0 to 1 across and down."""
    if LITE: n = 10 if n > 50 else 6
    bm = bmesh.new(); L = bm.loops.layers.uv.new('uv'); c, s = math.cos(rad(turn)), math.sin(rad(turn)); ox, ov = (x + w / 2, v + d / 2) if centre else (x, v); m = max(2, round(n * d / w)); g = []
    for j in range(m + 1):
        for i in range(n + 1):
            a, b = x + w * i / n - ox, v + d * j / m - ov; g.append(bm.verts.new(P(ox + a * c - b * s, ov + a * s + b * c, base + lift(i / n, j / m))))
    for j in range(m):
        for i in range(n):
            k = j * (n + 1) + i; f = bm.faces.new((g[k], g[k + n + 1], g[k + n + 2], g[k + 1]))
            for l, (p, q) in zip(f.loops, ((i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j))): l[L].uv = (p / n, 1 - q / m)
    bm.normal_update(); o = add(name, bm, mat, True); o['flip'] = 1; so = o.modifiers.new('thick', 'SOLIDIFY'); so.thickness = .005; so.offset = -1; return o

# ---------------------------------------------------------------- the room
FLOOR = -231.8
foot = lambda px: on(px, 183 - (px - 50) * math.tan(rad(.8)), h=FLOOR)  # the wall stands where the page shows its foot
f0, f1 = foot(-250), foot(350); wv = on(50, 183, h=FLOOR)[1]; wa = math.atan2(f1[1] - f0[1], f1[0] - f0[0]); wx0 = on(50, 183, h=FLOOR)[0]
along = Matrix.Translation(P(wx0, wv, 0)) @ Matrix.Rotation(-wa, 4, 'Z') @ Matrix.Translation(-P(wx0, wv, 0))  # not quite parallel to the desk
wall = Mat('wall'); z = wall.xyz()[2]; wall.set(Base_Color=wall.mix(wall.noise(.05, 3), (.55, .586, .614), (.58, .614, .638)), Roughness=wall.ramp(wall.noise(.4, 3), .3, .7, .62, .78), Specular_IOR_Level=.4, Normal=wall.bump(wall.math('ADD', wall.noise(11, 4, rough=.55), wall.math('MULTIPLY', wall.noise(.5, 3), 1.6)), .011, .6))  # roller-painted plaster
bm = bmesh.new(); bm.faces.new([bm.verts.new(P(*q)) for q in ((-1500, wv, FLOOR), (1600, wv, FLOOR), (1600, wv, 700), (-1500, wv, 700))]); add('wall', bm, wall.m).matrix_world = along
fl = Mat('floor'); q = fl.xyz(); uv = fl.vec(fl.math('DIVIDE', q[0], 54.4), fl.math('DIVIDE', q[1], 54.4), 0); f = MAT + '/laminate_floor_02_'
bw = fl.n('ShaderNodeRGBToBW'); fl.put(bw.inputs[0], fl.img(f + 'diff.jpg', uv).outputs[0]); r = fl.n('ShaderNodeValToRGB'); fl.put(r.inputs[0], fl.ramp(bw.outputs[0], .04, .40)); e = r.color_ramp.elements
e[0].color, e[1].color = (*lin((143, 149, 154)), 1), (*lin((203, 207, 211)), 1); n = e.new(.5); n.color = (*lin((180, 185, 190)), 1)
nm = fl.n('ShaderNodeNormalMap'); nm.inputs[0].default_value = .5; fl.put(nm.inputs[1], fl.img(f + 'nor_gl.jpg', uv, False).outputs[0])
fl.set(Base_Color=r.outputs[0], Roughness=fl.math('ADD', fl.math('MULTIPLY', fl.img(f + 'rough.jpg', uv, False).outputs[0], .45), fl.ramp(fl.noise(.18, 4), .3, .7, .06, .2)), Normal=nm.outputs[0], Specular_IOR_Level=.5, Coat_Weight=.15, Coat_Roughness=.2)
bm = bmesh.new(); bm.faces.new([bm.verts.new(P(*q)) for q in ((-1500, 1400, FLOOR), (1600, 1400, FLOOR), (1600, wv - 200, FLOOR), (-1500, wv - 200, FLOOR))]); add('floor', bm, fl.m)
top = on(50, 172, v=wv)[2]; step = on(50, 178.2, v=wv)[2]; white = paint('skirting', (.80, .815, .83), .38, .002, 8)
for o in (block('skirting', -1500, wv, 3100, 2.6, FLOOR, step, white, .25), block('skirting top', -1500, wv, 3100, 1.5, step, top, white, .5)): o.matrix_world = along

# ---------------------------------------------------------------- the desk
block('table top', -140, -45, 380, 190, -9.8, -1.8, wood('oak top', 0, 2.4, 3, 1., shift=.12), .45)
block('apron', -120, 133, 340, 3, -26.8, -9.8, wood('oak apron', 0, 0, 5, .97), .2)
for i, (x, v) in enumerate(((-134, 123), (218, 123), (-134, -39), (218, -39))): block(f'leg {i}', x, v, 16, 16, FLOOR, -9.8, wood(f'oak leg {i}', 2, 0, 11 + i * 1.7, 1.), .4)
case = wood('oak case', 1, 0, 21, .96); front = [wood(f'oak drawer {i}', 0, 0, 31 + i * 2.3, 1.) for i in range(3)]; dark = paint('gap', (.012, .008, .006), .9)
block('case', 104, 3, 110, 127.6, -225.8, -9.8, case, .2); block('case front', 104.6, 130.5, 108.8, .7, -225.4, -26, dark, 0)
handle = paint('handle', (.035, .03, .027), .34, .0006, 60, Metallic=1.)
for i in range(3):
    t = -9.8 - 17 - 66.4 * i; block(f'drawer {i}', 104, 130.9, 110, 2.1, max(t - 66.4, -225.8), t - 1.5, front[i], .3)
    c = -9.8 - 31 - 66.4 * i; slab(f'handle {i}', 142, 133.8, 34, 1.3, c - 3.4, c, handle, bevel=.35); [block(f'post {i}{x}', x, 132.8, 2, 1.6, c - 2.6, c - .8, handle, .1) for x in (146, 170)]

# ---------------------------------------------------------------- the Mac
K = json.load(open(ART + '/keys.json')); metal = alu('aluminium', prints=() if LITE else ((17, 57, .3, .07), (22.5, 60.5, .1, .05), (80, 56, -.4, .07), (86, 61.5, -.2, .05), (50, 70, 0, .05))); black = paint('black', (.006, .006, .007), .42); glassy = alu('pad', .985, .01, () if LITE else ((46, 54, .4, .08), (55, 58, -.2, .07), (51, 49, .1, .05)))
body = slab('body', 0, 0, 100, 70.7, -1.55, 0, metal, 3, .22, 14, 4)
wx, wy, ww, wh = (c / 10 for c in K['well'])
cutters = [slab('c1', wx, wy, ww, wh, -.5, 1, metal, .9), slab('c2', 29.62, 42.82, 40.76, 25.56, -.22, 1, metal, 1.45), slab('c3', 9, -2, 82, 2.9, -.6, 1, metal, (0, 0, .5, .5)), slab('c4', 42.4, 69.0, 15.2, 5, -.36, 1.5, metal, 1.0, .5, 10, 5)]
cut(body, cutters); body.data.set_sharp_from_angle(angle=rad(35)); [setattr(p, 'use_smooth', True) for p in body.data.polygons]; body.data.set_sharp_from_angle(angle=rad(35))
slab('well', wx - .05, wy - .05, ww + .1, wh + .1, -.55, -.46, black, .9); slab('pad', 29.72, 42.92, 40.56, 25.36, -.4, -.03, glassy, 1.4, .05)
slab('hinge', 9.1, -1.2, 81.8, 2, -.9, -.12, black, .3, .2)
[slab(f'foot {x}{v}', x, v, 6, 6, -1.8, -1.5, black, 3) for x in (5, 89) for v in (4, 60)]
cap = Mat('keys'); q = cap.xyz(); le = cap.img(ART + '/legends.png', cap.vec(cap.math('DIVIDE', q[0], 10), cap.math('ADD', cap.math('DIVIDE', q[1], 7.07), 1), 0), False, 'EXTEND').outputs[0]; up = cap.n('ShaderNodeNewGeometry').outputs['Normal']; le = cap.math('MULTIPLY', le, cap.ramp(cap.xyz(up)[2], .8, .95))
wear = cap.noise(.55, 4); cap.set(Base_Color=cap.mix(le, cap.mix(wear, (.0105, .0105, .0115), (.015, .015, .016)), (.72, .73, .75)), Roughness=cap.math('ADD', cap.ramp(wear, .3, .7, .30, .50), cap.math('MULTIPLY', cap.noise(40, 2), .06)), Specular_IOR_Level=.45, Emission_Color=(.9, .95, 1.), Emission_Strength=cap.math('MULTIPLY', le, .12), Normal=cap.bump(cap.noise(70, 2), .0006, .4))
for i, (x, y, w_, h_, c) in enumerate(K['keys']):
    j = random.uniform(-.012, .012); slab(f'key {i}', x / 10, y / 10, w_ / 10, h_ / 10, -.44, .06 + j, cap.m, .55, .1, 6, 3)
    if c == 'id': slab('touch id ring', (x + w_ / 2) / 10 - 1.75, (y + h_ / 2) / 10 - 1.75, 3.5, 3.5, 0, .085, paint('ring', (.05, .05, .055), .3, Metallic=1.), 1.75); slab('touch id', (x + w_ / 2) / 10 - 1.62, (y + h_ / 2) / 10 - 1.62, 3.24, 3.24, 0, .095, paint('id', (.006, .006, .007), .12), 1.62)

hinge = bpy.data.objects.new('lid', None); sc.collection.objects.link(hinge)
# The lid is built lying on its back, then stood up: x right, v down the screen, h towards the viewer
hinge.matrix_world = Matrix.Translation(P(0, 0, -.2)) @ Matrix.Rotation(rad(90 - LID), 4, 'X') @ Matrix.Translation(Vector((0, LIDH * U, 0)))
lid = lambda *a, **k: slab(*a, **k, parent=hinge)
lid('lid back', -.18, -.18, 100.36, LIDH + .30, -.86, -.03, metal, r=(3.18, 3.18, .7, .7), bevel=.2, seg=14, bseg=4)
sm = Mat('screen'); q = sm.xyz(); u = sm.vec(sm.math('DIVIDE', sm.math('SUBTRACT', q[0], .15), 9.7), sm.math('ADD', sm.math('DIVIDE', sm.math('ADD', q[1], .15), 6.0625), 1), 0); im = sm.img(ART + '/screen.png', u, ext='CLIP')
sm.set(Base_Color=(.004, .004, .005), Roughness=.05, Specular_IOR_Level=.5, Emission_Color=im.outputs[0], Emission_Strength=0. if arg['part'] == 'glass' else .9)
lid('screen', 0, 0, 100, LIDH, -.06, 0, sm.m, r=(3, 3, .6, .6), bevel=.03, seg=14)

# ---------------------------------------------------------------- on the desk
def crumple(seed, amp, fold=None):
    r = np.random.default_rng(seed); w = [(r.uniform(.6, 3.2), r.uniform(.6, 3.2), r.uniform(0, 6.3), r.uniform(.4, 1)) for _ in range(6)]
    def f(s, t):
        y = sum(a * math.sin(kx * s * 3.1 + ky * t * 3.1 + ph) for kx, ky, ph, a in w) / 3 * amp + amp * 1.3
        y += 1.6 * amp * (abs(s - .5) * 2) ** 6 * (abs(t - .5) * 2) ** 5
        if fold: y += fold * math.exp(-abs(t - .49) / .045) + fold * .28 * math.exp(-abs(s - .505) / .03)
        y += amp * .10 * math.sin(9.1 * s + 4.3 * t + seed) * math.sin(6.7 * t - 3.1 * s)
        return max(y, .03)
    return f
PAGES = () if LITE else ((1, .30, -.25, .5), (2, -.35, .35, -.7))
for k, dx, dv, tw in PAGES:
    under = paint(f'page {k}', (.78, .78, .765), .8, .003, 26)
    for nm_, a, amp, fo in (('left', (-111, 11, 82.8, 114.08, -5), .5, .95), ('right', (119, 51, 63, 86.8, 6), .44, .8)): f_ = crumple({'left': 3, 'right': 8}[nm_], amp, fo); sheet(f'paper {nm_} page {k}', a[0] + dx, a[1] + dv, a[2], a[3], a[4] + tw * .12, under, lambda s, t, f_=f_, k=k: f_(s, t) + .36 - .15 * k - .05 * math.sin(3 * s + 5 * t + k))
raised = lambda f: f if LITE else lambda s, t: f(s, t) + .36
sheet('paper left', -111, 11, 82.8, 114.08, -5, printed('print a', ART + '/paper_a.png'), raised(crumple(3, .5, .95)))
sheet('paper right', 119, 51, 63, 86.8, 6, printed('print d', ART + '/paper_d.png'), raised(crumple(8, .44, .8)))
def note(name, x, v, turn, pic, base): sheet(name, x, v, 16.5, 16.5, turn, printed(name, ART + f'/{pic}.png', sheer=.18, bump=.0015), lambda s, t: .12 + 1.25 * max(0, t - .3) ** 2.1 * (1 + .35 * s), True, base, 40)
note('note 1', -20.8, 40, -7, 'note_1', -1.75); note('note 2', -18.4, 63, 5, 'note_2', -1.75); note('note 3', 105, 71.6, -5, 'note_3', -.95 if LITE else -.6)

cer = Mat('ceramic'); u = cer.n('ShaderNodeUVMap', uv_map='uv').outputs[0]; q = cer.xyz(u); a, b = q[0], q[1]; A = lambda s: cer.math('ABSOLUTE', s); lt, gt, mx, mn = (lambda o: lambda s, t: cer.math(o, s, t))('LESS_THAN'), (lambda o: lambda s, t: cer.math(o, s, t))('GREATER_THAN'), (lambda o: lambda s, t: cer.math(o, s, t))('MAXIMUM'), (lambda o: lambda s, t: cer.math(o, s, t))('MINIMUM')
E_ = mn(mn(lt(A(a), 1), lt(A(b), 1)), mx(mx(lt(a, -.35), gt(A(b), .62)), mn(lt(A(b), .2), lt(a, .75))))
glaze = cer.noise(2.2, 3); cer.set(Base_Color=cer.mix(E_, cer.mix(cer.ramp(cer.noise(1.1, 4), .35, .7), (.80, .80, .79), (.755, .75, .73)), (.012, .012, .014)), Roughness=cer.math('ADD', cer.ramp(glaze, .3, .7, .05, .12), cer.math('MULTIPLY', E_, .4)), Coat_Weight=cer.math('MULTIPLY', cer.math('SUBTRACT', 1, E_), .4), Coat_Roughness=.03, Subsurface_Weight=.08, Subsurface_Scale=.05, Normal=cer.bump(cer.math('ADD', glaze, cer.math('MULTIPLY', cer.noise(9, 3), .12)), .010, .45))
mx_, mv = drop(113, 6, 41, low=.35); S = 8.45 * 1.027; turn = rad(-TURN)
prof = fillet([(0, .03), (.80, .03), (.82, 0), (.90, 0), (1, .10), (1, 1.95), (.89, 1.95), (.89, .22), (.80, .12), (0, .12)], .07, 7)
turned('mug', prof, cer.m, (mx_, mv, -1.8), S, spin=turn, uv=lambda t, z: ((t + .02) / .36, (z - 1.) / .40 if True else 0))
bm = bmesh.new(); rings = []; N, T = (14, 8) if LITE else (64, 28)
for i in range(N + 1):
    t = rad(-100 + 200 * i / N); fl_ = 1 + .55 * abs(2 * i / N - 1) ** 7; c = Vector((1. + .52 * math.cos(t), 0, 1. + .52 * 1.12 * math.sin(t))); o = Vector((math.cos(t), 0, 1.12 * math.sin(t))).normalized()
    rings.append([bm.verts.new(c + o * (.105 * fl_ * math.cos(a)) + Vector((0, .131 * fl_ * math.sin(a), 0))) for a in (2 * math.pi * k / T for k in range(T))])
[bm.faces.new((a[k], a[(k + 1) % T], b[(k + 1) % T], b[k])) for a, b in zip(rings, rings[1:]) for k in range(T)]
bmesh.ops.delete(bm, geom=[v for v in bm.verts if math.hypot(v.co.x, v.co.y) < .925], context='VERTS')
plain = paint('handle glaze', (.80, .80, .79), .09, .006, 2.2, Coat_Weight=.4, Coat_Roughness=.03, Subsurface_Weight=.08, Subsurface_Scale=.05); o = add('mug handle', bm, plain, True); o.matrix_world = Matrix.Translation(P(mx_, mv, -1.8)) @ Matrix.Rotation(turn, 4, 'Z') @ Matrix.Scale(S * U, 4)
cof = Mat('coffee'); q = cof.xyz(); rr = cof.math('SQRT', cof.math('ADD', cof.math('MULTIPLY', q[0], q[0]), cof.math('MULTIPLY', q[1], q[1]))); film = cof.math('MULTIPLY', cof.ramp(cof.noise(3.2, 5, rough=.6), .50, .72), cof.ramp(rr, .25, .85)); cof.set(Base_Color=cof.mix(cof.math('MAXIMUM', cof.ramp(rr, .76, .885), cof.math('MULTIPLY', film, .55)), (.012, .005, .0025), (.17, .078, .032)), Roughness=cof.math('ADD', .03, cof.math('MULTIPLY', film, .10)), IOR=1.34, Normal=cof.bump(cof.noise(2.5, 2), .004, .4))
turned('coffee', [(0, 1.62), (.84, 1.62), (.875, 1.628), (.892, 1.655)], cof.m, (mx_, mv, -1.8), S, spin=turn)

if not LITE:  # a few tiny bubbles where the coffee meets the cup
    bub = paint('bubble', (.42, .22, .11), .06, Transmission_Weight=.55, IOR=1.15, Coat_Weight=.6, Coat_Roughness=.02); rb = random.Random(7); spots = []
    for c0 in (.6, 2.3, 2.75, 4.4, 5.6): spots += [(c0 + rb.gauss(0, .16), .862 - abs(rb.gauss(0, .022)), rb.uniform(.008, .021)) for _ in range(rb.randint(4, 9))]
    for i, (t, q_, z_) in enumerate(spots):
        bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=8, radius=z_); o = add(f'coffee bubble {i}', bm, bub, True); o.matrix_world = Matrix.Translation(P(mx_, mv, -1.8)) @ Matrix.Scale(S * U, 4) @ Matrix.Translation(Vector((q_ * math.cos(t), q_ * math.sin(t), 1.626))) @ Matrix.Diagonal((1, 1, .7, 1))
steel = paint('steel', (.6, .6, .62), .22, Metallic=1.)
for i, (x, v, c, h) in enumerate(((-12.6, 45.5, lin((88, 138, 170)), -1.6), (-8.8, 67.8, (.012, .012, .014), -1.6), (113.4, 76.6, lin((88, 138, 170)), -.8))):
    px, pv = drop(x, v, 9, h); mat = paint(f'pin {i}', c, .16, Coat_Weight=.5, Coat_Roughness=.05); k = 2.5 * 1.01
    body_ = fillet([(0, .62), (.42, .62), (.42, .75), (.25, .84), (.21, 1.05), (.25, 1.27), (.44, 1.36), (.44, 1.51), (0, 1.51)], .05, 5)
    turned(f'pin {i}', body_, mat, (px, pv, h), k, .32, turn, 64); turned(f'needle {i}', [(0, -.08), (.03, .1), (.035, .7)], steel, (px, pv, h), k, .32, turn, 16)

# ---------------------------------------------------------------- light: one big window at the upper left, and the room around it
def area(name, at, to, size, power, colour=(1, 1, 1), size2=None):
    l = bpy.data.lights.new(name, 'AREA'); l.shape = 'RECTANGLE'; l.size = size * U; l.size_y = (size2 or size) * U; l.energy = power; l.color = colour
    o = bpy.data.objects.new(name, l); sc.collection.objects.link(o); o.location = P(*at); o.rotation_euler = (P(*to) - P(*at)).to_track_quat('-Z', 'Y').to_euler(); o.visible_camera = False; return o
SUN, SOFT, FILL, REFL = (float(arg.get(k, d)) for k, d in (('sun', .285), ('soft', .40), ('fill', .70), ('refl', 1.2)))
S0, S1 = Vector(P(-1950, 960, 1330)), Vector(P(60, 20, -60)); sun = area('sun', (-1950, 960, 1330), (60, 20, -60), float(arg.get('disc', 80)), 560000 * SUN, (1, .972, .93)); sun.data.spread = rad(60)
# The sun comes through a window out of the picture: its frame and bars soften and shape the light, and leave the upper wall calm. Only the sun sees it.
if arg.get('frame', '1') == '1':
    sd = (S0 - S1).normalized(); sr = Vector((0, 0, 1)).cross(sd).normalized(); su = sd.cross(sr); C0 = S1 + sd * 62; bars = bpy.data.collections.new('window bars'); sc.collection.children.link(bars)
    def lands(px, py, **k):  # where the ray to a point of the picture crosses the window
        q = Vector(P(*on(px, py, **k))) - C0; hit = S0 - C0; w = (0 - q.dot(sd)) / (hit.dot(sd) - q.dot(sd)); q = q + (hit - q) * w; return q.dot(sr), q.dot(su)
    hi = max(lands(180, 6, v=wv)[1], lands(-60, 6, v=wv)[1]) if 'hi' not in arg else float(arg['hi']); mid_ = lands(58, 108, h=-1.8); near_ = lands(-60, 60, h=-1.8)
    def bar(name, a0, b0, a1, b1):
        bm = bmesh.new(); bm.faces.new([bm.verts.new(C0 + sr * a + su * b) for a, b in ((a0, b0), (a1, b0), (a1, b1), (a0, b1))]); o = add(name, bm, dark); sc.collection.objects.unlink(o); bars.objects.link(o); o.visible_camera = o.visible_glossy = o.visible_diffuse = o.visible_transmission = False
    bar('frame top', -200, hi, 200, hi + 200)
    bw_ = float(arg.get('bar', .8))
    for k in range(-3, 4): bar(f'bar v{k}', mid_[0] + k * 13 - bw_ / 2, hi - 200, mid_[0] + k * 13 + bw_ / 2, hi)
    for k in range(1, 5): bar(f'bar h{k}', -200, hi - k * 12.5 - bw_ / 2, 200, hi - k * 12.5 + bw_ / 2)
    sun.light_linking.blocker_collection = bars; [bars.objects.link(o) for o in sc.objects if o.type == 'MESH' and o.name not in bars.objects]
area('window', (-1750, 1150, 1750), (120, 0, -60), 600, 360000 * SOFT, (.985, .99, 1.), 780)
area('sky', (100, 300, 1000), (60, 0, -100), 900, 6000 * FILL, (.94, .97, 1.), 700).visible_glossy = False; area('wall wash', (1150, 520, 760), (760, -115, -60), 800, 40000 * FILL, (.97, .985, 1.), 700).visible_glossy = False
w_ = bpy.data.worlds.new('room'); sc.world = w_; w_.use_nodes = True; t = w_.node_tree; bg = t.nodes['Background']; tc = t.nodes.new('ShaderNodeTexCoord'); sp = t.nodes.new('ShaderNodeSeparateXYZ'); mr = t.nodes.new('ShaderNodeMapRange'); rp = t.nodes.new('ShaderNodeValToRGB')
t.links.new(tc.outputs['Generated'], sp.inputs[0]); t.links.new(sp.outputs[2], mr.inputs[0]); mr.inputs[1].default_value = -.2; mr.inputs[2].default_value = 1; t.links.new(mr.outputs[0], rp.inputs[0]); t.links.new(rp.outputs[0], bg.inputs[0])
rp.color_ramp.elements[0].color = (.30, .315, .33, 1); rp.color_ramp.elements[1].color = (.86, .90, .94, 1); bg.inputs[1].default_value = .62 * FILL
# A photographed room, seen only in shiny things
n_ = t.nodes.new; env = n_('ShaderNodeTexEnvironment'); env.image = bpy.data.images.load(MAT + '/photo_studio_loft_hall_2k.hdr'); mp = n_('ShaderNodeMapping'); mp.inputs['Rotation'].default_value = (0, 0, rad(float(arg.get('hdr', 0)))); t.links.new(tc.outputs['Generated'], mp.inputs[0]); t.links.new(mp.outputs[0], env.inputs[0])
hs = n_('ShaderNodeHueSaturation'); hs.inputs['Saturation'].default_value = .3; t.links.new(env.outputs[0], hs.inputs['Color']); b2 = n_('ShaderNodeBackground'); b2.inputs[1].default_value = .8 * REFL; t.links.new(hs.outputs[0], b2.inputs[0]); lp = n_('ShaderNodeLightPath'); mxs = n_('ShaderNodeMixShader')
t.links.new(lp.outputs['Is Glossy Ray'], mxs.inputs[0]); t.links.new(bg.outputs[0], mxs.inputs[1]); t.links.new(b2.outputs[0], mxs.inputs[2]); t.links.new(mxs.outputs[0], t.nodes['World Output'].inputs[0])

# ---------------------------------------------------------------- photograph
sc.render.engine = 'CYCLES'; cy = sc.cycles; pr = bpy.context.preferences.addons['cycles'].preferences; pr.compute_device_type = 'METAL'; pr.get_devices(); [setattr(d, 'use', d.type == 'METAL') for d in pr.devices]; cy.device = 'GPU'
cy.samples = int(arg['spp']); cy.use_adaptive_sampling = True; cy.adaptive_threshold = .01; cy.use_denoising = True; cy.denoiser = 'OPENIMAGEDENOISE'; cy.denoising_input_passes = 'RGB_ALBEDO_NORMAL'; cy.max_bounces = 8; cy.diffuse_bounces = 4; cy.glossy_bounces = 4; cy.caustics_reflective = cy.caustics_refractive = False; cy.sample_clamp_indirect = 6
sc.render.resolution_percentage = 100; sc.view_settings.view_transform = 'Khronos PBR Neutral'; sc.view_settings.look = 'None'; sc.view_settings.exposure = float(arg.get('ev', 0))
bpy.context.view_layer.update()
if arg['part'] == 'check':
    names = dict(screen_tl=None); print('POINTS', json.dumps({k: project(*v) for k, v in dict(base_fl=(0, 70.7, 0), base_fr=(100, 70.7, 0), base_bl=(0, 0, 0), table_bl=(-140, -45, -1.8), table_br=(240, -45, -1.8), table_fl=(-140, 145, -1.8), table_fr=(240, 145, -1.8), leg_fl=(-134, 139, FLOOR), leg_fr=(234, 139, FLOOR), mug=(113, 6, 0), drawer_bl=(104, 133, -225.8)).items()}))
    from bpy_extras.object_utils import world_to_camera_view as wc
    c = Matrix(hinge.matrix_world); pts = dict(screen_tl=c @ P(1.5, 1.5, 0), screen_tr=c @ P(98.5, 1.5, 0), screen_bl=c @ P(1.5, 62.125, 0), screen_br=c @ P(98.5, 62.125, 0), base_fl=P(0, 70.7, 0), table_fr=P(240, 145, -1.8), leg_fr=P(234, 139, FLOOR))
    print('CAMERA', json.dumps({k: [x0 + wc(sc, co, p).x * w, y0 + (1 - wc(sc, co, p).y) * h] for k, p in pts.items()})); print('WALL', wv, 'skirting', top - FLOOR); sys.exit()
if LITE:  # the shapes as the page wants them: x, y down, z towards the viewer, in em; a twentieth of an em is enough
    ORDER = ('room', 'desk', 'things'); vs, ix, starts = [], [], []; dg = bpy.context.evaluated_depsgraph_get()
    skip = ('key', 'touch', 'foot', 'well', 'pad', 'hinge', 'screen', 'needle', 'post')
    for g in ORDER:
        starts.append(len(ix))
        for o in bpy.data.objects:
            if o.type != 'MESH' or group(o.name) != g or o.name.split()[0] in skip: continue
            [o.modifiers.remove(m) for m in list(o.modifiers)]; bm = bmesh.new(); bm.from_mesh(o.data); bm.transform(o.matrix_world); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0005); bmesh.ops.triangulate(bm, faces=bm.faces); bm.verts.index_update()
            b = len(vs); vs += [(v.co.x / U, LIDH - .2 - v.co.z / U, -v.co.y / U) for v in bm.verts]; ix += [b + v.index for f in bm.faces for v in f.verts]; bm.free()
    a = np.clip(np.round(np.array(vs) * 20), -32767, 32767).astype('<i2'); starts.append(len(ix))
    open(arg['out'], 'wb').write(np.array([len(vs), *starts], '<u2').tobytes() + a.tobytes() + np.array(ix, '<u2').tobytes()); print('POINTS', len(vs), starts); sys.exit()
im = sc.render.image_settings
if arg['part'] in ('room', 'desk'):  # what stands in front is taken away from the picture, but its shadow stays
    for o in bpy.data.objects:
        if o.type == 'MESH' and (group(o.name) == 'things' or arg['part'] == 'room' and group(o.name) == 'desk'): o.visible_camera = False
if arg['part'] == 'tile':  # the same table top seen from straight above, for the page's wooden background; it repeats
    for o in bpy.data.objects:
        if o.type == 'MESH' and o.name != 'table top': o.hide_render = True
    cam.type = 'ORTHO'; cam.ortho_scale = 32; cam.shift_x = cam.shift_y = 0; co.matrix_world = Matrix.Translation(Vector((5, -4.74, 40))); sc.render.resolution_x, sc.render.resolution_y = 4000, 1200
if arg['part'] == 'mask':  # white where the Mac is, for keeping it sharp
    on_, off_ = (paint(n, (0, 0, 0), 1, Emission_Color=(c, c, c), Emission_Strength=1.) for n, c in (('on', 1.), ('off', 0.)))
    for o in bpy.data.objects:
        if o.type == 'MESH':
            o.data.materials.clear(); o.data.materials.append(on_ if o.parent == hinge or o.name.split()[0] in ('body', 'key', 'well', 'pad', 'hinge', 'touch', 'foot') else off_)
        elif o.type == 'LIGHT': o.hide_render = True
    bg.inputs[1].default_value = 0; sc.view_settings.view_transform = 'Raw'; cy.use_denoising = False
if arg['out'].endswith('.exr'): im.file_format = 'OPEN_EXR'; im.color_depth = '16'; im.color_mode = 'RGB'
else: im.file_format = 'PNG'; im.color_mode = 'RGB'
t0 = time.time(); sc.render.use_persistent_data = arg['part'] == 'opening'
if arg['part'] in ('opening', 'plate'):  # what is behind the lid: with the lid's shadow at every step, or with no lid at all
    for o in hinge.children_recursive: o.visible_camera = False; o.hide_render = arg['part'] == 'plate'
if arg['part'] == 'opening':
    turns = [float(a) for a in arg['angles'].split(',')] if arg.get('angles') else [-38 + i for i in range(67)]  # a degree each; the last ones are past the resting place
    for i, a in enumerate(turns):
        hinge.matrix_world = Matrix.Translation(P(0, 0, -.2)) @ Matrix.Rotation(rad(90 - a), 4, 'X') @ Matrix.Translation(Vector((0, LIDH * U, 0)))
        sc.render.filepath = f"{arg['out']}_{i:02d}.png"; bpy.ops.render.render(write_still=True)
else: sc.render.filepath = arg['out']; bpy.ops.render.render(write_still=True); print('TOOK', round(time.time() - t0), 's')
