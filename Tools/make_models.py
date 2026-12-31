# Builds the car and furniture meshes: Blender --background --factory-startup --python Tools/make_models.py
# Authored with y up and x along the car, z across; written as plain buffers for MeshWriter.
import bpy, bmesh, math, os, random, struct
from mathutils import Vector, noise

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Bino", "Resources", "Models")


def place(p):
    return Vector((p[0], -p[2], p[1]))


def new(name, points, faces):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([place(p) for p in points], [], faces)
    mesh.update()
    item = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(item)
    clean(item)
    return item


def clean(item):
    bm = bmesh.new()
    bm.from_mesh(item.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(item.data)
    bm.free()


def apply(item, kind, **values):
    step = item.modifiers.new(kind, kind)
    for key, value in values.items():
        setattr(step, key, value)
    graph = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(item.evaluated_get(graph))
    item.modifiers.clear()
    item.data = mesh
    return item


def copy(item):
    twin = item.copy()
    twin.data = item.data.copy()
    bpy.context.collection.objects.link(twin)
    return twin


def drop(item):
    bpy.data.objects.remove(item)


def block(centre, size, bevel=0.0, segments=3):
    (x, y, z), (a, b, c) = centre, [v / 2 for v in size]
    points = [(x + i * a, y + j * b, z + k * c) for i in (-1, 1) for j in (-1, 1) for k in (-1, 1)]
    item = new("block", points, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)])
    return apply(item, "BEVEL", width=bevel, segments=segments, limit_method="NONE") if bevel else item


# Round bar along z (across) or y (up).
def rod(centre, radius, length, axis="z", sides=20, top=None, bevel=0.0):
    x, y, z = centre
    points, faces = [], []
    for end, r in ((-length / 2, radius), (length / 2, radius if top is None else top)):
        for i in range(sides):
            a = 2 * math.pi * i / sides
            u, v = r * math.cos(a), r * math.sin(a)
            points.append((x + u, y + v, z + end) if axis == "z" else (x + u, y + end, z + v))
    faces = [(i, (i + 1) % sides, sides + (i + 1) % sides, sides + i) for i in range(sides)]
    faces += [tuple(range(sides)), tuple(range(sides, 2 * sides))]
    item = new("rod", points, faces)
    return apply(item, "BEVEL", width=bevel, segments=2, limit_method="ANGLE") if bevel else item


def cut(item, tool, operation="DIFFERENCE", keep=False):
    apply(item, "BOOLEAN", object=tool, operation=operation, solver="EXACT")
    if not keep:
        drop(tool)
    return item


# Skin over cross-sections given for one half; both ends are closed.
def loft(sections, level):
    points, faces, rows = [], [], []
    for section in sections:
        ring = list(section) + [(x, y, -z) for x, y, z in reversed(section) if abs(z) > 1e-4]
        rows.append(len(ring))
        points += ring
    n = rows[0]
    for s in range(len(sections) - 1):
        for i in range(n):
            a, b = s * n + i, s * n + (i + 1) % n
            faces.append((a, b, b + n, a + n))
    faces += [tuple(range(n)), tuple(range((len(sections) - 1) * n, len(sections) * n))]
    return apply(new("loft", points, faces), "SUBSURF", levels=level, render_levels=level)


