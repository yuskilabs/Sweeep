# Identidad de Sweeep. Genera:
#   AppIcon.icns, assets/icon.png              icono de la app (recuadro claro con el remolino)
#   assets/logo.png                            remolino sin recuadro (vale para fondo claro y oscuro)
#   assets/sweeep-claro.png / -oscuro.png      remolino + «Sweeep» para fondos claros / oscuros
#   assets/banner.png                          banner de GitHub (1280×400)
#   Resources/Logo.png                         remolino para la app
#   Resources/SweeepClaro.png / SweeepOscuro.png  logo con nombre para la pantalla inicial
#   Resources/MenuClaro.png / MenuOscuro.png   icono del menú del Finder (claro / oscuro)
# Fuente: Baloo 2 Medium (assets/fonts, licencia OFL).
# Las tres «e» son un solo trazo enlazado, dibujado a mano con curvas, con degradado azul oscuro → azul → turquesa.
import cairocffi as cairo, math, os, shutil, io
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

FUENTE = os.path.join(HERE, 'fonts', 'Baloo2-Medium.ttf')
FUENTE_LEMA = os.path.join(HERE, 'fonts', 'Baloo2-Medium.ttf')

def hx(h, a=1):
    h = h.lstrip('#'); return tuple(int(h[i:i+2], 16)/255 for i in (0, 2, 4)) + (a,)

AZUL_OSC = hx('#1F47D6'); AZUL = hx('#0A84FF'); TEAL = hx('#2FB3C8')
GRAFITO = hx('#1C1E24'); BLANCO = hx('#F4F5F7')

def rrect(c, x, y, w, h, r):
    c.new_sub_path()
    c.arc(x+w-r, y+r, r, -math.pi/2, 0); c.arc(x+w-r, y+h-r, r, 0, math.pi/2)
    c.arc(x+r, y+h-r, r, math.pi/2, math.pi); c.arc(x+r, y+r, r, math.pi, 1.5*math.pi); c.close_path()

def superficie(w, h):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, int(w), int(h)); return s, cairo.Context(s)

# ---------- El remolino ----------
def _aspa(c, cx, cy, R, fi, rho, d, span, w, col0, col1, hueco):
    """Brazo en forma de media luna: arco de una circunferencia de radio rho·R cuyo centro está a d·R
    del centro del remolino (en el ángulo fi). Empieza fuera (d+rho) y acaba dentro (rho-d)."""
    ox, oy = cx + d*R*math.cos(fi), cy + d*R*math.sin(fi)
    N = 160; izq = []; der = []
    for i in range(N+1):
        t = i/N
        a = fi + span*t
        g = w*R*(math.sin(math.pi*t)**0.8)
        r = rho*R
        izq.append((ox+(r+g/2)*math.cos(a), oy+(r+g/2)*math.sin(a)))
        der.append((ox+(r-g/2)*math.cos(a), oy+(r-g/2)*math.sin(a)))
    c.new_path(); c.move_to(*izq[0])
    for p in izq[1:]: c.line_to(*p)
    for p in reversed(der): c.line_to(*p)
    c.close_path()
    # hueco transparente alrededor del brazo, para que se separe del que tiene debajo
    c.save(); c.set_operator(cairo.OPERATOR_CLEAR); c.set_line_width(hueco*R); c.set_line_join(cairo.LINE_JOIN_ROUND)
    c.stroke_preserve(); c.restore()
    g = cairo.LinearGradient(izq[0][0], izq[0][1], izq[-1][0], izq[-1][1])
    g.add_color_stop_rgba(0, *col0); g.add_color_stop_rgba(1, *col1)
    c.set_source(g); c.fill()

def remolino(lado, simple=False):
    """Superficie cuadrada transparente con el remolino centrado (radio 0.46·lado)."""
    s, c = superficie(lado, lado)
    cx = cy = lado/2; R = lado*0.46
    # seis medias lunas cada 60°, alternando: exteriores (turquesa→azul) e interiores (azul→azul oscuro)
    span = math.radians(165)
    hueco = 0.045 if not simple else 0.06
    w = 0.20 if not simple else 0.24
    for k in (1, 3, 5, 0, 2, 4):       # primero las interiores, encima las exteriores
        ext = k % 2 == 0
        col0, col1 = (TEAL, AZUL) if ext else (AZUL_OSC, AZUL)
        rho, d = (0.655, 0.325) if ext else (0.595, 0.265)
        _aspa(c, cx, cy, R, k*math.pi/3 + math.radians(240), rho, d, span, w, col0, col1, hueco)
    return s

def pegar(c, surf, x, y, lado):
    c.save(); c.translate(x, y); c.scale(lado/surf.get_width(), lado/surf.get_height())
    c.set_source_surface(surf, 0, 0); c.get_source().set_filter(cairo.FILTER_BEST); c.paint(); c.restore()

