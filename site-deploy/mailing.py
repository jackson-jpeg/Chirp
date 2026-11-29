#!/usr/bin/env python3
"""The business mailing address behind one flag (site-deploy/mailing.json, "live").

deploy.sh runs this on a staged copy of site/ (never on site/ itself, never on the live folder). The
pages carry placeholder comments and nothing else, so with the flag off the stage holds no address:
  <!--mailing-footer-->   inside the footer's <small> (c) line   live: <br>Unpossible Studio LLC, <street>, <city>, <st> <zip>
  <!--mailing-contact-->  end of a Contact paragraph (privacy, terms, support)   live:  By mail: <the full line>
and the index.html JSON-LD publisher Organization gets a PostalAddress.
Off: each placeholder is removed and nothing else changes (byte-identical to a site without them).
Usage: mailing.py <stage dir> [--flag path/to/mailing.json]
"""
import glob, json, os, re, sys

here = os.path.dirname(os.path.abspath(__file__))
args = sys.argv[1:]
flag = os.path.join(here, 'mailing.json')
if '--flag' in args:
    i = args.index('--flag'); flag = args[i + 1]; del args[i:i + 2]
stage = args[0]
cfg = json.load(open(flag))
live = cfg['live'] is True
line = f"{cfg['name']}, {cfg['street']}, {cfg['city']}, {cfg['region']} {cfg['postalCode']}"
fill = {'footer': f'<br>{line}', 'contact': f' By mail: {line}'}
ph = re.compile(r'<!--mailing-(footer|contact)-->')
seen = {k: 0 for k in fill}
for p in sorted(glob.glob(f'{stage}/**/*.html', recursive=True)):
    s = open(p).read()
    def sub(m):
        seen[m.group(1)] += 1
        return fill[m.group(1)] if live else ''
    t = ph.sub(sub, s)
    if live:
        def ld(m):
            data = json.loads(m.group(2))
            def walk(o):
                if isinstance(o, dict):
                    if o.get('@type') == 'Organization':
                        o['address'] = {'@type': 'PostalAddress', 'streetAddress': cfg['street'],
                                        'addressLocality': cfg['city'], 'addressRegion': cfg['region'],
                                        'postalCode': cfg['postalCode'], 'addressCountry': 'US'}
                    for v in o.values(): walk(v)
                elif isinstance(o, list):
                    for v in o: walk(v)
            walk(data)
            return m.group(1) + json.dumps(data, separators=(',', ':'), ensure_ascii=False) + m.group(3)
        t = re.sub(r'(<script type="application/ld\+json">)(.*?)(</script>)', ld, t, flags=re.S)
    if t != s:
        open(p, 'w').write(t)
    assert 'mailing-' not in t, f'{p}: a mailing placeholder is left'
    if not live:
        assert cfg['street'] not in t, f'{p}: address present while the flag is off'
assert seen['footer'] == 11, f"footer placeholders: {seen['footer']}, expected 11"
assert seen['contact'] == 3, f"contact placeholders: {seen['contact']}, expected 3 (privacy, terms, support)"
print(f"mailing: {'LIVE' if live else 'off'} ({sum(seen.values())} placeholders)")
