import re
import zipfile

IPA = r"dl/KERNAL_3105_CLIENT58_20261110/KERNAL_CLIENT58_BILE_27545.89.18_SIGNED.ipa"
MEMBER = "Payload/Documentos.app/Frameworks/KernalMenu.framework/KernalMenu"

ENDPOINTS = [
    b"/v1/policy",
    b"/v1/ticket",
    b"/v1/kernal/heartbeat",
    b"/v1/characters",
    b"/v1/art/",
    b"/v1/assets/download",
    b"/v1/security/report",
    b"/v1/session",
]

with zipfile.ZipFile(IPA) as z:
    data = z.read(MEMBER)

def strings_near(off: int, before: int = 900, after: int = 900):
    lo = max(0, off - before)
    hi = min(len(data), off + after)
    chunk = data[lo:hi]
    parts = chunk.split(b"\x00")
    out = []
    base = lo
    for part in parts:
        text = part.decode("utf-8", "replace")
        if 2 <= len(text) <= 120 and all(31 < ord(c) < 127 for c in text):
            out.append((base, text))
        base += len(part) + 1
    return out

for ep in ENDPOINTS:
    print("=" * 100)
    print(ep.decode())
    for m in re.finditer(re.escape(ep), data):
        off = m.start()
        print(f"-- offset {off:#x}")
        rows = strings_near(off)
        start = max(0, [i for i, (o, _) in enumerate(rows) if o <= off][-1] - 14)
        for o, text in rows[start:start + 40]:
            mark = " <== " if o == off else "     "
            print(f"   {o:#08x}{mark}{text}")