REM = remolino(2048)

# ---------- Icono de la app ----------
def icono(M, claro=False, sombra=True, margen=0.0977):
    s, c = superficie(M, M)
    x = M*margen; L = M - 2*x; r = L*0.225
    if sombra:
        for i in range(20, 0, -1):
            rrect(c, x, x + M*0.01, L, L, r + i*M/1024); c.set_source_rgba(0, 0, 0, 0.012); c.fill()
    rrect(c, x, x, L, L, r)
    g = cairo.LinearGradient(0, x, 0, x+L)
    if claro: g.add_color_stop_rgba(0, *hx('#FFFFFF')); g.add_color_stop_rgba(1, *hx('#E8E9EE'))
    else:     g.add_color_stop_rgba(0, *hx('#2C2E33')); g.add_color_stop_rgba(1, *hx('#131417'))
    c.set_source(g); c.fill_preserve()
    c.set_line_width(M*0.006); c.set_source_rgba(*((0, 0, 0, 0.10) if claro else (1, 1, 1, 0.10))); c.stroke()
    lado = L*0.74
    pegar(c, REM if M > 128 else remolino(512, simple=True), x + (L-lado)/2, x + (L-lado)/2, lado)
    return s

icono(1024, claro=True).write_to_png(os.path.join(HERE, 'icon.png'))
Image.open(os.path.join(HERE, 'icon.png')).save(os.path.join(ROOT, 'AppIcon.icns'),
    sizes=[(16, 16), (32, 32), (64, 64), (128, 128), (256, 256), (512, 512), (1024, 1024)])

os.makedirs(os.path.join(ROOT, 'Resources'), exist_ok=True)
# Menú del Finder: icono a sangre, sin sombra ni margen, remolino simplificado
for nombre, claro in (('Claro', True), ('Oscuro', False)):
    M = 512
    s, c = superficie(M, M)
    rrect(c, 0, 0, M, M, M*0.225)
    g = cairo.LinearGradient(0, 0, 0, M)
    if claro: g.add_color_stop_rgba(0, *hx('#FFFFFF')); g.add_color_stop_rgba(1, *hx('#E6E8EC'))
    else:     g.add_color_stop_rgba(0, *hx('#2C2E33')); g.add_color_stop_rgba(1, *hx('#131417'))
    c.set_source(g); c.fill_preserve()
    c.set_line_width(M*0.02); c.set_source_rgba(*((0, 0, 0, 0.12) if claro else (1, 1, 1, 0.10))); c.stroke()
    lado = M*0.84
    pegar(c, remolino(1024, simple=True), (M-lado)/2, (M-lado)/2, lado)
    s.write_to_png(os.path.join(ROOT, 'Resources', f'Menu{nombre}.png'))

# Remolino solo
p = os.path.join(HERE, 'logo.png'); REM.write_to_png(p)
img = Image.open(p); img = img.crop(img.getbbox()); img.save(p)
img.resize((512, round(512*img.height/img.width)), Image.LANCZOS).save(os.path.join(ROOT, 'Resources', 'Logo.png'))

# ---------- Logotipo: remolino + «Sweeep» ----------
COLORES_E = (AZUL_OSC, AZUL, TEAL)
def rgb(col): return tuple(round(v*255) for v in col[:3])

def eee(h):
    """Las tres «e» como un solo trazo enlazado (como escritas a mano), con degradado azul oscuro → azul → turquesa.
    h = alto de la x en píxeles. Devuelve una imagen PIL RGBA de alto ≈ h."""
    sw = 0.19                          # grosor del trazo, algo menos que el de Baloo 2 Medium
    paso = 0.96; ancho = paso*2 + 0.98
    m = sw/2 + 0.02
    s, c = superficie(math.ceil((ancho + 2*m)*h), math.ceil((1 + 2*m)*h))
    c.translate(m*h, m*h); c.scale(h, h)
    def P(ox, x, y): return (ox + x, y)
    S0, R, T, L, B = (0.20, 0.63), (0.74, 0.27), (0.46, 0.10), (0.10, 0.50), (0.50, 0.90)
    c.move_to(*S0)
    for i in range(3):
        o = i*paso
        r = P(o, *R); t = P(o, *T); l = P(o, *L); b = P(o, *B)
        if i == 0:
            c.curve_to(S0[0] + 0.25, S0[1] - 0.10, r[0] - 0.03, r[1] + 0.12, *r)
        c.curve_to(r[0] + 0.03, r[1] - 0.14, t[0] + 0.20, t[1], *t)
        c.curve_to(t[0] - 0.22, t[1], l[0], l[1] - 0.22, *l)
        c.curve_to(l[0], l[1] + 0.24, b[0] - 0.24, b[1], *b)
        if i < 2:
            rn = P(o + paso, *R)
            c.curve_to(b[0] + 0.32, b[1], rn[0] - 0.06, rn[1] + 0.16, *rn)
        else:
            c.curve_to(b[0] + 0.20, b[1], o + 0.86, 0.80, o + 0.95, 0.70)
    c.set_line_width(sw); c.set_line_cap(cairo.LINE_CAP_ROUND); c.set_line_join(cairo.LINE_JOIN_ROUND)
    g = cairo.LinearGradient(0, 0, ancho, 0)
    g.add_color_stop_rgba(0.05, *AZUL_OSC); g.add_color_stop_rgba(0.5, *AZUL); g.add_color_stop_rgba(0.92, *TEAL)
    c.set_source(g); c.stroke()
    buf = io.BytesIO(); s.write_to_png(buf); buf.seek(0)
    im = Image.open(buf).convert('RGBA'); return im, m*h      # m*h = margen por arriba hasta la línea de la x

