# Builds the Vixeo logo from the reference image of the developer (30/11/2026): a green V whose
# right arm is a band folded into a triangle around a play button, then « ixeo » in white
# (Poppins SemiBold, as outlines). Writes the SVG of brand/ and brand/icons, the Android vector
# drawables (launcher foreground, notification icon, TV banner) and the shapes drawn by the app
# (lib/core/widgets/logo_shapes.dart). The PNG files come next:
#   node brand/tools/raster.js brand/tools/icons.json && python3 brand/tools/finish_icons.py
# Run from the repository root: python3 brand/tools/make_logo.py
import math
import uharfbuzz as hb
from fontTools.ttLib import TTFont
from fontTools.pens.basePen import BasePen
from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.transformPen import TransformPen

FONT = 'brand/fonts/Poppins-SemiBold.ttf'
OUT = 'brand'
ANDROID_RES = 'android/app/src/main/res'
DART = 'lib/core/widgets/logo_shapes.dart'
WORD = '#FFFFFF'   # « ixeo »
BG = '#0C1B16'     # VxColors.background: behind the icons, and at their edges
# The icons' background, like Bingers' (developer's request, 01/12/2026): the background color at
# the edges, lit in the middle by a jade glow behind the mark. Radial gradient: (offset, color).
GLOW = [(0.0, '#15362C'), (0.5, '#123026'), (1.0, BG)]
GLOW_CENTER_Y = 0.54  # the glow a little under the middle, as in Bingers' icon
GLOW_RADIUS = 0.72    # of the side: the corners keep the background color

# ---------------------------------------------------------------------------------------------
# The mark, measured on the reference image (589 × 158 px; these numbers are its pixels).
# Each edge is a line « x = x0 + slope × (y − TOP) »: the two edges of the left arm are parallel,
# so are the two edges of the right band.
TOP = 10.5
L1 = (12.29, 0.603)    # outer edge of the left arm
L2 = (57.44, 0.603)    # inner edge of the left arm (and the fold of the band under it)
R1 = (216.91, -0.705)  # outer edge of the right band
R2 = (179.33, -0.705)  # inner edge of the right band
N = (96.00, 0.470)     # the notch at the top left of the band
T2 = (127.0, 35.77, 0.0626)  # top of the hole: through (127, 35.77), dy/dx 0.0626


def x_on(line, y):
    return line[0] + line[1] * (y - TOP)


def cross(a, b):
    """Where two edges « x = x0 + slope × (y − TOP) » meet."""
    y = TOP + (b[0] - a[0]) / (a[1] - b[1])
    return (x_on(a, y), y)


def cross_t2(line):
    """Where an edge meets the top of the hole (y = y0 + k (x − x0))."""
    x0, y0, k = T2
    # x = line0 + s (y − TOP), y = y0 + k (x − x0)
    y = (y0 + k * (line[0] - line[1] * TOP - x0)) / (1 - k * line[1])
    return (x_on(line, y), y)


# The outline, corner by corner (with its radius): the left arm, the hole between the arm and the
# band (open at the top), the band, the rounded bottom of the V.
MARK = [
    ((x_on(L1, TOP), TOP), 2.0),   # top left of the arm
    ((x_on(L2, TOP), TOP), 2.0),   # top right of the arm
    (cross(L2, R2), 1.5),          # bottom of the hole
    (cross_t2(R2), 2.5),           # right corner of the hole
    (cross_t2(N), 1.5),            # left corner of the hole, under the notch
    ((x_on(N, TOP), TOP), 1.5),    # the notch
    ((x_on(R1, TOP), TOP), 20.8),  # top right, well rounded
    (cross(L1, R1), 28.6),         # bottom of the V, well rounded
]
# The left arm: the part of the outline on the left of its inner edge, drawn over the band.
ARM = [(0, 0), (x_on(L2, 0), 0), (x_on(L2, 200), 200), (0, 200)]
# The play button in the hole.
PLAY = [((109.85, 41.88), 2.6), ((134.9, 54.52), 2.6), ((115.14, 74.53), 2.6)]
# Two linear gradients, measured too: the band (and the play button), light jade at the top right
# to deep jade at the bottom; the arm, almost vertical, a little deeper, so the fold shows. The
# « Jade » palette (developer's choice, 01/12/2026; before: lime and green).
BAND_GRADIENT = ((161.4, 9.0, '#4AF5C0'), (133.1, 127.7, '#1BC994'))
ARM_GRADIENT = ((69.7, 9.7, '#2AE0A4'), (78.1, 142.0, '#14BD87'))

