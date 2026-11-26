import json, math, os, struct, zlib

OUT = "Sources/Assets.xcassets/AppIcon.appiconset"
import shutil
shutil.rmtree(OUT, ignore_errors=True)
os.makedirs(OUT, exist_ok=True)

def png(path, w, h, rows):
    raw = b"".join(b"\x00" + bytes(r) for r in rows)
    def chunk(t, d):
        c = struct.pack(">I", len(d)) + t + d
        return c + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) \
        + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    open(path, "wb").write(data)

def pix(x, y):
    # x, y en 0..1. Fondo azul con degradado, aro de velocimetro y aguja.
    t = y
    r = int(10 + (0 - 10) * t); g = int(132 + (80 - 132) * t); b = int(255 + (200 - 255) * t)
    dx, dy = x - 0.5, y - 0.54
    d = math.hypot(dx, dy)
    ang = math.degrees(math.atan2(dy, dx))  # 0 = derecha, 90 = abajo
    white = False
    if 0.27 <= d <= 0.35 and not (45 < ang < 135):
        white = True
    # aguja hacia arriba a la derecha (-50 grados)
    a = math.radians(-50)
    px, py = dx * math.cos(a) + dy * math.sin(a), -dx * math.sin(a) + dy * math.cos(a)
    if 0 <= px <= 0.25 and abs(py) <= 0.02:
        white = True
    if d <= 0.045:
        white = True
    if white:
        # cristal: ligero tinte azul abajo del aro, brillo arriba
        k = max(0.0, 1.0 - y * 1.6) * 0.0
        return (255, 255, 255)
    # reflejo especular suave en la parte alta (efecto cristal)
    gl = max(0.0, 0.5 - y) * 0.45 * (1.0 - min(1.0, abs(x - 0.35) * 1.6))
    # borde interior oscuro suave
    ed = min(x, y, 1 - x, 1 - y)
    dk = 0.12 * max(0.0, 1.0 - ed * 14)
    return (min(255, int((r + (255 - r) * gl) * (1 - dk))), min(255, int((g + (255 - g) * gl) * (1 - dk))), min(255, int((b + (255 - b) * gl) * (1 - dk))))

def render(size):
    ss = 2 if size <= 180 else 1
    rows = []
    for j in range(size):
        row = []
        for i in range(size):
            acc = [0, 0, 0]
            for sj in range(ss):
                for si in range(ss):
                    p = pix((i + (si + 0.5) / ss) / size, (j + (sj + 0.5) / ss) / size)
                    for k in range(3):
                        acc[k] += p[k]
            row += [v // (ss * ss) for v in acc]
        rows.append(row)
    return rows

specs = [
    ("iphone", 20, 2), ("iphone", 20, 3), ("iphone", 29, 2), ("iphone", 29, 3),
    ("iphone", 40, 2), ("iphone", 40, 3), ("iphone", 60, 2), ("iphone", 60, 3),
    ("ipad", 20, 1), ("ipad", 20, 2), ("ipad", 29, 1), ("ipad", 29, 2),
    ("ipad", 40, 1), ("ipad", 40, 2), ("ipad", 76, 1), ("ipad", 76, 2),
    ("ipad", 83.5, 2), ("ios-marketing", 1024, 1),
]
images = []
cache = {}
for idiom, pt, sc in specs:
    px = int(round(pt * sc))
    name = f"Icon-{idiom}-{pt}@{sc}x.png"
    if px not in cache:
        cache[px] = render(px)
    h = len(cache[px])
    png(os.path.join(OUT, name), px, h, cache[px])
    s = f"{pt:g}x{pt:g}"
    images.append({"size": s, "idiom": idiom, "filename": name, "scale": f"{sc}x"})
json.dump({"images": images, "info": {"version": 1, "author": "xcode"}}, open(os.path.join(OUT, "Contents.json"), "w"), indent=2)
print("AppIcon generado:", len(images), "imagenes")
