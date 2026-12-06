"""Build body-relative Monolith weapon models from the unscaled source assets."""
import argparse
import math
import struct
from pathlib import Path

# Relative to each authored model. Shared reload parts use the same factor.
GROUPS = (
    (0.38, ("v_pistol", "pistol_mag")),
    (0.65, ("v_mvrnail", "mvr_nailmag", "v_plasmatrench", "plasmatrench_mag")),
    (0.70, ("v_spiker", "spikermag", "v_trenchgun", "trenchgun_mag", "v_mvrflak", "mvr_flakshell")),
    (0.55, ("v_mvrrebar", "mvr_rebarbundle", "v_quadlauncher")),
    (0.60, ("v_mvrmmml", "mvr_mmmlrack", "v_mvrgren", "mvr_canister")),
    (0.62, ("v_mvrwrench",)),
    (0.80, ("v_trenchmace", "v_greatsword", "v_mvrinvoker")),
)


def floats(data, offset, count, factor):
    fmt = f"<{count}f"
    values = struct.unpack_from(fmt, data, offset)
    struct.pack_into(fmt, data, offset, *(v * factor for v in values))


def scaled_model(path, factor):
    data = bytearray(path.read_bytes())
    if data[:4] == b"IDPO":
        # Vertex decoding scale, origin, radius and eye position, for every frame.
        floats(data, 8, 10, factor)
        return data
    if data[:4] != b"IDP3":
        raise ValueError(f"Unknown model format in {path}")
    frames, tags, surfaces = struct.unpack_from("<3i", data, 76)
    frame, tag, surface = struct.unpack_from("<3i", data, 92)
    for i in range(frames):
        floats(data, frame + 56*i, 10, factor)
    for i in range(frames*tags):
        floats(data, tag + 112*i + 64, 3, factor)
    for _ in range(surfaces):
        count, _, vertices = struct.unpack_from("<3i", data, surface + 72)
        xyz, end = struct.unpack_from("<2i", data, surface + 100)
        for i in range(count*vertices):
            pos = surface + xyz + i*8
            point = struct.unpack_from("<3h", data, pos)
            struct.pack_into("<3h", data, pos, *(round(v*factor) for v in point))
        surface += end
    return data


def tracked_pistol(data):
    """Retain the animated gun and magazine, removing the two legacy arm meshes."""
    skins, width, height, count, triangles, frames = struct.unpack_from("<6i", data, 48)
    uv = 84 + skins * (4 + width * height)
    tri = uv + count * 12
    start = tri + triangles * 16
    faces = list(struct.iter_unpack("<4i", data[tri:start]))
    pose = start + 28
    points = [bytes(data[pose + i*4:pose + i*4 + 3]) for i in range(count)]
    neighbors = {}
    for _, a, b, c in faces:
        vertices = [points[i] for i in (a, b, c)]
        for v in vertices:
            neighbors.setdefault(v, set()).update(vertices)
    scale = struct.unpack_from("<3f", data, 8)
    origin = struct.unpack_from("<3f", data, 20)
    arms = set()
    while neighbors:
        component = {next(iter(neighbors))}
        todo = list(component)
        for v in todo:
            new = neighbors.pop(v) - component
            component.update(new)
            todo.extend(new)
        # Only the arms extend behind the rear of the slide, including the wrist.
        if min(p[0] * scale[0] + origin[0] for p in component) < 0:
            arms.update(component)
    kept = [i for i in range(count) if points[i] not in arms]
    remap = {v: i for i, v in enumerate(kept)}
    faces = [(f, remap[a], remap[b], remap[c]) for f,a,b,c in faces if a in remap]
    if len(kept) == count or not faces:
        raise ValueError("Could not isolate the pistol from its glove meshes")
    out = bytearray(data[:uv])
    struct.pack_into("<2i", out, 60, len(kept), len(faces))
    struct.pack_into("<3f", out, 20, *(o-p for o,p in zip(origin,(10,-3.4,-7))))
    for i in kept:
        out.extend(data[uv+12*i:uv+12*i+12])
    for face in faces:
        out.extend(struct.pack("<4i", *face))
    for frame in range(frames):
        pos = start + frame * (28+count*4)
        if struct.unpack_from("<i",data,pos)[0]:
            raise ValueError("Grouped pistol frame")
        out.extend(data[pos:pos+28])
        for i in kept:
            out.extend(data[pos+28+i*4:pos+32+i*4])
    return out



