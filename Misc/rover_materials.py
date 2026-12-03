"""Paint Rover's sleeve, forearm and short glove on continuous VR texture coordinates."""
import math
import random
import struct
import zlib


def byte(value):
    return max(0, min(255, round(value)))


def write_rgb_png(path, width, height, pixels):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    stride = width * 3
    rows = b"".join(b"\0" + pixels[i:i+stride] for i in range(0, len(pixels), stride))
    path.write_bytes(b"\x89PNG\r\n\x1a\n"
                     + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))


# Axial distances (metres) come from the lean rig's loft stations, measured
# from its shoulder cap. The skin and wrist share the .46 m ring.
ARM_END = .607
RINGS = (0, .05, .11, .18, .26, .34, .39, .46)
SKIN_JOIN_V = .015625 + .36875 * 7 / 9
BRACER_V_START = .515625


def arm_turn(u):
    if u < .5:
        return (u - .015625) / .46875
    return (u - .765625) / .21875


def arm_uv(u, v):
    if u < .5:
        ring = max(0, min(7, (v - .015625) * 9 / .36875))
        i = min(int(ring), len(RINGS) - 2)
        length = RINGS[i] + (RINGS[i+1] - RINGS[i]) * (ring-i)
    else:
        length = .47 + (v - BRACER_V_START) * .137 / .46875
    return (528 + 480 * arm_turn(u)) / 1024, (16 + 976 * length / ARM_END) / 1024


def arm_strip():
    rng = random.Random(1408)
    rows = []
    for y in range(1024):
        along = (y-16) * ARM_END / 976
        row = bytearray()
        for col in range(512):
            # Periodic grain and padding at the seam keep filtering continuous.
            x = (col-16) % 480
            theta = math.tau*x/480
            grain = rng.gauss(0, 1)
            mottling = math.sin(3*theta + 11*along) * math.sin(36*along-theta)
            hem = .242 + .008*math.cos(theta) + .003*math.sin(3*theta)
            cuff = .565 + .003*math.cos(theta)
            if along < hem:
                folds = math.sin(theta*6 + 12*along + .5*math.sin(28*along))
                shade = 7*folds + 4*mottling + 3*grain + 2*math.sin(2.1*(x+y))
                if hem-along < .015:
                    shade += 5
                for offset in (.002, .014):
                    delta = abs(hem-along-offset)
                    shade -= 18*math.exp(-(delta/.0015)**2)
                    if delta < .0007 and x % 8 < 5:
                        shade += 22
                rgb = (68+shade, 65+shade, 49+shade*.83)
            elif along < cuff:
                flex = along-.34-.006*math.cos(2*theta)
                crease = sum(math.exp(-((flex-k)/.0025)**2) for k in (-.008,.004))
                shade = (7*mottling + 5*math.sin(theta-18*along) + 2.5*grain
                         - 9*max(0,math.cos(theta))*crease)
                if grain < -2.65:
                    shade -= 12
                # A shallow diagonal groove divides the forearm flexors. Its
                # relief fades towards both the wrist and the elbow.
                taper = max(0, 1 - ((along-.453)/.115)**2)
                ridge = math.cos(theta - 8*(along-.34))
                shade += taper * (8*ridge - 10*math.exp(-((ridge-.32)/.17)**2))
                warmth = 5*math.exp(-(flex/.035)**2)
                rgb = (120+shade+warmth, 76+shade*.85, 55+shade*.7)
            else:
                welt = along-cuff
                shade = 4*grain + 5*mottling + 2*math.sin(theta*10)
                for offset in (.003, .013, .040):
                    shade -= 11*math.exp(-((welt-offset)/.0013)**2)
                if abs(welt-.009) < .0008 and x % 9 < 5:
                    shade += 16
                rgb = (55+shade, 45+shade, 43+shade)
            r,g,b = map(byte, rgb)
            row.extend((b,g,r,255))
        rows.append(row)
    return rows


def glove_texture(rig, out, palette):
    base = (rig / "hand_rig_00_00.lmp").read_bytes()[8:]
    rng = random.Random(7341)
    clean = bytearray()
    for i, index in enumerate(base):
        x,y = i % 512, i // 512
        # Preserve the sculpted knuckle and finger-joint shading of the VR unwrap.
        relief = (index - 120) * 3.2 if 112 <= index < 128 else -7
        grain = rng.gauss(0, 2.7) + 1.5*math.sin((x+y)*1.5)
        # A rounded, sewn leather reinforcement on the back of the glove.
        dx,dy = abs(x-89)-42, abs(y-99)-49
        edge = math.hypot(max(0,dx),max(0,dy)) + min(0,max(dx,dy)) - 9
        shade = relief + grain
        if edge < 0:
            shade += 7
        shade -= 14*math.exp(-(edge/1.6)**2) if abs(edge)<5 else 0
        if -5 < edge < -3 and (x+y)%9 < 5:
            shade += 16
        clean.extend(map(byte,(55+shade,45+shade,43+shade)))
    for level in range(4):
        skin = (rig / f"hand_rig_{level:02}_00.lmp").read_bytes()[8:]
        pixels = clean.copy()
        for i, (old, damaged) in enumerate(zip(base,skin)):
            if old != damaged:
                pixels[3*i:3*i+3] = palette[3*damaged:3*damaged+3]
        write_rgb_png(out / f"hand_rig_rover_{level:02}_00.png", 512, 512, pixels)
