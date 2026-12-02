import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

export const mobileRoot = fileURLToPath(new URL('../../', import.meta.url));
export const cvisorRoot = path.resolve(process.env.CVISOR_ROOT || path.join(mobileRoot, '..', 'CVisor'));

export const backendRequire = createRequire(path.join(cvisorRoot, 'backend/package.json'));
