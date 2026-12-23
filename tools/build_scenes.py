#!/usr/bin/env python3
"""Generate the twin's USD layers and save them through LunCoSim's document API.

    tools/build_scenes.py --api 4100          push every layer into a running LunCoSim
    tools/build_scenes.py --print NAME        show one layer's source

Start LunCoSim first: luncosim --no-ui --api 4100. All numbers are in metres,
kilograms and seconds, in the frame of docs/MODEL.md: origin on the ground under
the Pad 2 launch mount, X east, Y up, Z south.
"""
import argparse, json, math, sys, time, urllib.error, urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
G0 = 9.80665
RAIL = 118.0                      # rail height
HINGE_X, HINGE_Z = 1.5, -21.0     # arm hinges
ARM_LENGTH, ARM_INNER, ARM_WIDTH = 25.0, 3.1, 3.9
TOWER = (-2.45, -30.9)            # Pad 2 tower centre (OSM way 1207227015)

# ---------------------------------------------------------------- USD writing
def num(v):
    return repr(round(float(v), 5))

def vec(v):
    return "(" + ", ".join(num(c) for c in v) + ")"

def indent(text, n=1):
    return "\n".join(("    " * n + l if l else l) for l in text.strip("\n").split("\n"))

def prim(kind, name, body="", api=(), refs=None, over=False):
    meta = []
    if api:
        meta.append("prepend apiSchemas = [%s]" % ", ".join(f'"{a}"' for a in api))
    if refs:
        meta.append(f"prepend references = {refs}")
    head = f'{"over" if over else "def " + kind if kind else "def"} "{name}"'
    if meta:
        head += " (\n" + indent("\n".join(meta)) + "\n)"
    return head + "\n{\n" + (indent(body) + "\n" if body.strip() else "") + "}\n"

def xform(t=None, r=None, s=None):
    out, order = [], []
    for value, op in ((t, "translate"), (r, "rotateXYZ"), (s, "scale")):
        if value is not None:
            out.append(f"double3 xformOp:{op} = {vec(value)}")
            order.append(f'"xformOp:{op}"')
    out.append(f"uniform token[] xformOpOrder = [{', '.join(order)}]")
    return "\n".join(out) + "\n"

def bind(material):
    return f"rel material:binding = <{material}>\n"

def layer(default, body, doc):
    return ('#usda 1.0\n(\n    defaultPrim = "%s"\n    doc = "%s"\n    metersPerUnit = 1.0\n    upAxis = "Y"\n)\n\n' % (default, doc)) + body

# ---------------------------------------------------------------- meshes
class Mesh:
    def __init__(self):
        self.p, self.f = [], []
    def add(self, pts, faces):
        o = len(self.p)
        self.p += pts
        self.f += [[i + o for i in f] for f in faces]
    def beam(self, a, b, w, d=None):
        """A square bar from a to b."""
        d = d or w
        ax = [b[i] - a[i] for i in range(3)]
        n = math.sqrt(sum(c * c for c in ax)); ax = [c / n for c in ax]
        ref = (0, 1, 0) if abs(ax[1]) < 0.9 else (1, 0, 0)
        u = [ax[1]*ref[2]-ax[2]*ref[1], ax[2]*ref[0]-ax[0]*ref[2], ax[0]*ref[1]-ax[1]*ref[0]]
        m = math.sqrt(sum(c * c for c in u)); u = [c / m for c in u]
        v = [ax[1]*u[2]-ax[2]*u[1], ax[2]*u[0]-ax[0]*u[2], ax[0]*u[1]-ax[1]*u[0]]
        pts = [tuple(e[i] + su*u[i]*w/2 + sv*v[i]*d/2 for i in range(3))
               for e in (a, b) for su, sv in ((-1,-1),(1,-1),(1,1),(-1,1))]
        self.add(pts, [[3,2,1,0],[4,5,6,7],[0,1,5,4],[1,2,6,5],[2,3,7,6],[3,0,4,7]])
    def box(self, c, s):
        self.beam((c[0], c[1]-s[1]/2, c[2]), (c[0], c[1]+s[1]/2, c[2]), s[2], s[0])
    def lathe(self, profile, n=48, a0=0.0, a1=2*math.pi, at=(0, 0)):
        """Turn (radius, y) points about +Y; closed when a full circle."""
        full = abs(a1 - a0 - 2*math.pi) < 1e-9
        k = n if full else n + 1
        pts = [(at[0] + r*math.cos(a0+(a1-a0)*i/n), y, at[1] + r*math.sin(a0+(a1-a0)*i/n)) for r, y in profile for i in range(k)]
        faces = []
        for j in range(len(profile)-1):
            for i in range(n):
                q = (i+1) % k
                faces.append([j*k+i, (j+1)*k+i, (j+1)*k+q, j*k+q])
        self.add(pts, faces)
    def usd(self, name, material, smooth=False, extra=""):
        lo = [min(p[i] for p in self.p) for i in range(3)]; hi = [max(p[i] for p in self.p) for i in range(3)]
        body = (f"point3f[] points = [{', '.join(vec(p) for p in self.p)}]\n"
                f"int[] faceVertexCounts = [{', '.join(str(len(f)) for f in self.f)}]\n"
                f"int[] faceVertexIndices = [{', '.join(str(i) for f in self.f for i in f)}]\n"
                f"float3[] extent = [{vec(lo)}, {vec(hi)}]\n"
                'uniform token subdivisionScheme = "none"\nuniform bool doubleSided = true\n' + self.normals(smooth) + bind(material) + extra)
        return prim("Mesh", name, body, ["MaterialBindingAPI"])
    def normals(self, smooth):
        if not smooth:
            return ""
        acc = [[0, 0, 0] for _ in self.p]
        for f in self.f:
            a, b, c = (self.p[f[i]] for i in (0, 1, 2))
            if len(f) > 3 and math.dist(a, b) < 1e-6: b, c = self.p[f[2]], self.p[f[3]]
            if math.dist(a, c) < 1e-6 or math.dist(b, c) < 1e-6: c = self.p[f[3]]
            u = [b[i]-a[i] for i in range(3)]; v = [c[i]-a[i] for i in range(3)]
            n = [u[1]*v[2]-u[2]*v[1], u[2]*v[0]-u[0]*v[2], u[0]*v[1]-u[1]*v[0]]
            for i in f:
                for k in range(3): acc[i][k] += n[k]
        out = []
        for n in acc:
            m = math.sqrt(sum(c*c for c in n)) or 1
            out.append(vec([c/m for c in n]))
        return f"normal3f[] normals = [{', '.join(out)}] (\n    interpolation = \"vertex\"\n)\n"

def truss(m, corners, y0, y1, step, leg, brace):
    """Vertical lattice through four (x, z) corners."""
    n = max(1, round((y1-y0)/step)); h = (y1-y0)/n
    for c in corners: m.beam((c[0], y0, c[1]), (c[0], y1, c[1]), leg)
    for j in range(n+1):
        for i in range(4):
            a, b = corners[i], corners[(i+1) % 4]; y = y0 + j*h
            m.beam((a[0], y, a[1]), (b[0], y, b[1]), brace)
            if j < n:
                p, q = (a, b) if (i+j) % 2 else (b, a)
                m.beam((p[0], y, p[1]), (q[0], y+h, q[1]), brace)

