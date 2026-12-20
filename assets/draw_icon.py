# Identidad de Sweeep. Genera:
#   AppIcon.icns, assets/icon.png              icono de la app (recuadro grafito con el remolino)
#   assets/logo.png                            remolino sin recuadro (vale para fondo claro y oscuro)
#   assets/sweeep-claro.png / -oscuro.png      remolino + «Sweeep» para fondos claros / oscuros
#   assets/banner.png                          banner de GitHub (1280×400)
#   Resources/Logo.png                         remolino para la app
#   Resources/SweeepClaro.png / SweeepOscuro.png  logo con nombre para la pantalla inicial
#   Resources/MenuClaro.png / MenuOscuro.png   icono del menú del Finder (claro / oscuro)
# Fuente: Poppins SemiBold (assets/fonts, licencia OFL).
import cairocffi as cairo, math, os, shutil
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

_fd = os.path.join(HERE, 'fonts'); _dst = os.path.expanduser('~/.local/share/fonts')
os.makedirs(_dst, exist_ok=True)
for f in os.listdir(_fd):
    if f.endswith('.ttf'): shutil.copy(os.path.join(_fd, f), _dst)
os.system('fc-cache -f >/dev/null 2>&1')
FUENTE = 'Poppins SemiBold'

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
def _aspa(c, cx, cy, R, rot, r0, r1, da, w, col0, col1, hueco):
    N = 120; izq = []; der = []
    for i in range(N+1):
        t = i/N
        r = (r0 + (r1-r0)*t)*R
        a = rot + da*t
        g = w*R*(math.sin(math.pi*t)**0.85)
        izq.append((cx+(r+g/2)*math.cos(a), cy+(r+g/2)*math.sin(a)))
        der.append((cx+(r-g/2)*math.cos(a), cy+(r-g/2)*math.sin(a)))
    c.new_path(); c.move_to(*izq[0])
    for p in izq[1:]: c.line_to(*p)
    for p in reversed(der): c.line_to(*p)
    c.close_path()
    # hueco transparente alrededor del aspa, para que se separe de la que tiene debajo
    c.save(); c.set_operator(cairo.OPERATOR_CLEAR); c.set_line_width(hueco*R); c.set_line_join(cairo.LINE_JOIN_ROUND)
    c.stroke_preserve(); c.restore()
    g = cairo.LinearGradient(izq[0][0], izq[0][1], izq[-1][0], izq[-1][1])
    g.add_color_stop_rgba(0, *col0); g.add_color_stop_rgba(1, *col1)
    c.set_source(g); c.fill()

def remolino(lado, simple=False):
    """Superficie cuadrada transparente con el remolino centrado (radio 0.46·lado)."""
    s, c = superficie(lado, lado)
    cx = cy = lado/2; R = lado*0.46
    # seis brazos de la misma espiral, cada 60°, alternando colores: de fuera (turquesa) hacia dentro (azul)
    da = math.radians(165)
    hueco = 0.03 if not simple else 0.05
    w = 0.17 if not simple else 0.21
    for k in range(6):
        col0, col1 = (TEAL, AZUL) if k % 2 == 0 else (AZUL, AZUL_OSC)
        _aspa(c, cx, cy, R, k*math.pi/3, 0.98 if k % 2 == 0 else 0.90, 0.30, da, w, col0, col1, hueco)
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

icono(1024).write_to_png(os.path.join(HERE, 'icon.png'))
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
def lockup(c, x, y, alto, texto):
    """Remolino de alto `alto` y «Sweeep» a su derecha. Devuelve el ancho total."""
    pegar(c, REM, x, y, alto)
    tam = alto*0.50
    c.select_font_face(FUENTE, cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_NORMAL)
    c.set_font_size(tam)
    tx = x + alto*1.10
    ty = y + alto*0.5 + tam*0.34
    for i, ch in enumerate('Sweeep'):
        col = COLORES_E[i-2] if 2 <= i <= 4 else texto
        c.move_to(tx, ty); c.set_source_rgba(*col); c.show_text(ch)
        tx += c.text_extents(ch)[4]
    return tx - x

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
c.select_font_face('Poppins', cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_NORMAL)
c.set_font_size(32)
lema = 'Desinstala apps de macOS sin dejar ni un resto'
e = c.text_extents(lema)
c.move_to((W - e[4])/2, 322); c.set_source_rgba(*hx('#F4F5F7', 0.75)); c.show_text(lema)
s.write_to_png(os.path.join(HERE, 'banner.png'))
print('ok')
