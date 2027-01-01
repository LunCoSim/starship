#!/usr/bin/env python3
"""Generate the twin's USD layers and save them through LunCoSim's document API.

    tools/build_scenes.py --api 4100          push every layer into a running LunCoSim
    tools/build_scenes.py --print NAME        show one layer's source

Start LunCoSim first: luncosim --no-ui --api 4100. All numbers are in metres,
kilograms and seconds, in the frame of docs/MODEL.md: origin on the ground under
the Pad 2 launch mount, X east, Y up, Z south.
"""
import argparse, json, math, re, sys, time, urllib.error, urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
G0 = 9.80665
RAIL = 118.0                      # rail height
HINGE_X, HINGE_Z = 1.5, -21.0     # arm hinges
ARM_LENGTH, ARM_INNER, ARM_WIDTH = 25.0, 3.1, 3.9
SHIP_PIN = 18.5      # the ship's catch fittings above its landing centre of mass: 39.5 m above its base (m)
TOWER = (-2.45, -30.9)            # Pad 2 tower centre (OSM way 1207227015)

# ---------------------------------------------------------------- USD writing
def num(v):
    return repr(round(float(v), 5))

def vec(v):
    return "(" + ", ".join(num(c) for c in v) + ")"

def indent(text, n=1):
    return "\n".join(("    " * n + l if l else l) for l in text.strip("\n").split("\n"))

def prim(kind, name, body="", api=(), refs=None, over=False, variants=None):
    meta = []
    if api:
        meta.append("prepend apiSchemas = [%s]" % ", ".join(f'"{a}"' for a in api))
    if refs:
        meta.append(f"prepend references = {refs}")
    if variants:
        meta.append("variants = {\n" + "".join(f'    string {k} = "{v}"\n' for k, v in variants.items()) + "}")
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
    cut = False         # True while a ship is drawn cut open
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
    def half(self):
        """What has x > 0: the faces that the plane x = 0 crosses end there."""
        m = Mesh(); new = {}
        def point(key, p):
            if key not in new: new[key] = len(m.p); m.p.append(p)
            return new[key]
        for f in self.f:
            out = []
            for i, j in zip(f, f[1:] + f[:1]):
                a, b = self.p[i], self.p[j]
                if a[0] >= 0: out.append(point(i, a))
                if (a[0] >= 0) != (b[0] >= 0):
                    t = a[0]/(a[0] - b[0]); out.append(point((min(i, j), max(i, j)), tuple(u + (v - u)*t for u, v in zip(a, b))))
            if len(out) > 2: m.f.append(out)
        return m
    def usd(self, name, material, smooth=False, extra="", whole=False):
        """`whole`: a part that stays whole in a ship cut open, such as an engine."""
        if Mesh.cut and not whole:
            self = self.half()
            if not self.p: return ""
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
def shader(L, name, file, terminal="surface", **inputs):
    """A material drawn by one of the twin's own shaders, on `outputs:surface` or `outputs:volume`; a triple is a colour."""
    values = "".join(f"color3f inputs:{k} = {vec(v)}\n" if isinstance(v, tuple) else f"float inputs:{k} = {num(v)}\n" for k, v in inputs.items())
    return prim("Material", name, f"token outputs:{terminal}.connect = <{L}/{name}/Shader.outputs:{terminal}>\n" + prim("Shader", "Shader",
        f'uniform token info:implementationSource = "sourceAsset"\nasset info:wesl:sourceAsset = @../shaders/{file}.wesl@\n{values}token outputs:{terminal}\n'))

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

def plane(name, half, y, material, hole=None, cells=1):
    """A square of ground with north at the top of its picture; `hole` leaves out the inner square.
    With `cells` above 1 each part is that many squares a side and follows the round Earth."""
    if not hole:
        rects = [(-half, -half, half, half)]
    else:
        h = hole
        rects = [(-half, -half, half, -h), (-half, h, half, half), (-half, -h, -h, h), (h, -h, half, h)]
    pts, st, idx = [], [], []
    # A little flatter than the Earth, so that far out it stays clear above LunCoSim's own globe.
    drop = (lambda x, z: y - 0.9*(x*x + z*z)/(2*6373900.0)) if cells > 1 else (lambda x, z: y)
    for X0, Z0, X1, Z1 in rects:
        for i in range(cells):
            for j in range(cells):
                x0, x1 = X0 + (X1-X0)*i/cells, X0 + (X1-X0)*(i+1)/cells; z0, z1 = Z0 + (Z1-Z0)*j/cells, Z0 + (Z1-Z0)*(j+1)/cells
                o = len(pts)
                pts += [(x0, drop(x0, z1), z1), (x1, drop(x1, z1), z1), (x1, drop(x1, z0), z0), (x0, drop(x0, z0), z0)]
                idx += [o, o+1, o+2, o+3]
    for x, _, z in pts: st.append(((x+half)/(2*half), 1-(z+half)/(2*half)))      # north (-z) at t = 1, the picture's top row (USD)
    return prim("Mesh", name, f"point3f[] points = [{', '.join(map(vec, pts))}]\nint[] faceVertexCounts = [{', '.join(['4']*(len(pts)//4))}]\nint[] faceVertexIndices = [{', '.join(map(str, idx))}]\n"
        f"normal3f[] normals = [{', '.join(['(0, 1, 0)']*len(pts))}] (\n    interpolation = \"vertex\"\n)\ntexCoord2f[] primvars:st = [{', '.join(map(vec, st))}] (\n    interpolation = \"vertex\"\n)\n"
        'uniform token subdivisionScheme = "none"\nuniform bool doubleSided = true\n' + bind(material), ["MaterialBindingAPI"])