# ---------------------------------------------------------------- materials
def surface(name, color, metallic=0.0, rough=0.8):
    return prim("Material", name, f"token outputs:surface.connect = <{{looks}}/{name}/Shader.outputs:surface>\n" + prim("Shader", "Shader",
        f'uniform token info:id = "UsdPreviewSurface"\ncolor3f inputs:diffuseColor = {vec(color)}\nfloat inputs:metallic = {metallic}\nfloat inputs:roughness = {rough}\ntoken outputs:surface\n'))

def picture(name, file):
    base = f"{{looks}}/{name}"
    return prim("Material", name, f"token outputs:surface.connect = <{base}/Shader.outputs:surface>\n"
        + prim("Shader", "Shader", f'uniform token info:id = "UsdPreviewSurface"\ncolor3f inputs:diffuseColor.connect = <{base}/Pixels.outputs:rgb>\nfloat inputs:roughness = 1.0\nfloat inputs:metallic = 0.0\ntoken outputs:surface\n')
        + prim("Shader", "Pixels", f'uniform token info:id = "UsdUVTexture"\nasset inputs:file = @{file}@\ntoken inputs:sourceColorSpace = "sRGB"\ntoken inputs:wrapS = "clamp"\ntoken inputs:wrapT = "clamp"\nfloat2 inputs:st.connect = <{base}/UV.outputs:result>\nfloat3 outputs:rgb\n')
        + prim("Shader", "UV", 'uniform token info:id = "UsdPrimvarReader_float2"\ntoken inputs:varname = "st"\nfloat2 outputs:result\n'))

def looks(path, *mats):
    return prim("Scope", "Looks", "".join(mats).replace("{looks}", path + "/Looks"))

def plane(name, half, y, material, hole=None):
    """A square of ground with north at the top of its picture; `hole` leaves out the inner square."""
    if not hole:
        rects = [(-half, -half, half, half)]
    else:
        h = hole
        rects = [(-half, -half, half, -h), (-half, h, half, half), (-half, -h, -h, h), (h, -h, half, h)]
    pts, st, idx = [], [], []
    for x0, z0, x1, z1 in rects:
        o = len(pts)
        pts += [(x0, y, z1), (x1, y, z1), (x1, y, z0), (x0, y, z0)]
        idx += [o, o+1, o+2, o+3]
    for x, _, z in pts: st.append(((x+half)/(2*half), 1-(z+half)/(2*half)))
    return prim("Mesh", name, f"point3f[] points = [{', '.join(map(vec, pts))}]\nint[] faceVertexCounts = [{', '.join(['4']*len(rects))}]\nint[] faceVertexIndices = [{', '.join(map(str, idx))}]\n"
        f"normal3f[] normals = [{', '.join(['(0, 1, 0)']*len(pts))}] (\n    interpolation = \"vertex\"\n)\ntexCoord2f[] primvars:st = [{', '.join(map(vec, st))}] (\n    interpolation = \"vertex\"\n)\n"
        'uniform token subdivisionScheme = "none"\nuniform bool doubleSided = true\n' + bind(material), ["MaterialBindingAPI"])

# ---------------------------------------------------------------- components
def starbase():
    P = "/Starbase"; L = P + "/Looks"
    osm = json.loads((ROOT / "data/osm_starbase.json").read_text())["structures"]
    body = looks(P, picture("GroundNear", "../textures/starbase_near.jpg"), picture("GroundFar", "../textures/starbase_far.jpg"),
        surface("Sea", (0.105, 0.26, 0.285), 0, 0.5), surface("Concrete", (0.46, 0.45, 0.43)), surface("Scorched", (0.2, 0.19, 0.18)),
        surface("Steel", (0.17, 0.18, 0.2), 0.3, 0.6), surface("ArmSteel", (0.24, 0.25, 0.27), 0.3, 0.55), surface("Rail", (0.72, 0.6, 0.18), 0.1, 0.6),
        surface("TankWhite", (0.8, 0.8, 0.78), 0, 0.5), surface("Stainless", (0.78, 0.79, 0.81), 0.35, 0.36))
    body += plane("GroundNear", 1000, 0.0, L + "/GroundNear") + plane("GroundFar", 5000, 0.0, L + "/GroundFar", hole=1000)
    body += plane("Horizon", 60000, -0.6, L + "/Sea", hole=4990)
    body += prim("Cube", "GroundContact", 'double size = 1.0\ntoken visibility = "invisible"\nbool physics:collisionEnabled = true\n' + xform((0, -10, 0), None, (4000, 20, 4000)), ["PhysicsCollisionAPI"])
    pad = Mesh(); pad.box((0, 0.15, 5), (74, 0.3, 82))
    body += pad.usd("Apron", L + "/Concrete")
    mount = Mesh()
    for i in range(12):      # deck ring around the 10.8 m opening mapped in OSM
        a, b = 2*math.pi*i/12, 2*math.pi*(i+1)/12
        mount.beam((7.4*math.cos(a), 17.0, 7.4*math.sin(a)), (7.4*math.cos(b), 17.0, 7.4*math.sin(b)), 2.6, 3.6)
    for x in (-9, 9):
        for z in (-9, 9): mount.beam((x, 0, z), (x, 15.4, z), 3.0)
        mount.beam((x, 16, -10.5), (x, 16, 10.5), 2.4, 2.8)
    for z in (-9, 9): mount.beam((-9, 16, z), (9, 16, z), 2.4, 2.8)
    body += mount.usd("LaunchMount", L + "/ArmSteel")
    body += prim("Cylinder", "Deflector", 'uniform token axis = "Y"\ndouble radius = 7.0\ndouble height = 0.5\n' + xform((0, 0.45, 0)) + bind(L + "/Scorched"), ["MaterialBindingAPI"])
    # The Pad 2 tower: 144.5 m lattice, 11.5 m square, its open side to the mount.
    tx, tz = TOWER; h = 5.75
    t = Mesh(); truss(t, [(tx-h, tz-h), (tx+h, tz-h), (tx+h, tz+h), (tx-h, tz+h)], 0, 138, 11.5, 1.6, 0.8)
    t.box((tx, 141, tz), (13, 7, 13)); t.beam((tx, 144, tz), (tx, 150, tz), 0.5)
    t.box((tx-9, 7, tz), (6, 14, 14))
    body += t.usd("Tower", L + "/Steel")
    c = Mesh()               # carriage that carries the arms, around three sides of the tower
    for y in (RAIL-7, RAIL-2):
        for x in (tx-h-1.6, tx+h+1.6): c.beam((x, y, tz-h-1), (x, y, HINGE_Z-1), 1.6, 2.2)
        c.beam((tx-h-2.4, y, tz+h+1.8), (tx+h+2.4, y, tz+h+1.8), 1.6, 2.2)
        c.beam((HINGE_X-7, y, HINGE_Z-1), (HINGE_X+6, y, HINGE_Z-1), 1.6, 2.2)
    for x in (tx-h-1.6, tx+h+1.6, -HINGE_X, HINGE_X): c.beam((x, RAIL-8, HINGE_Z-1), (x, RAIL-1, HINGE_Z-1), 1.4)
    body += c.usd("Carriage", L + "/ArmSteel")
    for name, side in (("ArmEast", 1), ("ArmWest", -1)):
        a = Mesh(); x0, x1 = side*(ARM_INNER+0.35), side*(ARM_INNER+ARM_WIDTH-0.35)
        for x in (x0, x1):
            for y in (-0.7, -4.6):
                a.beam((x, y, 2.0), (x, y if y > -1 else -3.0, ARM_LENGTH), 0.7)
            for j in range(6):
                z0, z1 = 2 + j*23/6, 2 + (j+1)*23/6; d = lambda z: -4.6 + 1.6*(z-2)/23
                a.beam((x, -0.7, z0), (x, d(z1), z1), 0.4); a.beam((x, d(z0), z0), (x, -0.7, z0), 0.4)
        for j in range(7):
            z = 2 + j*23/6; a.beam((x0, -0.7, z), (x1, -0.7, z), 0.45); a.beam((x0, -4.6+1.6*j/6, z), (x1, -4.6+1.6*j/6, z), 0.45)
        a.beam((0, -0.9, 0.3), (x1, -0.9, 2.3), 1.0); a.beam((0, -4.4, 0.3), (x1, -4.4, 2.3), 1.0); a.beam((0, -5.4, 0), (0, 0.2, 0), 1.5)
        rail = Mesh(); rail.box((side*(ARM_INNER+1.9), -0.18, 15), (1.2, 0.36, 20)); rail.box((side*(ARM_INNER+0.12), -1.4, 15), (0.24, 1.6, 20))
        body += prim("Xform", name, 'custom token starship:part = "catch arm: +Z runs to the tip, the origin is on the hinge at rail height"\n' + xform((side*HINGE_X, RAIL, HINGE_Z), (0, side*30, 0))
                     .replace("double3 xformOp:rotateXYZ", "double3 xformOp:rotateXYZ") + a.usd("Truss", L + "/ArmSteel") + rail.usd("CatchRail", L + "/Rail"))
    tanks = Mesh(); hopper = Mesh(); other = Mesh()
    for s in osm:
        a = math.radians(s["heading_deg"]); u = (math.cos(a), -math.sin(a))
        if s["kind"] == "Starhopper": hopper.lathe([(0.1, 17.9), (4.5, 16), (4.5, 5), (4.5, 4.5)], 24, at=(s["x"], s["z"]))
        elif "Tower" in s["kind"]: truss(other, [(s["x"]-6+q[0], s["z"]+q[1]) for q in ((-6, -6), (6, -6), (6, 6), (-6, 6))], 0, 143, 11.5, 1.6, 0.8)
        elif s["length"] < 1.6*s["width"]:
            hh = float(s["height"] or 6); tanks.lathe([(0.05, hh+0.5), (s["width"]/2, hh), (s["width"]/2, 0)], 12, at=(s["x"], s["z"]))
        else:
            r = s["width"]/2; k = s["length"]/2
            for i in range(10):
                f0, f1 = 2*math.pi*i/10, 2*math.pi*(i+1)/10
                q = lambda f, e: (s["x"]+e*k*u[0]-r*math.cos(f)*u[1], 1+r+r*math.sin(f), s["z"]+e*k*u[1]+r*math.cos(f)*u[0])
                tanks.add([q(f0, -1), q(f0, 1), q(f1, 1), q(f1, -1)], [[0, 1, 2, 3]])
            for e in (-1, 1): tanks.add([(s["x"]+e*k*u[0]-r*math.cos(2*math.pi*i/10)*u[1], 1+r+r*math.sin(2*math.pi*i/10), s["z"]+e*k*u[1]+r*math.cos(2*math.pi*i/10)*u[0]) for i in range(10)], [list(range(10))])
    body += tanks.usd("PropellantTanks", L + "/TankWhite") + hopper.usd("Starhopper", L + "/Stainless") + other.usd("Tower1", L + "/Steel")
    return layer("Starbase", prim("Xform", "Starbase", body), "SpaceX Starbase, Pad 2: tower with catch arms, launch mount, aerial ground picture. Sources in docs/REFERENCES.md.")