# « ixeo »: Poppins SemiBold fitted on the reference: x-height 96.5, baseline 136.5, the « i »
# (its dot included) starting at 211, 4 more between letters. The dot of the « i » is a circle as
# wide as its stem, its top level with the mark.
X_HEIGHT, BASELINE, WORD_LEFT, TRACKING, DOT_CENTER_Y = 96.5, 136.5, 211.0, 4.0, 22.7


# ---------------------------------------------------------------------------------------------
# Paths: lists of segments ('M', x, y), ('L', x, y), ('Q', x1, y1, x, y), ('C', x1, y1, x2, y2, x, y), ('Z',).

def rounded(corners):
    """A closed polygon whose corners are circular arcs of the given radii (as cubic curves)."""
    n = len(corners)
    def unit(p, q):
        dx, dy = q[0] - p[0], q[1] - p[1]
        length = math.hypot(dx, dy)
        return (dx / length, dy / length)
    arcs = []
    for i, (p, r) in enumerate(corners):
        u, v = unit(p, corners[i - 1][0]), unit(p, corners[(i + 1) % n][0])
        angle = math.acos(max(-1, min(1, u[0] * v[0] + u[1] * v[1])))
        d = r / math.tan(angle / 2)  # from the corner to where the arc starts
        a = (p[0] + u[0] * d, p[1] + u[1] * d)
        b = (p[0] + v[0] * d, p[1] + v[1] * d)
        k = 4 / 3 * math.tan((math.pi - angle) / 4) * r  # handles of a cubic arc
        arcs.append((a, (a[0] - u[0] * k, a[1] - u[1] * k), (b[0] - v[0] * k, b[1] - v[1] * k), b))
    segs = [('M', *arcs[0][3])]
    for a, c1, c2, b in arcs[1:] + arcs[:1]:
        segs += [('L', *a), ('C', *c1, *c2, *b)]
    return segs + [('Z',)]


def polygon(points):
    return [('M', *points[0])] + [('L', *p) for p in points[1:]] + [('Z',)]


def circle(cx, cy, r):
    k = 0.5523 * r
    return [('M', cx + r, cy), ('C', cx + r, cy + k, cx + k, cy + r, cx, cy + r),
            ('C', cx - k, cy + r, cx - r, cy + k, cx - r, cy), ('C', cx - r, cy - k, cx - k, cy - r, cx, cy - r),
            ('C', cx + k, cy - r, cx + r, cy - k, cx + r, cy), ('Z',)]


class SegmentPen(BasePen):
    """Glyph outlines as segments, through an affine transform (TransformPen)."""
    def __init__(self, glyphs):
        super().__init__(glyphs)
        self.contours, self.segs = [], []
    def _moveTo(self, p): self.segs = [('M', *p)]
    def _lineTo(self, p): self.segs.append(('L', *p))
    def _curveToOne(self, a, b, c): self.segs.append(('C', *a, *b, *c))
    def _qCurveToOne(self, a, b): self.segs.append(('Q', *a, *b))
    def _closePath(self):
        self.contours.append(self.segs + [('Z',)])
        self.segs = []
    _endPath = _closePath


