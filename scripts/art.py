"""The landing's own drawings, turned into one list of filled and stroked curves that both apps draw natively (and move).
   py -3 scripts/art.py <maqraa-platform folder>"""
import re, sys, json, math, glob, os
import xml.etree.ElementTree as E
src = sys.argv[1].replace('\\', '/'); here = os.path.dirname(os.path.abspath(__file__)) + '/..'
WANT = ['ascent', 'ask', 'hifz', 'house', 'ijazah', 'join', 'live', 'n-headset', 'n-mushaf', 'n-phone', 'n-room', 's-circle', 's-form', 's-listen', 's-note', 's-scroll', 'stages', 'tilawah', 'together', 'small', 'w-child', 'w-woman', 'w-start', 'h-sheikh', 'w-far', 'w-hafiz', 'alone', 'sanad']
I = (1, 0, 0, 1, 0, 0)
def mul(m, n): a, b, c, d, e, f = m; A, B, C, D, X, Y = n; return (a*A + c*B, b*A + d*B, a*C + c*D, b*C + d*D, a*X + c*Y + e, b*X + d*Y + f)
def matrix(t):
    m = I
    for name, v in re.findall(r'(\w+)\(([^)]*)\)', t or ''):
        v = [float(x) for x in re.findall(r'-?\d*\.?\d+(?:e-?\d+)?', v)]
        if name == 'translate': n = (1, 0, 0, 1, v[0], v[1] if len(v) > 1 else 0)
        elif name == 'scale': n = (v[0], 0, 0, v[1] if len(v) > 1 else v[0], 0, 0)
        elif name == 'rotate':
            r = math.radians(v[0]); n = (math.cos(r), math.sin(r), -math.sin(r), math.cos(r), 0, 0)
            if len(v) > 1: n = mul(mul((1, 0, 0, 1, v[1], v[2]), n), (1, 0, 0, 1, -v[1], -v[2]))
        elif name == 'skewX': n = (1, 0, math.tan(math.radians(v[0])), 1, 0, 0)
        elif name == 'skewY': n = (1, math.tan(math.radians(v[0])), 0, 1, 0, 0)
        elif name == 'matrix': n = tuple(v)
        else: raise SystemExit(name)
        m = mul(m, n)
    return m
def arc(x1, y1, rx, ry, phi, large, sweep, x2, y2):
    if rx == 0 or ry == 0: return [('L', [x2, y2])]
    p = math.radians(phi); c, s = math.cos(p), math.sin(p); dx, dy = (x1 - x2) / 2, (y1 - y2) / 2
    x, y = c*dx + s*dy, -s*dx + c*dy; rx, ry = abs(rx), abs(ry); l = x*x/rx/rx + y*y/ry/ry
    if l > 1: rx *= math.sqrt(l); ry *= math.sqrt(l)
    q = max(0, (rx*rx*ry*ry - rx*rx*y*y - ry*ry*x*x) / (rx*rx*y*y + ry*ry*x*x)); k = (-1 if large == sweep else 1) * math.sqrt(q)
    cx, cy = k*rx*y/ry, -k*ry*x/rx; X, Y = c*cx - s*cy + (x1 + x2)/2, s*cx + c*cy + (y1 + y2)/2
    a = math.atan2((y - cy)/ry, (x - cx)/rx); b = math.atan2((-y - cy)/ry, (-x - cx)/rx); d = b - a
    if sweep and d < 0: d += 2*math.pi
    if not sweep and d > 0: d -= 2*math.pi
    n = max(1, math.ceil(abs(d) / (math.pi/2) - 1e-6)); out = []; d /= n; t = 4/3*math.tan(d/4)
    at = lambda u: (X + rx*math.cos(u)*c - ry*math.sin(u)*s, Y + rx*math.cos(u)*s + ry*math.sin(u)*c)
    dv = lambda u: (-rx*math.sin(u)*c - ry*math.cos(u)*s, -rx*math.sin(u)*s + ry*math.cos(u)*c)
    for i in range(n):
        u = a + i*d; v = u + d; p0, p1, d0, d1 = at(u), at(v), dv(u), dv(v)
        out.append(('C', [p0[0] + t*d0[0], p0[1] + t*d0[1], p1[0] - t*d1[0], p1[1] - t*d1[1], p1[0], p1[1]]))
    return out
