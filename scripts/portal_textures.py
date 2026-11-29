# Texturas del fondo «Portal» de ATENEA (gui/res/portal-core.png y portal-glow.png).
# Uso: python3 scripts/portal_textures.py gui/res
# Dos líneas de luz casi verticales que se cierran hacia abajo. Las dos texturas comparten
# geometría para superponerse exacto; el QML (AmbientBackground.qml) usa las mismas constantes:
#   W=672, H=1240, punta en y=40, largo 1200, separación 388 arriba y 190 abajo.
import math, struct, sys, zlib

W, H, TIP, LEN, GAP_TOP, GAP_BOTTOM = 672, 1240, 40, 1200, 388, 190
CX = W / 2

def png(path, px_rows):
    raw = bytearray()
    for row in px_rows:
        raw.append(0); raw.extend(row)
    def chunk(t, d):
        c = struct.pack('>I', len(d)) + t + d
        return c + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
    data = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', W, H, 8, 6, 0, 0, 0))
    data += chunk(b'IDAT', zlib.compress(bytes(raw), 9)) + chunk(b'IEND', b'')
    open(path, 'wb').write(data)

def smooth(a, b, t):
    t = max(0.0, min(1.0, (t - a) / (b - a)))
    return t * t * (3 - 2 * t)

def rows(layers, fade_len, rgb):
    for y in range(H):
        t = (y + 0.5 - TIP) / LEN
        gap = GAP_TOP + (GAP_BOTTOM - GAP_TOP) * max(0.0, min(1.0, t))
        xl, xr = CX - gap / 2, CX + gap / 2
        v = smooth(-0.01, fade_len, t) * (0.80 + 0.20 * smooth(0.0, 0.7, t))
        row = bytearray()
        for x in range(W):
            px = x + 0.5
            a = 0.0
            for amp, sig in layers:
                k = -1.0 / (2 * sig * sig)
                dl, dr = px - xl, px - xr
                a += amp * (math.exp(dl * dl * k) + math.exp(dr * dr * k))
            a = min(1.0, a * v)
            row.extend((rgb[0], rgb[1], rgb[2], int(round(255 * a))))
        yield row

out = sys.argv[1]
png(f'{out}/portal-core.png', rows([(1.0, 1.15), (0.20, 3.6)], 0.09, (255, 253, 249)))
png(f'{out}/portal-glow.png', rows([(0.17, 14.0), (0.08, 44.0)], 0.16, (232, 234, 240)))
print('ok')
