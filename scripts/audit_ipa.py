#!/usr/bin/env python3
"""Audit Maps Plus output IPAs. Exit !=0 on any failed assertion."""
import zipfile, plistlib, struct, math, collections, sys, hashlib

path = sys.argv[1]
expect_bundle = sys.argv[2] if len(sys.argv) > 2 else None
z = zipfile.ZipFile(path)
names = z.namelist()
fails = []

apps = sorted({n.split('/')[1] for n in names if n.startswith('Payload/') and len(n.split('/')) > 1 and n.split('/')[1].endswith('.app')})
assert len(apps) == 1, f'expected exactly one .app in Payload, got {apps}'
app = apps[0]
pl = plistlib.loads(z.read(f'Payload/{app}/Info.plist'))
bid = pl.get('CFBundleIdentifier')
ver = pl.get('CFBundleShortVersionString')
print(f'app={app} bundle={bid} version={ver}')
if expect_bundle and bid != expect_bundle:
    fails.append(f'bundle id is {bid}, expected {expect_bundle}')

# Frameworks
fw = [n for n in names if n.startswith(f'Payload/{app}/Frameworks/') and n.endswith('.dylib')]
print('framework dylibs:', [n.split('/')[-1] for n in fw])
if not any('MapsPlus.dylib' in n for n in fw):
    fails.append('Frameworks/MapsPlus.dylib missing')
if any('Watch' in n for n in names[:10**9] and '.app/' in n and '/Watch/' in n):
    fails.append('watch app still present')

# Main binary Mach-O audit
exe = f'Payload/{app}/{pl["CFBundleExecutable"]}'
data = z.read(exe)
print(f'main binary: {len(data)} bytes, sha256 {hashlib.sha256(data).hexdigest()[:12]}')
assert struct.unpack('<I', data[:4])[0] == 0xfeedfacf, 'not arm64 Mach-O'
ncmds, _ = struct.unpack('<II', data[16:24])
off = 32
dylibs, crypt, rpaths = [], None, []
for _ in range(ncmds):
    cmd, cmdsize = struct.unpack('<II', data[off:off + 8])
    base = cmd & 0x7fffffff
    if base in (0xc, 0x18, 0x1f):
        nameoff, = struct.unpack('<I', data[off + 8:off + 12])
        end = data.find(b'\0', off + nameoff)
        dylibs.append((base, data[off + nameoff:end].decode()))
    elif base in (0x21, 0x2C):
        co, cs, cid = struct.unpack('<III', data[off + 8:off + 20])
        crypt = (base, co, cs, cid)
    elif base == 0x1C:
        nameoff, = struct.unpack('<I', data[off + 8:off + 12])
        end = data.find(b'\0', off + nameoff)
        rpaths.append(data[off + nameoff:end].decode())
    off += cmdsize

if not crypt or crypt[3] != 0:
    fails.append(f'cryptid != 0 ({crypt})')
co, cs = (crypt[1], crypt[2]) if crypt else (0, 0)
chunk = data[co:co + cs]
if len(chunk) > 8 << 20:
    chunk = chunk[:4 << 20] + chunk[len(chunk)//2:][:4 << 20]
cnt = collections.Counter(chunk)
ent = -sum((v / len(chunk)) * math.log2(v / len(chunk)) for v in cnt.values())
print(f'crypt-region entropy: {ent:.3f}')
if ent > 7.55:
    fails.append(f'entropy {ent:.2f} looks encrypted')

names_lc = [n for _, n in dylibs]
mapsplus_lc = [n for n in names_lc if 'MapsPlus' in n]
if not mapsplus_lc:
    fails.append('no MapsPlus load command in main binary')
print('mapsplus load cmd:', mapsplus_lc, '| rpaths:', rpaths)
bad = [n for n in names_lc if any(s in n.lower() for s in
       ('substrate', 'substitute', 'ellekit', 'frida'))]
if bad:
    fails.append(f'unexpected tweak-loader dylibs: {bad}')

if fails:
    print('AUDIT FAILED:')
    [print(' -', f) for f in fails]
    sys.exit(1)
print('AUDIT OK')