# ---------------------------------------------------------------- components
def starbase():
    P = "/Starbase"; L = P + "/Looks"
    osm = json.loads((ROOT / "data/osm_starbase.json").read_text())["structures"]
    body = looks(P, picture("GroundPad", "../textures/starbase_pad.jpg"), picture("GroundNear", "../textures/starbase_near.jpg"), picture("GroundFar", "../textures/starbase_far.jpg"), picture("GroundRegion", "../textures/starbase_region.jpg"), picture("GroundWide", "../textures/starbase_wide.jpg"), picture("GroundCountry", "../textures/starbase_country.jpg"),
        surface("Sea", (0.105, 0.26, 0.285), 0, 0.5), surface("Concrete", (0.34, 0.33, 0.3), 0, 0.9), surface("Joint", (0.25, 0.24, 0.22), 0, 0.9), surface("Scorched", (0.2, 0.19, 0.18)),
        surface("Steel", (0.13, 0.137, 0.148), 0.2, 0.7), surface("ArmSteel", (0.06, 0.064, 0.072), 0.3, 0.6), surface("Galvanised", (0.3, 0.31, 0.32), 0.6, 0.5),
        surface("Cladding", (0.36, 0.37, 0.38), 0.4, 0.55), surface("CladdingB", (0.27, 0.28, 0.295), 0.4, 0.6), surface("BlastBlack", (0.03, 0.03, 0.033), 0, 0.9),
        surface("Shield", (0.44, 0.44, 0.45), 0.7, 0.42), surface("Lamp", (0.95, 0.95, 0.92), 0, 0.3), surface("Rail", (0.16, 0.165, 0.175), 0.5, 0.55),
        surface("TankWhite", (0.8, 0.8, 0.78), 0, 0.5), surface("Stainless", (0.78, 0.79, 0.81), 0.35, 0.36))
    body += plane("GroundPad", 300, 0.0, L + "/GroundPad") + plane("GroundNear", 1000, 0.0, L + "/GroundNear", hole=300) + plane("GroundFar", 5000, 0.0, L + "/GroundFar", hole=1000)
    # From high up: the coast for 20 km around, and the country for 250 km, on the round Earth.
    body += plane("GroundRegion", 20000, -0.3, L + "/GroundRegion", hole=5000) + plane("GroundCountry", 80000, 12.0, L + "/GroundCountry", hole=20000, cells=8) + plane("GroundWide", 250000, 30.0, L + "/GroundWide", hole=80000, cells=12)
    body += plane("Horizon", 60000, -0.6, L + "/Sea", hole=19990)
    body += prim("Cube", "GroundContact", 'double size = 1.0\ntoken visibility = "invisible"\nbool physics:collisionEnabled = true\n' + xform((0, -10, 0), None, (4000, 20, 4000)), ["PhysicsCollisionAPI"])
    # The concrete of the launch site, the road to Pad 1 and the steel flame trench under the mount: outlines by eye from aerial photographs.
    pad = Mesh(); pad.box((47, 0.15, -22), (142, 0.3, 176)); pad.box((270, 0.1, -40), (330, 0.2, 14))
    joints = Mesh()
    for i in range(1, 12): joints.box((47 - 71 + 12*i, 0.31, -22), (0.07, 0.02, 176))
    for i in range(1, 14): joints.box((47, 0.31, -22 - 88 + 12.5*i), (142, 0.02, 0.07))
    def wedge(m, a, b, ha, hb, thick):
        """A wall on the ground from a to b (x, z), ha high at a and hb at b."""
        n = math.hypot(b[0]-a[0], b[1]-a[1]); ux, uz = (b[1]-a[1])/n*thick/2, -(b[0]-a[0])/n*thick/2
        m.add([(a[0]-ux, ha, a[1]-uz), (a[0]+ux, ha, a[1]+uz), (a[0]+ux, 0, a[1]+uz), (a[0]-ux, 0, a[1]-uz),
               (b[0]-ux, hb, b[1]-uz), (b[0]+ux, hb, b[1]+uz), (b[0]+ux, 0, b[1]+uz), (b[0]-ux, 0, b[1]-uz)], [[3,2,1,0],[4,5,6,7],[0,1,5,4],[1,2,6,5],[2,3,7,6],[3,0,4,7]])
    # The mount of Pad 2: a block of concrete, closed to the north, east and west. The flame leaves to the south down a
    # dark ramp between concrete walls that slope down with it. Black blast walls along the west side of the pad, with a
    # gap for the road. Shapes and places by eye from a picture of the pad with the ship on the arms (docs/MODEL.md).
    trench = Mesh(); trench.box((0, 0.33, 36), (18, 0.06, 46)); trench.beam((0, 10, -9), (0, 0.6, 16), 19.6, 0.8)
    black = Mesh(); wings = Mesh()
    for x in (-10.4, 10.4): wedge(wings, (x, 13), (x, 60), 11.0, 1.2, 2.2)
    wedge(black, (-21, -42), (-21, -76), 1.5, 8.5, 1.2); wedge(black, (-21, -92), (-21, -240), 8.5, 3.0, 1.2)
    body += pad.usd("Apron", L + "/Concrete") + joints.usd("ApronJoints", L + "/Joint") + trench.usd("FlameTrench", L + "/Scorched") + black.usd("BlastWalls", L + "/BlastBlack")
    mount = Mesh(); deck = Mesh()
    for i in range(12):      # deck ring around the 10.8 m opening mapped in OSM
        a, b = 2*math.pi*i/12, 2*math.pi*(i+1)/12
        deck.beam((7.4*math.cos(a), 17.0, 7.4*math.sin(a)), (7.4*math.cos(b), 17.0, 7.4*math.sin(b)), 2.6, 3.6)
    for x in (-11.5, 11.5): mount.box((x, 7.6, 0), (3, 15.2, 26)); mount.box((x*0.9, 15.6, 0), (5.4, 2.8, 26))
    mount.box((0, 7.6, -11.5), (20, 15.2, 3)); mount.box((0, 15.6, -10.3), (15.2, 2.8, 5.4)); mount.box((0, 15.6, 10.3), (15.2, 2.8, 5.4))
    for z in (-7, 3): mount.beam((19.5, 0, z), (13.2, 12.5, z), 2.4); mount.beam((-19.5, 0, z), (-13.2, 12.5, z), 2.4)
    body += mount.usd("LaunchMount", L + "/Concrete") + wings.usd("TrenchWalls", L + "/Concrete") + deck.usd("MountDeck", L + "/Shield")
    body += prim("Cylinder", "Deflector", 'uniform token axis = "Y"\ndouble radius = 7.0\ndouble height = 0.5\n' + xform((0, 0.45, 0)) + bind(L + "/Scorched"), ["MaterialBindingAPI"])
    # The Pad 2 tower: 144.5 m lattice, 11.5 m square, its open side to the mount.
    tx, tz = TOWER; h = 5.75
    # Eight sections of 17.25 m: square columns, both diagonals on every face, a deck in each section. The face to the
    # mount carries the rails that the carriage of the arms runs on. On top the frame of the hoist with its sheaves
    # over the mount, and a lightning rod. Sections, decks, hoist and rod by eye from photographs.
    t = Mesh(); detail = Mesh(); decks = Mesh(); pipes = Mesh(); corners = [(tx-h, tz-h), (tx+h, tz-h), (tx+h, tz+h), (tx-h, tz+h)]; sec = 138/8
    for x, z in corners: t.beam((x, 0, z), (x, 140, z), 2.0)
    for j in range(9):
        y = j*sec
        for i in range(4):
            p, q = corners[i], corners[(i+1) % 4]
            t.beam((p[0], y, p[1]), (q[0], y, q[1]), 1.0, 1.2)
            if j < 8:
                t.beam((p[0], y, p[1]), (q[0], y+sec, q[1]), 0.62); t.beam((q[0], y, q[1]), (p[0], y+sec, p[1]), 0.62)
                t.beam((p[0], y+sec/2, p[1]), (q[0], y+sec/2, q[1]), 0.4)
        if 0 < j < 9: decks.box((tx, y+0.5, tz), (2*h-1.2, 0.15, 2*h-1.2))
    # Lift and stairs inside, cable trays up one column, and the two rails on the face to the mount.
    detail.box((tx-2.2, 69, tz-2.6), (3.2, 138, 3.2)); detail.box((tx+h+0.2, 69, tz-h+1.6), (0.5, 136, 1.4))
    for j in range(46):
        y = 1.5 + 3*j; x = tx + 1.2 + (1.6 if j % 2 else -0.2)
        decks.beam((x-1.6 if j % 2 else x, y, tz+1.8), (x if j % 2 else x+1.8, y+3, tz+1.8), 1.0, 0.12)
    # Pale sheets close the lowest 57.5 m and the top 16 m on all four sides, in two tones as sheets of different age
    # have; three insulated pipes run up the west side. A plinth of concrete at the foot. By eye from the picture of the pad.
    clad = Mesh(); clad_b = Mesh(); plinth = Mesh(); plinth.box((tx, 3.0, tz), (2*h+5, 6.0, 2*h+5)); wide = (2*h + 2.2)/4
    for face in range(4):
        for col in range(4):
            for row in range(13):
                m = clad_b if (face*7 + col*3 + row*5 + (row*col) % 3) % 4 == 0 else clad; k = -1.5*wide + col*wide
                y = 6.0 + 5.15*(row + 0.5) if row < 10 else 124.2 + 5.27*(row - 9.5)
                if face < 2: m.box((tx + (h+1.1)*(1 if face else -1), y, tz + k), (0.2, 5.05, wide-0.08))
                else: m.box((tx + k, y, tz + (h+1.1)*(1 if face == 3 else -1)), (wide-0.08, 5.05, 0.2))
    for k in range(3): pipes.beam((tx-h-0.75, 1, tz-2.4+1.1*k), (tx-h-0.75, 123, tz-2.4+1.1*k), 0.38)
    rails = Mesh()
    for x in (tx-h, tx+h): rails.box((x, 72, tz+h+1.5), (0.9, 132, 0.5))
    # The top: a deck, the hoist frame that reaches out over the arms, two sheave housings, the winch house and the rod.
    t.box((tx, 140.6, tz), (2*h+2.6, 1.2, 2*h+2.6))
    for x in (tx-3.2, tx+3.2):
        t.beam((x, 146.2, tz-h), (x, 146.2, tz+h+7.5), 1.1, 1.5); t.beam((x, 141, tz-h+0.6), (x, 146, tz-h+0.6), 0.9); t.beam((x, 141, tz+h-0.6), (x, 146, tz+h-0.6), 0.9)
        t.beam((x, 141.2, tz+h-0.6), (x, 145.6, tz+h+7.0), 0.6); t.beam((x, 141.2, tz-h+0.6), (x, 145.6, tz+h-0.6), 0.5)
        detail.box((x, 146.3, tz+h+6.2), (1.5, 2.6, 2.8))
    t.beam((tx-3.2, 146.2, tz+h+7.2), (tx+3.2, 146.2, tz+h+7.2), 1.0); t.beam((tx-3.2, 146.2, tz-h+0.6), (tx+3.2, 146.2, tz-h+0.6), 1.0)
    crown = Mesh(); crown.box((tx, 144.3, tz - 0.4), (2*h - 1.0, 6.2, 2*h - 2.2))       # the pale house on top
    for x, z in corners: decks.beam((x, 141.2, z), (x, 142.4, z), 0.2)
    for i in range(4):
        p, q = corners[i], corners[(i+1) % 4]; decks.beam((p[0]*1.0 + (p[0]-tx)*0.2, 142.4, p[1] + (p[1]-tz)*0.2), (q[0] + (q[0]-tx)*0.2, 142.4, q[1] + (q[1]-tz)*0.2), 0.12)
    t.beam((tx, 146.8, tz-h+0.6), (tx, 158, tz-h+0.6), 0.34); t.beam((tx, 158, tz-h+0.6), (tx, 163, tz-h+0.6), 0.14)
    # The hoist's ropes from the sheaves down to the carriage.
    for x in (tx-3.2, tx+3.2): detail.beam((x, RAIL, tz+h+6.2), (x, 145.2, tz+h+6.2), 0.16)
    # Machinery houses at the foot.
    t.box((tx-10, 3.5, tz-1), (7, 7, 12)); detail.box((tx+10.5, 2.2, tz-3), (6, 4.4, 8))
    # The arm that fuels the ship: a lattice from the tower towards the mount, with the plate of the connection at its end. Placed by eye.
    # In the picture it is just under the ship that hangs in the arms: 74.5 m here, ending 6 m short of the stack's axis.
    QD = 74.5; q0 = (tx*0.9, QD, tz + h); q1 = (tx*0.3, QD, -7.4); run = [q1[i]-q0[i] for i in range(3)]; qd = detail
    for dy in (-1.6, 1.6):
        for dx in (-2.0, 2.0): qd.beam((q0[0]+dx, q0[1]+dy, q0[2]), (q1[0]+dx, q1[1]+dy*0.6, q1[2]), 0.4)
    for j in range(7):
        f0, f1 = j/7, (j+1)/7; mid = lambda f, dx, dy: (q0[0]+run[0]*f+dx, QD+dy*(1-0.4*f), q0[2]+run[2]*f)
        for dx in (-2.0, 2.0): qd.beam(mid(f0, dx, -1.6 if j % 2 else 1.6), mid(f1, dx, 1.6 if j % 2 else -1.6), 0.22)
        qd.beam(mid(f1, -2.0, 1.6), mid(f1, 2.0, 1.6), 0.22); qd.beam(mid(f1, -2.0, -1.6), mid(f1, 2.0, -1.6), 0.22)
    qd.box((q1[0], QD, q1[2]+0.6), (5.2, 3.0, 1.4)); decks.beam((q0[0], QD+1.75, q0[2]), (q1[0], QD+1.1, q1[2]+1.2), 4.6, 0.14)
    body += detail.usd("TowerDetail", L + "/ArmSteel") + rails.usd("TowerRails", L + "/Rail") + decks.usd("TowerDecks", L + "/Galvanised") + pipes.usd("TowerPipes", L + "/Stainless")
    body += clad.usd("TowerCladding", L + "/Cladding") + clad_b.usd("TowerCladdingB", L + "/CladdingB") + crown.usd("TowerCrown", L + "/Cladding") + plinth.usd("TowerPlinth", L + "/Concrete")
    body += t.usd("Tower", L + "/Steel")
    masts = Mesh(); lamps = Mesh()
    for x, z in ((-52, 58), (52, 58), (62, -20), (-62, -62)):
        masts.beam((x, 0, z), (x, 38, z), 0.55); masts.beam((x-3.2, 38, z), (x+3.2, 38, z), 0.4)
        for i in range(4): lamps.box((x - 2.4 + 1.6*i, 37.2, z), (1.2, 1.0, 0.5))
    body += masts.usd("LampMasts", L + "/ArmSteel") + lamps.usd("Lamps", L + "/Lamp")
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
            # The arm is an open truss, seen through from below (reference 39): braces cross its top and bottom.
            if j < 6:
                zn = z + 23/6; u, v = (x0, x1) if j % 2 == 0 else (x1, x0)
                a.beam((u, -0.7, z), (v, -0.7, zn), 0.3); a.beam((u, -4.6+1.6*j/6, z), (v, -4.6+1.6*(j+1)/6, zn), 0.3)
        a.beam((0, -0.9, 0.3), (x1, -0.9, 2.3), 1.0); a.beam((0, -4.4, 0.3), (x1, -4.4, 2.3), 1.0); a.beam((0, -5.4, 0), (0, 0.2, 0), 2.2)
        a.box(((x0+x1)/2, -2.8, 2.4), (abs(x1-x0)+0.9, 4.6, 2.2)); a.box(((x0+x1)/2, -1.9, ARM_LENGTH-0.4), (abs(x1-x0)+0.7, 2.6, 0.8))
        rail = Mesh(); rail.box((side*(ARM_INNER+1.9), -0.16, 14.9), (1.2, 0.4, 19.4)); rail.box((side*(ARM_INNER+0.06), -1.4, 14.9), (0.24, 1.5, 19.4))
        body += prim("Xform", name, 'custom token starship:part = "catch arm: +Z runs to the tip, the origin is on the hinge at rail height"\n' + xform((side*HINGE_X, RAIL, HINGE_Z), (0, side*30, 0))
                     .replace("double3 xformOp:rotateXYZ", "double3 xformOp:rotateXYZ") + a.usd("Truss", L + "/ArmSteel") + rail.usd("CatchRail", L + "/Rail"))
    tanks = Mesh(); upright = Mesh(); hopper = Mesh(); other = Mesh(); cradle = Mesh(); walk = Mesh(); banks = {}
    for s in osm:
        a = math.radians(s["heading_deg"]); u = (math.cos(a), -math.sin(a))
        if s["kind"] == "Starhopper": hopper.lathe([(0.1, 17.9), (4.5, 16), (4.5, 5), (4.5, 4.5)], 24, at=(s["x"], s["z"]))
        elif "Tower" in s["kind"]: truss(other, [(s["x"]-6+q[0], s["z"]+q[1]) for q in ((-6, -6), (6, -6), (6, 6), (-6, 6))], 0, 143, 11.5, 1.6, 0.8)
        elif s["length"] < 1.6*s["width"]:
            hh = float(s["height"] or (24 if 70 < s["x"] < 110 and s["width"] < 3 else 9 if s["x"] < 40 else 6)); r = s["width"]/2; upright.lathe([(0.05, hh+0.36*r), (0.5*r, hh+0.3*r), (0.85*r, hh+0.15*r), (r, hh), (r, 0)], 28, at=(s["x"], s["z"]))
        else:
            r = s["width"]/2; k = s["length"]/2
            for i in range(20):
                f0, f1 = 2*math.pi*i/20, 2*math.pi*(i+1)/20
                q = lambda f, e: (s["x"]+e*k*u[0]-r*math.cos(f)*u[1], 1+r+r*math.sin(f), s["z"]+e*k*u[1]+r*math.cos(f)*u[0])
                tanks.add([q(f0, -1), q(f0, 1), q(f1, 1), q(f1, -1)], [[0, 1, 2, 3]])
            # Rounded ends, three saddles under each tank, and the bank it belongs to (tanks of one length, side by side).
            for e in (-1, 1):
                for j in range(4):
                    c0, c1 = math.cos(j*math.pi/8), math.cos((j+1)*math.pi/8); d0, d1 = math.sin(j*math.pi/8)*r*0.6, math.sin((j+1)*math.pi/8)*r*0.6
                    for i in range(20):
                        f0, f1 = 2*math.pi*i/20, 2*math.pi*(i+1)/20
                        g = lambda f, c, d: (s["x"]+e*(k+d)*u[0]-r*c*math.cos(f)*u[1], 1+r+r*c*math.sin(f), s["z"]+e*(k+d)*u[1]+r*c*math.cos(f)*u[0])
                        tanks.add([g(f0, c0, d0), g(f0, c1, d1), g(f1, c1, d1), g(f1, c0, d0)], [[0, 1, 2, 3]])
            for e in (-0.7, 0.0, 0.7):
                cx, cz = s["x"]+e*k*u[0], s["z"]+e*k*u[1]
                cradle.beam((cx + 0.55*r*u[1]*-1, 0.3, cz + 0.55*r*u[0]), (cx + 0.55*r*u[1]*-1, 1.0 + 0.45*r, cz + 0.55*r*u[0]), 0.7)
                cradle.beam((cx - 0.55*r*u[1]*-1, 0.3, cz - 0.55*r*u[0]), (cx - 0.55*r*u[1]*-1, 1.0 + 0.45*r, cz - 0.55*r*u[0]), 0.7)
                cradle.beam((cx + r*u[1]*-1, 0.75, cz + r*u[0]), (cx - r*u[1]*-1, 0.75, cz - r*u[0]), 0.9, 0.7)
            banks.setdefault((round(s["length"]/3), round(s["x"]/130)), []).append(s)
    # Over each bank a walkway with rails, a pipe header along one end and a slab under all of it: by eye from photographs.
    for members in banks.values():
        if len(members) < 3: continue
        a = math.radians(members[0]["heading_deg"]); u = (math.cos(a), -math.sin(a)); k = members[0]["length"]/2; r = members[0]["width"]/2
        members.sort(key=lambda m: m["x"]); first, last = members[0], members[-1]; top = 1 + 2*r
        for e in (-0.55, 0.55):
            p0 = (first["x"]+e*k*u[0], top+0.9, first["z"]+e*k*u[1]); p1 = (last["x"]+e*k*u[0], top+0.9, last["z"]+e*k*u[1])
            walk.beam(p0, p1, 1.4, 0.12)
            for dy in (0.6, 1.1): walk.beam((p0[0], p0[1]+dy, p0[2]), (p1[0], p1[1]+dy, p1[2]), 0.06)
            for m in members: walk.beam((m["x"]+e*k*u[0], top, m["z"]+e*k*u[1]), (m["x"]+e*k*u[0], top+2.0, m["z"]+e*k*u[1]), 0.12)
        e = 1.08
        walk.beam((first["x"]+e*k*u[0], 1.6, first["z"]+e*k*u[1]), (last["x"]+e*k*u[0], 1.6, last["z"]+e*k*u[1]), 0.7)
        walk.beam((first["x"]+e*k*u[0], 2.6, first["z"]+e*k*u[1]), (last["x"]+e*k*u[0], 2.6, last["z"]+e*k*u[1]), 0.45)
        for m in members: walk.beam((m["x"]+e*k*u[0], 1.6, m["z"]+e*k*u[1]), (m["x"]+0.98*k*u[0], 1+r, m["z"]+0.98*k*u[1]), 0.3)
        mx, mz = (first["x"]+last["x"])/2, (first["z"]+last["z"])/2; across = math.hypot(last["x"]-first["x"], last["z"]-first["z"]) + 2*r + 8
        slab = Mesh(); slab.beam((mx - (k+6)*u[0], 0.2, mz - (k+6)*u[1]), (mx + (k+6)*u[0], 0.2, mz + (k+6)*u[1]), across, 0.4); cradle.p += [q for q in slab.p]; cradle.f += [[i + len(cradle.p) - len(slab.p) for i in f] for f in slab.f]
    # Black pipe racks between the tower and the tanks, and a long dark shed north of them: by eye from the picture of the pad.
    racks = Mesh()
    for i in range(5):
        for j in range(3):
            x, z = 30 + 5.5*i, -52 + 5.5*j; racks.beam((x, 0, z), (x, 7.6, z), 0.4)
            if i < 4:
                for y in (4.0, 7.4): racks.beam((x, y, z), (x + 5.5, y, z), 0.3)
            if j < 2:
                for y in (4.0, 7.4): racks.beam((x, y, z), (x, y, z + 5.5), 0.3)
    for k in range(4): racks.beam((30, 4.5 + 0.9*(k % 2), -51 + 3.2*k), (52, 4.5 + 0.9*(k % 2), -51 + 3.2*k), 0.5)
    racks.box((128, 4.2, -112), (58, 8.4, 13))
    body += cradle.usd("TankSaddles", L + "/Concrete") + walk.usd("TankWalkways", L + "/ArmSteel") + racks.usd("PipeRacks", L + "/BlastBlack")
    body += tanks.usd("PropellantTanks", L + "/TankWhite", smooth=False) + (upright.usd("UprightTanks", L + "/TankWhite", smooth=True) if upright.p else "") + hopper.usd("Starhopper", L + "/Stainless") + other.usd("Tower1", L + "/Steel")
    return layer("Starbase", prim("Xform", "Starbase", body), "SpaceX Starbase, Pad 2: tower with catch arms, launch mount, aerial ground picture. Sources in docs/REFERENCES.md.")