NOZZLE = [(0.28, 0.0), (0.30, -0.3), (0.45, -0.9), (0.58, -1.5), (0.65, -2.0)]
def nozzles(points, y, scale=1.0):
    m = Mesh()
    for x, z in points:
        m.lathe([(r*scale, y+h*scale) for r, h in NOZZLE], 14, at=(x, z)); m.lathe([(0.4*scale, y+1.1), (0.4*scale, y)], 10, at=(x, z))
    return m
def ring(n, r, phase=0.0):
    return [(r*math.cos(phase+2*math.pi*i/n), r*math.sin(phase+2*math.pi*i/n)) for i in range(n)]

def booster():
    P = "/SuperHeavy"; L = P + "/Looks"; b, top = -26.0, 46.3          # 72.3 m
    body = looks(P, surface("Stainless", (0.78, 0.79, 0.81), 0.35, 0.36), surface("Dark", (0.1, 0.1, 0.11), 0.4, 0.55), surface("Nozzle", (0.2, 0.18, 0.17), 0.8, 0.4), surface("Fin", (0.3, 0.31, 0.33), 0.6, 0.45))
    hull = Mesh(); hull.lathe([(0.1, b+1.5), (4.4, b+1.5), (4.5, b), (4.5, top-4.5), (4.2, top-4.5), (0.1, top-3.2)], 64)
    body += hull.usd("Hull", L + "/Stainless", extra="")
    seams = Mesh()
    for i in range(1, 36): seams.lathe([(4.512, b+i*1.83), (4.512, b+i*1.83+0.05)], 48)
    for i in range(4):      # chines over the pressure vessels
        a = math.pi/4 + i*math.pi/2; seams.beam((4.7*math.cos(a), b+3, 4.7*math.sin(a)), (4.7*math.cos(a), b+27, 4.7*math.sin(a)), 0.8)
    body += seams.usd("SeamsAndChines", L + "/Fin")
    hot = Mesh()            # open truss of the hot-staging section
    for i in range(18):
        a, a2 = 2*math.pi*i/18, 2*math.pi*(i+1)/18; q = lambda w, y: (4.35*math.cos(w), y, 4.35*math.sin(w))
        hot.beam(q(a, top-4.5), q(a2, top-0.4), 0.22); hot.beam(q(a2, top-4.5), q(a, top-0.4), 0.22); hot.beam(q(a, top-0.3), q(a2, top-0.3), 0.6)
    body += hot.usd("HotStageTruss", L + "/Dark")
    fins = Mesh(); pins = Mesh()
    for dx, dz in ((1, 0), (-1, 0), (0, 1)):    # three fins, 90/90/180 degrees apart
        y = 36.4; w, r0, r1 = 5.4, 4.9, 10.9
        for i in range(7):
            k = -w/2 + i*w/6
            fins.beam((dx*r0-dz*k, y, dz*r0+dx*k), (dx*r1-dz*k, y, dz*r1+dx*k), 0.1, 1.2)
        for i in range(8):
            r = r0 + i*(r1-r0)/7; fins.beam((dx*r-dz*w/2, y, dz*r-dx*w/2), (dx*r+dz*w/2, y, dz*r+dx*w/2), 0.1, 1.2)
        fins.beam((dx*4.3, y, dz*4.3), (dx*5.2, y, dz*5.2), 1.3)
    for s in (1, -1): pins.beam((s*4.4, 35.3, 0), (s*6.1, 35.3, 0), 0.6)
    body += fins.usd("GridFins", L + "/Fin") + pins.usd("CatchPins", L + "/Dark")
    body += nozzles(ring(20, 3.85), b+1.0).usd("OuterEngines", L + "/Nozzle")
    inner = nozzles(ring(10, 2.45, math.pi/10), 0).usd("RingEngines", L + "/Nozzle") + nozzles(ring(3, 0.85, math.pi/2), 0).usd("CentreEngines", L + "/Nozzle")
    body += prim("Xform", "Gimbal", 'custom token starship:part = "the 13 landing engines, turned by the display program"\n' + xform((0, b+1.0, 0)) + inner)
    return layer("SuperHeavy", prim("Xform", "SuperHeavy", body), "Super Heavy V3 shape (Booster 23). Origin at the landing centre of mass, +Y to the nose. Shape only: mass and forces are in the scene.")