def palabra(texto, S=900):
    """«Sweeep» como imagen PIL RGBA: Baloo 2 Medium y las «eee» enlazadas. S = cuerpo de letra en píxeles."""
    font = ImageFont.truetype(FUENTE, S)
    xh = -font.getbbox('x', anchor='ls')[1]
    W, H = int(S*4.2), int(S*1.6); base = int(S*1.05)
    im = Image.new('RGBA', (W, H), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    col = rgb(texto) + (255,)
    x = S*0.05
    d.text((x, base), 'Sw', font=font, fill=col, anchor='ls'); x += font.getlength('Sw') + xh*0.04
    e, top = eee(xh)
    im.alpha_composite(e, (int(x - top*0.6), int(base - xh - top)))
    x += e.width - top*1.2 + xh*0.05
    d.text((x, base), 'p', font=font, fill=col, anchor='ls')
    return im.crop(im.getbbox())

def a_cairo(im):
    buf = io.BytesIO(); im.save(buf, 'PNG'); buf.seek(0)
    return cairo.ImageSurface.create_from_png(buf)

def lockup(c, x, y, alto, texto):
    """Remolino de alto `alto` y «Sweeep» a su derecha. Devuelve el ancho total."""
    pegar(c, REM, x, y, alto)
    pal = palabra(texto)
    h = alto*0.62; w = pal.width*h/pal.height
    sup = a_cairo(pal)
    tx = x + alto*1.12; ty = y + (alto - h)/2 + alto*0.02
    c.save(); c.translate(tx, ty); c.scale(h/pal.height, h/pal.height)
    c.set_source_surface(sup, 0, 0); c.get_source().set_filter(cairo.FILTER_BEST); c.paint(); c.restore()
    return tx + w - x

for nombre, texto in (('claro', GRAFITO), ('oscuro', BLANCO)):
    s, c = superficie(2000, 520)
    lockup(c, 30, 30, 440, texto)
    p = os.path.join(HERE, f'sweeep-{nombre}.png'); s.write_to_png(p)
    img = Image.open(p); img = img.crop(img.getbbox()); img.save(p)
    alto = 300; ancho = round(img.width*alto/img.height)
    img.resize((ancho, alto), Image.LANCZOS).save(os.path.join(ROOT, 'Resources', f'Sweeep{nombre.capitalize()}.png'))

# ---------- Banner de GitHub (1280×400) ----------
W, H = 1280, 400
s, c = superficie(W, H)
g = cairo.LinearGradient(0, 0, W, H)
g.add_color_stop_rgba(0, *hx('#24262C')); g.add_color_stop_rgba(1, *hx('#111215'))
c.rectangle(0, 0, W, H); c.set_source(g); c.fill()
rg = cairo.RadialGradient(W*0.33, H*0.38, 10, W*0.33, H*0.38, 380)
rg.add_color_stop_rgba(0, *hx('#0A84FF', 0.16)); rg.add_color_stop_rgba(1, *hx('#0A84FF', 0))
c.rectangle(0, 0, W, H); c.set_source(rg); c.fill()
tmp, tc = superficie(10, 10)
ALTO = 190
ancho = lockup(tc, 0, 0, ALTO, BLANCO)
lockup(c, (W - ancho)/2, 150 - ALTO/2, ALTO, BLANCO)
s.write_to_png(os.path.join(HERE, 'banner.png'))
ban = Image.open(os.path.join(HERE, 'banner.png')).convert('RGBA')
d = ImageDraw.Draw(ban); f = ImageFont.truetype(FUENTE_LEMA, 34)
lema = 'Desinstala apps de macOS sin dejar ni un resto'
d.text((W/2, 322), lema, font=f, fill=(244, 245, 247, 190), anchor='ms')
ban.save(os.path.join(HERE, 'banner.png'))
print('ok')
