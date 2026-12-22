#!/usr/bin/env python3
"""Generate the Maps Plus ding: a short bell (fundamental + inharmonic
partial, exponential decay) as 16-bit PCM WAV, emitted as a C array."""
import math, struct, wave, io, sys

RATE = 44100
DUR = 0.72

def synth():
    frames = bytearray()
    f0 = 1046.5  # C6
    partials = [(1.0, 1.0), (2.76, 0.42), (5.40, 0.14)]  # bell-like inharmonicity
    for i in range(int(RATE * DUR)):
        t = i / RATE
        env = math.exp(-t * 5.2)
        atk = min(1.0, t / 0.006)  # 6 ms attack
        s = sum(a * math.sin(2 * math.pi * f0 * r * t) for r, a in partials)
        v = 0.72 * atk * env * s
        frames += struct.pack('<h', max(-32767, min(32767, int(v * 32767))))
    buf = io.BytesIO()
    w = wave.open(buf, 'wb')
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
    w.writeframes(bytes(frames))
    w.close()
    return buf.getvalue()

wav = synth()
out_c = sys.argv[1] if len(sys.argv) > 1 else 'Source/DingData.c'
out_h = sys.argv[2] if len(sys.argv) > 2 else 'Source/DingData.h'

with open(out_c, 'w') as f:
    f.write('#include "DingData.h"\n\nconst unsigned char MPDingWav[] = {\n')
    for i in range(0, len(wav), 24):
        f.write(','.join(str(b) for b in wav[i:i + 24]) + ',\n')
    f.write('};\nconst unsigned int MPDingWavLen = sizeof(MPDingWav);\n')
with open(out_h, 'w') as f:
    f.write('#include <stddef.h>\n\n'
            'extern const unsigned char MPDingWav[];\nextern const unsigned int MPDingWavLen;\n')
print(f'wrote {len(wav)} bytes wav -> {out_c}')