NOZZLE = [(0.28, 0.0), (0.30, -0.3), (0.45, -0.9), (0.58, -1.5), (0.65, -2.0)]
def nozzles(points, y, scale=1.0):
    m = Mesh()
    for x, z in points:
        m.lathe([(r*scale, y+h*scale) for r, h in NOZZLE], 28, at=(x, z)); m.lathe([(0.4*scale, y+1.1), (0.4*scale, y)], 20, at=(x, z))
    return m
def swivelling(rings, y, look):
    """The engines of `rings` that swivel, each a prim E0, E1, ... with its origin on its own pivot, 1.1 m above
    the throat at height `y`: the display program turns them."""
    return "".join(prim("Xform", f"E{i}", xform((x, y + 1.1, z)) + nozzles([(0, 0)], -1.1).usd("Nozzle", look, smooth=True, whole=True))
                   for i, (x, z) in enumerate(p for r in rings for p in ring(*r)))
def ring(n, r, phase=0.0):
    return [(r*math.cos(phase+2*math.pi*i/n), r*math.sin(phase+2*math.pi*i/n)) for i in range(n)]

# Rings of engines, from the middle outwards: engines, radius (m), angle of the first (rad).
BOOSTER_RINGS = ((3, 0.85, math.pi/2), (10, 2.45, math.pi/10), (20, 3.85, 0.0))
DOCK_DROGUES, DOCK_COUPLINGS, DOCK_HALF, DOCK_OUT = (10.0, 20.0), (5.2, 22.9), 0.95, 0.30     # each coupling just above the floor of its tank: heights above the base; half the width between drogues; how far they stand off the hull (m)
SHIP_RINGS = ((3, 1.05, math.pi/2), (3, 2.75, math.pi/2 + math.pi/3))

def booster():
    P = "/SuperHeavy"; L = P + "/Looks"; b, top = -26.0, 46.3          # 72.3 m
    body = looks(P, shader(L, "Stainless", "hull_steel", frost_from_m=FROST["Booster"][0], frost_to_m=FROST["Booster"][1], frost=0.3, full_kg=FROST["Booster"][2], propellant_kg=0, air_pressure_pa=0), surface("Dark", (0.1, 0.1, 0.11), 0.4, 0.55), surface("Nozzle", (0.12, 0.105, 0.095), 0.7, 0.5), surface("Fin", (0.2, 0.21, 0.23), 0.9, 0.35), surface("Plain", (0.5, 0.51, 0.54), 0.95, 0.3))
    hull = Mesh(); hull.lathe([(0.1, b+1.5), (4.4, b+1.5), (4.5, b), (4.5, top-4.5), (4.2, top-4.5), (0.1, top-3.2)], 64)
    body += hull.usd("Hull", L + "/Stainless", smooth=True)
    seams = Mesh()
    for i in range(4):      # chines over the pressure vessels: round covers, pointed at both ends
        a = math.pi/4 + i*math.pi/2; seams.lathe([(0.04, b+2.2), (0.5, b+4.0), (0.55, b+25.5), (0.04, b+28.0)], 16, at=(4.45*math.cos(a), 4.45*math.sin(a)))
    body += seams.usd("Chines", L + "/Plain", smooth=True)
    # Cable runs up the tanks and a shield round the engines: sizes by eye.
    runs = Mesh(); skirt = Mesh()
    for a in (0.5, math.pi + 0.5): runs.beam((4.62*math.cos(a), b+5, 4.62*math.sin(a)), (4.62*math.cos(a), top-6, 4.62*math.sin(a)), 0.5, 0.4)
    skirt.lathe([(4.56, b-0.1), (4.56, b+2.6)], 64)
    body += runs.usd("CableRuns", L + "/Plain") + skirt.usd("EngineShield", L + "/Dark")
    hot = Mesh()            # open truss of the hot-staging section
    for i in range(24):
        a, a2 = 2*math.pi*i/24, 2*math.pi*(i+1)/24; q = lambda w, y: (4.35*math.cos(w), y, 4.35*math.sin(w))
        hot.beam(q(a, top-4.4), q(a2, top-0.7), 0.13); hot.beam(q(a2, top-4.4), q(a, top-0.7), 0.13)
    rims = Mesh()           # round rims close the truss above and below
    for y0, y1 in ((top-0.85, top-0.1), (top-4.75, top-4.3)): rims.lathe([(4.56, y0), (4.56, y1), (4.2, y1), (4.2, y0), (4.56, y0)], 64)
    body += hot.usd("HotStageTruss", L + "/Fin") + rims.usd("HotStageRims", L + "/Plain", smooth=False)
    pins = Mesh(); y = 36.4; w, r0, r1 = 5.4, 4.9, 10.9
    for name, dx, dz in (("FinEast", 1, 0), ("FinWest", -1, 0), ("FinSouth", 0, 1)):    # three fins, 90/90/180 degrees apart
        fin = Mesh()            # about its hinge, which runs outwards from the hull
        for i in range(9):          # a lattice of thin plates in a stronger frame
            k = -w/2 + i*w/8; t = 0.1 if i in (0, 8) else 0.04
            fin.beam((dx*r0-dz*k, 0, dz*r0+dx*k), (dx*r1-dz*k, 0, dz*r1+dx*k), t, 0.3)
        for i in range(11):
            r = r0 + i*(r1-r0)/10; t = 0.1 if i in (0, 10) else 0.04
            fin.beam((dx*r-dz*w/2, 0, dz*r-dx*w/2), (dx*r+dz*w/2, 0, dz*r+dx*w/2), t, 0.3)
        fin.beam((dx*4.3, 0, dz*4.3), (dx*5.2, 0, dz*5.2), 1.3)
        body += prim("Xform", name, 'custom token starship:part = "grid fin: turns about the line from the hull outwards"\n' + xform((0, y, 0), (0, 0, 0)) + fin.usd("Grid", L + "/Fin"))
    # A V3 booster has no pins of its own on the hull: the arms carry it under the roots of its two side fins
    # (docs/REFERENCES.md 33). A pad under each root, down to the height where CatchArms.mo holds it. Sizes by eye.
    for s in (1, -1):
        pins.box((s*5.25, 35.4, 0), (1.7, 0.8, 1.5)); pins.box((s*5.75, 35.08, 0), (0.6, 0.16, 0.9))
    body += pins.usd("CatchPins", L + "/Dark")
    body += nozzles(ring(*BOOSTER_RINGS[2][:2]), b+1.0).usd("OuterEngines", L + "/Nozzle")
    body += prim("Xform", "Gimbal", 'custom token starship:part = "the 13 landing engines E0 to E12, each turned on its own pivot by the display program"\n' + xform((0, b+1.0, 0)) + swivelling(BOOSTER_RINGS[:2], 0, L + "/Nozzle"))
    return layer("SuperHeavy", prim("Xform", "SuperHeavy", body), "Super Heavy V3 shape (Booster 23). Origin at the landing centre of mass, +Y to the nose. Shape only: mass and forces are in the scene.")

