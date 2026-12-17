"""Fit Rover to QuakeVR's body rig. Run after rover_body.py.
Arguments: rover_body.mdl, upstream directory, output directory, original player_qbj.mdl."""
import ast
import math
from rover_hands import make_hands
from rover_materials import BRACER_V_START, SKIN_JOIN_V, arm_strip, arm_turn, arm_uv, glove_texture
from pathlib import Path
import re
import shutil
import struct
import sys

body, upstream, out = map(Path, sys.argv[1:4])
original = Path(sys.argv[4]) if len(sys.argv) > 4 else upstream.parent / "qbj3/progs/player_qbj.mdl"
rig = upstream / "quakevr/progs"
template = (rig / "vrbody_lean.md5mesh").read_text()
header, mesh = template.split("mesh {", 1)
joints = []
for name, parent, xyz, rotation in re.findall(r'"(\w+)"\s+(-?\d+) \( ([^)]*) \) \( ([^)]*) \)', header):
    joints.append((name, tuple(map(float, xyz.split())), tuple(map(float, rotation.split()))))

verts, weights, tris = [], [], []
# Join the bare forearm and wrist into one surface. The original bracer's
# raised rim cuts across the middle of Rover's exposed skin.
source_weights = re.findall(r'weight \d+ (\d+) ([\d.]+) \( ([^)]*) \)', mesh)
indices = {}
skin_join = {}
bracer_start = {}
for index, uv, start, count in re.findall(r'vert (\d+) \( ([^)]*) \) (\d+) (\d+)', mesh):
    ws = source_weights[int(start):int(start) + int(count)]
    if not any(joints[int(j)][0].startswith(("upperarm", "fore", "wrist", "hand", "clavicle")) for j, _, _ in ws):
        continue
    index = int(index)
    u, v = map(float, uv.split())
    joint = joints[int(ws[0][0])][0]
    ring_key = joint[-1], round(12 * arm_turn(u))
    # Both discarded end caps are centered in their UV tiles and weighted
    # to the second and third forearm twist joints.
    if joint.startswith("foretwist2_") and (u, v) in ((.25, .2), (.875, .75)):
        continue
    if u > .5 and math.isclose(v, BRACER_V_START, abs_tol=1e-6):
        bracer_start[index] = ring_key
        continue
    if u < .5 and v > SKIN_JOIN_V + 1e-6:
        continue
    if u < .5 and math.isclose(v, SKIN_JOIN_V, abs_tol=1e-6):
        skin_join[ring_key] = len(verts)
    indices[index] = len(verts)
    arm_u, arm_v = arm_uv(u, v)
    verts.append((arm_u, arm_v, len(weights), len(ws)))
    weights.extend((int(j), float(b), tuple(map(float, p.split()))) for j, b, p in ws)
assert len(bracer_start) == len(skin_join) == 2 * 13
indices.update((index, skin_join[key]) for index, key in bracer_start.items())
for face in re.findall(r'tri \d+ (\d+) (\d+) (\d+)', mesh):
    corners = tuple(map(int, face))
    if all(i in indices for i in corners):
        tris.append(tuple(indices[i] for i in corners))

d = body.read_bytes()
scale = struct.unpack_from("<3f", d, 8)
origin = struct.unpack_from("<3f", d, 20)
_, width, height, nv, nt = struct.unpack_from("<5i", d, 48)
assert (width, height) == (512, 256)
st = 88 + width * height
faces = st + 12 * nv
# Frame 12 is stand1. Undo the old camera offset and centre the staggered feet.
frame = faces + 16 * nt + 12 * (28 + 4 * nv) + 28

def cross(a, b):
    return tuple(a[(i+1)%3]*b[(i+2)%3] - a[(i+2)%3]*b[(i+1)%3] for i in range(3))

