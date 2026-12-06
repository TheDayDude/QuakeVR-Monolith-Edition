"""Build removable box magazines and bolt frames from the extracted soldier guns."""
import struct
from pathlib import Path

def read(path, frame=0):
    b = path.read_bytes()
    skins,w,h,n,t,frames = struct.unpack_from('<6i',b,48)
    assert skins == 1 and frames <= 2 and (w,h) == (512,256)
    scale = struct.unpack_from('<3f',b,8)
    origin = struct.unpack_from('<3f',b,20)
    uv = 88+w*h
    tri = uv+n*12
    fr = tri+t*16+28+frame*(28+n*4)
    pts = [tuple(b[fr+i*4+j]*scale[j]+origin[j] for j in range(3)) for i in range(n)]
    return b[:84],b[88:uv],pts,list(struct.iter_unpack('<3i',b[uv:tri])),list(struct.iter_unpack('<4i',b[tri:tri+t*16])),list(b[fr+3:fr+4*n:4])

def write(path,header,skin,uv,faces,frames,normals):
    head = bytearray(header)
    origin = [min(p[j] for frame in frames for p in frame) for j in range(3)]
    scale = [max(.001,(max(p[j] for frame in frames for p in frame)-origin[j])/255) for j in range(3)]
    struct.pack_into('<6f',head,8,*scale,*origin)
    struct.pack_into('<5i',head,52,512,len(skin)//512,len(uv),len(faces),len(frames))
    out=head+bytes(4)+skin
    for st in uv: out.extend(struct.pack('<3i',*st))
    for tri in faces: out.extend(struct.pack('<4i',*tri))
    for frame in frames:
        pts=[tuple(round((v-origin[j])/scale[j]) for j,v in enumerate(p)) for p in frame]
        bounds=[fn(p[j] for p in pts) for fn in (min,max) for j in range(3)]
        out.extend(struct.pack('<i3Bx3Bx16s',0,*bounds,b'bolt'))
        for p,n in zip(pts,normals): out.extend(bytes((*p,n)))
    path.write_bytes(out)

def build(folder):
    plasma=read(folder/'v_plasmatrench.mdl')
    _,metal,points,st,faces,norm=plasma
    def magazine(face):
        pts=[points[i] for i in face[1:]]
        return all(4.7<x<10.1 and z<1.55 for x,y,z in pts)
    selected=[f for f in faces if magazine(f)]
    assert len(selected)>20
    for name,center,z in [('trenchgun',6,2.8),('plasmatrench',7.35,1.4)]:
        path=folder/f'v_{name}.mdl'
        header,skin,pts,uv,tris,normals=read(path)
        if name=='plasmatrench': tris=[f for f in tris if not magazine(f)]
        # Preserve the original vertex numbers used by the VR grip configuration.
        body=len(pts)
        magpts=[]; maguv=[]; magfaces=[]; magn=[]
        def triangle(coords,tex,ns):
            base=len(magpts)
            magpts.extend(coords); maguv.extend(tex); magn.extend(ns)
            magfaces.append((1,base,base+1,base+2))
        for front,*ids in selected:
            coords=[((points[i][0]-7.35)*.96, points[i][1]*.82, min(0,points[i][2]-1.45) if points[i][2]<1.3 else 0) for i in ids]
            if all(p[2] == 0 for p in coords): continue
            tex=[(0,st[i][1]+(256 if st[i][0] and not front else 0),st[i][2]) for i in ids]
            triangle(coords,tex,[norm[i] for i in ids])
            # Mirror the exposed lower half into the well, closing the upper end
            # with the original bottom faces and repeating its side texture.
            triangle([(x,y,-z) for x,y,z in reversed(coords)],tex[::-1],[norm[i] for i in reversed(ids)])
        write(folder/f'{name}_mag.mdl',header,metal,maguv,magfaces,[magpts],magn)
        pts.extend((x+center,y,z+dz) for x,y,dz in magpts)
        uv.extend((a,u,v+256) for a,u,v in maguv)
        normals.extend(magn)
        tris.extend((f,a+body,b+body,c+body) for f,a,b,c in magfaces)
        handle=len(pts)
        # Side-mounted charging lug with a wider outer knob.
        def box(x0,x1,y0,y1,z0,z1):
            start=len(pts)
            pts.extend((x,y,z) for z in (z0,z1) for y in (y0,y1) for x in (x0,x1))
            uv.extend([(0,maguv[i][1],maguv[i][2]+256) for i in range(8)])
            normals.extend([5]*8)
            for a,b,c,d in [(0,2,3,1),(4,5,7,6),(0,1,5,4),(2,6,7,3),(0,4,6,2),(1,3,7,5)]:
                tris.extend([(1,start+a,start+c,start+b),(1,start+a,start+d,start+c)])
        if name == "trenchgun":
            retracted = read(path,1)[2]
        else:
            box(5,6.2,-2.8,-.6,4.1,4.9)
            box(4.5,6.7,-3.6,-2.6,3.9,5.2)
        frames=[]
        for empty in (False,True):
            for step in range(5):
                frame=pts.copy()
                if empty: frame[body:handle]=[(center,0,z)]*(handle-body)
                if name == "trenchgun":
                    for i, (x,y,h) in enumerate(retracted):
                        frame[i] = (pts[i][0]+(x-pts[i][0])*step/4,y,h)
                frame[handle:]=[(x-step*.8,y,h) for x,y,h in pts[handle:]]
                frames.append(frame)
        write(path,header,skin+metal,uv,tris,frames,normals)

if __name__=='__main__':
    import sys
    build(Path(sys.argv[1]))