def word_segments():
    blob = hb.Blob.from_file_path(FONT)
    font = hb.Font(hb.Face(blob))
    buf = hb.Buffer()
    buf.add_str('ixeo')
    buf.guess_segment_properties()
    hb.shape(font, buf, {'kern': True})
    tt = TTFont(FONT)
    glyphs, order = tt.getGlyphSet(), tt.getGlyphOrder()
    s = X_HEIGHT / tt['OS/2'].sxHeight
    bounds = BoundsPen(glyphs)
    glyphs['i'].draw(bounds)
    segs, x = [], 0
    for index, (info, pos) in enumerate(zip(buf.glyph_infos, buf.glyph_positions)):
        name = order[info.codepoint]
        pen = SegmentPen(glyphs)
        left = WORD_LEFT + (x - bounds.bounds[0]) * s + index * TRACKING
        glyphs[name].draw(TransformPen(pen, (s, 0, 0, -s, left, BASELINE)))
        for contour in pen.contours:
            if name == 'i' and min(seg[-1] for seg in contour if len(seg) > 1) < BASELINE - X_HEIGHT * 1.05:
                continue  # the font's dot: replaced below
            segs += contour
            if name == 'i':
                xs = [seg[-2] for seg in contour if len(seg) > 1]
                stem = (min(xs), max(xs))
        x += pos.x_advance
    segs += circle((stem[0] + stem[1]) / 2, DOT_CENTER_Y, (stem[1] - stem[0]) / 2)
    return segs


MARK_SEGS = rounded(MARK)
ARM_SEGS = polygon(ARM)
PLAY_SEGS = rounded(PLAY)
WORD_SEGS = word_segments()


def points(segs):
    """Points on the path (curves sampled), for its bounds."""
    out, last = [], (0, 0)
    for seg in segs:
        if seg[0] in 'ML':
            out.append(seg[1:])
        elif seg[0] in 'QC':
            ctrl = [last] + [seg[i:i + 2] for i in range(1, len(seg), 2)]
            for step in range(1, 17):
                t = step / 16
                pts = list(ctrl)
                while len(pts) > 1:
                    pts = [(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t) for a, b in zip(pts, pts[1:])]
                out.append(pts[0])
        if len(seg) > 1:
            last = seg[-2:]
    return out


def bounds(segs):
    pts = points(segs)
    return (min(p[0] for p in pts), min(p[1] for p in pts), max(p[0] for p in pts), max(p[1] for p in pts))


# Logo units: the mark is 80 high and starts at (0, 0).
mark_box = bounds(MARK_SEGS)
UNIT = 80 / (mark_box[3] - mark_box[1])
ORIGIN = (mark_box[0], mark_box[1])
word_box = bounds(WORD_SEGS)
MARK_W = (mark_box[2] - mark_box[0]) * UNIT
LOGO_W = (word_box[2] - ORIGIN[0]) * UNIT
LOGO_H = (max(mark_box[3], word_box[3]) - min(mark_box[1], word_box[1])) * UNIT
assert word_box[1] >= mark_box[1] - 0.5, 'the dot of the « i » is above the mark'
print(f'mark {MARK_W:.1f} x 80, logo {LOGO_W:.1f} x {LOGO_H:.1f}, word x-height {X_HEIGHT * UNIT:.1f}')


def place(segs, scale=1.0, tx=0.0, ty=0.0):
    """From reference pixels to logo units, then scaled by [scale] and moved by (tx, ty)."""
    f = UNIT * scale
    out = []
    for seg in segs:
        values = [(v - ORIGIN[i % 2]) * f + (tx if i % 2 == 0 else ty) for i, v in enumerate(seg[1:])]
        out.append((seg[0], *values))
    return out


def place_point(x, y, scale=1.0, tx=0.0, ty=0.0):
    return ((x - ORIGIN[0]) * UNIT * scale + tx, (y - ORIGIN[1]) * UNIT * scale + ty)


def num(v):
    text = f'{v:.2f}'.rstrip('0').rstrip('.')
    return '0' if text == '-0' else text


def svg_d(segs):
    return ''.join(seg[0] + ' '.join(num(v) for v in seg[1:]) for seg in segs)


# ---------------------------------------------------------------------------------------------
# SVG.

