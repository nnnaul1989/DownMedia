from pathlib import Path
import struct
import subprocess

root = Path.cwd()
source = root / 'work/media_saver_icon_1024.png'

def png_at(size: int, destination: Path):
    destination.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(['sips', '-z', str(size), str(size), str(source), '--out', str(destination)], check=True, stdout=subprocess.DEVNULL)

mac = root / 'macos/Runner/Assets.xcassets/AppIcon.appiconset'
for size in [16, 32, 64, 128, 256, 512, 1024]:
    png_at(size, mac / f'app_icon_{size}.png')

ios = root / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
for name, size in {
    'Icon-App-20x20@1x.png':20, 'Icon-App-20x20@2x.png':40, 'Icon-App-20x20@3x.png':60,
    'Icon-App-29x29@1x.png':29, 'Icon-App-29x29@2x.png':58, 'Icon-App-29x29@3x.png':87,
    'Icon-App-40x40@1x.png':40, 'Icon-App-40x40@2x.png':80, 'Icon-App-40x40@3x.png':120,
    'Icon-App-60x60@2x.png':120, 'Icon-App-60x60@3x.png':180,
    'Icon-App-76x76@1x.png':76, 'Icon-App-76x76@2x.png':152,
    'Icon-App-83.5x83.5@2x.png':167, 'Icon-App-1024x1024@1x.png':1024,
}.items():
    png_at(size, ios / name)

android = root / 'android/app/src/main/res'
for density, size in {'mdpi':48, 'hdpi':72, 'xhdpi':96, 'xxhdpi':144, 'xxxhdpi':192}.items():
    png_at(size, android / f'mipmap-{density}/ic_launcher.png')

# Windows ICO with PNG-compressed frames from 16 through 256 pixels.
frames = []
for size in [16, 32, 48, 64, 128, 256]:
    frame = root / f'work/icon_{size}.png'
    png_at(size, frame)
    frames.append((size, frame.read_bytes()))
header = struct.pack('<HHH', 0, 1, len(frames))
offset = 6 + 16 * len(frames)
entries = []
for size, data in frames:
    dimension = size if size < 256 else 0
    entries.append(struct.pack('<BBBBHHII', dimension, dimension, 0, 0, 1, 32, len(data), offset))
    offset += len(data)
(root / 'windows/runner/resources/app_icon.ico').write_bytes(header + b''.join(entries) + b''.join(data for _, data in frames))

# High-resolution source is also available for the Linux package's icon metadata.
png_at(256, root / 'linux/runner/resources/app_icon.png')