def curves(d):
    out = []; x = y = sx = sy = 0; last = None; ctl = (0, 0)
    for op, body in re.findall(r'([MmLlHhVvCcSsQqTtAaZz])([^MmLlHhVvCcSsQqTtAaZz]*)', d):
        rel = op.islower(); o = op.upper()
        if o == 'A':
            v = []
            for g in re.findall(r'\s*,?\s*(-?\d*\.?\d+)[\s,]*(-?\d*\.?\d+)[\s,]*(-?\d*\.?\d+)[\s,]*([01])[\s,]*([01])[\s,]*(-?\d*\.?\d+)[\s,]*(-?\d*\.?\d+)', body): v += [float(z) for z in g]
        else: v = [float(z) for z in re.findall(r'-?\d*\.?\d+(?:e-?\d+)?', body)]
        if o == 'Z': out.append(('Z', [])); x, y = sx, sy; last = 'Z'; continue
        size = {'M': 2, 'L': 2, 'H': 1, 'V': 1, 'C': 6, 'S': 4, 'Q': 4, 'T': 2, 'A': 7}[o]; first = True
        for i in range(0, len(v), size):
            n = v[i:i+size]; k = o
            if k == 'M' and not first: k = 'L'
            first = False
            if k == 'H': n = [n[0] + (x if rel else 0), y]; k = 'L'
            elif k == 'V': n = [x, n[0] + (y if rel else 0)]; k = 'L'
            elif k == 'A':
                e = [n[5] + (x if rel else 0), n[6] + (y if rel else 0)]; out += arc(x, y, n[0], n[1], n[2], int(n[3]), int(n[4]), *e); x, y = e; last = 'A'; continue
            elif rel: n = [z + (x if j % 2 == 0 else y) for j, z in enumerate(n)]
            if k == 'S': c1 = (2*x - ctl[0], 2*y - ctl[1]) if last in ('C', 'S') else (x, y); n = [*c1, *n]; ctl = (n[2], n[3]); out.append(('C', n)); last = 'S'
            elif k in 'QT':
                q = (n[0], n[1]) if k == 'Q' else ((2*x - ctl[0], 2*y - ctl[1]) if last in ('Q', 'T') else (x, y)); e = n[-2:]; ctl = q; last = k
                out.append(('C', [x + 2/3*(q[0]-x), y + 2/3*(q[1]-y), e[0] + 2/3*(q[0]-e[0]), e[1] + 2/3*(q[1]-e[1]), *e])); n = e
            else:
                if k == 'C': ctl = (n[2], n[3])
                out.append((k, n)); last = k
                if k == 'M': sx, sy = n[0], n[1]
            x, y = n[-2], n[-1]
    return out
def oval(cx, cy, rx, ry): k = .5523; return [('M', [cx-rx, cy]), ('C', [cx-rx, cy-k*ry, cx-k*rx, cy-ry, cx, cy-ry]), ('C', [cx+k*rx, cy-ry, cx+rx, cy-k*ry, cx+rx, cy]), ('C', [cx+rx, cy+k*ry, cx+k*rx, cy+ry, cx, cy+ry]), ('C', [cx-k*rx, cy+ry, cx-rx, cy+k*ry, cx-rx, cy]), ('Z', [])]
def box(x, y, w, h, r):
    r = min(r, w/2, h/2); k = .4477*r
    if r <= 0: return [('M', [x, y]), ('L', [x+w, y]), ('L', [x+w, y+h]), ('L', [x, y+h]), ('Z', [])]
    return [('M', [x+r, y]), ('L', [x+w-r, y]), ('C', [x+w-k, y, x+w, y+k, x+w, y+r]), ('L', [x+w, y+h-r]), ('C', [x+w, y+h-k, x+w-k, y+h, x+w-r, y+h]), ('L', [x+r, y+h]), ('C', [x+k, y+h, x, y+h-k, x, y+h-r]), ('L', [x, y+r]), ('C', [x, y+k, x+k, y, x+r, y]), ('Z', [])]
