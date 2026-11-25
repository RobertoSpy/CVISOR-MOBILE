// Public platform identifiers only. Missing identifiers deliberately authorize no application.
export const mobileLinkPaths = [
  '/oportunitati/*', '/organizatii/*', '/cv/*', '/verify/*', '/certificat-voluntariat/*', '/document/*', '/ro/document/*', '/en/document/*',
  '/app', '/app/*', '/admin', '/admin/*', '/organization', '/organization/*', '/faculty', '/faculty/*', '/faculty-public/*',
  '/settings', '/settings/*', '/partener',
  '/en/oportunitati/*', '/en/organizatii/*', '/en/cv/*', '/en/verify/*', '/en/certificat-voluntariat/*', '/en/faculty/*',
];
type MobileEnvironment = Record<string, string | undefined>;
export function androidAssociation(env: MobileEnvironment = process.env) {
  const raw = (env.MOBILE_ANDROID_SHA256_CERT_FINGERPRINTS || '').trim();
  if (!raw) return [];
  const fingerprints = raw.split(/[,\s]+/).filter(Boolean).map(value => value.toUpperCase());
  if (fingerprints.some(value => !/^(?:[A-F0-9]{2}:){31}[A-F0-9]{2}$/.test(value))) throw new Error('Invalid MOBILE_ANDROID_SHA256_CERT_FINGERPRINTS');
  const packageName = env.MOBILE_ANDROID_PACKAGE_ID || 'ro.cvisor.cvisor';
  if (!/^[a-zA-Z]\w*(?:\.\w+)+$/.test(packageName)) throw new Error('Invalid MOBILE_ANDROID_PACKAGE_ID');
  return [{ relation: ['delegate_permission/common.handle_all_urls'], target: { namespace: 'android_app', package_name: packageName, sha256_cert_fingerprints: [...new Set(fingerprints)] } }];
}
export function appleAssociation(env: MobileEnvironment = process.env) {
  const team = env.MOBILE_APPLE_TEAM_ID || '';
  if (!team) return { applinks: { apps: [], details: [] } };
  if (!/^[A-Z0-9]{10}$/.test(team)) throw new Error('Invalid MOBILE_APPLE_TEAM_ID');
  const bundle = env.MOBILE_IOS_BUNDLE_ID || 'ro.cvisor.cvisor';
  if (!/^[a-zA-Z]\w*(?:\.[a-zA-Z0-9-]+)+$/.test(bundle)) throw new Error('Invalid MOBILE_IOS_BUNDLE_ID');
  return { applinks: { apps: [], details: [{ appID: `${team}.${bundle}`, paths: mobileLinkPaths }] } };
}