def ship():
    P = "/Ship"; L = P + "/Looks"; b, top = -21.0, 31.1               # 52.1 m
    body = looks(P, surface("Stainless", (0.78, 0.79, 0.81), 0.35, 0.36), surface("Tiles", (0.035, 0.035, 0.04), 0, 0.75), surface("Nozzle", (0.2, 0.18, 0.17), 0.8, 0.4), surface("Dark", (0.1, 0.1, 0.11), 0.4, 0.55))
    base = 17.5; n = 16; nose = [(4.5*math.sqrt(max(0.0004, 1-((i/n)**2.2))), base+(top-base)*i/n) for i in range(n+1)]
    hull = Mesh(); hull.lathe([(4.5, b), (4.5, base)] + nose[1:], 48, 0, math.pi)
    tiles = Mesh(); tiles.lathe([(4.53, b), (4.53, base)] + [(r+0.03, y) for r, y in nose[1:]], 48, math.pi, 2*math.pi)
    inside = Mesh(); inside.lathe([(4.45, b), (4.45, b+3), (0.1, b+3)], 32)
    body += hull.usd("LeewardHull", L + "/Stainless") + tiles.usd("HeatShield", L + "/Tiles") + inside.usd("Skirt", L + "/Dark")
    pins = Mesh()
    for s in (1, -1): pins.beam((s*4.0, 20.25, 0), (s*5.8, 20.25, 0), 0.5)
    body += pins.usd("CatchPins", L + "/Dark")
    flaps = (("AftEast", 1, [(0, -19.8), (0, -7.0), (3.4, -12.2), (4.4, -19.4)], 4.45, 0), ("AftWest", -1, [(0, -19.8), (0, -7.0), (3.4, -12.2), (4.4, -19.4)], 4.45, 0),
             ("ForwardEast", 1, [(0, 21.5), (0, 28.2), (1.8, 26.6), (3.2, 22.4)], 3.35, 0.9), ("ForwardWest", -1, [(0, 21.5), (0, 28.2), (1.8, 26.6), (3.2, 22.4)], 3.35, 0.9))
    for name, s, out, r, z in flaps:
        m = Mesh(); k = len(out); y0 = out[0][1]
        pts = [(s*x, y-y0, e) for e in (-0.22, 0.22) for x, y in out]
        m.add(pts, [list(range(k)), list(range(k, 2*k))[::-1]] + [[i, (i+1) % k, (i+1) % k+k, i+k] for i in range(k)])
        body += prim("Xform", name, 'custom token starship:part = "flap: hinge along +Y"\n' + xform((s*r, y0, z)) + m.usd("Flap", L + "/Tiles"))
    vac = Mesh()
    for x, z in ring(3, 2.75, math.pi/2+math.pi/3): vac.lathe([(0.3, b+2.4), (0.7, b+1.6), (1.05, b+0.6), (1.2, b-0.2)], 18, at=(x, z))
    body += vac.usd("VacuumEngines", L + "/Nozzle")
    body += prim("Xform", "Gimbal", 'custom token starship:part = "the three sea-level engines, turned by the display program"\n' + xform((0, b+2.0, 0)) + nozzles(ring(3, 1.05, math.pi/2), 0).usd("CentreEngines", L + "/Nozzle"))
    return layer("Ship", prim("Xform", "Ship", body), "Starship V3 upper stage shape (Ship 43). Origin at the landing centre of mass, +Y to the nose, heat shield on -Z. Shape only: mass and forces are in the scene.")

# ---------------------------------------------------------------- scenes
def program(name, asset, parameters=None, inputs=None, outputs=(), wires=None):
    b = 'uniform token info:implementationSource = "sourceAsset"\nuniform asset info:sourceAsset = @%s@\n' % asset
    for k, v in (parameters or {}).items(): b += f"custom double parameters:{k} = {num(v)}\n"
    for k, v in (inputs or {}).items(): b += f"double inputs:{k} = {num(v)}\n"
    for k, v in (wires or {}).items(): b += f"double inputs:{k}.connect = <{v}>\n"
    for k in outputs: b += f"double outputs:{k}\n"
    return prim("Scope", name, b, ["LunCoProgramAPI"])

RENDER = ["color_b", "color_g", "color_r", "envelope_center_y_m", "envelope_length_m", "envelope_radius_m", "intensity", "radius", "render_throttle", "visual_length_fraction", "luminous_efficacy_out_lm_w", "flow_phase_sin", "flow_phase_cos"] \
    + [f"profile_{k}_{i}" for k in ("radius_m", "temperature_k", "emission_w_m3") for i in range(5)]
FLAME = {"throttle": "render_throttle", "plume_length_fraction": "visual_length_fraction", "fuel_color_r": "color_r", "fuel_color_g": "color_g", "fuel_color_b": "color_b",
    "scale_x": "envelope_radius_m", "scale_z": "envelope_radius_m", "scale_y": "envelope_length_m", "translation_y": "envelope_center_y_m", "bound_radius_m": "envelope_radius_m",
    "profile_length_m": "envelope_length_m", "luminous_efficacy_lm_w": "luminous_efficacy_out_lm_w", "flow_phase_sin": "flow_phase_sin", "flow_phase_cos": "flow_phase_cos"}
for _i in range(5):
    FLAME[f"radius_m_{_i}"] = f"profile_radius_m_{_i}"; FLAME[f"temperature_k_{_i}"] = f"profile_temperature_k_{_i}"; FLAME[f"emission_w_m3_{_i}"] = f"profile_emission_w_m3_{_i}"

def photometry(world, k):
    b = 'uniform token info:implementationSource = "sourceAsset"\nuniform asset info:sourceAsset = @../models/SeaLevelPlume.mo@\n'
    b += "".join(f"double inputs:{n}.connect = <{world}/Vehicle/EngineGroups.outputs:{o}_{k}>\n" for n, o in (("thrust_n", "thrust"), ("flow_kgs", "flow")))
    for n in RENDER: b += f"float outputs:{n} = 0.0\n"
    return prim("Scope", f"Plume{k}", b, ["LunCoProgramAPI"])

def flame(world, name, k, x, y, z, light):
    src = f"{world}/Vehicle/Plume{k}"
    fl = "".join(f"float inputs:{a}.connect = <{src}.outputs:{b}>\n" for a, b in FLAME.items())
    lt = "".join(f"float inputs:light_{a}.connect = <{src}.outputs:{b}>\n" for a, b in (("intensity", "intensity"), ("radius", "radius"), ("color_r", "color_r"), ("color_g", "color_g"), ("color_b", "color_b"))) + "float lunco:light:range = 220.0\n"
    ex = prim("", "Flame", fl, over=True) + (prim("", "PlumeLight", lt, over=True) if light else prim("", "PlumeLight", "active = false", over=True).replace('over "PlumeLight"\n{\n    active = false\n}', 'over "PlumeLight" (\n    active = false\n)\n{\n}'))
    ex += prim('', 'Looks', prim('', 'Flame_Mat', prim('', 'Surface', 'float inputs:steps = 40.0\n', over=True), over=True), over=True)
    hide = 'over "Bell" (\n    active = false\n)\n{\n}\n'
    return prim("Xform", name, xform((x, y, z)) + prim("", "Exhaust", ex, over=True) + hide, refs="@lunco://components/propulsion/rocket_engine_visual.usda@</Engine>")