def ship(cut=False):
    P = "/Ship"; L = P + "/Looks"; b, top = -21.0, 31.1               # 52.1 m
    body = looks(P, shader(L, "Stainless", "hull_steel", frost_from_m=FROST["Ship"][0], frost_to_m=FROST["Ship"][1], frost=0.3, full_kg=FROST["Ship"][2], propellant_kg=0, air_pressure_pa=0), shader(L, "Tiles", "heat_tiles"), shader(L, "FlapTiles", "heat_tiles", flat=1), surface("Nozzle", (0.12, 0.105, 0.095), 0.7, 0.5), surface("Dark", (0.1, 0.1, 0.11), 0.4, 0.55), surface("Plain", (0.5, 0.51, 0.54), 0.95, 0.3))
    base = 17.5; n = 20; long = top - base; rho = (4.5**2 + long**2)/(2*4.5)       # a tangent ogive, closed by a ball that meets it smoothly
    def ogive(f): return math.sqrt(rho**2 - (long*f)**2) + 4.5 - rho
    nose = [(ogive(0.94*i/n), base + long*0.94*i/n) for i in range(n+1)]
    lean = math.atan2(long*0.94, math.sqrt(rho**2 - (long*0.94)**2)); ball = nose[-1][0]/math.cos(lean)
    nose += [(max(0.01, ball*math.sin(a)), nose[n][1] - ball*math.sin(lean) + ball*math.cos(a)) for a in [(math.pi/2 - lean)*(1 - i/6) for i in range(1, 7)]]
    hull = Mesh(); hull.lathe([(4.5, b), (4.5, base)] + nose[1:], 48, -0.05, math.pi+0.05)
    tiles = Mesh(); tiles.lathe([(4.53, b), (4.53, base)] + [(r+0.03, y) for r, y in nose[1:]], 48, math.pi, 2*math.pi)
    inside = Mesh(); inside.lathe([(4.45, b), (4.45, b+3), (0.1, b+3)], 32)
    body += hull.usd("LeewardHull", L + "/Stainless", smooth=True) + tiles.usd("HeatShield", L + "/Tiles", smooth=True) + inside.usd("Skirt", L + "/Dark")
    pins = Mesh()
    # The ship's two catch fittings, one on each side of the nose 2.8 m below the forward flaps: a wedge with a flat
    # underside, 1.5 m wide at the hull and 0.55 m at its outer end, which stands 0.5 m off the hull. After the
    # estimates of docs/REFERENCES.md 33 (0.44 m off the hull, 39.5 m above the base).
    for s in (1, -1):
        end = lambda x, half, y1: [(x, y1, -s*half), (x, y1, s*half), (x, SHIP_PIN, s*half), (x, SHIP_PIN, -s*half)]
        pins.add(end(s*4.38, 0.75, SHIP_PIN + 0.9) + end(s*5.0, 0.275, SHIP_PIN + 0.16), [[3,2,1,0],[4,5,6,7],[0,1,5,4],[1,2,6,5],[2,3,7,6],[3,0,4,7]])
    body += pins.usd("CatchPins", L + "/Dark")
    # The gear on the back that holds another ship and passes propellant: four drogues, cones that catch a probe, and two
    # couplings. SpaceX says that V3 ships have four drogues and propellant connections there; places and sizes are assumed.
    rim = Mesh(); cone = Mesh(); plug = Mesh()
    def outwards(m, x, y, profile, n=32):
        """Turn (metres off the hull's back, radius) points about a line that runs out of the back."""
        m.add([(x + r*math.cos(2*math.pi*j/n), y + r*math.sin(2*math.pi*j/n), 4.5 + t) for t, r in profile for j in range(n)],
              [[i*n+j, i*n+(j+1) % n, (i+1)*n+(j+1) % n, (i+1)*n+j] for i in range(len(profile)-1) for j in range(n)])
    for h in DOCK_DROGUES:
        for x in (-DOCK_HALF, DOCK_HALF):
            outwards(rim, x, b+h, [(-0.22, 0.62), (DOCK_OUT-0.1, 0.62)]); outwards(rim, x, b+h, [(DOCK_OUT-0.1, 0.62), (DOCK_OUT, 0.55)]); outwards(rim, x, b+h, [(DOCK_OUT, 0.55), (DOCK_OUT, 0.47)])
            outwards(cone, x, b+h, [(-0.2, 0.01), (-0.2, 0.10)]); outwards(cone, x, b+h, [(-0.2, 0.10), (DOCK_OUT, 0.47)])
    for h in DOCK_COUPLINGS:
        outwards(rim, 0, b+h, [(-0.1, 0.52), (DOCK_OUT-0.1, 0.52)]); outwards(rim, 0, b+h, [(DOCK_OUT-0.1, 0.52), (DOCK_OUT, 0.44)]); outwards(rim, 0, b+h, [(DOCK_OUT, 0.44), (DOCK_OUT, 0.30)])
        outwards(plug, 0, b+h, [(0.1, 0.01), (0.1, 0.30)]); outwards(plug, 0, b+h, [(0.1, 0.30), (DOCK_OUT, 0.30)])
    body += rim.usd("DockingRims", L + "/Plain") + cone.usd("Drogues", L + "/Dark", smooth=True) + plug.usd("Couplings", L + "/Nozzle")
    # Round covers over the aft flaps' hinges, two cable runs on the steel side and the payload door: sizes by eye.
    trim = Mesh(); slot = Mesh()
    for s in (1, -1):
        trim.lathe([(0.03, -20.6), (0.62, -19.6), (0.7, -9.0), (0.45, -6.6), (0.03, -4.6)], 14, 0.0, math.pi, at=(s*4.32, 0.0))
        trim.lathe([(0.02, -19.8), (0.2, -19.0), (0.2, 14.6), (0.02, 15.6)], 10, at=(s*2.4, 3.83))
    slot.beam((-2.6, 13.2, 3.72), (2.6, 13.2, 3.72), 0.5, 0.9)
    if not cut: body += trim.usd("Fairings", L + "/Stainless", smooth=True) + slot.usd("PayloadDoor", L + "/Dark")
    # Flaps: name, side, chord at the hinge (from, to), chord at the tip, span, hinge's radius and z. A rounded body, thick at the hinge
    # and thin at the tip; tiles on the face to the air, steel behind. Shape by eye.
    flaps = (("AftEast", 1, (-19.8, -7.0), (-19.5, -13.4), 4.4, 4.45, 0), ("AftWest", -1, (-19.8, -7.0), (-19.5, -13.4), 4.4, 4.45, 0),
             ("ForwardEast", 1, (21.3, 27.6), (21.6, 24.6), 2.9, 3.35, 0.5), ("ForwardWest", -1, (21.3, 27.6), (21.6, 24.6), 2.9, 3.35, 0.5))
    for name, s, root, tip, span, r, z in flaps:
        m = Mesh(); back = Mesh(); y0 = root[0]; stations = 12; round_n = 9; rows = []
        for i in range(stations + 1):
            t = min(i/stations, 0.992); lo = root[0] + (tip[0]-root[0])*t; hi = root[1] + (tip[1]-root[1])*t
            half = (hi-lo)/2*math.sqrt(1 - t**7); thick = 0.24 - 0.14*t
            row = []
            for k in range(round_n + 1):
                y = (lo+hi)/2 + half*math.cos(math.pi*k/round_n)
                # on the nose the hull narrows: the flap's inner edge follows it, a little inside the skin
                inner = (ogive(min(0.94, (y - base)/long)) - 0.25 - r) if y > base else 0.0
                row.append((s*(inner + span*t), y - y0, thick*math.sin(math.pi*k/round_n)*math.sqrt(1 - t**7)))
            rows.append(row)
        for side, shell in ((-1, m), (1, back)):
            pts = [(x, y, side*e) for row in rows for x, y, e in row]; w = round_n + 1
            shell.add(pts, [[i*w+k, i*w+k+1, (i+1)*w+k+1, (i+1)*w+k] for i in range(stations) for k in range(round_n)])
        body += prim("Xform", name, 'custom token starship:part = "flap: hinge along +Y"\n' + xform((s*r, y0, z)) + m.usd("Flap", L + "/FlapTiles", smooth=True) + back.usd("Back", L + "/Stainless", smooth=True))
    vac = Mesh()
    for x, z in ring(*SHIP_RINGS[1]): 
        bell = lambda t, off=0.0: (0.14 + 1.05*(1.55*t - 0.55*t*t) + off, b + 2.4 - 2.6*t)
        vac.lathe([bell(t/14) for t in range(15)], 40, at=(x, z)); vac.lathe([(0.01, b+3.1), (0.22, b+3.1), (0.30, b+2.9), (0.30, b+2.5), (0.14, b+2.4)], 24, at=(x, z))
        for t in (0.3, 0.5, 0.7, 0.9): vac.lathe([bell(t-0.012, 0.0), bell(t-0.008, 0.03), bell(t+0.008, 0.03), bell(t+0.012, 0.0)], 40, at=(x, z))
    body += vac.usd("VacuumEngines", L + "/Nozzle", smooth=True, whole=True)
    # The engine bay from below: the dark dome over the engines, a ring of stiffeners inside the skirt, and pipes
    # from the dome to each engine. Sizes by eye from photographs.
    bay = Mesh(); bay.lathe([(0.01, b+3.6), (2.2, b+3.3), (3.6, b+2.6), (4.35, b+1.6)], 36)
    for i in range(24):
        a = 2*math.pi*i/24; bay.beam((4.38*math.cos(a), b+0.1, 4.38*math.sin(a)), (4.38*math.cos(a), b+1.7, 4.38*math.sin(a)), 0.16)
    for x, z in ring(*SHIP_RINGS[1]) + ring(*SHIP_RINGS[0]):
        bay.beam((x*0.8, b+3.2, z*0.8), (x, b+2.3, z), 0.22); bay.beam((x*1.12, b+2.9, z*1.12), (x*1.05, b+2.2, z*1.05), 0.14)
    for x, z in ring(*SHIP_RINGS[1]): bay.lathe([(1.26, b-0.2), (1.26, b+0.0), (1.1, b+0.6)], 18, at=(x, z))
    body += bay.usd("EngineBay", L + "/Dark")
    body += prim("Xform", "Gimbal", 'custom token starship:part = "the three sea-level engines E0 to E2, each turned on its own pivot by the display program"\n' + xform((0, b+2.0, 0)) + swivelling(SHIP_RINGS[:1], 0, L + "/Nozzle"))
    if cut: return layer("ShipCut", prim("Xform", "ShipCut", (body + tanks_inside(nose)).replace("/Ship/", "/ShipCut/")), "Starship V3 upper stage, cut open along its length: the half of ship.usda with x > 0, and its tanks. Shape only.")
    return layer("Ship", prim("Xform", "Ship", body), "Starship V3 upper stage shape (Ship 43). Origin at the landing centre of mass, +Y to the nose, heat shield on -Z. Shape only: mass and forces are in the scene.")

# The ship's two tanks, as lowest point and height on the hull's axis (m). Together they hold the published 1600 t at 3.6 to 1:
# 1252 t of oxygen at 1140 kg/m3 and 348 t of methane at 424. Where they stand in the hull is assumed; the real ends are domes.
TANK_R, LOX_TANK, CH4_TANK = 4.38, (-17.6, 18.25), (0.95, 13.65)
def tanks_inside(nose):
    """What the cut shows: the inside of the hull, the walls of the tanks with their rings, and the bright cut edge."""
    L = "/Ship/Looks"; wall = Mesh(); rings = Mesh(); edge = Mesh(); b = -21.0
    outline = [(4.5, b), (4.5, 17.5)] + nose[1:]
    wall.lathe([(4.41, b+2.0), (4.41, 17.5)] + [(max(0.01, r-0.09), y) for r, y in nose[1:]], 64)
    def rim(points, w):
        for s in (-1, 1):
            for (r0, y0), (r1, y1) in zip(points, points[1:]): edge.add([(0.0, y0, s*r0), (0.0, y1, s*r1), (0.0, y1, s*max(0, r1-w)), (0.0, y0, s*max(0, r0-w))], [[0, 1, 2, 3]])
    rim(outline, 0.10)
    for y0, h in (LOX_TANK, CH4_TANK):
        for y in (y0 - 0.05, y0 + h + 0.05):
            wall.lathe([(TANK_R, y), (0.01, y)], 64); edge.add([(0.0, y-0.05, -TANK_R), (0.0, y+0.05, -TANK_R), (0.0, y+0.05, TANK_R), (0.0, y-0.05, TANK_R)], [[0, 1, 2, 3]])
        for q in range(1, int(h/2.2) + 1): y = y0 + 2.2*q; rings.lathe([(4.40, y-0.045), (4.25, y-0.045), (4.25, y+0.045), (4.40, y+0.045)], 64)
    for y in (16.8, 19.2, 21.6, 24.0, 26.4):
        r = 4.40 if y < 17.5 else next(a[0] + (c[0]-a[0])*(y-a[1])/(c[1]-a[1]) for a, c in zip(nose, nose[1:]) if y <= c[1]) - 0.1
        rings.lathe([(r, y-0.06), (r-0.16, y-0.06), (r-0.16, y+0.06), (r, y+0.06)], 64)
    half = wall.half(); cut, Mesh.cut = Mesh.cut, False
    text = looks("/Ship", surface("Lining", (0.30, 0.31, 0.33), 0.5, 0.45), surface("Edge", (0.62, 0.63, 0.65), 0.6, 0.35)).replace('"Looks"', '"Inside"').replace("/Looks/", "/Inside/")
    text += half.usd("TankWalls", "/Ship/Inside/Lining", smooth=False) + rings.half().usd("TankRings", "/Ship/Inside/Edge") + edge.usd("CutEdge", "/Ship/Inside/Edge")
    Mesh.cut = cut; return text
def ship_cut():
    Mesh.cut = True
    try: return ship(True)
    finally: Mesh.cut = False

# ---------------------------------------------------------------- scenes
def program(name, asset, parameters=None, inputs=None, outputs=(), wires=None):
    b = 'uniform token info:implementationSource = "sourceAsset"\nuniform asset info:sourceAsset = @%s@\n' % asset
    for k, v in (parameters or {}).items(): b += f"custom double parameters:{k} = {float(v)!r}\n"
    for k, v in (inputs or {}).items(): b += f"double inputs:{k} = {num(v)}\n"
    for k, v in (wires or {}).items(): b += f"double inputs:{k}.connect = <{v}>\n"
    for k in outputs: b += f"double outputs:{k}\n"
    return prim("Scope", name, b, ["LunCoProgramAPI"])

