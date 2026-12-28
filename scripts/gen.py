# Shared resources for the two apps, made from the web app's own files so nothing is typed twice:
# icons (as plain M/L/C/Z paths), the mushaf tables, fonts, the look-alike verses table and the launcher art.
import io, json, os, re, shutil, sys
from fontTools.svgLib.path import SVGPath
from fontTools.pens.recordingPen import DecomposingRecordingPen, RecordingPen

WEB = sys.argv[1]
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NASHIE = sys.argv[2]
A = os.path.join(ROOT, 'android/app/src/main')
I = os.path.join(ROOT, 'ios')
read = lambda p: open(p, encoding='utf-8').read()

def write(p, text):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, 'w', encoding='utf-8', newline='\n').write(text)

def flat(svg):
    pen = RecordingPen()
    SVGPath.fromstring(svg.encode('utf-8')).draw(pen)
    out = []
    n = lambda v: ('%.3f' % v).rstrip('0').rstrip('.')
    for op, pts in pen.value:
        if op in ('endPath',): continue
        if op == 'closePath': out.append('Z'); continue
        if op == 'qCurveTo':
            raise SystemExit('quadratic curve in an icon')
        out.append({'moveTo': 'M', 'lineTo': 'L', 'curveTo': 'C'}[op] + ' '.join(n(c) for p in pts for c in p))
    return ' '.join(out)