def rover_vertex(i, back, head=False):
    seam, s, t = struct.unpack_from("<3i", d, st + i * 12)
    x, y, z = [origin[k] + scale[k]*d[frame + 4*i+k] for k in range(3)]
    side = "l" if y > 0 else "r"
    leg = min(1, max(0, (3-z)/18))
    pos = ((x + 7 - leg*(5 if y > 0 else -7))*.85,
           y * (.80 - .18*leg), (z + 24)*.83)
    # Smoothly transfer influence between adjacent anatomical landmarks.
    chain = [(2, "foot_"+side), (7, "calf_"+side), (14, "calf_"+side),
             (19, "thigh_"+side), (22, "thigh_"+side), (25, "pelvis"),
             (28, "spine"), (34, "chest")]
    ws = [(chain[-1][1], 1)]
    for (lo, a), (hi, b) in zip(chain, chain[1:]):
        if pos[2] <= hi:
            f = max(0, (pos[2]-lo)/(hi-lo))
            ws = [(a, 1)] if a == b else [(a, 1-f), (b, f)]
            break
    # Keep the entire separate head rigid so it collapses to one point in
    # the eyes' pose. The preview and shadow poses restore its full scale.
    if head:
        ws = [("head", 1)]
    start = len(weights)
    for name, bias in ws:
        if bias <= 0:
            continue
        j = next(k for k, joint in enumerate(joints) if joint[0] == name)
        _, center, q = joints[j]
        p = tuple(a-b for a,b in zip(pos, center))
        # Inverse MD5 bind rotation (MD5 stores the negative quaternion root).
        w = math.sqrt(max(0, 1-sum(a*a for a in q)))
        t1 = cross(q, p)
        t2 = cross(q, t1)
        weights.append((j, bias, tuple(a+2*(w*b+c) for a,b,c in zip(p,t1,t2))))
    verts.append(((s + (width//2 if seam and back else 0) + .5)/1024,
                  (t+.5)/1024, start, len(weights)-start))
    return len(verts)-1

# rover_body.py retains all vertices and UVs but strips disconnected faces.
# Recover only the head island from the matching QBJ3 model.
full = original.read_bytes()
full_nt, = struct.unpack_from("<i", full, 64)
if nv != 1976 or full[48:64] != d[48:64] or full[88:faces] != d[88:faces] or full[faces+16*full_nt:] != d[faces+16*nt:]:
    raise ValueError("Expected the matching QBJ3 player model")
head_ids = set(range(977, 1252))
head_faces = [f for f in struct.iter_unpack("<4i", full[faces:faces+16*full_nt])
              if f[1] in head_ids]
if {i for f in head_faces for i in f[1:]} != head_ids:
    raise ValueError("Unexpected QBJ3 head topology")
body_faces = list(struct.iter_unpack("<4i", d[faces:faces+16*nt]))
corners = {}
for face, (front, *ids) in enumerate(body_faces + head_faces):
    tri = []
    for i in ids:
        key = i, not front
        if key not in corners:
            corners[key] = rover_vertex(*key, head=face >= nt)
        tri.append(corners[key])
    tris.append(tri)

with (out/"vrbody.md5mesh").open("w", newline="\n") as f:
    f.write(header + 'mesh {\n shader "rover_vr"\n')
    f.write(f" numverts {len(verts)}\n")
    for i,(u,v,start,count) in enumerate(verts):
        f.write(f" vert {i} ( {u:.7f} {v:.7f} ) {start} {count}\n")
    f.write(f" numtris {len(tris)}\n")
    for i,(a,b,c) in enumerate(tris):
        f.write(f" tri {i} {a} {b} {c}\n")
    f.write(f" numweights {len(weights)}\n")
    for i,(j,b,(x,y,z)) in enumerate(weights):
        f.write(f" weight {i} {j} {b:.7f} ( {x:.6f} {y:.6f} {z:.6f} )\n")
    f.write("}\n")

palette_src = (upstream/"Misc/quakevr/mdlpolish.py").read_text()
palette = bytes.fromhex(ast.literal_eval(re.search(r'PALETTE_HEX = (\(.*?\))', palette_src, re.S)[1]))
bgra = [palette[i:i+3][::-1] + b'\xff' for i in range(0,768,3)]
# Preserve the original torso tile at its native texel density and give the
# whole arm a dedicated 480 by 976 wrap. Extend the torso edge into the gutter.
strip = arm_strip()
atlas = bytearray(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, 1024, 1024, 32, 8))
for row in reversed(range(1024)):
    start = 88 + min(row,height-1)*width
    atlas.extend(b"".join(bgra[c] for c in d[start:start+width]))
    atlas.extend(strip[row])
(out/"rover_vr_00_00.tga").write_bytes(atlas)
for name in ("vrbody.mdl", "vrbody.md5anim", "hand_rig.mdl", "hand_rig.md5anim"):
    shutil.copyfile(rig/name, out/name)

make_hands(rig, out)
glove_texture(rig, out, palette)