def svg_gradient(gid, gradient, scale, tx, ty):
    (x1, y1, c1), (x2, y2, c2) = gradient
    p1, p2 = place_point(x1, y1, scale, tx, ty), place_point(x2, y2, scale, tx, ty)
    return (f'<linearGradient id="{gid}" gradientUnits="userSpaceOnUse" x1="{num(p1[0])}" y1="{num(p1[1])}" '
            f'x2="{num(p2[0])}" y2="{num(p2[1])}"><stop offset="0" stop-color="{c1}"/>'
            f'<stop offset="1" stop-color="{c2}"/></linearGradient>')


def svg_mark(scale=1.0, tx=0.0, ty=0.0, word=False):
    """The mark (and the word): defs then paths, at [scale] logo units, moved by (tx, ty)."""
    mark = svg_d(place(MARK_SEGS, scale, tx, ty))
    body = ('<defs>' + svg_gradient('vx-band', BAND_GRADIENT, scale, tx, ty)
            + svg_gradient('vx-arm', ARM_GRADIENT, scale, tx, ty)
            + f'<clipPath id="vx-arm-clip"><path d="{svg_d(place(ARM_SEGS, scale, tx, ty))}"/></clipPath></defs>'
            + f'<path fill="url(#vx-band)" d="{mark}"/>'
            + f'<path fill="url(#vx-arm)" clip-path="url(#vx-arm-clip)" d="{mark}"/>'
            + f'<path fill="url(#vx-band)" d="{svg_d(place(PLAY_SEGS, scale, tx, ty))}"/>')
    if word:
        body += f'<path fill="{WORD}" d="{svg_d(place(WORD_SEGS, scale, tx, ty))}"/>'
    return body


def svg(width, height, body, title='Vixeo'):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {num(width)} {num(height)}" role="img" '
            f'aria-label="{title}"><title>{title}</title>{body}</svg>\n')


def write(path, content):
    with open(path, 'w') as fh:
        fh.write(content)


# Logo for dark backgrounds (the app, the site), transparent.
write(f'{OUT}/vixeo-logo.svg', svg(LOGO_W, LOGO_H, svg_mark(word=True)))
# The mark alone.
write(f'{OUT}/vixeo-mark.svg', svg(MARK_W, 80, svg_mark()))
# The logo on the background color (documents, social images).
pad = 40
write(f'{OUT}/vixeo-logo-fond.svg', svg(
    LOGO_W + 2 * pad, LOGO_H + 2 * pad,
    f'<rect width="{num(LOGO_W + 2 * pad)}" height="{num(LOGO_H + 2 * pad)}" fill="{BG}"/>'
    + svg_mark(1, pad, pad, word=True)))


def svg_glow(gid):
    """The radial glow of the icons' background, for a square (objectBoundingBox)."""
    stops = ''.join(f'<stop offset="{num(offset)}" stop-color="{color}"/>' for offset, color in GLOW)
    return f'<radialGradient id="{gid}" cx="0.5" cy="{num(GLOW_CENTER_Y)}" r="{num(GLOW_RADIUS)}">{stops}</radialGradient>'


def icon(size_ratio, radius_ratio, name):
    """The mark centered on a square of the background color, lit in the middle by the glow;
    [size_ratio]: mark width / side."""
    side = MARK_W / size_ratio
    body = (f'<defs>{svg_glow("vx-glow")}</defs>'
            f'<rect width="{num(side)}" height="{num(side)}" rx="{num(side * radius_ratio)}" fill="url(#vx-glow)"/>'
            + svg_mark(1, (side - MARK_W) / 2, (side - 80) / 2))
    write(f'{OUT}/icons/{name}', svg(side, side, body))


icon(0.80, 0.22, 'favicon.svg')        # browser tab: big mark, rounded square
icon(0.62, 0.0, 'icon.svg')             # app icons (iOS, Apple): square, the system rounds it
icon(0.62, 0.22, 'icon-rounded.svg')    # Android before 8 and Windows: a rounded square
icon(0.50, 0.0, 'icon-maskable.svg')    # maskable: the mark inside the safe circle (80 %)


# ---------------------------------------------------------------------------------------------
# Android vector drawables: every coordinate already in the viewport (no group transform, so the
# gradients and the clip follow the paths).