def proportioned_pistol(data):
    """Shorten the lower grip and extend the muzzle, about the existing grip.

    Carry each rest-pose correction through the authored animation's rotation.
    The magazine has its own rotation during reloads. Keep the header origin
    fixed because the VR renderer applies the user's scale about that origin.
    UVs, vertex order, grip offsets and the rear slide contact stay intact.
    """
    skins, width, height, count, triangles, frames = struct.unpack_from("<6i", data, 48)
    tri = 84 + skins * (4 + width * height) + count * 12
    start = tri + triangles * 16
    stride = 28 + count * 4
    scale = struct.unpack_from("<3f", data, 8)
    origin = struct.unpack_from("<3f", data, 20)
    poses = [
        [tuple(data[start + frame * stride + 28 + i * 4 + j] * scale[j] + origin[j]
               for j in range(3)) for i in range(count)]
        for frame in range(frames)
    ]
    rest = poses[0]

    def subtract(a, b):
        return tuple(x - y for x, y in zip(a, b))

    def dot(a, b):
        return sum(x * y for x, y in zip(a, b))

    def cross(a, b):
        return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])

    def normalize(v):
        length = math.sqrt(dot(v, v))
        if length < 1e-6:
            raise ValueError("Degenerate pistol animation reference")
        return tuple(x / length for x in v)

    def references(indices):
        a = min(indices)
        b = max(indices, key=lambda i: dot(subtract(rest[i], rest[a]), subtract(rest[i], rest[a])))
        axis = subtract(rest[b], rest[a])
        c = max(indices, key=lambda i: dot(cross(axis, subtract(rest[i], rest[a])), cross(axis, subtract(rest[i], rest[a]))))
        return a, b, c

    def basis(points, indices):
        a, b, c = (points[i] for i in indices)
        x = normalize(subtract(b, a))
        z = normalize(cross(x, subtract(c, a)))
        return x, cross(z, x), z

    # Weld the authored UV seams to identify the detachable magazine. Its base
    # is the lowest connected part of the resting gun.
    neighbors = {}
    for _, a, b, c in struct.iter_unpack("<4i", data[tri:start]):
        points = [rest[i] for i in (a, b, c)]
        for point in points:
            neighbors.setdefault(point, set()).update(points)
    lowest = min(rest, key=lambda p: p[2])
    magazine = {lowest}
    pending = [lowest]
    for point in pending:
        for neighbor in neighbors[point] - magazine:
            magazine.add(neighbor)
            pending.append(neighbor)
    mag_indices = {i for i, point in enumerate(rest) if point in magazine}
    body_refs = references([i for i, point in enumerate(rest) if point[0] < 0 and point[2] < 2.3])
    mag_refs = references(mag_indices)
    rest_bases = (basis(rest, body_refs), basis(rest, mag_refs))
    corrections = [(max(0, p[0] - 2.0) * 0.16, 0.0, -min(0, p[2]) * 0.40) for p in rest]
    # Frames 65 onward are the flat-screen twirl, disabled for tracked weapons.
    # Its exaggerated rotations exceed the fixed grip-centered encoding range.
    for frame, points in enumerate(poses[:65]):
        bases = (basis(points, body_refs), basis(points, mag_refs))
        for i, point in enumerate(points):
            part = int(i in mag_indices)
            local = [dot(corrections[i], axis) for axis in rest_bases[part]]
            delta = [sum(local[k] * bases[part][k][j] for k in range(3)) for j in range(3)]
            points[i] = tuple(point[j] + delta[j] for j in range(3))

    # Preserve the existing quantization where possible. Never clip an animated
    # vertex when the extended muzzle needs more range.
    for frame, points in enumerate(poses):
        if any(point[j] < origin[j] - 1e-5 for point in points for j in range(3)):
            raise ValueError(f"Reshaped pistol frame {frame} min {tuple(min(p[j] for p in points) for j in range(3))} exceeds origin {origin}")
    scale = tuple(max(scale[j], (max(p[j] for points in poses for p in points) - origin[j]) / 255)
                  for j in range(3))
    out = bytearray(data)
    struct.pack_into("<3f", out, 8, *scale)
    for frame, points in enumerate(poses):
        at = start + frame * stride
        packed = [tuple(round((p[j] - origin[j]) / scale[j]) for j in range(3)) for p in points]
        for j in range(3):
            out[at + 4 + j] = min(p[j] for p in packed)
            out[at + 8 + j] = max(p[j] for p in packed)
        for i, point in enumerate(packed):
            out[at + 28 + i * 4:at + 31 + i * 4] = bytes(point)
    return out


