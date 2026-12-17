# Flutter, site și API în producție

Aplicația folosește aceleași conturi, roluri și date ca React. Configurația actuală a infrastructurii
este `https://cvisor.ro` (site), `https://api.cvisor.ro` (API), `https://cdn.cvisor.ro` (imagini R2).
Fișierele private, inclusiv CV-urile încărcate, rămân pe API și folosesc sesiunea utilizatorului.

## Medii și build

| Mediu | Configurație | Utilizare |
| --- | --- | --- |
| Android și iOS local | `config/development.json` | Emulatorul Android folosește `10.0.2.2`, simulatorul iOS folosește `127.0.0.1`. Porturile sunt 5000 pentru API și 3000 pentru site. |
| Web local | `config/development-web.json` | API și imagini locale prin proxy-ul `tool/serve.mjs` |
| Producție Android/iOS | `config/production.json` | API HTTPS, site și CDN existente |
| Producție web | `config/production-web.json` | `/api` pe originea site-ului, aceleași cookie-uri ca React |
| Staging | copiază `config/staging.example.json` în `config/staging.json` | înlocuiește domeniile exemplu cu infrastructura reală |

Din rădăcina CVisor-mobile:

```bash
node tool/build.mjs web production --check
node tool/build.mjs web production
node tool/build.mjs appbundle production
# Pe Mac, cu identitatea Apple configurată:
node tool/build.mjs ipa production
```

Webul pregătit pentru `/mobile/` este în `build/web-production/`. Pentru Android/iOS, cheia de
semnare este obligatorie. `CVISOR_BUILD_NUMBER` poate seta un număr de build pozitiv; în workflowul
Android se folosește numărul rulării GitHub. Versiunea publică rămâne cea din `pubspec.yaml`.

`APP_ENV=production` sau `staging` verifică HTTPS și respinge adresele locale, domeniile exemplu,
credentialele în URL și `VERIFY=true`. Un build release nativ fără parametri folosește implicit
API-ul de producție. Testele browser folosesc explicit `APP_ENV=test` și `VERIFY=true`.
Fișierele JSON conțin exclusiv configurare publică. Parolele DB, JWT, cheile Google private,
cheile de semnare și tokenurile R2 rămân în server/CI, conform exemplelor existente ale backendului.

## Servirea webului lângă React

Din rădăcina repository-ului Flutter, pe hostul cu rețeaua externă `coolify`:

```bash
docker compose -f docker-compose.mobile.yml up -d --build --wait mobile-web
```

Acest serviciu publică Flutter la `https://cvisor.ro/mobile/`, cu prioritate Traefik doar pentru
acest prefix. Rutele React și proxy-ul său `/api` continuă să deservească site-ul. În acest fel
varianta Flutter web folosește aceeași origine și sesiune web. Nginx servește corect `.mjs`, WASM,
PDF.js local, refreshurile SPA și răspunde 404 pentru un asset lipsă. Fișierele aplicației sunt
revalidate, astfel încât un deploy nou să nu păstreze un `main.dart.js` vechi în cache.