def android_gradient(gradient, scale, tx, ty, indent='        '):
    (x1, y1, c1), (x2, y2, c2) = gradient
    p1, p2 = place_point(x1, y1, scale, tx, ty), place_point(x2, y2, scale, tx, ty)
    return (f'{indent}<aapt:attr name="android:fillColor">\n'
            f'{indent}    <gradient android:type="linear" android:startX="{num(p1[0])}" '
            f'android:startY="{num(p1[1])}" android:endX="{num(p2[0])}" android:endY="{num(p2[1])}"\n'
            f'{indent}        android:startColor="#FF{c1[1:]}" android:endColor="#FF{c2[1:]}"/>\n'
            f'{indent}</aapt:attr>\n')


def android_mark(scale, tx, ty, word=False, color=None):
    """The mark (and the word) at [scale], moved by (tx, ty); one [color] (notification icon) or
    its gradients."""
    mark = svg_d(place(MARK_SEGS, scale, tx, ty))
    play = svg_d(place(PLAY_SEGS, scale, tx, ty))
    if color:
        out = (f'    <path android:fillColor="{color}" android:pathData="{mark}"/>\n'
               f'    <path android:fillColor="{color}" android:pathData="{play}"/>\n')
    else:
        band = android_gradient(BAND_GRADIENT, scale, tx, ty)
        out = (f'    <path android:pathData="{mark}">\n{band}    </path>\n'
               '    <group>\n'
               f'        <clip-path android:pathData="{svg_d(place(ARM_SEGS, scale, tx, ty))}"/>\n'
               f'        <path android:pathData="{mark}">\n'
               + android_gradient(ARM_GRADIENT, scale, tx, ty, indent='            ')
               + '        </path>\n    </group>\n'
               f'    <path android:pathData="{play}">\n{band}    </path>\n')
    if word:
        out += f'    <path android:fillColor="#FF{WORD[1:]}" android:pathData="{svg_d(place(WORD_SEGS, scale, tx, ty))}"/>\n'
    return out


def vector(width, height, body, comment, gradients=True):
    namespace = '\n    xmlns:aapt="http://schemas.android.com/aapt"' if gradients else ''
    return ('<?xml version="1.0" encoding="utf-8"?>\n'
            f'<!-- {comment} Generated by brand/tools/make_logo.py. -->\n'
            f'<vector xmlns:android="http://schemas.android.com/apk/res/android"{namespace}\n'
            f'    android:width="{width}dp"\n    android:height="{height}dp"\n'
            f'    android:viewportWidth="{width}"\n    android:viewportHeight="{height}">\n{body}</vector>\n')


def android_glow(width, height):
    """A rectangle filled with the glow of the icons' background (radial, from its center a
    little low, out to the corners)."""
    radius = GLOW_RADIUS * max(width, height)
    (_, start), (middle_at, middle), (_, end) = GLOW
    assert middle_at == 0.5, 'Android puts centerColor halfway'
    return (f'    <path android:pathData="M0,0h{width}v{height}h-{width}z">\n'
            '        <aapt:attr name="android:fillColor">\n'
            f'            <gradient android:type="radial" android:centerX="{num(width / 2)}" '
            f'android:centerY="{num(height * GLOW_CENTER_Y)}" android:gradientRadius="{num(radius)}"\n'
            f'                android:startColor="#FF{start[1:]}" android:centerColor="#FF{middle[1:]}" '
            f'android:endColor="#FF{end[1:]}"/>\n'
            '        </aapt:attr>\n    </path>\n')


# Adaptive launcher icon (Android 8+): 108 dp, the background with its glow, then the mark inside
# the 66 dp safe circle (50 wide).
write(f'{ANDROID_RES}/drawable/ic_launcher_background.xml', vector(
    108, 108, android_glow(108, 108),
    'Launcher icon background: the background color, lit in the middle by a jade glow.'))
s_fg = 50 / MARK_W
write(f'{ANDROID_RES}/drawable/ic_launcher_foreground.xml', vector(
    108, 108, android_mark(s_fg, (108 - 50) / 2, (108 - 80 * s_fg) / 2),
    'Launcher icon foreground: the Vixeo mark, inside the safe zone.'))