def cut_pistol_port(vertices, faces):
    """Cut the marked top/right opening out of the moving slide."""
    planes = ((0, 2.05, 1), (0, 3.65, -1), (1, 0.20, -1), (2, 3.28, 1))
    clipped = []

    def polygon_faces(front, polygon):
        for i in range(1, len(polygon) - 1):
            clipped.append((front, polygon[0], polygon[i], polygon[i + 1]))

    for front, a, b, c in faces:
        inside = [a, b, c]
        for axis, limit, sign in planes:
            if not inside:
                break
            outside, next_inside = [], []
            for a, b in zip(inside, inside[1:] + inside[:1]):
                va, vb = vertices[a], vertices[b]
                da, db = (va[axis] - limit) * sign, (vb[axis] - limit) * sign
                (next_inside if da >= 0 else outside).append(a)
                if (da >= 0) != (db >= 0):
                    fraction = da / (da - db)
                    edge = tuple(x + (y - x) * fraction for x, y in zip(va, vb))
                    index = len(vertices)
                    vertices.append(edge)
                    next_inside.append(index)
                    outside.append(index)
            polygon_faces(front, outside)
            inside = next_inside

        # Give the cut metal thickness, with an inward-facing surface at each
        # exposed edge. Edges across source triangles are not part of the rim.
        for a, b in zip(inside, inside[1:] + inside[:1]):
            va, vb = vertices[a], vertices[b]
            if not any(abs(va[axis] - limit) < 1e-6 and abs(vb[axis] - limit) < 1e-6
                       for axis, limit, _ in planes):
                continue
            inner = []
            for x, y, z, u, v, normal in (va, vb):
                inner.append(len(vertices))
                vertices.append((x, y * 0.83, z - 0.20, u, v, normal))
            polygon_faces(front, [a, b, inner[1], inner[0]])
    return clipped


def pistol_chamber(vertices, faces, interior_uv):
    """Add the fixed chamber hood and the recessed receiver under the slide."""
    def box(low, high, uv_low, uv_high):
        start = len(vertices)
        corners = ((0, 0, 0), (1, 0, 0), (1, 1, 0), (0, 1, 0),
                   (0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1))
        quads = ((0, 1, 2, 3), (0, 4, 5, 1), (1, 5, 6, 2),
                 (2, 6, 7, 3), (3, 7, 4, 0), (4, 7, 6, 5))
        normals = (84, 104, 52, 32, 143, 5)
        u, v = uv_low
        edge_u, edge_v = uv_high
        for i, quad in enumerate(quads):
            textures = ((u, v), (edge_u, v), (edge_u, edge_v), (u, edge_v))
            for index, uv in zip(quad, textures):
                xyz = tuple(high[j] if side else low[j] for j, side in enumerate(corners[index]))
                vertices.append((*xyz, *uv, normals[i]))
            a = start + i*4
            faces.extend(((1, a, a+1, a+2), (1, a, a+2, a+3)))

    box((2.17, -0.42, 2.96), (3.42, 0.20, 3.98), (189, 127), (205, 161))
    box((0.72, -0.61, 2.57), (3.59, 0.58, 3.07), interior_uv, interior_uv)
    box((0.72, 0.27, 3.07), (3.59, 0.56, 3.38), interior_uv, interior_uv)
    box((0.72, -0.56, 3.07), (0.94, 0.29, 3.50), interior_uv, interior_uv)


def pistol_round(destination):
    """Build a compact live-round pickup with distinct brass and copper colors."""
    palette = (115, 109, 106, 105)
    rings = ((-0.49, 0.15), (-0.41, 0.18), (0.12, 0.18),
             (0.32, 0.15), (0.49, 0.055))
    sides = 8
    points = [(x, radius*math.cos(2*math.pi*i/sides), radius*math.sin(2*math.pi*i/sides))
              for x, radius in rings for i in range(sides)]
    triangles = []
    for band in range(len(rings) - 1):
        for side in range(sides):
            a = band * sides + side
            b = band * sides + (side + 1) % sides
            triangles.extend(((band, a, b+sides, b), (band, a, a+sides, b+sides)))
    for side in range(1, sides - 1):
        triangles.extend(((0, 0, side, side+1), (3, 4*sides, 4*sides+side+1, 4*sides+side)))

    out = bytearray(struct.pack("<4sI10f8if", b"IDPO", 6, *([1/128]*3), -1, -1, -1, 1, 0, 0, 0,
                                1, 16, 4, len(triangles)*3, len(triangles), 1, 0, 0, 1))
    out.extend(struct.pack("<i", 0))
    out.extend(bytes(color for _ in range(4) for color in palette for _ in range(4)))
    for material, *_ in triangles:
        out.extend(struct.pack("<3i", 0, material*4+1, 1) * 3)
    for i in range(len(triangles)):
        out.extend(struct.pack("<4i", 1, i*3, i*3+1, i*3+2))
    out.extend(struct.pack("<i4s4s16s", 0, bytes((64, 104, 104, 0)), bytes((192, 152, 152, 0)), b"round"))
    for _, *face in triangles:
        for index in face:
            out.extend(bytes((*[round((p + 1)*128) for p in points[index]], 5)))
    (destination / "mvr_pistol_round.mdl").write_bytes(out)