def car(name, tall):
    # x, half width, sill, shoulder, top of bonnet or boot
    k = 0.14 if tall else 0.0
    stations = [
        (-2.20, 0.70, 0.36, 0.74 + k, 0.86 + k), (-2.10, 0.84, 0.27, 0.80 + k, 0.97 + k), (-1.60, 0.91, 0.22, 0.86 + k, 1.00 + k),
        (-0.60, 0.92, 0.21, 0.86 + k, 0.97 + k), (0.50, 0.92, 0.21, 0.84 + k, 0.95 + k), (1.10, 0.91, 0.21, 0.80 + k, 0.92 + k),
        (1.70, 0.88, 0.23, 0.72 + k, 0.83 + k), (2.08, 0.78, 0.27, 0.62 + k, 0.72 + k), (2.20, 0.60, 0.34, 0.54 + k, 0.61 + k),
    ]
    sections = []
    for x, w, sill, side, top in stations:
        middle = (sill + side) / 2
        sections.append([
            (x, sill, 0), (x, sill, w * 0.86), (x, sill + 0.08, w * 0.98), (x, middle + 0.04, w * 1.0), (x, side, w * 0.965), (x, top - 0.03, w * 0.80), (x, top, 0)
        ])
    body = loft(sections, 2)
    base = 0.93 + k
    roof = 1.44 + k * 2
    ends = [(-2.02, 0), (-1.86, 0.62), (-1.45, 0.98), (-0.5, 1.0), (0.18, 0.97), (0.62, 0.62), (1.18, 0)] if tall else \
           [(-1.86, 0), (-1.42, 0.55), (-0.92, 0.95), (-0.3, 1.0), (0.25, 0.96), (0.68, 0.58), (1.22, 0)]
    cabin = []
    for x, share in ends:
        h = base - 0.06 + (roof - base + 0.06) * share
        low = base - 0.12
        w = 0.80 - 0.02 * abs(x)
        cabin.append([(x, low, 0), (x, low, w), (x, low + (h - low) * 0.45, w * 0.97), (x, low + (h - low) * 0.9, w * 0.80), (x, h, w * 0.60), (x, h + 0.015, 0)])
    house = loft(cabin, 2)

    skin = copy(body)
    apply(skin, "DISPLACE", strength=0.007, mid_level=0.0)

    def patch(centre, size):
        return cut(copy(skin), block(centre, size, 0.02, 2), "INTERSECT")

    front, rear, dark, rim = [], [], [], []
    for side in (-1, 1):
        front.append(patch((2.05, 0.615 + k, side * 0.60), (0.46, 0.075, 0.42)))
        rear.append(patch((-2.12, 0.80 + k, side * 0.60), (0.40, 0.10, 0.50)))
        dark.append(patch((-0.05, 0.27, side * 0.9), (2.1, 0.09, 0.3)))
        dark.append(block((0.78, base + 0.05, side * 0.95), (0.17, 0.11, 0.16), 0.03, 2))
        dark.append(patch((0.02, 0.55 + k, side * 0.92), (0.012, 0.62, 0.3)))
        dark.append(patch((-0.98, 0.60 + k, side * 0.92), (0.012, 0.50, 0.3)))
    dark.append(patch((2.16, 0.40, 0), (0.4, 0.13, 1.0)))
    dark.append(patch((-2.16, 0.34, 0), (0.4, 0.10, 1.2)))
    drop(skin)
    r = 0.345 + (0.02 if tall else 0)
    for x in (-1.33, 1.36):
        cut(body, rod((x, r, 0), r + 0.055, 2.4, sides=28))
        dark.append(rod((x, r, 0), r + 0.05, 1.45, sides=20))
        for side in (-1, 1):
            tyre = rod((x, r, side * 0.79), r, 0.21, sides=28, bevel=0.03)
            dark.append(tyre)
            rim.append(rod((x, r, side * 0.887), r * 0.62, 0.03, sides=24, bevel=0.01))
            for spoke in range(5):
                a = 2 * math.pi * spoke / 5
                hole = rod((x + math.cos(a) * r * 0.37, r + math.sin(a) * r * 0.37, side * 0.9), r * 0.13, 0.014, sides=10)
                dark.append(hole)

    # The roof panel is painted like the body, everything below it is glass.
    first, last = (-1.62, 0.30) if tall else (-0.98, 0.34)
    lid = block(((first + last) / 2, roof, 0), (last - first, 0.24, 1.06), 0.10, 4)
    roof_part = cut(copy(house), lid, "INTERSECT", keep=True)
    glass = cut(house, lid)
    for item, low in ((roof_part, roof - 0.115), (glass, base - 0.10)):
        bm = bmesh.new()
        bm.from_mesh(item.data)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_center_median().z < low or (item is roof_part and f.normal.z < 0.3)], context="FACES")
        bm.to_mesh(item.data)
        bm.free()
    for x in (-0.42,):
        for side in (-1, 1):
            pillar = cut(apply(copy(glass), "SOLIDIFY", thickness=0.012, offset=1), block((x, base + 0.25, side * 0.75), (0.07, 0.75, 0.6)), "INTERSECT")
            dark.append(pillar)
    save(name, {"body": [body, roof_part], "glass": [glass], "dark": dark, "front": front, "rear": rear, "rim": rim}, angle=38)