`deploy/Dockerfile` construiește din sursa oficială Flutter 3.47.9, fixată la commitul verificat
`c197ca5199e9ee5661e865596c9c07294dfab51c`, și servește cu Nginx. `.fvmrc` și CI folosesc același patch.
Acesta include corecțiile runtime din [avizul Flutter 3.47.8](https://github.com/flutter/flutter/blob/3.47.9/CHANGELOG.md).
HTTPS este terminat de Traefik, ca pentru React/API.
Originile permise în backend trebuie să includă `https://cvisor.ro` și `https://www.cvisor.ro`.
Nu sunt necesare origini `10.0.2.2` în configurația serverului de producție.

Pentru imaginile și fotografiile PDF citite din CDN de Flutter web, politica CORS a bucketului R2
trebuie să permită GET/HEAD din ambele origini ale site-ului. `config/r2-cors.dashboard.json` este
regula pregătită pentru integrare în politica existentă a bucketului public. Verifică regulile
existente înainte de aplicare; un bucket separat de staging are propriile origini. După schimbarea
politicii pe un custom domain, reîmprospătează cache-ul CDN, conform
[documentației Cloudflare R2](https://developers.cloudflare.com/r2/buckets/cors/).

## Google Sign-In

Pașii exacți pentru crearea clientului iOS și completarea automată a configurației sunt în
[GOOGLE-IOS.md](GOOGLE-IOS.md).

Aplicația folosește SDK-ul `google_sign_in` pe Android/iOS. Trimite ID token-ul la
`POST /api/auth/google/native`; backendul verifică semnătura Google, expirarea, emitentul și
audiența cu biblioteca oficială `google-auth-library`. Apoi refolosește aceleași reguli de cont
student, asociere, invitație și sesiune ca React. Nu există o bază separată de utilizatori sau
o integrare Firebase Auth paralelă. Endpointul nu returnează tokenuri de sesiune citibile browserelor.

- Backend: setează `GOOGLE_CLIENT_ID` la clientul OAuth **Web** al proiectului Google Cloud.
  `GOOGLE_CLIENT_SECRET` și redirectul existent sunt necesare pentru fluxul browser React/Flutter web;
  secretul rămâne numai pe server.
- Android: în același proiect Google Cloud, înregistrează clientul Android pentru `ro.cvisor.cvisor`
  și amprenta SHA-1 a cheii cu care instalezi aplicația. Pentru test folosește cheia debug; pentru
  distribuție adaugă certificatul de semnare Google Play când există. Nu este obligatoriu un
  `google-services.json`: aplicația primește publicul server client ID din `/api/auth/providers`.
- iOS: înregistrează clientul iOS pentru același bundle ID. Completează `GOOGLE_IOS_CLIENT_ID` și
  `GOOGLE_IOS_REVERSED_CLIENT_ID` în `ios/Flutter/Signing.xcconfig`, după exemplu. Info.plist are
  `GIDClientID` și schema de întoarcere pregătite. Trece același client ID și prin
  `--dart-define=GOOGLE_IOS_CLIENT_ID=...` sau cheia publică `GOOGLE_IOS_CLIENT_ID` din JSON-ul de build;
  schema inversată rămâne în configurația Xcode. Fără acest client ID butonul iOS rămâne ascuns.
- Web la `/mobile/`: butonul folosește fluxul OAuth existent cu cookie HttpOnly și revine la ruta
  Flutter cerută, inclusiv la login dacă utilizatorul anulează. Nu primește tokenuri în URL.

Providerul este ascuns până când serverul îl declară configurat. Testele locale verifică tokenuri
RSA semnate local, refuzul tokenurilor invalide și contractele de sesiune. Alegerea unui cont Google
real pe dispozitiv necesită clienții OAuth și certificatele de mai sus.

Documentație: [backend Google](https://developers.google.com/identity/sign-in/android/backend-auth),
[SDK Flutter](https://pub.dev/packages/google_sign_in).

## Activarea registrului

Registrul organizației are fluxuri pentru ciorne, editare, semnare și trimitere, import de contracte
pe hârtie, creare în masă, certificate și încetare. PDF/CSV folosesc componentele comune de export.
Pentru activare, aliniază **toate trei**: `FEATURE_VOLUNTEER_CONTRACTS=true` pe backend,
`NEXT_PUBLIC_FEATURE_VOLUNTEER_CONTRACTS=true` la buildul React și `FEATURE_VOLUNTEER_CONTRACTS: true`
în fișierul JSON public folosit la buildul Flutter. Valorile release păstrează lansarea dezactivată
până când infrastructura este activată împreună. CI și buildul UI de verificare testează ramura activă.

## Cheia Android

Identificatorul aplicației este `ro.cvisor.cvisor`, identic cu bundle ID-ul iOS configurat.
Copiază `android/key.properties.example` în `android/key.properties` sau setează pe builder:

```text
CVISOR_ANDROID_STORE_FILE
CVISOR_ANDROID_STORE_PASSWORD
CVISOR_ANDROID_KEY_ALIAS
CVISOR_ANDROID_KEY_PASSWORD
```

Cheia nu se comite. Buildurile release se opresc dacă semnarea lipsește; nu folosesc cheia debug.
HTTP local este permis numai în manifestul Android debug. Backupul datelor aplicației este dezactivat
pentru a evita restaurarea tokenurilor criptate pe un dispozitiv cu altă cheie.

Workflowul manual `.github/workflows/mobile-release.yml` generează webul și, opțional, un AAB semnat.
Pentru AAB, configurează environment-ul GitHub `production` și secretele de mai sus, plus
`CVISOR_ANDROID_KEYSTORE_BASE64`. Acest workflow produce artefacte și nu publică în magazin.

## Linkuri între site și aplicația instalată

Manifestul Android și entitlement-ul iOS declară `cvisor.ro` și `www.cvisor.ro`.
Linkurile publice către evenimente, organizații, CV-uri și certificate, precum și rutele pe rol,
sunt deschise de routerul comun. `/en/...` păstrează limba; profilurile publice `/faculty/<ref>`
sunt adaptate la ecranul Flutter public. Cheia partenerului din `#k=...` este păstrată în fragment.

Frontendul servește public, fără autentificare și cu `application/json`:

```text
/.well-known/assetlinks.json
/.well-known/apple-app-site-association
```

După crearea conturilor de publicare, completează în mediul runtime al frontendului/Coolify:

```text
MOBILE_ANDROID_PACKAGE_ID=ro.cvisor.cvisor
MOBILE_ANDROID_SHA256_CERT_FINGERPRINTS=<SHA-256 public, cu octeți separați prin :>
MOBILE_IOS_BUNDLE_ID=ro.cvisor.cvisor
MOBILE_APPLE_TEAM_ID=<Team ID Apple>
```

Pentru Android se folosește certificatul **Play App Signing** al aplicației livrate, conform
[documentației Android](https://developer.android.com/training/app-links/configure-assetlinks),
cu mai multe amprente separate prin virgulă când este necesară rotația. Pentru iOS, completează pe
Mac `ios/Flutter/Signing.xcconfig` după exemplu și activează Associated Domains în identitatea Apple,
conform [documentației Apple](https://developer.apple.com/documentation/xcode/supporting-associated-domains).
În lipsa acestor identificatori, endpointurile returnează asocieri goale valide și nu autorizează
nicio aplicație. Nu au fost introduse certificate sau ID-uri fictive de magazin.

La activare, verifică ambele hostname-uri prin HTTPS, apoi pe dispozitiv:

```bash
adb shell pm verify-app-links --re-verify ro.cvisor.cvisor
adb shell pm get-app-links ro.cvisor.cvisor
adb shell am start -a android.intent.action.VIEW -d 'https://cvisor.ro/cv/<slug-real>'
```

Aplicația nativă păstrează separat tokenurile în stocarea securizată și folosește bearer/refresh
pe API; React și Flutter web folosesc cookie-uri HTTP-only. Contul este comun, iar autentificarea
browserului nu transferă tokenuri prin linkuri în aplicația nativă.
Tokenurile, identificatorul dispozitivului și cheia partenerului sunt izolate după mediu și originea
API-ului. Un token de producție nu este reutilizat când rulezi aceeași aplicație pe staging/local.

## Verificări și limite

```bash
flutter analyze
flutter test
node tool/build.mjs web production --check
node --test ../frontend/tests/mobile-association.test.mjs
```

Testele acoperă configurația API/CDN, interzicerea adreselor de dezvoltare în producție,
linkurile cu limbă/rol și configurația publică a asocierilor. `verification/checks.json` păstrează
rezultatele efectiv rulate. Publicarea în magazine, verificarea linkurilor de către Android/iOS,
provisioningul Apple și testele pe dispozitive reale se pot confirma după furnizarea identităților.
Push nativ rămâne neimplementat. Google Sign-In nativ este implementat; autentificarea cu un cont
real necesită clienții OAuth ai platformelor și o verificare interactivă separată.
Contractele de voluntariat rămân sub același feature flag ca backendul.

## Validare în CI

CI verifică analiza Dart, testele de logică și widgeturi cu raport de acoperire și UI-ul Flutter
cu Playwright. Jobul Playwright folosește fixture-ul și validatorii din repo-ul privat
`RobertoSpy/CVisor`. Adaugă secretul `CVISOR_READ_TOKEN` cu permisiune doar de citire
pentru acel repo. Variabila `CVISOR_PARITY_REF` poate fixa un commit CVisor pentru verificarea
unei versiuni, iar valoarea implicită este `dev`.

Android și iOS rulează `integration_test/native_smoke_test.dart` pe emulator, respectiv simulator.
Scenariul verifică stocarea securizată, răspunsul unui API local de test, redirecționarea spre login
și navigarea spre recuperarea parolei. Fiecare job compilează și aplicația nativă de dezvoltare.

[Rularea din 16 noiembrie 2026](https://github.com/RobertoSpy/CVisor/actions/runs/43864807878)
a trecut cu Flutter 3.47.9, Dart 3.13.7 și Xcode 16.4. Logurile și captura sunt în
`verification/ios-ci/verification/ios/`; commitul verificat este în `verification/ios-ci-result.json`.
Acest rezultat validează simulatorul, fără semnare pentru TestFlight/App Store, hardware fizic
sau alegerea unui cont Google real. `GOOGLE_IOS_CLIENT_ID` și schema inversată rămân necesare
pentru activarea Google pe iOS.

Datele server Google se citesc din `.env.production` prin Compose de producție și nu intră în
Flutter sau în Git. Pentru verificarea backendului local, `node tool/verify-google-runtime.mjs`
preia doar cele două variabile Google din acel fișier; baza de date și restul serviciilor păstrează
configurația locală `.env`. Raportul face diferența între pornirea OAuth și un login complet.
`node tool/verify-google-credentials.mjs` verifică perechea server direct la Google: codul
intenționat invalid produce `invalid_grant`, iar secretul greșit de control produce `invalid_client`.
Nu folosește coduri de utilizator și nu creează sesiuni. Rezultatul este în
`verification/google-credentials.json`.
