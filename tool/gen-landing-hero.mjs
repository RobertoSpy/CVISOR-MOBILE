// Draws the landing hero's first frame (scroll 0, the phone's still sheets) as one SVG from the site's
// tunnel data (frontend/src/shared/components/site/paper/tunnel.ts), the way TunnelCanvas and the crew
// layer paint it: sheets deepest first with their offset shadow and white edge, the bubbles, the lip, the crew.
//   node --experimental-strip-types tool/gen-landing-hero.mjs
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const tunnelTs = path.resolve(here, '../../frontend/src/shared/components/site/paper/tunnel.ts');
const tmp = path.resolve(here, '../build/tunnel-data.mts');
fs.mkdirSync(path.dirname(tmp), { recursive: true });
fs.copyFileSync(tunnelTs, tmp);
const T = await import(pathToFileURL(tmp).href);

const [ox, oy] = T.TUNNEL_CENTER;
// SWAY at swing .5 (no idle motion on phones): odd sheets 0deg, even ones .15deg.
const SWAY = [[-0.8, 0.8], [0.9, -0.6]];
const rgba = (c) => {
  const m = /^rgba\(([\d.]+),\s*([\d.]+),\s*([\d.]+),\s*([\d.]+)\)$/.exec(c);
  if (!m) return `fill="${c}"`;
  const hex = '#' + [m[1], m[2], m[3]].map((v) => Number(v).toString(16).padStart(2, '0')).join('');
  return `fill="${hex}" fill-opacity="${m[4]}"`;
};
const strokeRgba = (c) => rgba(c).replace('fill=', 'stroke=').replace('fill-opacity=', 'stroke-opacity=');

let out = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1440 900">
<defs><radialGradient id="deep" gradientUnits="userSpaceOnUse" cx="${ox}" cy="${oy}" r="420"><stop offset="0" stop-color="#ffffff"/><stop offset=".16" stop-color="#e3f7ef"/><stop offset=".42" stop-color="#6aa3ff"/><stop offset="1" stop-color="#1e4fd6"/></radialGradient></defs>
<rect x="-400" y="-400" width="2240" height="1700" fill="url(#deep)"/>
`;
for (let k = T.TUNNEL_HOLES.length - 1; k >= 0; k--) {
  const [from, to] = SWAY[k % 2 === 1 ? 0 : 1];
  const angle = from + (to - from) * 0.5;
  const d = T.TUNNEL_FRAME + T.TUNNEL_HOLES[k];
  out += `<g transform="rotate(${angle.toFixed(3)} ${ox} ${oy})">`;
  out += `<path d="${d}" fill-rule="evenodd" transform="translate(-14 18)" ${rgba('rgba(12,32,96,.24)')}/>`;
  out += `<path d="${d}" fill-rule="evenodd" fill="${T.TUNNEL_COLORS[k]}"/>`;
  if (k > 0) out += `<path d="${d}" fill="none" stroke="#ffffff" stroke-opacity=".6" stroke-width="2"/>`;
  for (const [sheet, x, y, r] of T.TUNNEL_BUBBLES) {
    if (sheet !== k) continue;
    if (r > 6) {
      for (const [dx, dy, color] of [[-3, 4, 'rgba(12,32,96,.25)'], [0, 0, '#ffffff']]) {
        out += `<circle cx="${x + dx}" cy="${y + dy}" r="${r}" fill="none" stroke-width="${(r * 0.55).toFixed(2)}" ${color.startsWith('rgba') ? strokeRgba(color) : `stroke="${color}"`}/>`;
      }
    } else {
      out += `<circle cx="${x}" cy="${y}" r="${r}" fill="#ffffff"/>`;
    }
  }
  out += `</g>\n`;
}
// The crew layer: the lip with its shadow, each student with an offset flat shadow.
out += `<path d="${T.TUNNEL_LIP}" transform="translate(-12 -12)" ${rgba('rgba(12,32,96,.14)')}/><path d="${T.TUNNEL_LIP}" fill="#ffffff"/>\n`;
const part = (p, fill) => {
  const c = fill ?? p.fill;
  const f = c.startsWith('rgba') ? rgba(c) : `fill="${c}"`;
  switch (p.t) {
    case 'strap': return `<path d="${p.d}" ${f.replace('fill=', 'stroke=').replace('fill-opacity=', 'stroke-opacity=')} stroke-width="6" stroke-linecap="round" fill="none"/>`;
    case 'path': return `<path d="${p.d}" ${f}/>`;
    case 'circle': return `<circle cx="${p.cx}" cy="${p.cy}" r="${p.r}" ${f}/>`;
    case 'ellipse': return `<ellipse cx="${p.cx}" cy="${p.cy}" rx="${p.rx}" ry="${p.ry}" ${f}/>`;
    case 'rect': return `<rect x="${p.x}" y="${p.y}" width="${p.width}" height="${p.height}"${p.rx != null ? ` rx="${p.rx}"` : ''} ${f}/>`;
  }
  return '';
};
for (const person of T.TUNNEL_CREW) {
  out += `<g transform="${person.at}"><g transform="translate(-6 6)">${person.parts.map((p) => part(p, 'rgba(12,32,96,.22)')).join('')}</g>${person.parts.map((p) => part(p)).join('')}</g>\n`;
}
out += '</svg>\n';
fs.writeFileSync(path.resolve(here, '../assets/images/landing-hero.svg'), out);
fs.rmSync(tmp);
console.log('landing-hero.svg', out.length, 'bytes');
