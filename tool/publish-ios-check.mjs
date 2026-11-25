// Publish only the current Flutter sources and iOS workflow on an isolated validation branch.
// The user's branch and index stay untouched; server credentials never enter the snapshot.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import {execFileSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';

const root = fileURLToPath(new URL('../../', import.meta.url));
const branch = 'codex/ios-validation-20261116';
const sources = [
  '.github/workflows/mobile-ios.yml',
  'mobile/.gitignore', 'mobile/.metadata', 'mobile/.fvmrc',
  'mobile/analysis_options.yaml', 'mobile/pubspec.yaml', 'mobile/pubspec.lock',
  'mobile/lib', 'mobile/assets', 'mobile/ios', 'mobile/test', 'mobile/integration_test',
  'mobile/config/production.json',
];
const git = (args, options = {}) => execFileSync('git', args, {
  cwd: root, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], ...options,
}).trim();
const files = git(['ls-files', '--cached', '--others', '--exclude-standard', '-z', '--', ...sources])
  .split('\0').filter(Boolean).sort();
const manifest = files.map(file => {
  if (/(^|\/)\.env(?:\.|$)|Signing\.xcconfig$|Generated\.xcconfig$/.test(file)) {
    throw new Error(`Private/generated configuration in snapshot: ${file}`);
  }
  const data = fs.readFileSync(path.join(root, file));
  if (data.includes(Buffer.from('GOCSPX-')) || data.includes(Buffer.from('-----BEGIN PRIVATE KEY-----'))) {
    throw new Error(`Credential detected in ${file}`);
  }
  return {file, bytes: data.length, sha256: crypto.createHash('sha256').update(data).digest('hex')};
});
const snapshot = crypto.createHash('sha256').update(JSON.stringify(manifest)).digest('hex');
console.log(JSON.stringify({branch, files: files.length, bytes: manifest.reduce((n,f) => n+f.bytes,0), snapshot}));
if (!process.argv.includes('--publish')) process.exit(0);

const temporaryIndex = path.join(root, 'tmp', `ios-ci-${process.pid}.index`);
fs.mkdirSync(path.dirname(temporaryIndex), {recursive:true});
const env = {...process.env, GIT_INDEX_FILE:temporaryIndex};
try {
  const parent = git(['rev-parse','HEAD']);
  git(['read-tree',parent],{env});
  git(['add','--',...sources],{env});
  const tree = git(['write-tree'],{env});
  const commit = git(['commit-tree',tree,'-p',parent,'-m','Validate current Flutter sources on iOS simulator'],{env});
  git(['push','origin',`${commit}:refs/heads/${branch}`]);
  fs.mkdirSync(path.join(root,'mobile/verification'),{recursive:true});
  fs.writeFileSync(path.join(root,'mobile/verification/ios-ci-request.json'),JSON.stringify({
    checkedAt:new Date().toISOString(),branch,commit,snapshot,files:manifest,
    scope:'iOS simulator; no Apple signing or interactive Google account login',
  },null,2)+'\n');
  console.log(JSON.stringify({branch,commit,published:true}));
} finally {
  if (fs.existsSync(temporaryIndex)) fs.unlinkSync(temporaryIndex);
}
