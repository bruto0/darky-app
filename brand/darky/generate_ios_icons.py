from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'design/icon/icon-1024.png'
OUT = ROOT / 'app/ios/Runner/Assets.xcassets/AppIcon.appiconset'

# The same square artwork is used by the Android launcher icons. It is
# already opaque, as required for the iOS App Store icon.
sizes = {
    'Icon-App-20x20@1x.png': 20,
    'Icon-App-20x20@2x.png': 40,
    'Icon-App-20x20@3x.png': 60,
    'Icon-App-29x29@1x.png': 29,
    'Icon-App-29x29@2x.png': 58,
    'Icon-App-29x29@3x.png': 87,
    'Icon-App-40x40@1x.png': 40,
    'Icon-App-40x40@2x.png': 80,
    'Icon-App-40x40@3x.png': 120,
    'Icon-App-60x60@2x.png': 120,
    'Icon-App-60x60@3x.png': 180,
    'Icon-App-76x76@1x.png': 76,
    'Icon-App-76x76@2x.png': 152,
    'Icon-App-83.5x83.5@2x.png': 167,
    'Icon-App-1024x1024@1x.png': 1024,
}

with Image.open(SOURCE) as source:
    if source.mode != 'RGB' or source.size != (1024, 1024):
        raise ValueError('Expected an opaque 1024x1024 RGB icon')
    artwork = source.copy()

for name, size in sizes.items():
    artwork.resize((size, size), Image.Resampling.LANCZOS).save(
        OUT / name, format='PNG', optimize=True
    )