icons = {}
src = read(os.path.join(WEB, 'src/ui/Icon.svelte'))
for key, body in re.findall(r"^\s*'?([a-z-]+)'?: '(<.*>)',\s*$", src, re.M):
    icons[key] = flat(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">{body}</svg>')
print(len(icons), 'icons')

q = read(os.path.join(WEB, '../shared/quran.ts'))
table = lambda name: json.loads(re.search(name + r': readonly \w+\[\] = (\[.*?\]);', q).group(1))
surahs, ayat, start, juz = table('SURAHS'), table('AYAT'), table('PAGE_START'), table('JUZ_PAGE')
spage = table('SURAH_PAGE')
assert len(surahs) == 114 and len(start) == 604 and sum(ayat) == 6236

write(os.path.join(A, 'java/org/alerteqaa/maqraa/Tables.kt'), '// Made by scripts/gen.py. Do not edit.\npackage org.alerteqaa.maqraa\n\n'
  + 'val SURAHS = listOf(' + ', '.join(f'"{s}"' for s in surahs) + ')\n'
  + ''.join(f'val {n} = intArrayOf({", ".join(map(str, v))})\n' for n, v in (('AYAT', ayat), ('PAGE_START', start), ('SURAH_PAGE', spage), ('JUZ_PAGE', juz)))
  + 'val ICONS: Map<String, String> = mapOf(\n' + ''.join(f'    "{k}" to "{v}",\n' for k, v in icons.items()) + ')\n')
write(os.path.join(I, 'Sources/Tables.swift'), '// Made by scripts/gen.py. Do not edit.\n\n'
  + 'let SURAHS: [String] = [' + ', '.join(f'"{s}"' for s in surahs) + ']\n'
  + ''.join(f'let {n}: [Int] = [{", ".join(map(str, v))}]\n' for n, v in (('AYAT', ayat), ('PAGE_START', start), ('SURAH_PAGE', spage), ('JUZ_PAGE', juz)))
  + 'let ICONS: [String: String] = [\n' + ''.join(f'    "{k}": "{v}",\n' for k, v in icons.items()) + ']\n')

for d in (os.path.join(A, 'assets'), os.path.join(I, 'Resources')):
    os.makedirs(d, exist_ok=True)
    shutil.copy(os.path.join(WEB, 'public/_q/twins.json'), d)

names = {'plex_regular': 'IBMPlexSansArabic-Regular', 'plex_medium': 'IBMPlexSansArabic-Medium', 'plex_semibold': 'IBMPlexSansArabic-SemiBold', 'plex_bold': 'IBMPlexSansArabic-Bold', 'kfgqpc_hafs': 'KFGQPC-Hafs'}
os.makedirs(os.path.join(A, 'res/font'), exist_ok=True); os.makedirs(os.path.join(I, 'Resources/Fonts'), exist_ok=True)
for a, i in names.items():
    f = os.path.join(NASHIE, 'android/app/src/main/res/font', a + '.ttf')
    shutil.copy(f, os.path.join(A, 'res/font', a + '.ttf')); shutil.copy(f, os.path.join(I, 'Resources/Fonts', i + '.ttf'))

# the mark: a ring of listeners around their sheikh, one of them green
dots = [(32, 32, 8), (32, 11.5, 4.6), (49.8, 21.8, 4.6), (49.8, 42.2, 4.6), (14.2, 42.2, 4.6), (14.2, 21.8, 4.6)]
circle = lambda x, y, r: f'M{x - r},{y}a{r},{r} 0 1,0 {2 * r},0a{r},{r} 0 1,0 {-2 * r},0Z'
vec = lambda size, scale, tint=None: (f'<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="{size}dp" android:height="{size}dp" android:viewportWidth="{64 * scale:g}" android:viewportHeight="{64 * scale:g}">\n'
  f'  <group android:translateX="{32 * scale - 32:g}" android:translateY="{32 * scale - 32:g}">\n    <path android:fillColor="#ffffff" android:pathData="{"".join(circle(*d) for d in dots)}"/>\n'
  f'    <path android:fillColor="{tint or "#5faa43"}" android:pathData="{circle(32, 52.5, 5.4)}"/>\n  </group>\n</vector>\n')
write(os.path.join(A, 'res/drawable/ic_launcher_foreground.xml'), vec(108, 1.75))
write(os.path.join(A, 'res/drawable/ic_note.xml'), vec(24, 1.05, '#ffffff'))
write(os.path.join(A, 'res/drawable/mark.xml'), vec(64, 1.25))
write(os.path.join(A, 'res/mipmap-anydpi-v26/ic_launcher.xml'), '<?xml version="1.0" encoding="utf-8"?>\n<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android"><background android:drawable="@color/purple"/><foreground android:drawable="@drawable/ic_launcher_foreground"/><monochrome android:drawable="@drawable/ic_launcher_foreground"/></adaptive-icon>\n')
from PIL import Image, ImageDraw
S = 4096; img = Image.new('RGB', (S, S), '#4a3e97'); dr = ImageDraw.Draw(img); k = S / 64 * .86; o = S / 2 - 32 * k
for (x, y, r), c in [(d, '#ffffff') for d in dots] + [((32, 52.5, 5.4), '#5faa43')]: dr.ellipse([o + (x - r) * k, o + (y - r) * k, o + (x + r) * k, o + (y + r) * k], fill=c)
icon = os.path.join(I, 'Resources/Assets.xcassets/AppIcon.appiconset'); os.makedirs(icon, exist_ok=True)
img.resize((1024, 1024), Image.LANCZOS).save(os.path.join(icon, 'icon.png'))
info = '"info":{"author":"xcode","version":1}'
write(os.path.join(icon, 'Contents.json'), '{"images":[{"filename":"icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],' + info + '}')
write(os.path.join(I, 'Resources/Assets.xcassets/Contents.json'), '{' + info + '}')
col = lambda h: '{"colors":[{"idiom":"universal","color":{"color-space":"srgb","components":{"red":"0x%s","green":"0x%s","blue":"0x%s","alpha":"1.000"}}}],' % (h[0:2], h[2:4], h[4:6]) + info + '}'
write(os.path.join(I, 'Resources/Assets.xcassets/AccentColor.colorset/Contents.json'), col('4A3E97'))
write(os.path.join(I, 'Resources/Assets.xcassets/Launch.colorset/Contents.json'), col('F6F5FB'))
print('done')
