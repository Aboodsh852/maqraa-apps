"""The words of the mushaf as they are searched for: python scripts/words.py <folder _q> → shared/words.txt (and into both apps).
A line for each of the 6236 verses, in order. A word is written plain; where the printed spelling hides an alif that people type, both forms stand: «الرحمن|الرحمان».
Find.kt and Find.swift fold what is typed in the very same way."""
import json, re, sys, shutil, pathlib
HARAKA = re.compile("[\u0610-\u061A\u064B-\u0653\u0655-\u065F\u06D6-\u06E4\u06E8-\u06ED\u0640]")
def fold(w):
    w = HARAKA.sub("", w)
    w = re.sub("[ٱأإآ\u0654]", lambda m: "" if m[0] == "\u0654" else "ا", w)
    return w.replace("ى", "ي").replace("ؤ", "و").replace("ئ", "ي").replace("ء", "").replace("ة", "ه")
def forms(raw):
    w = HARAKA.sub("", raw)
    w = re.sub("وٰ(?=ة)|ىٰ(?=ة)", "ا", w).replace("بوٰا", "با").replace("ىٰ", "ى").replace("سموٰ", "سماوٰ").replace("\u06E5", "").replace("\u06E6", "").replace("\u06E7", "ي")
    a = fold(w.replace("\u0670", "")); b = fold(w.replace("\u0670", "ا"))
    return a if a == b else a + "|" + b
q = pathlib.Path(sys.argv[1]); ayat = {}
for n in range(1, 605):
    for l in json.loads((q / "p" / f"{n:03}.json").read_text("utf-8"))["lines"]:
        for t in l.get("t", []):
            if len(t) < 3: continue
            r = t[1].split(":")
            if len(r) == 3: ayat.setdefault((int(r[0]), int(r[1])), []).append(forms(re.sub(" (?=ة)", "", t[2].replace("\u200f", "").strip()))) # 5:52 is printed with a gap inside a word
keys = sorted(ayat); assert len(keys) == 6236, len(keys)
text = "\n".join(" ".join(ayat[k]) for k in keys)
root = pathlib.Path(__file__).parent.parent
for p in ["shared/words.txt", "android/app/src/main/assets/words.txt", "ios/Resources/words.txt"]:
    (root / p).write_text(text, "utf-8", newline="\n")
print(len(text.encode()), "bytes", len(keys), "verses")
out = (root / ".ci" / "words-look.txt"); out.write_text("\n".join(f"{k} {' '.join(ayat[k])}" for k in [(1,1),(1,2),(1,3),(2,3),(2,43),(2,189),(2,255),(18,10),(21,87),(36,1),(112,1)]), "utf-8")