STATE = ["position_x", "position_y", "position_z", "velocity_x", "velocity_y", "velocity_z", "quat_w", "quat_x", "quat_y", "quat_z"]
AXES = "xyz"
ENGINE_OUT = ["force_x_n", "force_y_n", "force_z_n", "torque_x_nm", "torque_y_nm", "torque_z_nm", "thrust_n", "thrust_per_engine_n", "engines_lit", "flow_kgs", "mass_kg", "inertia_long_kgm2", "inertia_roll_kgm2", "propellant_kg", "burnt_kg", "gimbal_deg", "throttle_out", "gimbal_x_rad", "gimbal_z_rad"]
AERO_OUT = ["force_x_n", "force_y_n", "force_z_n", "torque_x_nm", "torque_y_nm", "torque_z_nm", "airspeed_mps", "mach", "dynamic_pressure_pa", "density_kgm3", "drag_n", "surface_authority_nm", "angle_of_attack_deg"]
ARMS_OUT = ["force_x_n", "force_y_n", "force_z_n", "torque_x_nm", "torque_y_nm", "torque_z_nm", "arm_angle_rad", "arm_angle_deg", "load_east_n", "load_west_n", "load_n", "sag_m", "caught", "missed", "clearance_m", "tower_clearance_m", "pin_miss_m"]
GUIDE_OUT = ["engines_cmd", "throttle_cmd", "gimbal_x_cmd", "gimbal_z_cmd", "roll_cmd", "surface_x_cmd", "surface_z_cmd", "surface_roll_cmd", "close_cmd", "phase_out", "height_to_catch_m", "speed_reference_mps", "miss_m", "tilt_deg", "burn_time_s", "burn_start_height_m", "burn_start_speed_mps", "catch_speed_mps", "catch_time_s"]
SUM_OUT = [f"{k}_{a}" for k in ("force", "torque") for a in AXES] + ["load_factor"]

def vehicle(world, c):
    V = world + "/Vehicle"
    body = f"float physics:mass = {num(c['mass'])}\nfloat3 physics:diagonalInertia = {vec((c['mass']*c['ky']**2, c['mass']*c['kr']**2, c['mass']*c['ky']**2))}\npoint3f physics:centerOfMass = (0, 0, 0)\n"
    body += f"vector3f physics:velocity = {vec(c['velocity'])}\n" + xform(c["position"], c.get("rotation", (0, 0, 0)))
    for n in STATE + ["angvel_x", "angvel_y", "angvel_z"]: body += f"custom double outputs:{n} = {'1.0' if n == 'quat_w' else '0.0'}\n"
    for k in ("force", "torque"):
        for a in AXES: body += f"custom double inputs:{k}_{a}.connect = <{V}/Loads.outputs:{k}_{a}>\n"
    body += f"custom double inputs:mass.connect = <{V}/Engines.outputs:mass_kg>\n"
    for a, n in (("xx", "long"), ("yy", "roll"), ("zz", "long")): body += f"custom double inputs:inertia_{a}.connect = <{V}/Engines.outputs:inertia_{n}_kgm2>\n"
    body += prim("Xform", "Shape", "", refs=c["shape"])
    body += prim("Capsule", "Contact", f'uniform token axis = "Y"\ndouble radius = 4.5\ndouble height = {num(c["length"]-9)}\ntoken visibility = "invisible"\nbool physics:collisionEnabled = true\nfloat physics:density = 0.001\n' + xform((0, c["centre"], 0)), ["PhysicsCollisionAPI", "PhysicsMassAPI"])
    pose = {n: f"{V}.outputs:{n}" for n in STATE}; quat = {n: pose[n] for n in STATE[6:]}; vel = {n: pose[n] for n in STATE[3:6]}
    rate = {f"rate_{a}": f"{V}.outputs:angvel_{a}" for a in AXES}
    g, e, ae, ar = (f"{V}/{n}.outputs:" for n in ("Guidance", "Engines", "Aero", "Arms"))
    body += program("Guidance", "../models/CatchGuidance.mo", c["guidance"], {"failed_engines": c["failed"]}, GUIDE_OUT, {**pose, **rate, "mass_kg": e+"mass_kg", "inertia_long_kgm2": e+"inertia_long_kgm2", "thrust_n": e+"thrust_n", "engines_lit": e+"engines_lit",
        "air_force_x_n": ae+"force_x_n", "air_force_y_n": ae+"force_y_n", "air_force_z_n": ae+"force_z_n", "rail_load_n": ar+"load_n", "surface_authority_nm": ae+"surface_authority_nm"})
    body += program("Engines", "../models/LandingEngines.mo", c["engines"], {"failed_engines": c["failed"]}, ENGINE_OUT, {k: g+k for k in ("engines_cmd", "throttle_cmd", "gimbal_x_cmd", "gimbal_z_cmd", "roll_cmd")})
    body += program("Aero", "../models/StageAero.mo", c["aero"], {"wind_x": c.get("wind_x", 0), "wind_z": c.get("wind_z", 0)}, AERO_OUT, {**quat, **vel, **rate, "height_m": pose["position_y"], "pitch_x_cmd": g+"surface_x_cmd", "pitch_z_cmd": g+"surface_z_cmd", "roll_cmd": g+"surface_roll_cmd"})
    body += program("Arms", "../models/CatchArms.mo", c["arms"], None, ARMS_OUT, {**pose, **rate, "close_cmd": g+"close_cmd"})
    w = {**quat, "mass_kg": e+"mass_kg"}
    for a in AXES:
        w |= {f"engine_f{a}": e+f"force_{a}_n", f"engine_t{a}": e+f"torque_{a}_nm", f"aero_f{a}": ae+f"force_{a}_n", f"aero_t{a}": ae+f"torque_{a}_nm", f"rail_f{a}": ar+f"force_{a}_n", f"rail_t{a}": ar+f"torque_{a}_nm"}
    body += program("Loads", "../models/LoadSum.mo", None, None, SUM_OUT, w)
    body += program("EngineGroups", "../models/EngineGroups.mo", c["groups"], {"failed_engines": c["failed"]}, [f"{k}_{i}" for i in range(1, 6) for k in ("thrust", "flow")], {"engines_lit": e+"engines_lit", "thrust_per_engine_n": e+"thrust_per_engine_n"})
    used = sorted({k for k, *_ in c["flames"]})
    for k in used: body += photometry(world, k)
    body += prim("Xform", "Exhausts", xform((0, c["gimbal_y"], 0)) + "".join(flame(world, f"Flame{i+1}", k, x, -2.0, z, i == 0) for i, (k, x, z) in enumerate(c["flames"])))
    body += camera("Onboard", c["onboard"][0], c["onboard"][1], 14)
    return prim("Xform", "Vehicle", body, ["PhysicsRigidBodyAPI", "PhysicsMassAPI"])

def camera(name, at, rot=None, focal=24.0, look=None):
    b = f"float focalLength = {num(focal)}\nfloat2 clippingRange = (0.5, 200000)\nfloat exposure:fStop = 11\nfloat exposure:iso = 100\nfloat exposure:responsivity = 1\nfloat exposure:time = 0.004\n"
    if look: b += f"double3 lunco:cameraLookAt = {vec(look)}\n"
    return prim("Camera", name, b + xform(at, rot), ["LunCoCameraAPI"])

