import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const root = fileURLToPath(new URL('../../', import.meta.url));
const declarations = fs.readFileSync(path.join(root,'mobile/lib/features/routes.dart'),'utf8');
export function declaredRoutes(name) {
  const block = new RegExp(`const ${name} = \\[([\\s\\S]*?)\\];`).exec(declarations)?.[1];
  if (!block) throw new Error(`Missing ${name}`);
  return [...block.matchAll(/'([^']+)'/g)].map(m=>m[1]);
}
export const appRoutes = declaredRoutes('appPaths');
export const publicRoutes = ['/', ...declaredRoutes('publicPaths')];
export const authRoutes = ['/login','/register','/register/cont','/register/verify','/forgot-password'];
export function concreteRoute(value) {
  return value.replace(':oppId','1').replace(':code','test').replace(':id','1').replace(':slug','audit-cv').replace(':uuid','valid').replace(':oras','iasi').replace(':domain','test-university').replace(':ref','test-faculty');
}
function shape(value) { return value.replace(/\[[^\]]+\]|:[^/]+/g,':param'); }
export function routeCatalog() {
  const pages=[];
  const app = path.join(root,'frontend/src/app');
  function walk(dir) {
    for (const item of fs.readdirSync(dir,{withFileTypes:true})) {
      const file=path.join(dir,item.name);
      if(item.isDirectory()) walk(file);
      else if(/^page\.(tsx|ts|jsx|js)$/.test(item.name)) {
        const route='/'+path.relative(app,path.dirname(file)).split(path.sep).filter(s=>!s.startsWith('(')&&s!=='[locale]').join('/');
        pages.push(route);
      }
    }
  }
  walk(app);
  const mobile = [...appRoutes,...publicRoutes,...authRoutes,'/change-password'];
  const declared = new Set(mobile.map(shape));
  return [...new Set(pages)].sort().map(web=> {
    const expected=shape(web)==='/faculty/:param' ? '/faculty-public/:ref' : web;
    return {web,mobile:expected,mapped:declared.has(shape(expected)),kind:expected===web?'direct':'canonical link alias'};
  });
}
