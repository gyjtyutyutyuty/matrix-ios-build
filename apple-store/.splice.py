from pathlib import Path

root = Path(__file__).resolve().parent
index = root / "index.html"
s = index.read_text(encoding="utf-8")
home = (root / ".tmp-home.html").read_text(encoding="utf-8")

start = s.index("      <!-- INICIO -->")
end = s.index("      <!-- ESTADÍSTICAS -->")
s = s[:start] + home + s[end:]

start = s.index("      <!-- MODELO 3D -->")
end = s.index("      <!-- AGRESIVOS -->")
s = s[:start] + s[end:]

index.write_text(s, encoding="utf-8")
print("ok", len(s))
