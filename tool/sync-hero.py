"""Export the existing React vector illustration; no screenshot or duplicate geometry."""
import json
import re
from pathlib import Path
from xml.sax.saxutils import quoteattr

repo = Path(__file__).resolve().parents[2]
source = (repo / 'frontend/src/shared/components/site/paper/tunnel.ts').read_text(encoding='utf-8')

def constant(name):
    match = re.search(r'export const ' + name + r'(?:\s*:[^=]+)?\s*=\s*(.*?);', source)
    return json.loads(re.sub(r'\s+as const$', '', match[1]))

frame, holes, colors = [constant(n) for n in ['TUNNEL_FRAME', 'TUNNEL_HOLES', 'TUNNEL_COLORS']]
svg = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1440 900">',
       '<defs><radialGradient id="deep" cx="75%" cy="44%" r="50%"><stop stop-color="#fff"/><stop offset=".42" stop-color="#6aa3ff"/><stop offset="1" stop-color="#1e4fd6"/></radialGradient></defs>',
       '<rect width="1440" height="900" fill="url(#deep)"/>']
for i in reversed(range(len(holes))):
    path = quoteattr(frame + holes[i])
    svg += [f'<path d={path} fill="#0c2060" opacity=".24" fill-rule="evenodd" transform="translate(-14 18)"/>',
            f'<path d={path} fill="{colors[i]}" fill-rule="evenodd"/>']
    layer = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1440 900"><path d={path} fill="#0c2060" opacity=".24" fill-rule="evenodd" transform="translate(-14 18)"/><path d={path} fill="{colors[i]}" fill-rule="evenodd"/></svg>'
    (repo / f'mobile/assets/images/landing-layer-{i}.svg').write_text(layer, encoding='utf-8')
crew_start = len(svg)
svg.append(f'<path d={quoteattr(constant("TUNNEL_LIP"))} fill="#fff"/>')
for person in constant('TUNNEL_CREW'):
    svg.append(f'<g transform={quoteattr(person["at"])}>')
    for part in person['parts']:
        part = dict(part)
        tag = part.pop('t')
        if tag == 'strap':
            tag = 'path'
            part.update({'stroke': part['fill'], 'stroke-width': 6, 'stroke-linecap': 'round', 'fill': 'none'})
        svg.append('<' + tag + ' ' + ' '.join(k + '=' + quoteattr(str(v)) for k, v in part.items()) + '/>')
    svg.append('</g>')
svg.append('</svg>')
(repo / 'mobile/assets/images/landing-crew.svg').write_text('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1440 900">' + ''.join(svg[crew_start:]), encoding='utf-8')
target = repo / 'mobile/assets/images/landing-tunnel.svg'
target.write_text('\n'.join(svg), encoding='utf-8')
print(target.name, target.stat().st_size)

# The four existing paper university layers, exported without inventing another illustration.
faculties = (repo / 'frontend/src/shared/components/site/landing/Faculties.tsx').read_text(encoding='utf-8')
layers = re.findall(r'<svg viewBox="0 0 400 400">(.*?)</svg>', faculties, flags=re.S)
assert len(layers) == 4
for index, content in enumerate(layers):
    (repo / f'mobile/assets/images/landing-faculty-{index}.svg').write_text('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 400">'+content+'</svg>', encoding='utf-8')