def scene(name, c, doc):
    W = "/" + name
    b = prim("PhysicsScene", "Physics", f"vector3f physics:gravityDirection = (0, -1, 0)\nfloat physics:gravityMagnitude = {G0}\n")
    b += prim("DistantLight", "Sun", f"double3 xformOp:rotateXYZ = {vec(c['sun'])}\ncolor3f inputs:color = (1, 0.93, 0.84)\nfloat inputs:shadow:distance = 1500\nfloat lunco:shadow:firstCascadeFarBound = 120\n", refs="@lunco://lighting/sun.usda@</Sun>")
    b += prim("DomeLight", "Sky", "float inputs:intensity = 15000\ncolor3f inputs:color = (0.62, 0.74, 1)\n")
    b += sky(W)
    b += prim("Xform", "Starbase", "", refs="@../components/starbase_pad2.usda@</Starbase>")
    b += vehicle(W, c) + glow(W, "Glow", *c["glow"])
    b += prim("Scope", "Display", 'uniform token info:implementationSource = "sourceAsset"\nuniform asset info:sourceAsset = @../scripts/display.rhai@\nuniform bool lunco:program:realtimeSafe = false\n', ["LunCoProgramAPI"])
    b += camera("Track", (215, 14, 175), None, 22, (0, 220, 0)) + camera("Catch", (95, 128, 95), None, 26, (0, 104, -4)) + camera("Beach", (900, 6, 330), None, 40, (0, 160, 0)) + camera("Above", (45, 210, 60), None, 24, (0, 112, -6))
    b += prim("Camera", "Avatar", "uniform bool lunco:avatar = true\ndouble3 lunco:cameraLookAt = (0, 90, 0)\nfloat focalLength = 24\n" + xform((260, 60, 260)), ["LunCoCameraAPI", "LunCoAvatarAPI"], refs="@lunco://components/cameras/lunar_surface_camera.usda@</LunarSurfaceCamera>")
    head = 'int lunco:anchor:body = 399\ndouble lunco:anchor:lat = 25.996766\ndouble lunco:anchor:lon = -97.158042\ndouble lunco:anchor:height = 2.5\n'
    return layer(name, prim("Xform", name, b), doc)

BOOSTER = dict(mass=375000, ky=21, kr=4, position=(25, 4000, 110), velocity=(-2, -390, -5), sun=(-25, -44, 0), shape="@../components/super_heavy.usda@</SuperHeavy>", length=72.3, centre=10.15, failed=1,
    guidance={}, engines={}, aero={}, arms={}, groups=dict(n1=2, n2=1, n3=2, n4=1, n5=7), gimbal_y=-25.0, onboard=((7.5, 33, 7.5), (-78, 40, 0)))
_c = ring(3, 0.85, math.pi/2); _r = ring(10, 2.45, math.pi/10)
BOOSTER["glow"] = (1.9, 55)
BOOSTER["flames"] = [(1, *_c[1]), (1, *_c[2]), (2, *_c[0]), (3, *_r[0]), (3, *_r[5]), (4, *_r[2])] + [(5, *_r[i]) for i in (1, 3, 4, 6, 7, 8, 9)]
_s = ring(3, 1.05, math.pi/2)
# USD body velocities are in the body's own axes: world (0, -90, 15), belly down.
SHIP = dict(mass=156000, ky=14.5, kr=4, position=(6, 1700, -90), velocity=(0, -15, -90), rotation=(-90, 0, 0), sun=(-37, -23, 0), shape="@../components/ship.usda@</Ship>", length=52.1, centre=5.05, failed=0,
    guidance=dict(belly_first=1, pin_height_m=20, engine_arm_m=20, engines_a=3, engines_b=2, engines_c=1, decel_a=14, decel_b=9, decel_c=4, speed_b=55, speed_c=12, ignition_height_m=560,
        lateral_frequency=0.5, lateral_decel=3, percussion_m=10.5, belly_drift_mps=15, max_tilt_rad=0.6, attitude_frequency=2.5, close_height_m=45),
    engines=dict(dry_mass_kg=126000, initial_propellant_kg=30000, engine_arm_m=20, gyration_long_m=14.5, gyration_roll_m=4, roll_arm_m=1.0),
    aero=dict(length_m=52.1, surface_area_m2=90, axial_scale=0.5, pressure_centre_m=0, control_area_m2=40, control_arm_m=18, control_axial=0),
    arms=dict(base_below_m=21, pin_height_m=20, pin_reach_m=5.3, rail_stiffness=3e6, rail_damping=6e5), groups=dict(n1=1, n2=1, n3=1, n4=1, n5=1),
    glow=(1.0, 40), flames=[(1, *_s[0]), (2, *_s[1]), (3, *_s[2])], gimbal_y=-19.0, onboard=((0, 14, 9), (-80, 0, 0)))

LAUNCH_OUT = ["clock_s", "pace", "released", "height_m", "range_m", "climb_mps", "downrange_mps", "speed_mps", "mach", "dynamic_pressure_pa", "thrust_n", "throttle_out", "engines_lit", "mass_kg", "propellant_kg", "load_factor", "pitch_deg", "phase_out", "predicted_miss_m",
    "largest_q_pa", "largest_q_time_s", "staging_height_m", "staging_climb_mps", "staging_downrange_mps", "staging_range_m", "boostback_end_s", "highest_m", "handover_time_s"]
SHIP_OUT = ["clock_s", "pace", "height_m", "range_m", "climb_mps", "downrange_mps", "speed_mps", "inertial_speed_mps", "mach", "dynamic_pressure_pa", "thrust_n", "throttle_out", "engines_lit", "mass_kg", "propellant_kg", "load_factor", "pitch_deg", "bank_fraction", "heating_w_m2",
    "apogee_now_m", "perigee_now_m", "phase_out", "cutoff_time_s", "entry_time_s", "transonic_time_s", "handover_time_s", "largest_load", "largest_heating_w_m2"]

def sky(W):
    return prim("Xform", "SkyBackdrop", bind(f"{W}/SkyBackdrop/Looks/Daylight") + prim("Scope", "Looks", prim("Material", "Daylight",
        f"token outputs:surface.connect = <{W}/SkyBackdrop/Looks/Daylight/Shader.outputs:surface>\n" + prim("Shader", "Shader", 'uniform token info:implementationSource = "sourceAsset"\nasset info:wesl:sourceAsset = @../shaders/earth_sky.wesl@\nfloat inputs:air = 1.0\ntoken outputs:surface\n'))), ["LunCoProceduralSkyAPI", "MaterialBindingAPI"])

def glow(W, name, radius, length):
    """A plain flame along -Y, parked far away until a script puts it behind the engines. Only for
    windows, where LunCoSim refuses to update the plume shader (Hyperdrive task in docs/MODEL.md)."""
    L = f"{W}/{name}/Looks"; mats, body = "", ""
    for n, color, r, end in (("Core", (16000, 11000, 5500), 0.7, 0.5), ("Edge", (7000, 2300, 450), 1.0, 1.0)):
        mats += prim("Material", n, f"token outputs:surface.connect = <{L}/{n}/Shader.outputs:surface>\n" + prim("Shader", "Shader",
            f'uniform token info:id = "UsdPreviewSurface"\ncolor3f inputs:diffuseColor = (0, 0, 0)\ncolor3f inputs:emissiveColor = {vec(color)}\nfloat inputs:opacity = {1.0 if n == "Core" else 0.45}\ntoken outputs:surface\n'))
        m = Mesh(); m.lathe([(0.9*r*radius, 0), (1.1*r*radius, -0.15*end*length), (0.8*r*radius, -0.55*end*length), (0.02, -end*length)], 24)
        body += m.usd(n, f"{L}/{n}", smooth=True)
    return prim("Xform", name, xform((0, -1.0e9, 0)) + prim("Scope", "Looks", mats) + body)

