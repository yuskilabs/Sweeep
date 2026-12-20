# Icono de SinRastro. Genera assets/icon.png (1024 px) y AppIcon.icns.
# Misma base que BrilloSolar (fondo grafito); una app que se deshace en cuadraditos.
import cairocffi as cairo, math, os
from PIL import Image

S = 1024
surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, S, S); c = cairo.Context(surf)

def rrect(x, y, w, h, r):
    c.new_sub_path()
    c.arc(x+w-r, y+r, r, -math.pi/2, 0); c.arc(x+w-r, y+h-r, r, 0, math.pi/2)
    c.arc(x+r, y+h-r, r, math.pi/2, math.pi); c.arc(x+r, y+r, r, math.pi, 1.5*math.pi); c.close_path()

def hx(h, a=1):
    h = h.lstrip('#'); return tuple(int(h[i:i+2], 16)/255 for i in (0, 2, 4)) + (a,)

TURQ = hx('#38D1B8'); BLANCO = hx('#F2F3F5')

# sombra suave y fondo grafito
for i in range(20, 0, -1):
    rrect(100, 110, 824, 824, 185+i); c.set_source_rgba(0, 0, 0, 0.012); c.fill()
rrect(100, 100, 824, 824, 185)
g = cairo.LinearGradient(0, 100, 0, 924)
g.add_color_stop_rgba(0, *hx('#2B2F3A')); g.add_color_stop_rgba(1, *hx('#16181E'))
c.set_source(g); c.fill()

# "app": cuadrado redondeado a la izquierda, entero por su lado izquierdo
AX, AY, AW = 230, 330, 360
c.save()
c.rectangle(0, 0, AX + AW*0.55, S); c.clip()
rrect(AX, AY, AW, AW, 84); c.set_line_width(30); c.set_source_rgba(*BLANCO); c.stroke()
c.restore()

# el resto del cuadrado se deshace en cuadraditos que se van alejando y apagando
import random
random.seed(7)
cell = 44
cols = 9
for col in range(cols):
    t = col / (cols - 1)
    x0 = AX + AW*0.5 + col*cell*1.05
    n = max(1, int(8 - col*0.7))
    for k in range(n):
        y = AY + random.uniform(-0.15, 1.05)*AW
        sz = cell*(0.9 - 0.55*t)*random.uniform(0.75, 1.0)
        a = (1 - t)**1.3
        col_rgba = TURQ if (col + k) % 3 else BLANCO
        rrect(x0 + random.uniform(-8, 8), y, sz, sz, sz*0.25)
        c.set_source_rgba(col_rgba[0], col_rgba[1], col_rgba[2], 0.15 + 0.85*a); c.fill()

surf.write_to_png(os.path.join(os.path.dirname(__file__), 'icon.png'))
img = Image.open(os.path.join(os.path.dirname(__file__), 'icon.png'))
img.save(os.path.join(os.path.dirname(__file__), '..', 'AppIcon.icns'),
         sizes=[(16, 16), (32, 32), (64, 64), (128, 128), (256, 256), (512, 512), (1024, 1024)])
print('ok')
