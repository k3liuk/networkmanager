import struct

src = r'C:\Users\lukel\Desktop\Toggle-NetAdapters-Web-v1.0.2.exe'
dst = r'C:\Users\lukel\Desktop\Toggle-NetAdapters-Web-v1.0.2-eth2.exe'

with open(src, 'rb') as f:
    b = bytearray(f.read())

needle = '以太网'.encode('utf-8')          # 9 bytes
hits = []
i = 0
while True:
    j = b.find(needle, i)
    if j < 0:
        break
    hits.append(j)
    i = j + 1
assert len(hits) == 3, hits

# Only change adapter name: "以太网" -> "以太网 2" (insert " 2" after each)
text_start, text_end = 512, 36864
events = []
for h in hits:
    events.append((h + len(needle), 0, ' 2'.encode('ascii')))
events.sort()

body = bytearray()
idx = text_start
for pos, rm, ins in events:
    body += b[idx:pos]
    idx = pos + rm
    body += ins
body += b[idx:text_end]

base_len = text_end - text_start
extra = len(body) - base_len
padding = base_len - 36200
assert extra <= padding, ('padding exhausted', extra, padding)
if extra > 0:
    del body[len(body) - extra:]

out = bytearray(b)
out[512:512 + len(body)] = body

old_len = struct.unpack_from('<I', b, 7744)[0]
struct.pack_into('<I', out, 7744, old_len + extra)
old_rva = struct.unpack_from('<I', b, 520)[0]
struct.pack_into('<I', out, 520, old_rva + extra)
old_vs = struct.unpack_from('<I', b, 400)[0]
struct.pack_into('<I', out, 400, old_vs + extra)

with open(dst, 'wb') as f:
    f.write(out)

print('hits=', hits)
print('extra=', extra, 'resource_len=', old_len, '->', old_len + extra)
print('written=', dst, 'size=', len(out))
