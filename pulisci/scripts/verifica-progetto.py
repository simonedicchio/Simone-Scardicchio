#!/usr/bin/env python3
from pathlib import Path
import plistlib, sys
root = Path(__file__).resolve().parents[1]
required = [
    "project.yml", "README.md",
    "PulisciSpazioBomber/Info.plist",
    "PulisciSpazioBomber/PulisciSpazioBomberApp.swift",
    ".github/workflows/build-ipa-non-firmato.yml",
]
errors = [f"Manca {p}" for p in required if not (root/p).exists()]
if not errors:
    plist = plistlib.loads((root/"PulisciSpazioBomber/Info.plist").read_bytes())
    if "NSPhotoLibraryUsageDescription" not in plist:
        errors.append("Manca NSPhotoLibraryUsageDescription")
    swift = (root/"PulisciSpazioBomber/PulisciSpazioBomberApp.swift").read_text()
    for forbidden in ["URLSession", "http://", "https://", "apiKey", "API_KEY"]:
        if forbidden in swift:
            errors.append(f"Trovato contenuto vietato: {forbidden}")
    for needed in ["requestAuthorization", "deleteAssets", "photoScreenshot", "photoLive", "SHA256", "isNetworkAccessAllowed = false"]:
        if needed not in swift:
            errors.append(f"Manca funzione attesa: {needed}")
    if swift.count("{") != swift.count("}"):
        errors.append("Graffe Swift non bilanciate")
if errors:
    print("\n".join(errors)); sys.exit(1)
print("OK: file, plist, privacy locale e funzioni PhotoKit presenti.")
