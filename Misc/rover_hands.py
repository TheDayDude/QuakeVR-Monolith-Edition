"""Rover's first-person glove materials and articulated hand shape."""
import re
import struct


def make_hands(rig, out):
    mesh = (rig / "hand_rig.md5mesh").read_text()
    # The palm has an identity bind transform. Thin its depth about the
    # palm centre. Each finger's joint-local origin lies on its centreline.
    def shape(match):
        prefix, joint, xyz = match.groups()
        x, y, z = map(float, xyz.split())
        if int(joint) == 0:
            y = -1.65 + (y + 1.65) * .86
        else:
            y *= .87
            z *= .91
        return f"{prefix}( {x:.8f} {y:.8f} {z:.8f} )"

    mesh = re.sub(r"(weight \d+ (\d+) [\d.]+ )\( ([^)]*) \)", shape, mesh)
    mesh = mesh.replace('shader "hand_rig"', 'shader "hand_rig_rover"')
    (out / "hand_rig.md5mesh").write_text(mesh, newline="\n")

    # The split palm/finger renderer and the legacy single hand use MDL skins.
    leather = bytes(16 + (i - 112) // 2 if 112 <= i < 128 else i for i in range(256))
    for model in [rig / "hand.mdl", rig / "hand_base.mdl", *rig.glob("finger_*.mdl")]:
        data = bytearray(model.read_bytes())
        count, width, height = struct.unpack_from("<3i", data, 48)
        start = 84
        for _ in range(count):
            if struct.unpack_from("<i", data, start)[0]:
                raise ValueError(f"Unexpected grouped skin in {model}")
            start += 4
            end = start + width * height
            data[start:end] = data[start:end].translate(leather)
            start = end
        (out / model.name).write_bytes(data)
