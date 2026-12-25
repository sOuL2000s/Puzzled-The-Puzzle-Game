"""Adds Puzzled's Android pieces to the project that `flutter create` generates.

Run from the app/ folder, after `flutter create --platforms=android ...`:

    python3 native/android/apply.py
"""
import pathlib
import shutil

PERMISSIONS = [
    'android.permission.INTERNET',
    'android.permission.REQUEST_INSTALL_PACKAGES',  # to install updates from inside the app
]

app = pathlib.Path(__file__).resolve().parents[2]
main = app / 'android' / 'app' / 'src' / 'main'

manifest = main / 'AndroidManifest.xml'
s = manifest.read_text()
for permission in PERMISSIONS:
    if permission not in s:
        end = s.index('>', s.index('<manifest')) + 1
        s = s[:end] + f'\n    <uses-permission android:name="{permission}"/>' + s[end:]
s = s.replace('android:label="puzzled"', 'android:label="Puzzled"')
manifest.write_text(s)

target = main / 'kotlin' / 'com' / 'puzzled' / 'puzzled' / 'MainActivity.kt'
if not target.exists():
    raise SystemExit(f'Expected flutter create to have made {target}. Has the package name changed?')
shutil.copyfile(pathlib.Path(__file__).with_name('MainActivity.kt'), target)
print('Android project updated.')