# Small notification icon: the mark in white on transparent (Android only keeps the shape).
s_n = 20 / MARK_W
write(f'{ANDROID_RES}/drawable/ic_notification.xml', vector(
    24, 24, android_mark(s_n, 2, (24 - 80 * s_n) / 2, color='#FFFFFFFF'),
    'Small notification icon: the Vixeo mark, white on transparent as Android requires.', gradients=False))

# Android TV home screen banner (320 x 180 dp): the whole logo on the background color.
s_tv = 220 / LOGO_W
write(f'{ANDROID_RES}/drawable/tv_banner.xml', vector(
    320, 180,
    android_glow(320, 180)
    + android_mark(s_tv, (320 - 220) / 2, (180 - LOGO_H * s_tv) / 2, word=True),
    'Android TV home screen banner: the Vixeo logo.'))


# ---------------------------------------------------------------------------------------------
# The shapes drawn by VxLogo, in logo units.

def dart_ops(segs):
    """0 moveTo, 1 lineTo, 2 quadraticBezierTo, 3 cubicTo, 4 close, each followed by its points."""
    code = {'M': 0, 'L': 1, 'Q': 2, 'C': 3, 'Z': 4}
    values = []
    for seg in segs:
        values.append(str(code[seg[0]]))
        values += [num(v) for v in seg[1:]]
    lines, line = [], '    '
    for value in values:
        item = value + ', '
        if len(line) + len(item) > 118:
            lines.append(line.rstrip())
            line = '    '
        line += item
    lines.append(line.rstrip())
    return '\n'.join(lines)


def dart_double(v):
    text = num(v)
    return text if '.' in text else text + '.0'


def dart_gradient(gradient):
    (x1, y1, c1), (x2, y2, c2) = gradient
    p1, p2 = place_point(x1, y1), place_point(x2, y2)
    return (f'(Offset({num(p1[0])}, {num(p1[1])}), Offset({num(p2[0])}, {num(p2[1])}), '
            f'[Color(0xFF{c1[1:]}), Color(0xFF{c2[1:]})])')


write(DART, f'''// Generated by brand/tools/make_logo.py from the shapes of brand/vixeo-logo.svg: do not edit.
import 'dart:ui';

/// The shapes of the Vixeo logo, in logo units (the mark is 80 high): drawn by `VxLogo`.
abstract final class LogoShapes {{
  /// The whole logo.
  static const width = {dart_double(LOGO_W)};
  static const height = {dart_double(LOGO_H)};

  /// The mark alone (the V), from the left.
  static const markWidth = {dart_double(MARK_W)};

  /// The outline of the mark (filled with [band], then with [arm] inside [armClip]).
  static final mark = _path(const [
{dart_ops(place(MARK_SEGS))}
  ]);

  /// The left arm of the V: the part of [mark] on the left of its inner edge.
  static final armClip = _path(const [
{dart_ops(place(ARM_SEGS))}
  ]);

  /// The play button (filled with [band]).
  static final play = _path(const [
{dart_ops(place(PLAY_SEGS))}
  ]);

  /// « ixeo », white.
  static final word = _path(const [
{dart_ops(place(WORD_SEGS))}
  ]);

  static const Color wordColor = Color(0xFF{WORD[1:]});

  /// Linear gradients: from, to, colors.
  static const band = {dart_gradient(BAND_GRADIENT)};
  static const arm = {dart_gradient(ARM_GRADIENT)};

  static Path _path(List<double> ops) {{
    final path = Path();
    var i = 0;
    while (i < ops.length) {{
      switch (ops[i++].toInt()) {{
        case 0:
          path.moveTo(ops[i++], ops[i++]);
        case 1:
          path.lineTo(ops[i++], ops[i++]);
        case 2:
          path.quadraticBezierTo(ops[i++], ops[i++], ops[i++], ops[i++]);
        case 3:
          path.cubicTo(ops[i++], ops[i++], ops[i++], ops[i++], ops[i++], ops[i++]);
        default:
          path.close();
      }}
    }}
    return path;
  }}
}}
''')