STATE = ["position_x", "position_y", "position_z", "velocity_x", "velocity_y", "velocity_z", "quat_w", "quat_x", "quat_y", "quat_z"]
AXES = "xyz"
ENGINE_OUT = ["force_x_n", "force_y_n", "force_z_n", "torque_x_nm", "torque_y_nm", "torque_z_nm", "thrust_n", "thrust_per_engine_n", "engines_lit", "flame_light_lm", "flow_kgs", "mass_kg", "inertia_long_kgm2", "inertia_roll_kgm2", "propellant_kg", "burnt_kg", "gimbal_deg", "throttle_out", "gimbal_x_rad", "gimbal_z_rad"]
AERO_OUT = ["force_x_n", "force_y_n", "force_z_n", "torque_x_nm", "torque_y_nm", "torque_z_nm", "airspeed_mps", "mach", "dynamic_pressure_pa", "density_kgm3", "drag_n", "surface_authority_nm", "angle_of_attack_deg", "surface_x", "surface_z", "surface_roll"]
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
        w |= {f"{load}_{k}_{a}": f"{source}{k}_{a}_{unit}" for load, source in (("body", e), ("world", ae), ("contact", ar)) for k, unit in (("force", "n"), ("torque", "nm"))}
    body += program("Loads", "lunco://models/LunCo/Actuation/WrenchSum.mo", None, None, SUM_OUT, w)
    # Near the ground the air is that of sea level, the plume model's own value.
    body += fire("Fire", e+"engines_lit", e+"thrust_n", 5101 if c["flame_engines"] == 3 else 5203)
    body += plume("Plume", f"{V}/Fire", parameter("LandingEngines", "engine_thrust_n")*parameter("LaunchFlight", "engine_vacuum_n")/parameter("LaunchFlight", "engine_sea_level_n"),
        parameter("LandingEngines", "engine_thrust_n"), ground=pose["position_y"], below=2 - c["gimbal_y"])
    flame = exhaust(f"{V}/Exhausts", "Glow", *c["flame"], f"{V}/Engines", c["flame_engines"], c["flame_engines"]*parameter("LandingEngines", "engine_thrust_n"), f"{V}/Plume", f"{V}/Fire", y=-2, rings=c["rings"])
    body += prim("Xform", "Exhausts", xform((0, c["gimbal_y"], 0), (0, 0, 0)) + flame)
    # Cold gas out of the tanks and round the engines, white in the damp air and carried off by the wind of the fall: picture
    # only. That two vents sit at the ship's base and others on the oxygen tank and under the booster's common dome is
    # published (9); their exact places are by eye.
    body += program("Vents", "../models/TankVents.mo", None, None, ("flow_kgs", "stream_x", "stream_y", "stream_z"), {"engines_lit": e+"engines_lit", "throttle_out": e+"throttle_out", **quat, **vel, "wind_x": f"{V}/Aero.inputs:wind_x", "wind_z": f"{V}/Aero.inputs:wind_z"})
    body += "".join(vent(n, f"{V}/Vents", around, y) for n, around, y in c["vents"])
    # The camera on board hangs on the hull; heights on the hull count from its lower end.
    body += hull("Shake", c["length"], c["onboard"][0][1] + c["length"]/2 - c["centre"], f"{V}/Fire", e+"mass_kg", ae+"dynamic_pressure_pa", None)
    body += camera("Onboard", c["onboard"][0], c["onboard"][1], 14) + camera("Fins", (10, c["length"]*0.5 + 24, 26), (-43, 21, 0), 18)
    return prim("Xform", "Vehicle", body, ["PhysicsRigidBodyAPI", "PhysicsMassAPI"])

# ---------------------------------------------------------------- sound and shaking
NOISE_OUT = ["source_db", "peak_hz", "distance_m", "travel_s", "pitch", "level_db", "level_dba", "pressure_pa", "wave_pa", "shaking_pa"]
HULL_OUT = ["shake_x_m", "shake_y_m", "shake_z_m", "turn_x_deg", "turn_z_deg", "bend_hz", "stretch_hz", "hull_g", "vibration_g", "wall_db", "jet_pa", "stream_pa"]
GROUND_OUT = ["patch_m", "ground_pressure_pa", "shake_hz", "travel_s", "ground_m", "ground_mps2", "gas_pa"]
TRIPOD_OUT = ["shake_x_m", "shake_y_m", "turn_x_deg", "turn_y_deg"]
# Wet sand and clay under the pad, and a jet in air that mixes away: a few lengths of its core.
STARBASE_GROUND = dict(shear_mps=200, soil_kgm3=1900, quality=20, spread=0.1, core_m=250)

def burns(fires):
    """What burns now, from a program of `fire`."""
    return {"engines": f"{fires}.outputs:engines_out", "thrust_n": f"{fires}.outputs:thrust_out_n"}

def tripod(W, name, at, fires, length, place, nose, height):
    """What a camera on the ground hears and feels of a stage of `length`: the sound that arrives, with the bang of engines
    that light and the boom of a stage that comes in faster than sound; the ground; and its own legs."""
    b = program(name + "Sound", "lunco://models/LunCo/Acoustics/RocketNoise.mo", {"length_m": length}, {f"listener_{a}_m": v for a, v in zip(AXES, at)}, NOISE_OUT,
        {**burns(fires), **{f"place_{a}_m": place[a] for a in AXES}, **({f"nose_{a}": nose[a] for a in AXES} if nose else {})})
    b += program(name + "Ground", "lunco://models/LunCo/Acoustics/GroundShake.mo", STARBASE_GROUND, {"distance_m": math.hypot(at[0], at[2])}, GROUND_OUT, {"thrust_n": burns(fires)["thrust_n"], "height_m": height})
    return b + program(name + "Legs", "lunco://models/LunCo/Acoustics/TripodShake.mo", None, None, TRIPOD_OUT,
        {"sound_pa": f"{W}/{name}Sound.outputs:shaking_pa", "gas_pa": f"{W}/{name}Ground.outputs:gas_pa", "ground_mps2": f"{W}/{name}Ground.outputs:ground_mps2"})

def beside(W, stage, distance):
    """What is heard beside a stage from a camera that flies along: nothing where there is no air."""
    f = f"{W}/{stage}Flight.outputs:"
    return program(stage + "Sound", "lunco://models/LunCo/Acoustics/RocketNoise.mo", {"ground_db": 0}, {"nose_x": 1, "nose_y": 0, "listener_y_m": 0, "listener_z_m": distance}, NOISE_OUT,
        {**burns(f"{W}/{stage}Fire"), "origin_height_m": f + "height_m"})

def hull(name, length, camera_m, fires, mass, pressure, air, angle=0, **more):
    """A hull that its engines and the air shake, at the place of a camera on it."""
    return program(name, "lunco://models/LunCo/Acoustics/HullVibration.mo", dict(length_m=length, camera_m=camera_m, own_rough=0, **more), {"angle_deg": angle}, HULL_OUT,
        {**burns(fires), "mass_kg": mass, "dynamic_pressure_pa": pressure, **({"air_pressure_pa": air} if air else {})})

# The ship's nozzles for cold gas: which output of the pilot opens them, place on the hull and turn of the jet, which
# blows along its own +Y. Places are assumed: on the back and the sides, clear of the tiles and the flaps.
NOZZLES = {"ForwardBack": ("jet_forward_back", (0, 16, 4.5), (90, 0, 0)), "AftBack": ("jet_aft_back", (0, -17, 4.5), (90, 0, 0)),
    "ForwardRight": ("jet_forward_right", (4.3, 16, 1.5), (0, 0, -90)), "AftLeft": ("jet_forward_right", (-4.3, -17, 1.5), (0, 0, 90)),
    "ForwardLeft": ("jet_forward_left", (-4.3, 16, 1.5), (0, 0, 90)), "AftRight": ("jet_forward_left", (4.3, -17, 1.5), (0, 0, -90)),
    "RollRight": ("jet_roll_right", (4.6, 0, 1), (90, 0, 0)), "RollLeft": ("jet_roll_left", (-4.6, 0, 1), (90, 0, 0))}
PILOT_OUT = ["forward_right_deg", "forward_left_deg", "aft_right_deg", "aft_left_deg", "pitch_deg", "yaw_deg", "roll_deg", "busy_dps", "jet_flow_kgs", "gas_used_kg"] + sorted({n[0] for n in NOZZLES.values()})

# The booster's: four vents in the ring between the stages, at right angles (9), and two pairs of small ones that roll it.
# Its hull's turning point is that of the landing, so heights count from there. Places round the hull and the small ones are assumed.
BOOSTER_NOZZLES = {"East": ("jet_east", (4.7, 41.4, 0), (0, 0, -90)), "West": ("jet_west", (-4.7, 41.4, 0), (0, 0, 90)),
    "South": ("jet_south", (0, 41.4, 4.7), (90, 0, 0)), "North": ("jet_north", (0, 41.4, -4.7), (-90, 0, 0)),
    "RollEast": ("jet_roll_right", (4.7, 40.2, 0.5), (90, 0, 0)), "RollWest": ("jet_roll_right", (-4.7, 40.2, -0.5), (-90, 0, 0)),
    "RollBackEast": ("jet_roll_left", (4.7, 40.2, -0.5), (-90, 0, 0)), "RollBackWest": ("jet_roll_left", (-4.7, 40.2, 0.5), (90, 0, 0))}
BOOSTER_PILOT_OUT = ["pitch_deg", "roll_deg", "yaw_deg", "swivel_x_deg", "swivel_z_deg", "swivel_roll_deg", "fin_east_deg", "fin_west_deg", "fin_south_deg", "jet_flow_kgs", "gas_used_kg", "fins_moved_deg"] + sorted({n[0] for n in BOOSTER_NOZZLES.values()})

def booster_pilot(W):
    """BoosterPilot.mo: it holds the booster's hull to its path with swivelling engines, gas jets and grid fins."""
    f = f"{W}/BoosterFlight.outputs:"
    b = program("BoosterGusts", "lunco://models/LunCo/Aerodynamics/Gusts.mo", {"strength_mps": 6}, None, ["gust_x", "gust_y", "gust_z"], {"airspeed": f + "speed_mps"})
    return b + program("BoosterPilot", "../models/BoosterPilot.mo", None, {"engines_on": 1, "jets_on": 0, "fins_on": 0}, BOOSTER_PILOT_OUT, {"mass_kg": f + "mass_kg", "thrust_n": f + "thrust_n", "engines": f + "engines_lit",
        "dynamic_pressure": f + "dynamic_pressure_pa", "airspeed": f + "speed_mps", "pace": f + "pace", **{f"velocity_{a}": f"{f}velocity_{a}_mps" for a in AXES},
        **{f"{n}_{a}": f"{f}{n}_{a}" for n in ("nose", "back") for a in AXES}, **{f"gust_{a}": f"{W}/BoosterGusts.outputs:gust_{a}" for a in AXES}})

def pilot(W):
    """The ship's autopilot: it turns a hull that has inertia with flaps in the air and gas jets in space, against gusts
    and as its path asks. The behaviour tree in sim/scripts/sequence.rhai says which of them is in charge."""
    f = f"{W}/ShipFlight.outputs:"
    b = program("Gusts", "lunco://models/LunCo/Aerodynamics/Gusts.mo", {"strength_mps": 3}, None, ["gust_x", "gust_y", "gust_z"], {"airspeed": f + "speed_mps"})
    b += program("Pilot", "lunco://models/LunCo/GNC/AttitudePilot.mo", None, {"flaps_on": 0, "jets_on": 0, "held_on": 1}, PILOT_OUT, {"dynamic_pressure": f + "dynamic_pressure_pa", "airspeed": f + "speed_mps", "mass_kg": f + "mass_kg", "pace": f + "pace",
        **{f"{n}_{a}": f"{f}{n}_{a}" for n in ("nose", "back") for a in AXES}, **{f"gust_{a}": f"{W}/Gusts.outputs:gust_{a}" for a in AXES}})
    return b + prim("Scope", "Autopilot", prim("Scope", "Sequence", 'uniform token info:implementationSource = "sourceAsset"\nuniform asset info:sourceAsset = @../scripts/sequence.rhai@\n', ["LunCoProgramAPI"]))

GAS_ROOM = (110, 180)              # radius and length of the room for the gas of one jet (m)
def gas_jets(W, stage):
    """The gas jets on a stage's hull, each opened by its pilot. The Earth fills half of the view and sends back 0.3 of the Sun's light."""
    which, by = (BOOSTER_NOZZLES, "BoosterPilot") if stage == "Booster" else (NOZZLES, "Pilot")
    push = lambda port: parameter("BoosterPilot", "roll_jet_n" if "roll" in port else "jet_n") if stage == "Booster" else 10000
    return "".join(prim("Xform", "Jet" + n, xform(at, rot) + prim("", "Gas", values(None, {"open": f"{W}/{by}.outputs:{port}"}, dict(thrust_n=push(port), exit_mach=3)), over=True) + prim("", "Looks", prim("", "Gas", prim("", "Shader", values(dict(planet_share=0.6, asymmetry=0.3, fine=0.7, bound_m=GAS_ROOM[0], length_m=GAS_ROOM[1], steps=40), kind="float"), over=True), over=True), over=True)
        + prim("", "Bounds", f"double radius = {GAS_ROOM[0]}\ndouble height = {GAS_ROOM[1]}\nfloat3[] extent = [({-GAS_ROOM[0]}, {-GAS_ROOM[1]/2}, {-GAS_ROOM[0]}), ({GAS_ROOM[0]}, {GAS_ROOM[1]/2}, {GAS_ROOM[0]})]\ndouble3 xformOp:translate = (0, {GAS_ROOM[1]/2}, 0)\n", over=True), refs="@lunco://components/propulsion/cold_gas_jet.usda@</ColdGasJet>")
        for n, (port, at, rot) in which.items())

def pad_vents(W):
    """What boils off in the tanks leaves both stages until liftoff; in flight nothing more does. The stack stands
    upright then, so its axes are the world's."""
    f = f"{W}/BoosterFlight.outputs:"
    return program("PadVents", "../models/TankVents.mo", dict(idle_kgs=30, burn_kgs=0, after_kgs=0), dict(wind_x=BREEZE[0], wind_z=BREEZE[1]), ("flow_kgs", "stream_x", "stream_y", "stream_z"),
        {"engines_lit": f + "engines_lit", "velocity_y": f + "speed_mps"})
PAD_VENTS = {"Booster": (("VentEast", 20, 7.0), ("VentSouth", 70, 7.0)), "Ship": (("TankVent", 75, -4.0),)}