def plume(source, k, radius, length, full, glow=0.0003):
    """One glowing jet for all engines of a stage, from the flight model's thrust."""
    b = 'uniform token info:implementationSource = "sourceAsset"\nuniform asset info:sourceAsset = @../models/SeaLevelPlume.mo@\n'
    for n, v in (("nozzle_radius_m", radius), ("full_length_m", length), ("full_thrust_n", full), ("radiated_fraction", glow)): b += f"custom double parameters:{n} = {num(v)}\n"
    b += f"double inputs:thrust_n.connect = <{source}.outputs:thrust_n>\ndouble inputs:flow_kgs = 20000.0\n"
    for n in RENDER: b += f"float outputs:{n} = 0.0\n"
    return prim("Scope", f"Plume{k}", b, ["LunCoProgramAPI"])

def far_vehicle(W, name, shape, turn, jet, k, distance, up, height):
    """A stage that its flight model moves: shape, one plume, and cameras that travel with it."""
    body = prim("Xform", "Shape", xform(None, (0, turn, 0)), refs=shape)
    body += prim("Xform", "Exhausts", xform((0, jet[3], 0)) + flame(W, f"Flame{k}", k, 0, 0, 0, True)) + camera("Onboard", (9, 30, 9), (-78, 40, 0), 14)
    return prim("Xform", name, xform((0, height, 0)) + prim("Xform", "Body", xform(None, (0, 0, 0)) + body.replace('"Onboard"', f'"{name}Onboard"')) + camera(f"{name}Track", (0, 0.12*distance + up, distance), (-7, 0, 0), 30).replace("(0.5, 200000)", "(0.5, 100000000)"))

def far_scene(name, flights, sun, epoch, doc):
    """The far flight: a point-mass model places the vehicle over LunCoSim's own Earth."""
    W = "/" + name; V = W + "/Vehicle"
    b = prim("DistantLight", "Sun", f"double3 xformOp:rotateXYZ = {vec(sun)}\ncolor3f inputs:color = (1, 0.95, 0.88)\nfloat inputs:shadow:distance = 1500\nfloat lunco:shadow:firstCascadeFarBound = 120\n", refs="@lunco://lighting/sun.usda@</Sun>")
    b += prim("DomeLight", "Sky", "float inputs:intensity = 15000\ncolor3f inputs:color = (0.62, 0.74, 1)\n") + sky(W)
    b += prim("", "SolarSystem", "", refs="@lunco://celestial/solar_system.usda@</SolarSystem>")
    b += prim("Xform", "Starbase", "", refs="@../components/starbase_pad2.usda@</Starbase>")
    plumes = ""
    for k, (stage, model, outputs, parameters, inputs, wires, *look) in enumerate(flights, 1):
        b += program(stage + "Flight", f"../models/{model}.mo", parameters, inputs, outputs, {n: f"{W}/{v}" for n, v in wires.items()})
        shape, turn, jet, distance, up, height = look
        plumes += plume(f"{W}/{stage}Flight", k, *jet[:3])
        b += glow(W, stage + "Glow", *jet[:2])
        b += far_vehicle(W, stage, shape, turn, jet, k, distance, up, height)
    b += prim("Scope", "Vehicle", plumes)       # where flame() looks for the plumes
    b += prim("Xform", "Above", xform((0, 0, 0)) + camera("Globe", (0, 9.0e6, 0), (-90, 0, 0), 24).replace("(0.5, 200000)", "(1000, 100000000)"))
    # Black space, parked far away until the script brings it in: in a window LunCoSim refuses to
    # change the sky shader's `air` (Hyperdrive task in docs/MODEL.md). Remove it once that works.
    b += prim("Scope", "Looks", prim("Material", "Black", f"token outputs:surface.connect = <{W}/Looks/Black/Shader.outputs:surface>\n" + prim("Shader", "Shader", 'uniform token info:id = "UsdPreviewSurface"\ncolor3f inputs:diffuseColor = (0, 0, 0)\nfloat inputs:roughness = 1.0\nfloat inputs:specular = 0.0\ntoken outputs:surface\n')))
    b += prim("Sphere", "Space", "double radius = 30000000\nbool primvars:doNotCastShadows = true\nuniform bool doubleSided = true\n" + bind(f"{W}/Looks/Black") + xform((0, 1.0e9, 0)), ["MaterialBindingAPI"])
    b += prim("Sphere", "Marker", 'double radius = 90000\ncolor3f[] primvars:displayColor = [(1, 0.35, 0.1)]\n' + xform((0, -6373900, 0)))
    b += prim("Scope", "Display", 'uniform token info:implementationSource = "sourceAsset"\nuniform asset info:sourceAsset = @../scripts/mission.rhai@\nuniform bool lunco:program:realtimeSafe = false\n', ["LunCoProgramAPI"])
    b += camera("Pad", (620, 9, 520), None, 30, (0, 90, 0))
    b += prim("Camera", "Avatar", "uniform bool lunco:avatar = true\ndouble3 lunco:cameraLookAt = (0, 90, 0)\nfloat focalLength = 24\n" + xform((260, 60, 260)), ["LunCoCameraAPI", "LunCoAvatarAPI"], refs="@lunco://components/cameras/lunar_surface_camera.usda@</LunarSurfaceCamera>")
    head = f"int lunco:anchor:body = 399\ndouble lunco:anchor:lat = 25.996766\ndouble lunco:anchor:lon = -97.158042\ndouble lunco:anchor:height = 2.5\ndouble lunco:time:epochJd = {epoch}\n"
    return layer(name, prim("Xform", name, head + b, ["LunCoAnchorAPI", "LunCoEpochAPI"]), doc)

SUPER_HEAVY, STARSHIP = "@../components/super_heavy.usda@</SuperHeavy>", "@../components/ship.usda@</Ship>"
BOOSTER_JET, SHIP_JET = (3.6, 190, 33*2.45e6, -27), (2.4, 60, 6*2.45e6, -22)
RIDE = {"released": "BoosterFlight.outputs:released", "warp": "BoosterFlight.outputs:pace"} | {f"carrier_{a}": f"BoosterFlight.outputs:{b}" for a, b in
    (("clock_s", "clock_s"), ("height_m", "height_m"), ("range_m", "range_m"), ("climb_mps", "climb_mps"), ("ground_mps", "downrange_mps"), ("pitch_deg", "pitch_deg"))}
def booster_flight(): return ("Booster", "LaunchFlight", LAUNCH_OUT, None, {"warp": 0}, {}, SUPER_HEAVY, 0, BOOSTER_JET, 400, 32, 45.5)
def ship_flight(parameters, wires={}, jet=SHIP_JET): return ("Ship", "ShipFlight", SHIP_OUT, parameters, {} if wires else {"warp": 0}, wires, STARSHIP, -90, jet, 130, 0, 112.8)
RIDING = dict(start_phase=0, start_clock_s=-3, start_height_m=112.8, start_climb_mps=0, start_ground_mps=0, start_range_m=0)
# Where the ship is when the booster hangs in the arms, from the launch scene.
CLIMB = dict(start_phase=1, start_clock_s=409, start_height_m=136658, start_climb_mps=119.6, start_ground_mps=4857.2, start_range_m=842754, propellant_start_kg=451191)
ENTRY = dict(start_phase=4, start_clock_s=77740, start_height_m=276000, start_climb_mps=0, start_ground_mps=7304, start_range_m=-18.3e6, payload_kg=0, propellant_start_kg=33000)