# Upholstered pad: rounded, swollen, with a seam and a few folds.
def pad(centre, size, radius, puff=0.03, fold=0.006, seed=0, tilt=0.0):
    (a, b, c) = [v / 2 for v in size]
    item = block((0, 0, 0), size, min(radius, a * 0.9, b * 0.9, c * 0.9), 4)
    bm = bmesh.new()
    bm.from_mesh(item.data)
    bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if e.calc_length() > 0.16], cuts=5, use_grid_fill=True)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.normal_update()
    for v in bm.verts:
        x, z, y = v.co.x / a, -v.co.y / c, v.co.z / b
        swell = [(1 - y * y) * (1 - z * z), (1 - x * x) * (1 - z * z), (1 - x * x) * (1 - y * y)]
        n = v.normal
        amount = abs(n.x) * swell[0] + abs(n.z) * swell[1] + abs(n.y) * swell[2]
        ripple = noise.noise(Vector((v.co.x * 3.1 + seed, v.co.y * 3.7, v.co.z * 6 + seed * 2)))
        v.co += n * (puff * max(amount, 0) + fold * ripple)
        if tilt:
            y0, z0 = v.co.z, -v.co.y
            v.co.z = y0 * math.cos(tilt) - z0 * math.sin(tilt)
            v.co.y = -(y0 * math.sin(tilt) + z0 * math.cos(tilt))
        v.co += place(centre)
    bm.to_mesh(item.data)
    bm.free()
    return item


def sofa(width, depth):
    w, d = width, depth
    fabric = [pad((0, 0.25, 0.02), (w - 0.10, 0.20, d - 0.10), 0.05, 0.004, 0.002, 1)]
    for side in (-1, 1):
        fabric.append(pad((side * (w / 2 - 0.085), 0.39, 0.0), (0.17, 0.46, d - 0.02), 0.07, 0.012, 0.004, 3 + side))
    fabric.append(pad((0, 0.50, -d / 2 + 0.11), (w - 0.10, 0.62, 0.18), 0.08, 0.01, 0.004, 9))
    count, span = 2, (w - 0.36)
    for i in range(count):
        x = (i + 0.5) / count * span - span / 2
        fabric.append(pad((x, 0.435, 0.10), (span / count - 0.008, 0.17, d - 0.32), 0.06, 0.028, 0.006, 20 + i))
        fabric.append(pad((x, 0.70, -d / 2 + 0.29), (span / count - 0.02, 0.42, 0.17), 0.08, 0.045, 0.010, 30 + i, -0.16))
    accent = [pad((-span / 2 + 0.24, 0.68, -d / 2 + 0.44), (0.42, 0.42, 0.10), 0.05, 0.05, 0.012, 41, -0.30)]
    linen = [pad((span / 2 - 0.22, 0.66, -d / 2 + 0.45), (0.38, 0.38, 0.10), 0.05, 0.05, 0.012, 47, -0.34)]
    wood = [rod((x * (w / 2 - 0.16), 0.075, z * (d / 2 - 0.12)), 0.014, 0.15, "y", 12, 0.022) for x in (-1, 1) for z in (-1, 1)]
    save("sofa", {"fabric": fabric, "accent": accent, "linen": linen, "wood": wood}, angle=60)


def armchair(w, d):
    accent = [pad((0, 0.30, 0.02), (w - 0.22, 0.16, d - 0.14), 0.05, 0.006, 0.002, 2), pad((0, 0.42, 0.06), (w - 0.28, 0.14, d - 0.24), 0.055, 0.03, 0.006, 5)]
    for side in (-1, 1):
        accent.append(pad((side * (w / 2 - 0.08), 0.42, 0.02), (0.14, 0.40, d - 0.10), 0.065, 0.012, 0.004, 7 + side))
    accent.append(pad((0, 0.62, -d / 2 + 0.15), (w - 0.10, 0.60, 0.17), 0.08, 0.02, 0.006, 12, -0.14))
    wood = [rod((x * (w / 2 - 0.12), 0.11, z * (d / 2 - 0.12)), 0.012, 0.22, "y", 12, 0.02) for x in (-1, 1) for z in (-1, 1)]
    save("armchair", {"accent": accent, "wood": wood}, angle=60)