def far_shaking(W, name):
    s = f"{W}/ShipFlight.outputs:"; b = f"{W}/BoosterFlight.outputs:"
    ship = lambda n, angle=0: hull(n, 52.1, 52.1, f"{W}/ShipFire", s + "mass_kg", s + "dynamic_pressure_pa", s + "air_pressure_pa", angle)
    if name == "Launch":
        place = {a: f"{b}place_{a}_m" for a in AXES}; nose = {a: f"{b}nose_{a}" for a in AXES}
        out = tripod(W, "Pad", (620, 9, 520), f"{W}/BoosterFire", 124.4, place, nose, b + "height_m")
        # The booster and the ship on it are one hull until they part: its length and mass, and both cameras on it.
        for n, at in (("BoosterStackShake", 60), ("ShipStackShake", 125)):
            out += hull(n, 124.4, min(at, 124.4), f"{W}/BoosterFire", b + "mass_kg", b + "dynamic_pressure_pa", b + "air_pressure_pa")
        return out + hull("BoosterShake", 72.3, 60, f"{W}/BoosterFire", b + "mass_kg", b + "dynamic_pressure_pa", b + "air_pressure_pa") + ship("ShipShake") + beside(W, "Booster", 400) + beside(W, "Ship", 130) + pilot(W) + booster_pilot(W) + pad_vents(W)
    # The ship comes back lying across the stream.
    return (ship("ShipShake", 60 if name == "Return" else 0) + beside(W, "Ship", 130) + pilot(W) if name != "Coast" else "")

def camera(name, at, rot=None, focal=24.0, look=None):
    b = f"float focalLength = {num(focal)}\nfloat2 clippingRange = (0.5, 200000)\nfloat exposure:fStop = 11\nfloat exposure:iso = 100\nfloat exposure:responsivity = 1\nfloat exposure:time = 0.004\n"
    if look: b += f"double3 lunco:cameraLookAt = {vec(look)}\n"
    return prim("Camera", name, b + xform(at, rot), ["LunCoCameraAPI"])

BEACH = (900, 6, 330)              # camera with a long lens on the ground; also in sim/scripts/display.rhai
def scene(name, c, doc):
    W = "/" + name
    b = prim("PhysicsScene", "Physics", f"vector3f physics:gravityDirection = (0, -1, 0)\nfloat physics:gravityMagnitude = {G0}\n")
    b += prim("DistantLight", "Sun", f"double3 xformOp:rotateXYZ = {vec(sun_turn(LIFTOFF_JD + c['clock_s']/86400))}\nfloat inputs:shadow:distance = 1500\nfloat lunco:shadow:firstCascadeFarBound = 120\n", refs="@lunco://lighting/sun.usda@</Sun>")
    b += prim("Xform", "Starbase", "", refs="@../components/starbase_pad2.usda@</Starbase>")
    b += vehicle(W, c)
    # The catch is some 80 m up: the guidance counts height from there, which is near enough for the dust.
    b += cloud(f"{W}/Vehicle/Engines.outputs:thrust_n", f"{W}/Vehicle/Guidance.outputs:height_to_catch_m", f"{W}/Vehicle/Plume", c["dust_full_n"], 2.0, 0.3)
    v = f"{W}/Vehicle.outputs:"; e = f"{W}/Vehicle/Engines.outputs:"
    b += tripod(W, "Track", (215, 14, 175), f"{W}/Vehicle/Fire", c["length"], {a: f"{v}position_{a}" for a in AXES}, None, v+"position_y")
    b += tripod(W, "Beach", BEACH, f"{W}/Vehicle/Fire", c["length"], {a: f"{v}position_{a}" for a in AXES}, None, v+"position_y")
    b += prim("Scope", "Display", 'uniform token info:implementationSource = "sourceAsset"\nuniform asset info:sourceAsset = @../scripts/display.rhai@\nuniform bool lunco:program:realtimeSafe = false\n', ["LunCoProgramAPI"])
    # LunCoSim draws an object that enters another grid cell a step ahead (Hyperdrive task in docs/MODEL.md);
    # under a plain parent the moving camera has no cell.
    b += prim("Xform", "Rig", xform((0, 0, 0)) + camera("Track", (215, 14, 175), None, 22, (0, 220, 0)) + camera("Sweep", (60, 300, 60), None, 20, (0, 250, 0)) + camera("Beach", BEACH, None, 100, (0, 160, 0))) + camera("Below", (40, 4, 62), None, 25, (-1, 100, -10)) + camera("Catch", (95, 128, 95), None, 26, (0, 104, -4)) + camera("Above", (45, 210, 60), None, 24, (0, 112, -6)) + camera("Aerial", (300, 118, 86), None, 22, (0, 70, -16)) + camera("Side", (-150, 96, 50), None, 24, (0, 100, -14)) + camera("Under", (0, 30, 72), None, 28, (0, 98, -6))
    b += prim("Camera", "Avatar", "uniform bool lunco:avatar = true\ndouble3 lunco:cameraLookAt = (0, 90, 0)\nfloat focalLength = 24\n" + xform((260, 60, 260)), ["LunCoCameraAPI", "LunCoAvatarAPI"], refs="@lunco://components/cameras/lunar_surface_camera.usda@</LunarSurfaceCamera>")
    # The landing scenes are flat, with the gravity of `Physics`; they name the Earth for its sky and haze.
    return layer(name, prim("Xform", name, "int lunco:atmosphere:body = 399\n" + b, ["LunCoAtmosphereAPI"]), doc)

BOOSTER = dict(mass=375000, ky=21, kr=4, position=(25, 4000, 110), velocity=(-2, -390, -5), clock_s=360, dust_full_n=2.6e7, shape="@../components/super_heavy.usda@</SuperHeavy>", length=72.3, centre=10.15, failed=1, gimbal_y=-25, vents=(("VentEast", 20, 7.0), ("VentSouth", 70, 7.0)), flame=(2.3, 120), flame_engines=13, rings=BOOSTER_RINGS[:2],
    guidance={}, engines=dict(initial_propellant_kg=75000), aero={}, arms={}, onboard=((7.5, 33, 7.5), (-78, 40, 0)))
# USD body velocities are in the body's own axes: world (0, -90, 15), belly down.
SHIP = dict(mass=156000, ky=14.5, kr=4, position=(6, 1700, -90), velocity=(0, -15, -90), rotation=(-90, 0, 0), clock_s=81106, dust_full_n=2.4e8, shape="@../components/ship.usda@</Ship>", length=52.1, centre=5.05, failed=0,
    guidance=dict(belly_first=1, pin_height_m=SHIP_PIN, engine_arm_m=20, engines_a=3, engines_b=2, engines_c=1, decel_a=13, decel_b=4.3, decel_c=1.7, speed_b=32.6, speed_c=2.5, ignition_height_m=620,
        lateral_frequency=0.5, lateral_decel=3, percussion_m=10.5, belly_drift_mps=15, max_tilt_rad=0.6, attitude_frequency=2.5, close_height_m=45),
    engines=dict(dry_mass_kg=126000, initial_propellant_kg=30000, engine_arm_m=20, gyration_long_m=14.5, gyration_roll_m=4, roll_arm_m=1.0),
    aero=dict(length_m=52.1, surface_area_m2=90, axial_scale=0.5, pressure_centre_m=0, control_area_m2=40, control_arm_m=18, control_axial=0),
    arms=dict(base_below_m=21, pin_height_m=SHIP_PIN, pin_reach_m=5.0, rail_stiffness=3e6, rail_damping=6e5),
    gimbal_y=-19, vents=(("SkirtVentEast", 52, -18.6), ("SkirtVentWest", 128, -18.6), ("TankVent", 75, -4.0)), flame=(1.25, 60), flame_engines=3, rings=SHIP_RINGS[:1], onboard=((0, 14, 9), (-80, 0, 0)))

def outputs(model):
    """Every output that a flight model declares."""
    return re.findall(r"^  output Real (\w+)", (ROOT / f"sim/models/{model}.mo").read_text(), re.M)

def cylinder(radius, low, high):
    """The bound of a gas: a cylinder on the Y axis, from `low` to `high`."""
    return "Cylinder", f'uniform token axis = "Y"\ndouble radius = {num(radius)}\ndouble height = {num(high - low)}\nfloat3[] extent = [{vec((-radius, (low - high)/2, -radius))}, {vec((radius, (high - low)/2, radius))}]\n' + xform((0, (low + high)/2, 0))

def volume(W, name, file, bound, more="", y=0, wires=None, at=None, rot=None, lights=False, **inputs):
    """A gas that fills `bound`, a `cylinder`, fixed to the prim at `W` so that both always move together.
    `wires` names the model outputs that set shader values while the scene runs. LunCoSim takes
    such a wire on the shape that the material is bound to, for a value that the material declares;
    until the model runs the value is 0, and the shader draws nothing.
    `lights` says that the gas lights what is round it: the path tracer then aims rays at it."""
    L = f"{W}/{name}/Looks"; kind, shape = bound
    wired = "".join(f"custom double inputs:{k}\ndouble inputs:{k}.connect = <{v}>\n" for k, v in (wires or {}).items())
    return prim("Xform", name, xform(at or (0, y, 0), rot) + prim("Scope", "Looks", shader(L, "Gas", file, "volume", **inputs, **{k: 0 for k in wires or {}}))
        + prim(kind, "Bounds", shape + 'uniform token purpose = "render"\n' + bind(f"{L}/Gas") + wired, ["MaterialBindingAPI"] + ["VolumeLightAPI"]*lights) + more)

EFFECTS = "@lunco://components/environment/"
def values(inputs=None, wires=None, parameters=None, kind="double"):
    """Values and connections that a scene gives a prim of a library component."""
    return ("".join(f"custom double parameters:{k} = {float(v)!r}\n" for k, v in (parameters or {}).items()) + "".join(f"{kind} inputs:{k} = {num(v)}\n" for k, v in (inputs or {}).items())
        + "".join(f"double inputs:{k}.connect = <{v}>\n" for k, v in (wires or {}).items()))

def effect(name, asset, at=None, rot=None, looks=None, bound="", variant="", **models):
    """A gas from LunCoSim's library: its model works out how much there is and its shader draws it.
    `models` gives the values of the component's models, `looks` those of its shader and `bound` its bound's.
    LunCoSim takes a wire to a shader's value on the bound."""
    b = (xform(at, rot) if at else "") + "".join(prim("", k, v, over=True) for k, v in models.items())
    if looks: b += prim("", "Looks", prim("", "Gas", prim("", "Shader", values(looks, kind="float"), over=True), over=True), over=True)
    if bound: b += prim("", "Bound", bound, over=True)
    return prim("Xform", name, b, refs=EFFECTS + asset, variants={"body": variant} if variant else None)

def cloud(thrust, height, plume, full=7.6e7, rise=4.0, dusty=0.8):
    """Dust and steam round the mount: the library's cloud, from a stage's thrust and height.
    `full` is the thrust that raises the whole cloud, `rise` the seconds it takes to build, and `dusty` how much of it
    is dust from the ground, further out, and how much steam from the water under the mount: all three by eye from films.
    The flame that spreads over the ground under it, and the shaft the jet keeps clear, are those of the model at `plume`."""
    return effect("Dust", "ground_cloud.usda@</GroundCloud>", looks=dict(far_share=dusty), Growth=values(None, {"thrust_n": thrust, "height_m": height}, dict(full_thrust_n=full, rise_s=rise, flame_luminance_cd_m2=123000)),
        bound=values(None, {"splash_m": f"{plume}.outputs:splash_m", "jet_m": f"{plume}.outputs:radius_m"}))

def vent(name, gas, around, y, radius=4.5):
    """Cold gas from a vent on a hull, `around` degrees from its +X side towards +Z, at the height `y`: the library's plume.
    The model at `gas` (TankVents.mo) says how much flows and what air passes the hull."""
    a = math.radians(around)
    return effect(name, "vent_plume.usda@</VentPlume>", (radius*math.cos(a), y, radius*math.sin(a)), (180 - around, 0, 90),
        Plume=values(None, {k: f"{gas}.outputs:{k}" for k in ("flow_kgs", "stream_x", "stream_y", "stream_z")}, dict(on_hull=1, around_deg=around)))

def parameter(model, name):
    """A parameter's value as its flight model declares it."""
    return float(re.search(rf"^(?:  parameter Real |    ){name} = ([-+.\de]+)", (ROOT / f"sim/models/{model}.mo").read_text(), re.M).group(1))

# The part of each hull that cold propellant frosts (the tanks, by eye from photographs), from and to in
# metres along the hull, the propellant that fills it, and the name of the steel hull's mesh.
FROST = {"Booster": (-23.5, 38.0, parameter("LaunchFlight", "booster_propellant_kg"), "Hull"), "Ship": (-17.0, 9.0, parameter("ShipFlight", "propellant_start_kg"), "LeewardHull")}

# The breeze that carries the fog off the hulls, in the hull's axes (m/s). Assumed: light air, as on most afternoons there.
BREEZE = (-3.0, 2.0)
def fog(W, stage, flight, air):
    """FogAir.mo for a stage: its own propellant, and the height of the flight at `air`."""
    return program(stage + "FogAir", "../models/FogAir.mo", {"full_kg": FROST[stage][2]}, None, ("wetted", "air_k"), {"propellant_kg": f"{flight}.outputs:propellant_kg", "height_m": f"{air}.outputs:height_m"})

