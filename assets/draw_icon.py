# Identidad de SinRastro. Genera:
#   AppIcon.icns, assets/icon.png            icono de la app (con el recuadro grafito)
#   assets/logo-claro.png / logo-oscuro.png  logo sin recuadro, para fondos claros / oscuros
#   assets/sinrastro-claro.png / -oscuro.png logo + nombre
#   assets/banner.png                        banner de GitHub (1280×640)
#   Resources/LogoClaro.png / LogoOscuro.png logo pequeño para la app y el menú del Finder
import cairocffi as cairo, math, os, random
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

def hx(h, a=1):
    h = h.lstrip('#'); return tuple(int(h[i:i+2], 16)/255 for i in (0, 2, 4)) + (a,)

TURQ = hx('#38D1B8'); TURQ_OSC = hx('#1FA894')
BLANCO = hx('#F2F3F5'); GRAFITO = hx('#1E2230'); GRIS = hx('#8A90A0')

def rrect(c, x, y, w, h, r):
    c.new_sub_path()
    c.arc(x+w-r, y+r, r, -math.pi/2, 0); c.arc(x+w-r, y+h-r, r, 0, math.pi/2)
    c.arc(x+r, y+h-r, r, math.pi/2, math.pi); c.arc(x+r, y+r, r, math.pi, 1.5*math.pi); c.close_path()

def marca(c, x, y, s, trazo, acento, secundario):
    """La marca en un cuadrado de lado s con esquina en (x, y): una app que se deshace en cuadraditos."""
    c.save(); c.translate(x, y); c.scale(s/1000, s/1000)
    AX, AY, AW = 40, 230, 540
    c.save(); c.rectangle(0, 0, AX + AW*0.55, 1000); c.clip()
    rrect(c, AX, AY, AW, AW, 126); c.set_line_width(46); c.set_source_rgba(*trazo); c.stroke()
    c.restore()
    random.seed(7)
    cell = 66; cols = 9
    for col in range(cols):
        t = col/(cols-1)
        x0 = AX + AW*0.5 + col*cell*1.05
        n = max(1, int(8 - col*0.7))
        for k in range(n):
            yy = AY + random.uniform(-0.15, 1.05)*AW
            sz = cell*(0.9 - 0.55*t)*random.uniform(0.75, 1.0)
            a = (1 - t)**1.3
            col_rgba = acento if (col + k) % 3 else secundario
            rrect(c, x0 + random.uniform(-12, 12), yy, sz, sz, sz*0.25)
            c.set_source_rgba(col_rgba[0], col_rgba[1], col_rgba[2], 0.15 + 0.85*a); c.fill()
    c.restore()

def superficie(w, h):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h); return s, cairo.Context(s)

# ---------- Icono ----------
S = 1024
surf, c = superficie(S, S)
for i in range(20, 0, -1):
    rrect(c, 100, 110, 824, 824, 185+i); c.set_source_rgba(0, 0, 0, 0.012); c.fill()
rrect(c, 100, 100, 824, 824, 185)
g = cairo.LinearGradient(0, 100, 0, 924)
g.add_color_stop_rgba(0, *hx('#2B2F3A')); g.add_color_stop_rgba(1, *hx('#16181E'))
c.set_source(g); c.fill()
marca(c, 190, 190, 644, BLANCO, TURQ, BLANCO)
surf.write_to_png(os.path.join(HERE, 'icon.png'))
Image.open(os.path.join(HERE, 'icon.png')).save(os.path.join(ROOT, 'AppIcon.icns'),
    sizes=[(16, 16), (32, 32), (64, 64), (128, 128), (256, 256), (512, 512), (1024, 1024)])

# ---------- Logo sin recuadro ----------
VARIANTES = {
    'claro':  dict(trazo=GRAFITO, acento=TURQ_OSC, secundario=GRIS, texto=GRAFITO),   # para fondos claros
    'oscuro': dict(trazo=BLANCO, acento=TURQ, secundario=BLANCO, texto=BLANCO),        # para fondos oscuros
}
os.makedirs(os.path.join(ROOT, 'Resources'), exist_ok=True)
for nombre, v in VARIANTES.items():
    surf, c = superficie(1000, 1000)
    marca(c, 0, 0, 1000, v['trazo'], v['acento'], v['secundario'])
    p = os.path.join(HERE, f'logo-{nombre}.png'); surf.write_to_png(p)
    img = Image.open(p)
    img.resize((128, 128), Image.LANCZOS).save(os.path.join(ROOT, 'Resources', f'Logo{nombre.capitalize()}.png'))

# ---------- Logo + nombre ----------
FUENTE = 'Inter Display'
def lockup(c, x, y, alto, v):
    """Dibuja logo + «SinRastro» con la marca de alto `alto`. Devuelve el ancho total."""
    marca(c, x, y, alto, v['trazo'], v['acento'], v['secundario'])
    tam = alto*0.42
    c.select_font_face(FUENTE, cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_NORMAL)
    c.set_font_size(tam)
    tx = x + alto*0.98
    ty = y + alto*0.5 + tam*0.36
    c.move_to(tx, ty); c.set_source_rgba(*v['texto']); c.show_text('Sin')
    w1 = c.text_extents('Sin')[4]
    c.select_font_face(FUENTE, cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
    c.set_font_size(tam)
    c.move_to(tx + w1 + tam*0.02, ty); c.set_source_rgba(*v['acento']); c.show_text('Rastro')
    w2 = c.text_extents('Rastro')[4]
    return (tx + w1 + tam*0.02 + w2) - x

for nombre, v in VARIANTES.items():
    surf, c = superficie(1800, 460)
    lockup(c, 30, 30, 400, v)
    p = os.path.join(HERE, f'sinrastro-{nombre}.png'); surf.write_to_png(p)
    img = Image.open(p); img.crop(img.getbbox()).save(p)

# ---------- Banner de GitHub ----------
W, H = 1280, 640
surf, c = superficie(W, H)
g = cairo.LinearGradient(0, 0, W, H)
g.add_color_stop_rgba(0, *hx('#2B2F3A')); g.add_color_stop_rgba(1, *hx('#121419'))
c.rectangle(0, 0, W, H); c.set_source(g); c.fill()
# halo turquesa suave
rg = cairo.RadialGradient(W*0.72, H*0.42, 20, W*0.72, H*0.42, 520)
rg.add_color_stop_rgba(0, *hx('#38D1B8', 0.16)); rg.add_color_stop_rgba(1, *hx('#38D1B8', 0))
c.rectangle(0, 0, W, H); c.set_source(rg); c.fill()
# medir el conjunto para centrarlo
tmp, tc = superficie(10, 10)
ancho = lockup(tc, 0, 0, 230, VARIANTES['oscuro'])
lockup(c, (W - ancho)/2, 150, 230, VARIANTES['oscuro'])
c.select_font_face(FUENTE, cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_NORMAL)
c.set_font_size(34)
lema = 'Desinstala apps de macOS sin dejar ni un resto'
e = c.text_extents(lema)
c.move_to((W - e[4])/2, 468); c.set_source_rgba(*hx('#F2F3F5', 0.78)); c.show_text(lema)
c.set_font_size(22)
pie = 'yuskilabs'
e = c.text_extents(pie)
c.move_to((W - e[4])/2, 560); c.set_source_rgba(*hx('#38D1B8', 0.9)); c.show_text(pie)
surf.write_to_png(os.path.join(HERE, 'banner.png'))
print('ok')
