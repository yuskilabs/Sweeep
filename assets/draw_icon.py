# Identidad de SinRastro. Genera:
#   AppIcon.icns, assets/icon.png            icono de la app (con el recuadro grafito)
#   assets/logo-claro.png / logo-oscuro.png  logo sin recuadro, para fondos claros / oscuros
#   assets/sinrastro-claro.png / -oscuro.png logo + nombre
#   assets/banner.png                        banner de GitHub (1280×640)
#   Resources/LogoClaro.png / LogoOscuro.png logo recortado para la app
#   Resources/MenuClaro.png / MenuOscuro.png icono del menú del Finder (claro / oscuro)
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

def marca_simple(c, x, y, s, trazo, acento, secundario):
    """Versión simplificada para tamaños pequeños (menú del Finder): menos cuadraditos y más grandes."""
    c.save(); c.translate(x, y); c.scale(s/1000, s/1000)
    AX, AY, AW = 70, 170, 600
    c.save(); c.rectangle(0, 0, AX + AW*0.56, 1000); c.clip()
    rrect(c, AX, AY, AW, AW, 150); c.set_line_width(92); c.set_source_rgba(*trazo); c.stroke()
    c.restore()
    cuad = [  # (x, y, lado, color, opacidad)
        (AX+AW*0.50, AY+40, 150, acento, 1.0), (AX+AW*0.50, AY+240, 150, secundario, 1.0),
        (AX+AW*0.50, AY+440, 150, acento, 1.0),
        (AX+AW*0.50+190, AY+130, 120, acento, 0.85), (AX+AW*0.50+190, AY+330, 120, acento, 0.85),
        (AX+AW*0.50+350, AY+230, 90, secundario, 0.6),
    ]
    for (qx, qy, l, col, a) in cuad:
        rrect(c, qx, qy, l, l, l*0.26); c.set_source_rgba(col[0], col[1], col[2], a); c.fill()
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
    img = Image.open(p); img = img.crop(img.getbbox()); img.save(p)
    # recortado al dibujo (sin margen transparente) y a buena resolución para Retina
    alto = 256; ancho = round(img.width*alto/img.height)
    img.resize((ancho, alto), Image.LANCZOS).save(os.path.join(ROOT, 'Resources', f'Logo{nombre.capitalize()}.png'))

# ---------- Icono del menú del Finder ----------
# El icono de la app a sangre (sin sombra ni margen), en versión clara y oscura, con la marca simplificada.
FONDOS = {'claro': ('#FFFFFF', '#E6E9EE'), 'oscuro': ('#2B2F3A', '#16181E')}
for nombre, v in VARIANTES.items():
    M = 512
    surf, c = superficie(M, M)
    rrect(c, 0, 0, M, M, M*0.225)
    g = cairo.LinearGradient(0, 0, 0, M)
    g.add_color_stop_rgba(0, *hx(FONDOS[nombre][0])); g.add_color_stop_rgba(1, *hx(FONDOS[nombre][1]))
    c.set_source(g); c.fill_preserve()
    if nombre == 'claro':
        c.set_line_width(M*0.02); c.set_source_rgba(0, 0, 0, 0.12); c.stroke()
    else:
        c.new_path()
    marca_simple(c, M*0.14, M*0.12, M*0.86, v['trazo'], v['acento'], v['secundario'])
    surf.write_to_png(os.path.join(ROOT, 'Resources', f'Menu{nombre.capitalize()}.png'))

# ---------- Logo + nombre ----------
# Baloo 2 (assets/fonts, instancias estáticas): «Sin» en 500 y «Rastro» en 800
FUENTE_SIN = 'Baloo SR Medium'
FUENTE_RASTRO = 'Baloo SR ExtraBold'
FUENTE_LEMA = 'Baloo SR Medium'
_fd = os.path.join(HERE, 'fonts'); _dst = os.path.expanduser('~/.local/share/fonts')
if os.path.isdir(_fd):
    os.makedirs(_dst, exist_ok=True)
    for f in os.listdir(_fd):
        if f.endswith('.ttf'): import shutil; shutil.copy(os.path.join(_fd, f), _dst)
    os.system('fc-cache -f >/dev/null 2>&1')
def lockup(c, x, y, alto, v):
    """Dibuja logo + «SinRastro» con la marca de alto `alto`. Devuelve el ancho total."""
    marca(c, x, y, alto, v['trazo'], v['acento'], v['secundario'])
    tam = alto*0.50
    c.select_font_face(FUENTE_SIN, cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_NORMAL)
    c.set_font_size(tam)
    tx = x + alto*0.80          # pegado a los cuadraditos que se deshacen
    ty = y + alto*0.5 + tam*0.30
    c.move_to(tx, ty); c.set_source_rgba(*v['texto']); c.show_text('Sin')
    w1 = c.text_extents('Sin')[4]
    c.select_font_face(FUENTE_RASTRO, cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_NORMAL)
    c.set_font_size(tam)
    c.move_to(tx + w1, ty); c.set_source_rgba(*v['acento']); c.show_text('Rastro')
    w2 = c.text_extents('Rastro')[4]
    return (tx + w1 + w2) - x

for nombre, v in VARIANTES.items():
    surf, c = superficie(1800, 460)
    lockup(c, 30, 30, 400, v)
    p = os.path.join(HERE, f'sinrastro-{nombre}.png'); surf.write_to_png(p)
    img = Image.open(p); img = img.crop(img.getbbox()); img.save(p)
    # para la pantalla inicial de la app (alto 92 pt, @3x de sobra)
    alto = 300; ancho = round(img.width*alto/img.height)
    img.resize((ancho, alto), Image.LANCZOS).save(os.path.join(ROOT, 'Resources', f'SinRastro{nombre.capitalize()}.png'))

# ---------- Banner de GitHub (apaisado, 1280×400) ----------
W, H = 1280, 400
surf, c = superficie(W, H)
g = cairo.LinearGradient(0, 0, W, H)
g.add_color_stop_rgba(0, *hx('#2B2F3A')); g.add_color_stop_rgba(1, *hx('#121419'))
c.rectangle(0, 0, W, H); c.set_source(g); c.fill()
# halo turquesa suave
rg = cairo.RadialGradient(W*0.66, H*0.40, 20, W*0.66, H*0.40, 460)
rg.add_color_stop_rgba(0, *hx('#38D1B8', 0.16)); rg.add_color_stop_rgba(1, *hx('#38D1B8', 0))
c.rectangle(0, 0, W, H); c.set_source(rg); c.fill()
# medir el conjunto para centrarlo
tmp, tc = superficie(10, 10)
ALTO = 230
ancho = lockup(tc, 0, 0, ALTO, VARIANTES['oscuro'])
lockup(c, (W - ancho)/2, 150 - ALTO/2, ALTO, VARIANTES['oscuro'])
c.select_font_face(FUENTE_LEMA, cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_NORMAL)
c.set_font_size(34)
lema = 'Desinstala apps de macOS sin dejar ni un resto'
e = c.text_extents(lema)
c.move_to((W - e[4])/2, 318); c.set_source_rgba(*hx('#F2F3F5', 0.78)); c.show_text(lema)
surf.write_to_png(os.path.join(HERE, 'banner.png'))
print('ok')
