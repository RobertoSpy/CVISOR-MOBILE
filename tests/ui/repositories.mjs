import path from 'node:path';
import { fileURLToPath } from 'node:url';

export const mobileRoot = fileURLToPath(new URL('../../', import.meta.url));
/** The API the tests talk to: the mock kept here (tool/sync-ui-mock.mjs), or a CVisor checkout when CVISOR_ROOT names one. */
export const cvisorRoot = process.env.CVISOR_ROOT ? path.resolve(process.env.CVISOR_ROOT) : path.join(mobileRoot, 'tests', 'ui', 'mock');