def test_scene(root, base, script):
    body = prim("Scope", "Verification", prim("Scope", "Observer", f'uniform token info:implementationSource = "sourceAsset"\nuniform asset info:sourceAsset = @../../scripts/tests/{script}.rhai@\n', ["LunCoProgramAPI"]))
    return body, base

def verify(root, base, script, changes, doc):
    body, _ = test_scene(root, base, script)
    if changes:
        inner = "".join(prim("", n, "".join(f"custom double {k} = {num(v)}\n" if k.startswith("param") else f"double {k} = {num(v)}\n" for k, v in d.items()), over=True) for n, d in changes.items() if n != "body")
        body += prim("", "Vehicle", "".join(changes.get("body", [])) + inner, over=True)
    return layer(root, prim("Xform", root, body, refs=f"@../{base}.usda@"), doc)

LAYERS = {
    "sim/components/starbase_pad2.usda": starbase, "sim/components/super_heavy.usda": booster, "sim/components/ship.usda": ship,
    "sim/scenes/booster_catch.usda": lambda: scene("BoosterCatch", BOOSTER, "Flight 16: Booster 23 returns to the Pad 2 arms with one centre engine out."),
    "sim/scenes/ship_catch.usda": lambda: scene("ShipCatch", SHIP, "Flight 16: Ship 43 flips and lands in the Pad 2 arms."),
    "sim/scenes/launch.usda": lambda: far_scene("Launch", [booster_flight(), ship_flight(RIDING, RIDE)], (-27, -44, 0), 2461396.384028, "Flight 16 from liftoff to the start of the booster's landing."),
    "sim/scenes/orbit.usda": lambda: far_scene("Orbit", [ship_flight(CLIMB)], (-27, -44, 0), 2461396.388762, "Flight 16's ship, still burning when the booster is caught, reaches orbit."),
    "sim/scenes/return.usda": lambda: far_scene("Return", [ship_flight(ENTRY, {}, (0.8, 30, 2.45e6, -22))], (-37, -23, 0), 2461397.283796, "Flight 16's ship from its last orbit to the start of its landing."),
    "sim/scenes/mission_booster_catch.usda": lambda: layer("BoosterCatch", prim("Xform", "BoosterCatch", prim("", "Display", "custom double lunco:param:go_on = 1.0\n", over=True), refs="@booster_catch.usda@"), "The booster's landing as part of the whole mission: the ship's flight to orbit follows."),
    "sim/scenes/tests/verify_launch.usda": lambda: verify("Launch", "launch", "verify_launch", {}, "Liftoff, staging and both stages' flights until the booster lands."),
    "sim/scenes/tests/verify_orbit.usda": lambda: verify("Orbit", "orbit", "verify_orbit", {}, "The ship's climb to orbit."),
    "sim/scenes/tests/verify_return.usda": lambda: verify("Return", "return", "verify_return", {}, "Orbit to the ship's landing."),
    "sim/scenes/tests/verify_booster.usda": lambda: verify("BoosterCatch", "booster_catch", "verify_booster", {}, "Booster catch as flown."),
    "sim/scenes/tests/verify_ship.usda": lambda: verify("ShipCatch", "ship_catch", "verify_ship", {}, "Ship catch as flown."),
    "sim/scenes/tests/verify_booster_nominal.usda": lambda: verify("BoosterCatch", "booster_catch", "verify_booster", {n: {"inputs:failed_engines": 0} for n in ("Guidance", "Engines", "EngineGroups")}, "Booster catch with all 13 engines."),
    "sim/scenes/tests/verify_booster_wind.usda": lambda: verify("BoosterCatch", "booster_catch", "verify_booster", {"Aero": {"inputs:wind_x": 12}}, "Booster catch in a 12 m/s crosswind."),
    "sim/scenes/tests/verify_ship_wind.usda": lambda: verify("ShipCatch", "ship_catch", "verify_ship", {"Aero": {"inputs:wind_x": 10}}, "Ship catch in a 10 m/s crosswind."),
    "sim/scenes/tests/verify_ship_light.usda": lambda: verify("ShipCatch", "ship_catch", "verify_ship", {"Engines": {"parameters:dry_mass_kg": 110000}}, "Ship catch at 110 t dry mass, where three engines at lowest throttle push far more than asked."),
    "sim/scenes/tests/verify_ship_engine_out.usda": lambda: verify("ShipCatch", "ship_catch", "verify_miss", {"Engines": {"inputs:failed_engines": 3}}, "Ship without engines: the twin must report a miss."),
}

# ---------------------------------------------------------------- LunCoSim API
class Sim:
    def __init__(self, port): self.url = f"http://127.0.0.1:{port}/api"
    def cmd(self, command, **params):
        r = urllib.request.Request(self.url + "/commands", json.dumps({"type": "ExecuteCommand", "command": command, "params": params}).encode(), {"Content-Type": "application/json"})
        for _ in range(100):
            try:
                with urllib.request.urlopen(r, timeout=60) as f: return json.load(f)
            except urllib.error.HTTPError as e: why = e.read().decode()
            if "awaiting dependency" not in why and "lease" not in why: break
            time.sleep(0.2)     # LunCoSim is still loading the layer's references
        sys.exit(f"{command}: {why[:1500]}")
    def docs(self): return self.cmd("ListOpenDocuments")["data"]["open_documents"]

if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0]); ap.add_argument("--api", type=int); ap.add_argument("--print", dest="show"); ap.add_argument("--only", default="")
    a = ap.parse_args()
    if a.show: print(LAYERS[next(k for k in LAYERS if a.show in k)]()); sys.exit()
    if not a.api: ap.error("--api PORT or --print NAME")
    sim = Sim(a.api)
    for path, make in LAYERS.items():
        if a.only and not any(k in path for k in a.only.split(",")): continue
        text = make(); target = ROOT / path
        target.parent.mkdir(parents=True, exist_ok=True)
        before = {d["doc_id"] for d in sim.docs()}
        old = target.exists()
        sim.cmd("OpenFile", path=str(target)) if old else sim.cmd("NewDocument", kind="usd")
        doc = None
        for _ in range(100):
            fresh = [d["doc_id"] for d in sim.docs() if d["doc_id"] not in before and d["kind"] == "usd"]
            if fresh: doc = fresh[0]; break
            time.sleep(0.1)
        if doc is None: sys.exit(f"{path}: LunCoSim opened no document")
        if not old:     # relative references resolve only from a saved layer
            sim.cmd("SaveAsDocument", doc_id=doc, path=str(target)); time.sleep(0.4)
        reply = sim.cmd("ApplyUsdOps", doc_id=doc, label=f"Generate {path}", ops=[{"ReplaceSource": {"edit_target": "@root@", "text": text}}])
        saved = sim.cmd("SaveDocument", doc_id=doc)
        print(path, json.dumps(reply)[:260], json.dumps(saved)[:160])
        time.sleep(0.4)
        sim.cmd("CloseDocument", doc_id=doc)