def mist(stage, damp, air):
    """Fog off the frosted part of a hull: the library's, in the air that FogAir.mo at `damp` and the flight at `air` give."""
    low, high, _, _ = FROST[stage]; wall = high - low; below = 3.0 if stage == "Booster" else 2.0
    return effect("Mist", "tank_fog.usda@</TankFog>", (0, low, 0), looks=dict(wall_m=wall, below_m=below), bound=cylinder(15, -below, wall)[1],
        Fog=values(dict(wind_x=BREEZE[0], wind_z=BREEZE[1]), {"wetted": f"{damp}.outputs:wetted", "air_k": f"{damp}.outputs:air_k", "air_pressure_pa": f"{air}.outputs:air_pressure_pa", "speed": f"{air}.outputs:speed_mps"}, dict(wall_m=wall)))

PLUME_OUT = ("throttle", "pressure_ratio", "jet_mach", "widen", "radius_m", "spread_deg", "cell_m", "core_m", "length_m", "exit_pa", "exit_k", "exit_mps", "exit_kgm3", "fan_power", "veil_m", "shock_m", "barrel_m", "glow", "nozzle_height_m", "splash_m", "burn_off")
LEFT = [f"{n}_{k}" for k in range(6) for n in ("out", "lean_x", "lean_z")]
def fire(name, engines, thrust, seed):
    """What the engines really blow out, for the flame, the sound and the shaking alike: they light in groups and burn unevenly."""
    return program(name, "lunco://models/LunCo/Propulsion/UnsteadyCluster.mo", {"seed": seed}, None, ["engines_out", "thrust_out_n", "thrust_full_n", "share_out", "uneven", "since_s", "clock_s"] + LEFT, {"engines": engines, "thrust_n": thrust})
# One engine, for the library's ClusterPlume: assumptions of docs/MODEL.md.
RAPTOR = dict(chamber_pa=3.5e7, exit_mach=4.133, nozzle_m=0.65)     # 350 bar; an exit of 34.34 throats at a gamma of 1.2; exit radius (m)
def plume(name, fires, vacuum, sea, air=None, ground=None, below=0, stream=None):
    """The library's ClusterPlume for a cluster: the program of `fire` that says what burns, the air's pressure (sea level
    if not given), its dynamic pressure and the height of the stage above the ground (far away if not given)."""
    wires = {"engines": f"{fires}.outputs:engines_out", "thrust_n": f"{fires}.outputs:thrust_out_n", "thrust_full_n": f"{fires}.outputs:thrust_full_n"} | ({"air_pressure_pa": air} if air else {}) | ({"ground_m": ground} if ground else {}) | ({"stream_pa": stream} if stream else {})
    return program(name, "lunco://models/LunCo/Propulsion/ClusterPlume.mo", RAPTOR | {"engine_vacuum_n": vacuum, "engine_sea_level_n": sea, "nozzle_below_m": below}, None, PLUME_OUT, wires)

def exhaust(W, name, radius, length, flight, engines, thrust, plume, fires, y=0, rings=((1, 0, 0),), nozzle=0.65, veil=None, space=None, **more):
    """The flame of a stage's engines at height `y` of the prim at `W`. `radius` is that of all `engines`
    at the nozzles and `length` the longest flame in air; `space` is the radius and length of the room
    for the gas that expands freely in thin air; the model at `fires` (UnsteadyCluster) says how many burn, how
    hard and how unevenly, the one at `plume` (ClusterPlume) what shape that gives the flame in the air round it.
    Its light on the surroundings is the flight model's too: a lamp for the rasterizer, which stands for the
    flame that the path tracer takes its light from."""
    bound, room = space or (radius*11.6, length)
    light = prim("SphereLight", "Light", f"color3f inputs:color = (1, 0.55, 0.22)\nfloat inputs:intensity = 0\ndouble inputs:light_intensity = 0\ndouble inputs:light_intensity.connect = <{flight}.outputs:flame_light_lm>\nfloat inputs:radius = {num(radius)}\nbool inputs:shadow:enable = false\nfloat lunco:light:range = 400\nrel lunco:light:standsFor = <{W}/{name}/Bounds>\n" + xform((0, -4*radius, 0)), ["ShadowAPI", "LunCoLightAPI"])
    wires = {"engines": f"{fires}.outputs:engines_out", "thrust_n": f"{fires}.outputs:thrust_out_n"} | {k: f"{fires}.outputs:{k}" for k in ["share_out", "uneven", "since_s", "clock_s"] + LEFT}
    wires |= {k: f"{plume}.outputs:{v}" for k, v in (("jet_widen", "widen"), ("jet_length_m", "length_m"), ("cell_m", "cell_m"), ("fan_power", "fan_power"), ("veil_m", "veil_m"), ("exit_mps", "exit_mps"), ("shock_m", "shock_m"), ("barrel_m", "barrel_m"), ("glow", "glow"), ("nozzle_height_m", "nozzle_height_m"), ("burn_off", "burn_off"))}
    # `veil` names the cloud round the mount.
    if veil: wires |= {"veil": veil}
    # The rings of engines, as the stage's shape has them; each column of `rings` is count, radius, first angle.
    layout = {key: tuple((list(r[k] for r in rings) + [0, 0, 0])[:3]) for k, key in enumerate(("ring_count", "ring_radius_m", "ring_phase"))}
    return volume(W, name, "flame", cylinder(bound*1.01, -room, 0), light, y, wires, lights=True, radius_m=radius, length_m=room, air_length_m=length, bound_m=bound, full_engines=engines, full_thrust_n=thrust, nozzle_m=nozzle, **layout, **more)

REENTRY = "/Stack/Ship/Body/Reentry"
NOSE = 13.6                       # length over which the ship's hull draws in to its tip, for the reentry glow (m)
AIR_OUT = ("density_kgm3", "across_mps", "nose_mps", "back_mps")
def reentry_air(W):
    """ReentryAir.mo: the air stream of the ship's flight in the ship's own axes."""
    names = ["speed_mps", "dynamic_pressure_pa"] + [n for a in AXES for n in (f"velocity_{a}_mps", f"nose_{a}", f"back_{a}")]
    return program("ReentryAir", "../models/ReentryAir.mo", None, None, AIR_OUT, {n: f"{W}/ShipFlight.outputs:{n}" for n in names})

def entry_glow(W):
    """Hot air round the tiled side and behind the ship, the tile at the hottest place, and its glow: the library's."""
    air = {"density": "density_kgm3", "velocity_x": "across_mps", "velocity_y": "nose_mps", "velocity_z": "back_mps"}
    return effect("Reentry", "entry_glow.usda@</EntryGlow>", (0, SHIP["centre"], 0), looks=dict(length_m=SHIP["length"], nose_m=NOSE), variant="longBody",
        Air=values(None, {k: f"{W}/ReentryAir.outputs:{v}" for k, v in air.items()}), Shield=values(None, {"pace": f"{W}/ShipFlight.outputs:pace"}))

def far_vehicle(name, shape, turn, distance, up, height, more, flight):
    """A stage that its flight model moves: shape, flames, and cameras that travel with it. The steel takes
    its frost from the model at `flight`: how full the tanks are, and how thick the air is."""
    cold = "".join(f"custom double inputs:{k}\ndouble inputs:{k}.connect = <{flight}.outputs:{k}>\n" for k in ("propellant_kg", "air_pressure_pa"))
    body = prim("Xform", "Shape", xform(None, (0, turn, 0)) + prim("", FROST[name][3], cold, over=True), refs=shape)
    body += camera("Onboard", (13, 33, 13), (-72, 40, 0), 14) + more
    return prim("Xform", name, xform((0, height, 0)) + prim("Xform", "Body", xform(None, (0, 0, 0)) + body.replace('"Onboard"', f'"{name}Onboard"')) + prim("Xform", "Compass", xform(None, (0, 0, 0))) + camera(f"{name}Track", (0, 0.12*distance + up, distance), (-7, 0, 0), 30).replace("(0.5, 200000)", "(0.5, 100000000)"))

LIFTOFF_JD = 2461396.384688       # Flight 16's liftoff, 21 December 2026 21:13:57 UTC (reference 34), as a Julian date
SITE = (25.996766, -97.158042)    # the mount, degrees north and east
def sun_turn(jd):
    """The turn of a scene's sun light for the real sun over the site at that date: NOAA's solar position
    equations (gml.noaa.gov/grad/solcalc/calcdetails.html). The far scenes also carry the date, and there
    LunCoSim's ephemeris aims the light itself; this keeps the landing scenes, which are flat, in step."""
    t = (jd - 2451545.0)/36525; rad = math.radians
    l0 = (280.46646 + t*(36000.76983 + t*0.0003032)) % 360; m = 357.52911 + t*(35999.05029 - 0.0001537*t); e = 0.016708634 - t*(0.000042037 + 0.0000001267*t)
    c = math.sin(rad(m))*(1.914602 - t*(0.004817 + 0.000014*t)) + math.sin(rad(2*m))*(0.019993 - 0.000101*t) + math.sin(rad(3*m))*0.000289
    lam = l0 + c - 0.00569 - 0.00478*math.sin(rad(125.04 - 1934.136*t))
    eps = 23 + (26 + (21.448 - t*(46.815 + t*(0.00059 - t*0.001813)))/60)/60 + 0.00256*math.cos(rad(125.04 - 1934.136*t))
    dec = math.asin(math.sin(rad(eps))*math.sin(rad(lam))); y = math.tan(rad(eps/2))**2
    eot = 4*math.degrees(y*math.sin(2*rad(l0)) - 2*e*math.sin(rad(m)) + 4*e*y*math.sin(rad(m))*math.cos(2*rad(l0)) - 0.5*y*y*math.sin(4*rad(l0)) - 1.25*e*e*math.sin(2*rad(m)))
    minutes = ((jd + 0.5) % 1)*1440 + eot + 4*SITE[1]; hour = rad(minutes/4 - 180); lat = rad(SITE[0])
    el = math.asin(math.sin(lat)*math.sin(dec) + math.cos(lat)*math.cos(dec)*math.cos(hour))
    az = math.atan2(math.sin(hour), math.cos(hour)*math.sin(lat) - math.tan(dec)*math.cos(lat)) + math.pi     # clockwise from north
    # The light shines along its own -Z; x is east, z is south.
    return (round(-math.degrees(el), 2), round((180 - math.degrees(az) + 180) % 360 - 180, 2), 0)