def pistol_parts(data, destination):
    """Split the authored slide from the frame for continuous manual travel.

    Frame 12 moves the slide further back than the receiver. Classify connected
    triangle components by that motion, preserving UVs and the gun's header.
    Manual parts use the rest pose so the legacy recoil never moves the grip.
    """
    skins, width, height, vertices, triangles, frames = struct.unpack_from("<6i", data, 48)
    uv = 84 + skins * (4 + width * height)
    tri = uv + vertices * 12
    start = tri + triangles * 16
    stride = 28 + vertices * 4
    faces = list(struct.iter_unpack("<4i", data[tri:start]))
    neighbors = {i: set() for i in range(vertices)}
    for _, a, b, c in faces:
        for vertex in (a, b, c):
            neighbors[vertex].update((a, b, c))
    slide = set()
    scale_x = struct.unpack_from("<f", data, 8)[0]
    while neighbors:
        component = {next(iter(neighbors))}
        pending = list(component)
        for vertex in pending:
            for neighbor in neighbors.pop(vertex):
                if neighbor not in component:
                    component.add(neighbor)
                    pending.append(neighbor)
        displacement = sum(
            (data[start + 12 * stride + 28 + i * 4] - data[start + 28 + i * 4]) * scale_x
            for i in component
        ) / len(component)
        if displacement < -2.5:
            slide.update(component)
    if not slide or len(slide) == vertices:
        raise ValueError("Could not separate the pistol slide from its receiver")
    scale = struct.unpack_from("<3f", data, 8)
    origin = struct.unpack_from("<3f", data, 20)
    skin = data[88:88 + width * height]

    def metal_uv(shade):
        # Sample neutral metal tones from the existing skin, away from its edge.
        pixel = next(i for i, color in enumerate(skin)
                     if color == shade and 2 < i % width < width - 3 and 2 < i // width < height - 3)
        return pixel % width, pixel // width

    for name, selected in (("slide", slide), ("body", set(range(vertices)) - slide)):
        kept = sorted(selected)
        remap = {old: new for new, old in enumerate(kept)}
        part_faces = [(f, remap[a], remap[b], remap[c]) for f, a, b, c in faces if a in selected]
        points = []
        for i in kept:
            xyz = tuple(origin[j] + scale[j]*data[start + 28 + i*4 + j] for j in range(3))
            _, u, v = struct.unpack_from("<3i", data, uv + i*12)
            points.append((*xyz, u, v, data[start + 31 + i*4]))
        if name == "slide":
            part_faces = cut_pistol_port(points, part_faces)
        else:
            pistol_chamber(points, part_faces, metal_uv(4))

        write_pistol_part(data, destination, name, points, part_faces, uv, start, frames, origin, scale)
        if name == "body":
            # Flatten the baked round down to the feed surface and give
            # those faces the interior metal texture.
            round_uvs = {
                frozenset(((939, 135), (941, 145), (915, 149))),
                frozenset(((939, 135), (915, 149), (909, 143))),
                frozenset(((1125, 239), (1119, 247), (1111, 241))),
                frozenset(((986, 116), (956, 112), (962, 104))),
                frozenset(((986, 116), (962, 104), (986, 108))),
            }
            empty_faces = []
            interior_uv = metal_uv(4)
            for face, *indices in part_faces:
                if frozenset(points[i][3:5] for i in indices) in round_uvs:
                    first = len(points)
                    floor = min(points[i][2] for i in indices)
                    points.extend((*points[i][:2], floor, *interior_uv, points[i][5]) for i in indices)
                    indices = range(first, first + 3)
                empty_faces.append((face, *indices))
            if sum(a != b for a, b in zip(part_faces, empty_faces)) != len(round_uvs):
                raise ValueError("Could not isolate the pistol's baked chamber round")
            write_pistol_part(data, destination, "body_empty", points, empty_faces,
                              uv, start, frames, origin, scale)


def write_pistol_part(data, destination, name, points, part_faces, uv, start, frames, origin, scale):
    packed = [bytes((*[round((p[j] - origin[j])/scale[j]) for j in range(3)], round(p[5])))
              for p in points]
    part_faces = [(f, a, b, c) for f, a, b, c in part_faces
                  if len({packed[a][:3], packed[b][:3], packed[c][:3]}) == 3]
    out = bytearray(data[:uv])
    struct.pack_into("<2i", out, 60, len(points), len(part_faces))
    for _, _, _, u, v, _ in points:
        out.extend(struct.pack("<3i", 0, round(u), round(v)))
    for face in part_faces:
        out.extend(struct.pack("<4i", *face))
    for _ in range(frames):
        out.extend(data[start:start + 28])
        out.extend(b"".join(packed))
    (destination / f"mvr_pistol_{name}.mdl").write_bytes(out)


def pistol_magazine(data):
    """Use the seated magazine's actual mesh and texture for the loose part."""
    skins, width, height, count, triangles, _ = struct.unpack_from("<6i", data, 48)
    uv = 84 + skins * (4 + width * height)
    tri = uv + count * 12
    start = tri + triangles * 16
    points = [tuple(data[start + 28 + i*4:start + 31 + i*4]) for i in range(count)]
    faces = list(struct.iter_unpack("<4i", data[tri:start]))
    neighbors = {}
    for _, a, b, c in faces:
        for i in (a, b, c):
            neighbors.setdefault(points[i], set()).update(points[j] for j in (a, b, c))
    selected = {min(points, key=lambda p: p[2])}
    pending = list(selected)
    for point in pending:
        for neighbor in neighbors[point] - selected:
            selected.add(neighbor)
            pending.append(neighbor)
    kept = [i for i, point in enumerate(points) if point in selected]
    if not kept or len(kept) == count:
        raise ValueError("Could not isolate the seated pistol magazine")
    remap = {old: new for new, old in enumerate(kept)}
    faces = [(f, remap[a], remap[b], remap[c]) for f, a, b, c in faces if a in remap]
    out = bytearray(data[:uv])
    struct.pack_into("<3i", out, 60, len(kept), len(faces), 1)
    scale = struct.unpack_from("<3f", data, 8)
    center = [(min(p[j] for p in selected) + max(p[j] for p in selected)) / 2 for j in range(3)]
    struct.pack_into("<3f", out, 20, *(-center[j] * scale[j] for j in range(3)))
    for i in kept:
        out.extend(data[uv + i*12:uv + (i+1)*12])
    for face in faces:
        out.extend(struct.pack("<4i", *face))
    out.extend(data[start:start+28])
    for i in kept:
        out.extend(data[start+28+i*4:start+32+i*4])
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    dest = parser.parse_args().destination
    repo = Path(__file__).resolve().parents[1]
    for factor, names in GROUPS:
        for name in names:
            for ext in (".mdl", ".md3"):
                filename = name + ext
                source = repo / "mvr/progs" / filename
                if not source.exists():
                    source = repo.parent / "monolith_devkit/progs" / filename
                if source.exists():
                    (dest / filename).write_bytes(scaled_model(source, factor))
                elif ext == ".mdl":
                    raise FileNotFoundError(filename)


    # The jointed-hand solver reads Quake alias triangles for contact.
    for original, tracked in (("v_trenchmace","v_mvrmace"), ("v_greatsword","v_mvrsword")):
        (dest / (tracked+".mdl")).write_bytes((dest / (original+".mdl")).read_bytes())
    pistol = proportioned_pistol(tracked_pistol((dest / "v_pistol.mdl").read_bytes()))
    (dest / "v_mvrpistol.mdl").write_bytes(pistol)
    pistol_parts(pistol, dest)
    pistol_round(dest)
    # Match the VR live round's length (0.984 units) with the 4.594-unit brass mesh.
    casing = repo.parent / "monolith_devkit/progs/bullet_casing.mdl"
    (dest / "mvr_pistol_casing.mdl").write_bytes(scaled_model(casing, 0.984375 / 4.59403))
    (dest / "pistol_mag.mdl").write_bytes(pistol_magazine(pistol))


if __name__ == "__main__":
    main()