def chair(w, d):
    fabric = [pad((0, 0.455, 0.02), (w - 0.03, 0.055, d - 0.08), 0.026, 0.014, 0.002, 4)]
    back = pad((0, 0, 0), (w - 0.04, 0.30, 0.045), 0.021, 0.006, 0.001, 6)
    for v in back.data.vertices:
        x, y, z = v.co.x, v.co.z, -v.co.y
        z += 0.9 * x * x - 0.10 * y
        v.co = place((x, y + 0.72, z - d / 2 + 0.035))
    fabric.append(back)
    wood = []
    for x in (-1, 1):
        for z in (-1, 1):
            leg = rod((0, 0, 0), 0.011, 0.44, "y", 12, 0.017)
            for v in leg.data.vertices:
                px, py, pz = v.co.x, v.co.z, -v.co.y
                lean = (0.22 - py) / 0.44
                v.co = place((px + x * (w / 2 - 0.06 + 0.03 * lean), py + 0.22, pz + z * (d / 2 - 0.07 + 0.03 * lean)))
            wood.append(leg)
        wood.append(block((x * (w / 2 - 0.09), 0.56, -d / 2 + 0.045), (0.022, 0.26, 0.018), 0.006, 2))
    save("chair", {"fabric": fabric, "wood": wood}, angle=60)


# Bed with a channelled headboard, a loose duvet and a folded throw.
def bed(w, d):
    fabric = [pad((0, 0.24, 0.04), (w - 0.02, 0.20, d - 0.10), 0.04, 0.004, 0.002, 3)]
    count = 9
    for i in range(count):
        x = (i + 0.5) / count * w - w / 2
        fabric.append(pad((x, 0.62, -d / 2 + 0.07), (w / count - 0.004, 0.86, 0.11), 0.045, 0.012, 0.002, 60 + i))
    white = [pad((0, 0.41, 0.05), (w - 0.08, 0.17, d - 0.14), 0.05, 0.006, 0.003, 5)]
    columns, rows = 56, 48
    points, faces = [], []
    span, length = w + 0.30, d - 0.62
    for r in range(rows + 1):
        for c in range(columns + 1):
            u, v = c / columns - 0.5, r / rows
            x, z = u * span, -d / 2 + 0.68 + v * length
            over, foot = max(0, abs(x) - (w / 2 - 0.05)), max(0, z - (d / 2 - 0.10))
            fall = min(1, over / 0.06) * (over + 0.10) * 1.15 + min(1, foot / 0.06) * (foot + 0.06) * 1.2
            drape = 0.018 * math.sin(z * 17 + 2 * math.sin(z * 5)) * min(1, over / 0.08) * (1 if x > 0 else -1)
            drape_z = 0.016 * math.sin(x * 19) * min(1, foot / 0.06)
            puff = 0.045 * (1 - (2 * u) ** 6) * (1 - (2 * v - 1) ** 8)
            fold = 0.030 * noise.noise(Vector((x * 2.6, z * 3.4, 1.7))) + 0.013 * noise.noise(Vector((x * 7 + z * 4, z * 7, 4.1)))
            squeeze = (w / 2 + 0.02) / (abs(x) + 1e-6) if over > 0.07 else 1
            points.append((x * min(1, squeeze) + drape, 0.515 + puff + fold - fall, min(z, d / 2 - 0.02 + 0.02 * foot) + drape_z))
    n = columns + 1
    faces = [(r * n + c, r * n + c + 1, (r + 1) * n + c + 1, (r + 1) * n + c) for r in range(rows) for c in range(columns)]
    duvet = new("duvet", points, faces)
    apply(duvet, "SOLIDIFY", thickness=0.03, offset=-1)
    linen = [duvet, pad((0, 0.57, -d / 2 + 0.80), (w - 0.06, 0.07, 0.30), 0.034, 0.012, 0.010, 71)]
    accent = [pad((0, 0.575, d / 2 - 0.50), (w + 0.05, 0.05, 0.46), 0.024, 0.010, 0.012, 77)]
    for side in (-1, 1):
        white.append(pad((side * w * 0.235, 0.62, -d / 2 + 0.38), (w * 0.44, 0.16, 0.46), 0.075, 0.05, 0.012, 80 + side, -0.42))
        linen.append(pad((side * w * 0.215, 0.64, -d / 2 + 0.56), (w * 0.36, 0.14, 0.40), 0.065, 0.05, 0.012, 90 + side, -0.62))
    accent.append(pad((0, 0.65, -d / 2 + 0.72), (0.46, 0.13, 0.30), 0.06, 0.04, 0.010, 97, -0.60))
    dark = [block((x * (w / 2 - 0.12), 0.07, z * (d / 2 - 0.16)), (0.05, 0.14, 0.05), 0.006, 2) for x in (-1, 1) for z in (-1, 1)]
    save("bed", {"fabric": fabric, "white": white, "linen": linen, "accent": accent, "dark": dark}, angle=60)