def far_scene(name, flights, sun, epoch, doc, extra=lambda W: ""):
    """The far flight: a point-mass model places the vehicle over LunCoSim's own Earth."""
    W = "/" + name; V = W + "/Vehicle"
    b = prim("DistantLight", "Sun", f"double3 xformOp:rotateXYZ = {vec(sun_turn(epoch))}\nfloat inputs:shadow:distance = 1500\nfloat lunco:shadow:firstCascadeFarBound = 120\n", refs="@lunco://lighting/sun.usda@</Sun>")
    b += prim("", "SolarSystem", "", refs="@lunco://celestial/solar_system.usda@</SolarSystem>")
    b += prim("Xform", "Starbase", "", refs="@../components/starbase_pad2.usda@</Starbase>")
    stages = ""; carrier = W + ("/Rig/Stack" if name == "Launch" else "/Stack")
    for stage, model, outputs, parameters, inputs, wires, *look in flights:
        b += program(stage + "Flight", f"../models/{model}.mo", parameters, inputs, outputs, {n: f"{W}/{v}" for n, v in wires.items()})
        shape, turn, jet, distance, up, height = look
        # The shape of the flame in the air round the stage; at liftoff the booster's also meets the ground.
        f = f"{W}/{stage}Flight.outputs:"; first = name == "Launch" and stage == "Booster"; below = 22 if stage == "Ship" else 27
        sea = parameter("LaunchFlight", "engine_sea_level_n")/parameter("LaunchFlight", "engine_vacuum_n")*jet[3]/jet[2]
        # The ship's ends on the booster's dome while they are close.
        b += fire(stage + "Fire", f + "engines_lit", f + "thrust_n", 6101 if stage == "Ship" else 6203)
        b += plume(stage + "Plume", f"{W}/{stage}Fire", jet[3]/jet[2], sea, f + "air_pressure_pa", f + ("height_m" if first else "room_m") if name == "Launch" else None, below, None if model == "OrbitCoast" else f + "dynamic_pressure_pa")
        flame = exhaust(f"{carrier}/{stage}/Body", "Glow", jet[0], jet[1], f"{W}/{stage}Flight", jet[2], jet[3], f"{W}/{stage}Plume", f"{W}/{stage}Fire", y=-below, rings=jet[4], space=(700, 1500), steps=72,
            veil=f"{W}/Dust/Growth.outputs:level" if first else None)
        # On the way up through the damp air, fog streams off both frosted hulls; the booster's flight says what air that is.
        if name == "Launch":
            b += fog(W, stage, f"{W}/{stage}Flight", f"{W}/BoosterFlight")
            flame += mist(stage, f"{W}/{stage}FogAir", f"{W}/BoosterFlight") + "".join(vent(n, f"{W}/PadVents", around, y) for n, around, y in PAD_VENTS[stage])
        stages += far_vehicle(stage, shape, turn, distance, up, height, flame + (entry_glow(W) if name == "Return" else "") + (gas_jets(W, stage) if name != "Coast" else ""), f"{W}/{stage}Flight")
    # LunCoSim draws an object that enters another grid cell a step ahead (Hyperdrive task in
    # docs/MODEL.md). One carrier for both stages makes them do that together. In the launch, near
    # enough for single precision, a plain parent keeps the carrier out of the grid.
    b += prim("Xform", "Rig", xform((0, 0, 0)) + prim("Xform", "Stack", xform((0, 0, 0)) + stages)) if name == "Launch" else prim("Xform", "Stack", xform((0, 0, 0)) + stages)
    b += extra(W) + far_shaking(W, name)
    if name == "Launch": b += cloud(f"{W}/BoosterFlight.outputs:thrust_n", f"{W}/BoosterFlight.outputs:height_m", f"{W}/BoosterPlume")
    b += prim("Xform", "Above", xform((0, 0, 0)) + camera("Globe", (0, 9.0e6, 0), (-90, 0, 0), 24).replace("(0.5, 200000)", "(1000, 100000000)"))
    # One camera leaves the ship straight up until the whole Earth is in the picture (mission.rhai moves it); its lens is short, so that the Earth fits from 9000 km.
    b += prim("Xform", "Out", xform((0, 0, 0)) + camera("Pull", (0, 0, 0), (-90, 90, 0), 14).replace("(0.5, 200000)", "(5, 200000000)"))
    # Seen from space the ship is far too small: a copy of it, 12000 times as large, shows where it is and how it points.
    b += prim("Xform", "Marker", xform((0, -6373900, 0)) + prim("Xform", "Model", xform(None, None, (12000, 12000, 12000)), refs=STARSHIP))
    b += prim("Scope", "Display", 'uniform token info:implementationSource = "sourceAsset"\nuniform asset info:sourceAsset = @../scripts/mission.rhai@\nuniform bool lunco:program:realtimeSafe = false\n', ["LunCoProgramAPI"])
    b += camera("Pad", (620, 9, 520), None, 30, (0, 90, 0)) + camera("Close", (150, 5, 215), None, 20, (0, 70, 0))
    b += prim("Camera", "Avatar", "uniform bool lunco:avatar = true\ndouble3 lunco:cameraLookAt = (0, 90, 0)\nfloat focalLength = 24\n" + "float2 clippingRange = (0.5, 100000000)\n" + xform((260, 60, 260)), ["LunCoCameraAPI", "LunCoAvatarAPI"], refs="@lunco://components/cameras/lunar_surface_camera.usda@</LunarSurfaceCamera>")
    head = f"int lunco:anchor:body = 399\ndouble lunco:anchor:lat = 25.996766\ndouble lunco:anchor:lon = -97.158042\ndouble lunco:anchor:height = 2.5\ndouble lunco:time:epochJd = {epoch}\n"
    return layer(name, prim("Xform", name, head + b, ["LunCoAnchorAPI", "LunCoEpochAPI"]), doc)

SUPER_HEAVY, STARSHIP = "@../components/super_heavy.usda@</SuperHeavy>", "@../components/ship.usda@</Ship>"
# Radius and length of the flame of all engines, their number, and their thrust together in vacuum.
BOOSTER_JET = (3.8, 190, 33, 33*parameter("LaunchFlight", "engine_vacuum_n"), BOOSTER_RINGS)
SHIP_JET = (2.3, 110, 6, 3*parameter("ShipFlight", "sea_engine_n") + 3*parameter("ShipFlight", "vacuum_engine_n"), SHIP_RINGS)
RIDE = {"released": "BoosterFlight.outputs:released", "warp": "BoosterFlight.outputs:pace", "carrier_clock_s": "BoosterFlight.outputs:clock_s"}
for _a in "xyz": RIDE |= {f"carrier_{c}": f"BoosterFlight.outputs:{o}" for c, o in ((f"{_a}_m", f"place_{_a}_m"), (f"v{_a}_mps", f"velocity_{_a}_mps"), (f"nose_{_a}", f"nose_{_a}"), (f"heading_{_a}", f"heading_{_a}"))}
def booster_flight(): return ("Booster", "LaunchFlight", outputs("LaunchFlight"), None, {"warp": 0}, {}, SUPER_HEAVY, 0, BOOSTER_JET, 400, 32, 45.5)
def ship_flight(parameters, wires={}, jet=SHIP_JET, model="ShipFlight"): return ("Ship", model, outputs(model), parameters, {} if wires else {"warp": 0}, wires, STARSHIP, 0, jet, 130, 0, 112.8)
def start(clock, place, velocity, **more): return dict(start_clock_s=clock, **{f"start_{a}_m": v for a, v in zip(AXES, place)}, **{f"start_v{a}_mps": v for a, v in zip(AXES, velocity)}, **more)
# The booster's values reach the ship 0.53 steps of 1/60 s late; measured as the ship's distance from
# its place on the stack, which was that share of the way flown in a step all the way to staging.
RIDING = start(-3, (0, 112.8, 0), (0, 0, 0), start_phase=0, carrier_delay_s=0.53/60)
def orbit_elements(clock, place, velocity):
    """The numbers OrbitCoast.mo follows, from a place and a velocity in the scene."""
    dot = lambda a, b: sum(x*y for x, y in zip(a, b)); cross = lambda a, b: (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])
    sl, cl, spin, mu = 0.438321, 0.898819, 7.292115e-5, 3.986004418e14; c, s = math.cos(spin*clock), math.sin(spin*clock)
    def still(v):       # the pad's turning axes to axes that do not turn: pad's meridian at liftoff, east, north
        x, y, z = cl*v[1] + sl*v[2], v[0], sl*v[1] - cl*v[2]
        return (c*x - s*y, s*x + c*y, z)
    p = still((place[0], place[1] + 6373900, place[2])); v = still(velocity); v = (v[0] - spin*p[1], v[1] + spin*p[0], v[2])
    r = math.sqrt(dot(p, p)); h3 = cross(p, v); h = math.sqrt(dot(h3, h3)); node = math.atan2(h3[0], -h3[1])
    n = (math.cos(node), math.sin(node), 0); q = cross([a/h for a in h3], n); e = [a/mu - b/r for a, b in zip(cross(v, h3), p)]
    return dict(start_clock_s=clock, start_momentum=h, start_ex=dot(e, n), start_ey=dot(e, q), start_inclination_rad=math.acos(h3[2]/h), start_node_rad=node, start_angle_rad=math.atan2(dot(p, q), dot(p, n)))
# Where a part starts when its scene is opened on its own: where the tests print that the part before it ended (docs/MODEL.md,
# "Changing the flight"). In the mission sim/scripts/mission.rhai gives the state itself. Only CLIMB always starts from here.
CLIMB = start(389.008, (685200.0, 97294.9, 211059.5), (4131.830, -405.192, 1302.420), start_phase=1, propellant_start_kg=322561,
    start_engines=6, start_thrust_n=parameter("ShipFlight", "ascent_throttle")*SHIP_JET[3])
COAST = orbit_elements(1568.501, (6181505.9, -5165401.8, 2126064.9), (1246.808, -7205.236, 478.984)) | dict(propellant_start_kg=32892)
ENTRY = start(77706.519, (962518.9, -12927152.9, 542039.1), (-7244.455, -1069.294, -146.719), start_phase=4, payload_kg=0, propellant_start_kg=32892)
def test_scene(root, base, script):
    body = prim("Scope", "Verification", prim("Scope", "Observer", f'uniform token info:implementationSource = "sourceAsset"\nuniform asset info:sourceAsset = @../../scripts/tests/{script}.rhai@\n', ["LunCoProgramAPI"]))
    return body, base

def verify(root, base, script, changes, doc):
    body, _ = test_scene(root, base, script)
    over = lambda n, d: prim("", n, "".join(f"custom double {k} = {num(v)}\n" if k.startswith("param") else f"double {k} = {num(v)}\n" for k, v in d.items()), over=True)
    for path, d in changes.items():
        if path[0] != "/": continue
        *outer, last = path[1:].split("/"); changed = over(last, d)
        for name in reversed(outer): changed = prim("", name, changed, over=True)
        body += changed
    changes = {n: d for n, d in changes.items() if n[0] != "/"}
    if changes:
        inner = "".join(over(n, d) for n, d in changes.items() if n != "body")
        body += prim("", "Vehicle", "".join(changes.get("body", [])) + inner, over=True)
    return layer(root, prim("Xform", root, body, refs=f"@../{base}.usda@"), doc)

LAYERS = {
    "sim/components/starbase_pad2.usda": starbase, "sim/components/super_heavy.usda": booster, "sim/components/ship.usda": ship, "sim/components/ship_cut.usda": ship_cut,
    "sim/scenes/booster_catch.usda": lambda: scene("BoosterCatch", BOOSTER, "Flight 16: Booster 23 returns to the Pad 2 arms with one centre engine out."),
    "sim/scenes/ship_catch.usda": lambda: scene("ShipCatch", SHIP, "Flight 16: Ship 43 flips and lands in the Pad 2 arms."),
    "sim/scenes/launch.usda": lambda: far_scene("Launch", [booster_flight(), ship_flight(RIDING, RIDE)], (-27, -44, 0), LIFTOFF_JD, "Flight 16 from liftoff to the start of the booster's landing."),
    "sim/scenes/orbit.usda": lambda: far_scene("Orbit", [ship_flight(CLIMB)], (-27, -44, 0), LIFTOFF_JD + CLIMB["start_clock_s"]/86400, "Flight 16's ship, still burning when the booster is caught, reaches orbit."),
    "sim/scenes/coast.usda": lambda: far_scene("Coast", [ship_flight(COAST, model="OrbitCoast")], (-23, -47, 0), LIFTOFF_JD + COAST["start_clock_s"]/86400, "Flight 16's ship goes round the Earth 14 times, in time-lapse."),
    "sim/scenes/return.usda": lambda: far_scene("Return", [ship_flight(ENTRY, {}, (0.9, 60, 1, parameter("ShipFlight", "sea_engine_n"), SHIP_RINGS[:1]))], (-37, -23, 0), LIFTOFF_JD + ENTRY["start_clock_s"]/86400, "Flight 16's ship from its last orbit to the start of its landing.", reentry_air),
    "sim/scenes/mission_booster_catch.usda": lambda: layer("BoosterCatch", prim("Xform", "BoosterCatch", prim("", "Display", "custom double lunco:param:go_on = 1.0\n", over=True), refs="@booster_catch.usda@"), "The booster's landing as part of the whole mission: the ship's flight to orbit follows."),
    "sim/scenes/tests/verify_launch.usda": lambda: verify("Launch", "launch", "verify_launch", {}, "Liftoff, staging and both stages' flights until the booster lands."),
    "sim/scenes/tests/verify_orbit.usda": lambda: verify("Orbit", "orbit", "verify_orbit", {}, "The ship's climb to orbit."),
    "sim/scenes/tests/verify_coast.usda": lambda: verify("Coast", "coast", "verify_coast", {}, "The 14 orbits between insertion and the deorbit burn."),
    "sim/scenes/tests/verify_missing_tile.usda": lambda: verify("Return", "return", "verify_missing_tile", {REENTRY + "/Shield": {"parameters:tile_fitted": 0}}, "Reentry with a tile missing: the twin must report steel that is too hot."),
    "sim/scenes/tests/verify_return.usda": lambda: verify("Return", "return", "verify_return", {}, "Orbit to the ship's landing."),
    "sim/scenes/tests/verify_turn.usda": lambda: verify("Return", "return", "verify_turn", {"/ShipFlight": {"inputs:warp": 1}}, "The deorbit burn and the turn after it at true speed: gas jets alone turn the ship."),
    "sim/scenes/tests/verify_booster.usda": lambda: verify("BoosterCatch", "booster_catch", "verify_booster", {}, "Booster catch as flown."),
    "sim/scenes/tests/verify_ship.usda": lambda: verify("ShipCatch", "ship_catch", "verify_ship", {}, "Ship catch as flown."),
    "sim/scenes/tests/verify_booster_nominal.usda": lambda: verify("BoosterCatch", "booster_catch", "verify_booster", {n: {"inputs:failed_engines": 0} for n in ("Guidance", "Engines", "EngineGroups")}, "Booster catch with all 13 engines."),
    "sim/scenes/tests/verify_booster_wind.usda": lambda: verify("BoosterCatch", "booster_catch", "verify_booster", {"Aero": {"inputs:wind_x": 12}}, "Booster catch in a 12 m/s crosswind."),
    "sim/scenes/tests/verify_ship_wind.usda": lambda: verify("ShipCatch", "ship_catch", "verify_ship", {"Aero": {"inputs:wind_x": 10}}, "Ship catch in a 10 m/s crosswind."),
    "sim/scenes/tests/verify_ship_light.usda": lambda: verify("ShipCatch", "ship_catch", "verify_ship", {"Engines": {"parameters:dry_mass_kg": 110000}}, "Ship catch at 110 t dry mass, where three engines at lowest throttle push far more than asked and two are too many for the second part."),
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
