"""Packs everything that ships inside NexLoot Setup.exe into one zip: pack.py <out.zip>"""
import json, os, re, sys, zipfile
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); F = {}
for base, pre in (('payload', ''), ('installer/ui', 'ui/')):
    for d, _, fs in os.walk(os.path.join(R, base)):
        for f in fs:
            p = os.path.join(d, f); n = pre + os.path.relpath(p, os.path.join(R, base)).replace(os.sep, '/')
            if n != 'db/install.sql': F[n] = open(p, 'rb').read()
v = dict(addon=re.search(rb'^## Version:\s*(\S+)', F['addon/NexLoot/NexLoot.toc'], re.M)[1].decode(), web=re.search(rb'name="nexloot-web" content="([^"]+)"', F['web/index.html'])[1].decode(), companion=re.search(rb"AppVersion\s*=\s*'([^']+)'", F['companion/NexLootCompanion.ps1'])[1].decode())
txt = b'\n'.join(b for n, b in F.items() if not n.endswith(('.png', '.woff2', '.tga'))).decode('utf-8', 'replace')
bad = re.search(r'sb_publishable_[A-Za-z0-9_-]{20,}|sb_secret_[A-Za-z0-9]|webhooks/\d{10,}/[A-Za-z0-9]|NEXLOOT1:[A-Za-z0-9+/=]{40,}|eyJ[A-Za-z0-9_-]{30,}|[a-z]{20}\.supabase\.co', txt)
if bad: sys.exit('secret in payload: ' + bad[0][:24])
if 'NexLootWebData = nil' not in F['addon/NexLoot/WebData.lua'].decode(): sys.exit('WebData.lua must be empty')
F['versionen.json'] = json.dumps(v).encode()
with zipfile.ZipFile(sys.argv[1], 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for n in sorted(F): i = zipfile.ZipInfo(n, (2026, 1, 1, 0, 0, 0)); i.compress_type = zipfile.ZIP_DEFLATED; i.external_attr = 0o644 << 16; z.writestr(i, F[n])
ver = json.load(open(os.path.join(R, 'version.json')))
if {k: ver[k] for k in v} != v: sys.exit('version.json does not match the payload: %s' % v)
print(len(F), 'files,', os.path.getsize(sys.argv[1]), 'bytes,', v)