num = lambda v: ('%.1f' % v).rstrip('0').rstrip('.').replace('-0', '0') if abs(v) < .05 else ('%.1f' % v).rstrip('0').rstrip('.')
def flat(root, m=I, part='', o=1.0, inherit=None, clip=None, defs=None):
    out = []; inherit = inherit or {}; defs = defs if defs is not None else {e.get('id'): e for e in root.iter() if e.get('id')}
    for e in root:
        tag = e.tag.split('}')[-1]
        if tag in ('defs', 'title', 'desc', 'clipPath', 'linearGradient', 'radialGradient'): continue
        g = {**inherit, **{k: e.get(k) for k in ('fill', 'stroke', 'stroke-width', 'stroke-linecap', 'stroke-linejoin', 'stroke-dasharray') if e.get(k)}}
        n = mul(m, matrix(e.get('transform'))); a = o * float(e.get('opacity') or 1); f = lambda k, z=0: float(e.get(k) or z); c = clip
        if e.get('clip-path'): c = defs[re.search(r'#([\w-]+)', e.get('clip-path')).group(1)]; c = ('clip', c, n)
        if tag == 'g': out += flat(e, n, e.get('class') or part, a, g, c, defs); continue
        if tag == 'path': cs = curves(e.get('d'))
        elif tag == 'rect': cs = box(f('x'), f('y'), f('width'), f('height'), f('rx', e.get('ry') or 0))
        elif tag == 'circle': cs = oval(f('cx'), f('cy'), f('r'), f('r'))
        elif tag == 'ellipse': cs = oval(f('cx'), f('cy'), f('rx'), f('ry'))
        elif tag == 'line': cs = [('M', [f('x1'), f('y1')]), ('L', [f('x2'), f('y2')])]
        elif tag in ('polyline', 'polygon'): p = [float(z) for z in re.findall(r'-?\d*\.?\d+', e.get('points'))]; cs = [('M' if i == 0 else 'L', p[i:i+2]) for i in range(0, len(p), 2)] + ([('Z', [])] if tag == 'polygon' else [])
        else: raise SystemExit('unknown ' + tag)
        put = lambda cs, n: ' '.join(k + ' ' + ' '.join(num(z) for i in range(0, len(v), 2) for z in (n[0]*v[i] + n[2]*v[i+1] + n[4], n[1]*v[i] + n[3]*v[i+1] + n[5])) if v else k for k, v in cs)
        x = {'d': put(cs, n)}; fill = g.get('fill', '#000000'); st = g.get('stroke')
        def ink(v):
            if v and v.startswith('#') and len(v) == 9: return v[:7], int(v[7:], 16) / 255
            if v and v.startswith('#') and len(v) == 4: return '#' + ''.join(z*2 for z in v[1:]), 1
            if v == 'white': return '#ffffff', 1
            return v, 1
        if fill != 'none':
            h, z = ink(fill); assert h.startswith('#'), h
            x['f'] = h; a *= z
        if st and st != 'none': h, z = ink(st); x['s'] = h; a *= z if 'f' not in x else 1; x['w'] = round(float(g.get('stroke-width') or 1) * math.sqrt(abs(n[0]*n[3] - n[1]*n[2])), 2)
        if g.get('stroke-dasharray') and st: x['h'] = [round(float(z), 1) for z in re.findall(r'\d*\.?\d+', g['stroke-dasharray'])]
        if a < .995: x['o'] = round(a, 2)
        if part in ('hand', 'nod'): x['g'] = part
        if c: q = c[1][0]; t = q.tag.split('}')[-1]; h = lambda k: float(q.get(k) or 0); qs = curves(q.get('d')) if t == 'path' else box(h('x'), h('y'), h('width'), h('height'), h('rx')) if t == 'rect' else oval(h('cx'), h('cy'), h('r') or h('rx'), h('r') or h('ry')); x['c'] = put(qs, mul(c[2], matrix(q.get('transform'))))
        out.append(x)
    return out
art = {}
for n in WANT:
    r = E.parse(f'{src}/landing/public/art/m/{n}.svg').getroot(); art[n] = {'b': [float(z) for z in r.get('viewBox').split()], 'l': flat(r)}
s = open(f'{src}/landing/src/components/mazj/figures.ts', encoding='utf-8').read()
for n in ('sheikh', 'teacher', 'man', 'woman'):
    r = E.fromstring('<svg xmlns="http://www.w3.org/2000/svg">' + re.search(n + r': `(.*?)`', s, re.S).group(1) + '</svg>'); art[n] = {'b': [-100, -235, 200, 250], 'l': flat(r)}
t = json.dumps(art, separators=(',', ':'))
for p in ('android/app/src/main/assets/art.json', 'ios/Resources/art.json'): open(f'{here}/{p}', 'w', encoding='utf-8', newline='\n').write(t)
print(len(art), 'drawings', len(t), 'bytes')
h = '<body style="margin:0;background:#f6f5fb;display:grid;grid-template-columns:repeat(8,190px);gap:8px;font:12px sans-serif">'
for k, v in art.items():
    z = ''
    for i, q in enumerate(v['l']):
        z += (f'<clipPath id="{k}{i}"><path d="{q["c"]}"/></clipPath>' if 'c' in q else '') + f'<path d="{q["d"]}" fill="{q.get("f", "none")}" stroke="{q.get("s", "none")}" stroke-width="{q.get("w", 0)}" stroke-linecap="round" stroke-linejoin="round" opacity="{q.get("o", 1)}"' + (f' clip-path="url(#{k}{i})"' if 'c' in q else '') + (f' stroke-dasharray="{" ".join(map(str, q["h"]))}"' if 'h' in q else '') + '/>'
    h += f'<div><svg viewBox="{" ".join(map(str, v["b"]))}" width=190 height=170 style="background:#fff">{z}</svg><br>{k}</div>'
if len(sys.argv) > 2: open(sys.argv[2], 'w', encoding='utf-8').write(h)
