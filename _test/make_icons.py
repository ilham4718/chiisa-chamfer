# encoding: UTF-8
# Pembuat ikon Chiisa Chamfer tanpa dependensi luar (hanya stdlib).
# Menghasilkan PNG RGBA 24x24 dan 32x32 dengan supersampling 4x.

import os
import struct
import zlib

OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                       'chiisa_chamfer', 'icons')

SLATE = (47, 58, 74)
AMBER = (242, 169, 59)

# Bidang gambar ternormalisasi, y ke bawah.
OUTER = [(0.08, 0.88), (0.08, 0.34), (0.34, 0.08), (0.92, 0.08), (0.92, 0.88)]
FACET = [(0.08, 0.34), (0.34, 0.08), (0.425, 0.165), (0.165, 0.425)]


def inside(px, py, polygon):
    result = False
    j = len(polygon) - 1
    for i in range(len(polygon)):
        xi, yi = polygon[i]
        xj, yj = polygon[j]
        if (yi > py) != (yj > py):
            cross_x = xi + (py - yi) * (xj - xi) / (yj - yi)
            if px < cross_x:
                result = not result
        j = i
    return result


def render(size, supersample=4):
    w = size * supersample
    pixels = [[(0, 0, 0, 0)] * w for _ in range(w)]

    for y in range(w):
        py = (y + 0.5) / w
        for x in range(w):
            px = (x + 0.5) / w
            if inside(px, py, OUTER):
                color = AMBER if inside(px, py, FACET) else SLATE
                pixels[y][x] = (color[0], color[1], color[2], 255)

    out = []
    for y in range(size):
        row = []
        for x in range(size):
            r = g = b = a = 0
            for dy in range(supersample):
                for dx in range(supersample):
                    pr, pg, pb, pa = pixels[y * supersample + dy][x * supersample + dx]
                    r += pr * pa
                    g += pg * pa
                    b += pb * pa
                    a += pa
            count = supersample * supersample
            if a > 0:
                row.append((r // a, g // a, b // a, a // count))
            else:
                row.append((0, 0, 0, 0))
        out.append(row)
    return out


def write_png(path, pixels):
    size = len(pixels)
    raw = bytearray()
    for row in pixels:
        raw.append(0)
        for (r, g, b, a) in row:
            raw += bytes((r, g, b, a))

    def chunk(tag, data):
        return (struct.pack('>I', len(data)) + tag + data +
                struct.pack('>I', zlib.crc32(tag + data) & 0xFFFFFFFF))

    png = b'\x89PNG\r\n\x1a\n'
    png += chunk(b'IHDR', struct.pack('>IIBBBBB', size, size, 8, 6, 0, 0, 0))
    png += chunk(b'IDAT', zlib.compress(bytes(raw), 9))
    png += chunk(b'IEND', b'')
    with open(path, 'wb') as handle:
        handle.write(png)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    for size, name in ((24, 'chamfer24.png'), (32, 'chamfer32.png')):
        path = os.path.join(OUT_DIR, name)
        write_png(path, render(size))
        print('tulis', path)


if __name__ == '__main__':
    main()
