import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
const root = fileURLToPath(new URL('../verification/exports/', import.meta.url));
const sharp = createRequire(new URL('../../backend/package.json', import.meta.url))('sharp');
const decode = createRequire(new URL('../../frontend/package.json', import.meta.url))('jsqr');
const results = [];
for (const [file, expected] of [['qr.png','https://cvisor.ro/validate/123/test'],['story.png','https://cvisor.ro/oportunitati/workshop-de-leadership'],['certificate-1.png','/certificat-voluntariat/12345678-abcd-1234-5678-123456789abc']]) {
  const {data,info} = await sharp(path.join(root,file)).ensureAlpha().raw().toBuffer({resolveWithObject:true});
  const qr = decode(new Uint8ClampedArray(data), info.width, info.height);
  if (!qr || !qr.data.endsWith(expected)) throw new Error(`QR could not be decoded correctly: ${file}`);
  results.push({file,decoded:qr.data});
}
fs.writeFileSync(path.join(root,'qr-inspection.json'),JSON.stringify(results,null,2));
console.log('Decoded QR PNG, Story and certificate PDF QR successfully.');
