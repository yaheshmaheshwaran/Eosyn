"""Where things are, shared by the plan, Blender and the compositor. Units: em (the Mac is 100 wide). x right, v towards the viewer, h up."""
import numpy as np
LIDH, LID, W = 64.225, 26., (1.5, 1.5, 97., 60.625)  # lid height, its resting angle, and the picture area on the glass
rad = np.radians
PT = W[2] / 1440  # one point of the 1440 x 900 desktop
WIN = (160, 78, 1120, 760)  # the app window on that desktop
def hinge(angle):  # the lid's hinge moves up a little when it is shut, as on the real one
    return 0., -.2 + .62 * np.clip((-angle - 20) / 70, 0, 1)
def glass(px, py, angle=LID, out=0.):
    """A point of the desktop (in points) in the room, `out` em in front of the glass."""
    d = LIDH - (W[1] + np.asarray(py) * PT); a = rad(angle); v0, h0 = hinge(angle)
    return np.stack(np.broadcast_arrays(W[0] + np.asarray(px) * PT, v0 - d * np.sin(a) + out * np.cos(a), h0 + d * np.cos(a) + out * np.sin(a)), -1)
def normal(angle=LID): return np.array([0, np.cos(rad(angle)), np.sin(rad(angle))])
def paper(cx, cy, h=0.):
    """A point of the newspaper on the left (in its 900 x 1240 layout) on the desk."""
    a, b, c, s = cx * .092, cy * .092, np.cos(rad(-5)), np.sin(rad(-5)); return np.array([-111 + a * c - b * s, 11 + a * s + b * c, -1.44 + h])
def look(eye, target, roll=0.):
    """Camera axes: right, up, back."""
    z = eye - target; z = z / np.linalg.norm(z, axis=-1, keepdims=True); up = np.zeros_like(z); up[..., 2] = 1
    # x, v, h is a left-handed system, so the cross product is turned round
    r = np.cross(z, up); r /= np.linalg.norm(r, axis=-1, keepdims=True); u = np.cross(r, z); c, s = np.cos(roll), np.sin(roll)
    c, s = np.asarray(c)[..., None], np.asarray(s)[..., None]; return r * c + u * s, u * c - r * s, z
def project(p, eye, axes, lens, w, h):
    """Room points to picture points."""
    q = np.asarray(p) - eye; r, u, z = axes; d = -(q @ z); k = lens / 36 * w / d
    return np.stack([w / 2 + (q @ r) * k, h / 2 - (q @ u) * k, d], -1)
