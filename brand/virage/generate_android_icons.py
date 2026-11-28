from PIL import Image, ImageOps
from pathlib import Path

src = Image.open('brand/virage/icon-source.jpg').convert('RGB')
res = Path('app/android/app/src/virage/res')
sizes = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}
for density, size in sizes.items():
    folder = res / f'mipmap-{density}'
    folder.mkdir(parents=True, exist_ok=True)
    icon = src.resize((size, size), Image.Resampling.LANCZOS)
    icon.save(folder / 'ic_launcher.png', optimize=True)
    icon.save(folder / 'ic_launcher_round.png', optimize=True)

nodpi = res / 'drawable-nodpi'
nodpi.mkdir(parents=True, exist_ok=True)

# Adaptive icons crop the outer part of the foreground: keep the complete
# source artwork inside the 66% safe zone instead of filling the whole canvas.
foreground = Image.new('RGBA', (432, 432), (0, 0, 0, 0))
logo = src.resize((280, 280), Image.Resampling.LANCZOS).convert('RGBA')
foreground.alpha_composite(logo, ((432 - 280) // 2, (432 - 280) // 2))
foreground.save(nodpi / 'ic_launcher_foreground.png', optimize=True)

src.resize((288, 288), Image.Resampling.LANCZOS).save(
    nodpi / 'splash_logo.png', optimize=True
)

gray = ImageOps.grayscale(src)
mask = gray.point(lambda v: 255 if v > 170 else 0)
mono = Image.new('RGBA', src.size, (255, 255, 255, 0))
mono.putalpha(mask)
mono_small = mono.resize((280, 280), Image.Resampling.LANCZOS)
mono_foreground = Image.new('RGBA', (432, 432), (0, 0, 0, 0))
mono_foreground.alpha_composite(mono_small, ((432 - 280) // 2, (432 - 280) // 2))
mono_foreground.save(nodpi / 'ic_launcher_monochrome.png', optimize=True)

for name in ('values', 'values-night'):
    path = res / name / 'colors.xml'
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text('''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#0B0A0B</color>
    <color name="splash_background">#0B0A0B</color>
</resources>
''', encoding='utf-8')

for name in ('ic_launcher.xml', 'ic_launcher_round.xml'):
    path = res / 'mipmap-anydpi-v26' / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text('''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@drawable/ic_launcher_foreground" />
    <monochrome android:drawable="@drawable/ic_launcher_monochrome" />
</adaptive-icon>
''', encoding='utf-8')
