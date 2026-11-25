// Import only the public iOS OAuth client ID; the web client secret stays on the server.
import fs from 'node:fs';
import path from 'node:path';
import {createRequire} from 'node:module';
import {fileURLToPath} from 'node:url';
const root = fileURLToPath(new URL('../../', import.meta.url));
const configFile=path.join(root,'mobile/config/production.json');
const config=JSON.parse(fs.readFileSync(configFile,'utf8'));
const fromPublicConfig=process.argv.includes('--from-public-config');
const require = createRequire(path.join(root,'backend/package.json'));
const env = fromPublicConfig ? {} : require('dotenv').parse(fs.readFileSync(path.join(root,'.env.production')));
const id = (fromPublicConfig ? config.GOOGLE_IOS_CLIENT_ID : env.GOOGLE_IOS_CLIENT_ID)?.trim();
if (!id) {
  console.error('Adaugă GOOGLE_IOS_CLIENT_ID în .env.production după pașii din mobile/GOOGLE-IOS.md.');
  process.exit(2);
}
if (!/^\d+-[a-z0-9]+\.apps\.googleusercontent\.com$/.test(id) || id===env.GOOGLE_CLIENT_ID) {
  throw new Error('GOOGLE_IOS_CLIENT_ID trebuie să fie clientul iOS, diferit de clientul Web.');
}
if (env.GOOGLE_CLIENT_ID && id.split('-')[0]!==env.GOOGLE_CLIENT_ID.split('-')[0]) {
  throw new Error('Clientul iOS trebuie creat în același proiect Google Cloud ca clientul Web.');
}
const reversed=id.split('.').reverse().join('.');
const signingFile=path.join(root,'mobile/ios/Flutter/Signing.xcconfig');
config.GOOGLE_IOS_CLIENT_ID=id;
let signing=fs.existsSync(signingFile)?fs.readFileSync(signingFile,'utf8'):'';
for (const [key,value] of Object.entries({GOOGLE_IOS_CLIENT_ID:id,GOOGLE_IOS_REVERSED_CLIENT_ID:reversed})) {
  const pattern=new RegExp(`^\\s*${key}\\s*=.*$`,'m');
  signing=pattern.test(signing)?signing.replace(pattern,`${key} = ${value}`):`${signing.trimEnd()}\n${key} = ${value}\n`;
}
if (!process.argv.includes('--check')) {
  fs.writeFileSync(configFile,JSON.stringify(config,null,2)+'\n');
  fs.writeFileSync(signingFile,signing.trimStart());
}
console.log(JSON.stringify({configured:!process.argv.includes('--check'),bundleId:'ro.cvisor.cvisor',
  publicClientId:id,reversedClientId:reversed,files:['mobile/config/production.json','mobile/ios/Flutter/Signing.xcconfig'],
  serverSecretCopied:false}));
