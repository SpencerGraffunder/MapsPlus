#!/usr/bin/env python3
"""Validate a decrypted Google Maps base IPA."""
import zipfile, plistlib, struct, math, collections, sys

path = sys.argv[1]
z = zipfile.ZipFile(path)
info = [n for n in z.namelist()
        if n.startswith('Payload/') and n.count('/') == 2 and n.endswith('.app/Info.plist')]
assert len(info) == 1, f'unexpected Payload layout: {info}'
pl = plistlib.loads(z.read(info[0]))
assert pl['CFBundleIdentifier'] == 'com.google.Maps', pl['CFBundleIdentifier']
exe = 'Payload/' + info[0].split('/')[1] + '/' + pl['CFBundleExecutable']
d = z.read(exe)
assert struct.unpack('<I', d[:4])[0] == 0xfeedfacf, 'not arm64 Mach-O'
ncmds, _ = struct.unpack('<II', d[16:24])
off, crypt = 32, None
for _ in range(ncmds):
    cmd, cmdsize = struct.unpack('<II', d[off:off + 8])
    if (cmd & 0x7fffffff) in (0x21, 0x2C):
        co, cs, cid = struct.unpack('<III', d[off + 8:off + 20])
        crypt = (co, cs, cid)
    off += cmdsize
assert crypt and crypt[2] == 0, f'base IPA is still encrypted (cryptid={None if not crypt else crypt[2]})'
chunk = d[crypt[0]:crypt[0] + crypt[1]]
if len(chunk) > 8 << 20:
    chunk = chunk[:4 << 20] + chunk[len(chunk) // 2:][:4 << 20]
cnt = collections.Counter(chunk)
ent = -sum((v / len(chunk)) * math.log2(v / len(chunk)) for v in cnt.values())
assert ent < 7.55, f'crypt region entropy {ent:.2f} looks encrypted'
print(f'base ok: {pl["CFBundleIdentifier"]} {pl["CFBundleShortVersionString"]} (entropy {ent:.2f})')