# Strelitzia: long arching stems with broad blades.
def plant():
    random.seed(12)
    stems, blades = [], []
    for i in range(15):
        turn, lean = i * 2.4 + random.uniform(-0.2, 0.2), random.uniform(0.10, 0.62)
        tall, long, wide = random.uniform(0.42, 0.86) * (1.1 - lean * 0.4), random.uniform(0.34, 0.46), random.uniform(0.062, 0.085)
        side = (math.cos(turn), math.sin(turn))
        base = (side[0] * 0.05, 0.36, side[1] * 0.05)

        def path(t):
            out = lean * tall * t * t * 0.75
            return (base[0] + side[0] * out, base[1] + tall * t, base[2] + side[1] * out)

        points, faces = [], []
        for s in range(9):
            p, r = path(s / 8), 0.0075 - 0.003 * s / 8
            points += [(p[0] + r * math.cos(a), p[1], p[2] + r * math.sin(a)) for a in (k * math.pi / 3 for k in range(6))]
        for s in range(8):
            faces += [(s * 6 + k, s * 6 + (k + 1) % 6, s * 6 + 6 + (k + 1) % 6, s * 6 + 6 + k) for k in range(6)]
        stems.append(new("stem", points, faces))
        top, across = path(1), (-side[1], side[0])
        points, rows, cells = [], 14, 6
        rise = 0.9 - lean * 0.9
        for s in range(rows + 1):
            t = s / rows
            half = wide * (math.sin(math.pi * min(1, t * 0.97 + 0.03) ** 0.8) ** 0.75)
            out = long * (t * (0.35 + lean * 0.7) + 0.30 * t * t)
            up = long * (rise * t - (0.35 + 0.8 * lean) * t * t)
            for c in range(cells + 1):
                u = c / cells * 2 - 1
                lift = abs(u) * half * 0.55 + 0.006 * math.sin(t * 24 + u * 3) * abs(u)
                points.append((top[0] + side[0] * out + across[0] * u * half, top[1] + up + lift, top[2] + side[1] * out + across[1] * u * half))
        faces = [(s * (cells + 1) + c, s * (cells + 1) + c + 1, (s + 1) * (cells + 1) + c + 1, (s + 1) * (cells + 1) + c) for s in range(rows) for c in range(cells)]
        blade = new("blade", points, faces)
        apply(blade, "SOLIDIFY", thickness=0.0015, offset=0)
        blades.append(blade)
    pot = [rod((0, 0.18, 0), 0.125, 0.36, "y", 40, 0.165, 0.012)]
    soil = [rod((0, 0.362, 0), 0.145, 0.01, "y", 24)]
    save("plant", {"green": blades + stems, "pot": pot, "dark": soil}, angle=70)


def save(name, parts, angle):
    total, chunks = 0, []
    for part, items in parts.items():
        data, index, seen = [], [], {}
        for item in items:
            mesh = item.data
            for polygon in mesh.polygons:
                polygon.use_smooth = True
            mesh.set_sharp_from_angle(angle=math.radians(angle))
            mesh.calc_loop_triangles()
            normals = mesh.corner_normals
            for triangle in mesh.loop_triangles:
                if triangle.area < 1e-9:
                    continue
                for loop in triangle.loops:
                    p, n = mesh.vertices[mesh.loops[loop].vertex_index].co, normals[loop].vector
                    p, n = (p.x, p.z, -p.y), (n.x, n.z, -n.y)
                    big = max(range(3), key=lambda i: abs(triangle.normal[i]))
                    uv = (p[0], -p[2]) if big == 2 else ((p[2], p[1]) if big == 0 else (p[0], p[1]))
                    key = tuple(round(v, 4) for v in (*p, *n, *uv))
                    if key not in seen:
                        seen[key] = len(seen)
                        data += key
                    index.append(seen[key])
            drop(item)
        total += len(index) // 3
        chunks.append(part.encode().ljust(8, b"\0") + struct.pack("<II", len(seen), len(index)) + struct.pack(f"<{len(data)}f", *data) + struct.pack(f"<{len(index)}I", *index))
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, name + ".mesh"), "wb") as file:
        file.write(struct.pack("<I", len(chunks)) + b"".join(chunks))
    print("MODEL", name, total, "triangles")


for item in list(bpy.data.objects):
    drop(item)
car("sedan", False)
car("suv", True)
sofa(2.1, 0.9)
armchair(0.85, 0.85)
chair(0.45, 0.5)
bed(1.7, 2.1)
plant()
