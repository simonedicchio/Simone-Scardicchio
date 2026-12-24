#!/usr/bin/env python3
"""Controlli statici del prototipo Tastiera Bomber (non compila iOS)."""
from pathlib import Path
import plistlib
import sys

root = Path(__file__).resolve().parents[1]
required = [
    "README.md",
    "project.yml",
    "TastieraBomber/TastieraBomberApp.swift",
    "TastieraBomber/Info.plist",
    "TastieraBomberKeyboard/KeyboardViewController.swift",
    "TastieraBomberKeyboard/Info.plist",
    "Fonts/LEGGIMI-FONT.md",
]
errors = []
for rel in required:
    if not (root / rel).is_file():
        errors.append(f"manca {rel}")

for rel in ["TastieraBomber/Info.plist", "TastieraBomberKeyboard/Info.plist"]:
    try:
        with open(root / rel, "rb") as fh:
            plistlib.load(fh)
    except Exception as exc:  # noqa: BLE001
        errors.append(f"plist non valido {rel}: {exc}")

kb_plist = plistlib.loads((root / "TastieraBomberKeyboard/Info.plist").read_bytes())
attrs = kb_plist.get("NSExtension", {}).get("NSExtensionAttributes", {})
if kb_plist.get("NSExtension", {}).get("NSExtensionPointIdentifier") != "com.apple.keyboard-service":
    errors.append("NSExtensionPointIdentifier non è com.apple.keyboard-service")
if attrs.get("RequestsOpenAccess") is not True:
    errors.append("RequestsOpenAccess deve essere true per Copia/Incolla")
if attrs.get("PrimaryLanguage") != "it-IT":
    errors.append("PrimaryLanguage deve essere it-IT")

swift = "\n".join(p.read_text(encoding="utf-8") for p in root.rglob("*.swift"))
for forbidden in ["URLSession", "apiKey", "API_KEY", "sk-", "http://", "https://"]:
    if forbidden in swift:
        errors.append(f"contenuto vietato nel codice Swift: {forbidden}")
for expected in ["UIPasteboard.general.string", "hasFullAccess", "advanceToNextInputMode"]:
    if expected not in swift:
        errors.append(f"manca nel codice Swift: {expected}")

fonts = sorted(p.name for p in (root / "Fonts").glob("*.ttf"))
print("Font TTF presenti:", fonts if fonts else "nessuno (fallback attivo, vedi Fonts/LEGGIMI-FONT.md)")

if errors:
    print("ERRORI:")
    for error in errors:
        print("-", error)
    sys.exit(1)
print("OK: file, plist e controlli privacy statici superati. Build iOS non verificata (serve Xcode/macOS).")
