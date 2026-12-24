# CVISOR — aplicația mobilă (Flutter)

Aplicația de telefon a CVISOR, aceleași ecrane ca site-ul (`frontend/`), pe Android, iOS și web.
Vorbește cu același backend (`backend/`) și folosește aceleași texte (dicționarele site-ului).

## APK de release (producție), pe scurt

1. Instalează **Flutter 3.47.9**, **Android Studio**, **JDK 17** și **Node.js 24**.
2. Cere în privat, de la echipă, cele două fișiere de semnare: cheia (`cvisor-local-test.jks`) și `key.properties`.
3. Pune-le în folderul `android/`. Sunt excluse din git: **nu le urca niciodată aici**, repo-ul e public.
4. Din folderul proiectului:

   ```bash
   git checkout dev
   git pull
   flutter pub get --enforce-lockfile
   node tool/build.mjs apk production
   ```

5. APK-ul pentru telefoanele de acum (≈ 18 MB) e aici: `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`.

Aplicația folosește serverul real, `api.cvisor.ro`: pentru probe folosește un cont și o organizație de test.
Pentru lucru pe backend-ul local, vezi „Pornire”.

Portarea este în curs. Înregistrarea unei rute nu dovedește că toate stările și acțiunile ei au fost
verificate față de React. Paginile publice au acum implementări, inclusiv pagina principală,
evenimente, organizații, universități, documente și portalul partenerului. Profilul studentului are
editoare pentru fotografie, identitate, studii, experiență, limbi, contact și linkuri. Organizația
și contul oficial Admin refolosesc aceleași editoare pentru profil, media, contacte, FAQ și
departamente. Afilierea și datele legale au fluxuri proprii comune unde se aplică.

Decuparea fotografiilor este comună tuturor rolurilor, cu poziționare, zoom, resetare și export PNG;
uploadul păstrează tipul MIME cerut de backend pentru imagini și CV-uri PDF.

Configurațiile de mediu, semnarea, API/CDN, webul la `/mobile/` și legăturile cu site-ul sunt
documentate în [PRODUCTION.md](PRODUCTION.md). Nu sunt necesare conturi noi pentru utilizatori:
aplicația și React folosesc același backend.

Paritatea vizuală integrală cu React nu este încă demonstrată. Landingul include acum scene legate
de scroll, evantai de evenimente, poveste eveniment–CV, facultate, parteneri și mișcare redusă.
Verificarea pe dispozitiv a camerei, uploadurilor și
distribuirii fișierelor rămân de verificat/completat. Buildul web și API-ul simulat nu validează
aceste funcții hardware. Notificările push native nu sunt implementate; lista notificărilor din
aplicație folosește backendul comun. Buildul iOS și testul nativ au trecut pe macOS CI;
[rularea și dovezile](https://github.com/RobertoSpy/CVisor/actions/runs/43864807878) includ
Keychain, API-ul public real și navigarea spre autentificare. Dispozitivele fizice rămân de verificat.

Google Sign-In este integrat cu SDK Android/iOS și verificare criptografică în backend; configurarea
clienților OAuth și testul cu un cont real sunt descrise în `PRODUCTION.md`. Registrul organizației
implementează ramura activă React: ciorne, trimitere, import pe hârtie, operații în masă, certificate,
încetare și PDF/CSV. Flagul `FEATURE_VOLUNTEER_CONTRACTS` controlează împreună ecranul și navigația.
Auditul detaliat, cu rutele, verificările și limitele, este în
[verification/mobile-audit.md](verification/mobile-audit.md).

Revizia funcțională a adăugat restaurarea sesiunii native, reîncercarea uploadurilor și descărcărilor
după expirarea tokenului, sincronizarea creditelor după acțiuni și golirea cache-ului la schimbarea
contului/rolului. Payload-urile de profil din testele UI sunt verificate și cu validatorii backendului.

Exporturile PDF (CV, date personale, contracte, certificate, rapoarte organizație, partener și
recompense Admin) folosesc generatorul comun din `lib/core/exports/`. Previzualizarea PDF,
descărcarea și tipărirea folosesc aceiași octeți, cu fonturi locale pentru diacritice și paginare.
PDF.js este inclus local, pentru preview web fără CDN. CSV-urile au BOM UTF-8, citare și protecție
pentru formule; JSON-ul păstrează datele complete. QR-urile PNG au fundal alb și margine de scanare,
iar calendarul ICS gestionează trecerea peste miezul nopții și plierea liniilor UTF-8.
### Compatibilitatea cu API-ul

Jobul mobil `Flutter API compatibility` rulează `node tool/check-api-contract.cjs` la push și la pull request.
Compară apelurile literale din Dart cu metodele și rutele backendului, verifică obiectele JSON simple și câmpurile de răspuns cerute de client. Listează separat numărul apelurilor construite dinamic.
Referința din `tool/mobile-api-contract.json` conține operațiile consumate de aplicație și commitul CVisor verificat.

Pentru verificarea directă cu un checkout CVisor care are dependențele backend instalate, setează `CVISOR_ROOT` la rădăcina lui și rulează aceeași comandă. După o schimbare intenționată a contractului, rulează `node tool/check-api-contract.cjs --refresh`, verifică diferențele și include referința actualizată în schimbarea mobilă.

Verificare suplimentară: `flutter test test/exports_test.dart`, apoi `python tool/check-exports.py`.
Mostrele sintetice și paginile randate sunt în `verification/exports/`; testele browser verifică
și hash-ul PDF-ului afișat față de descărcare. Dialogurile native și imprimanta fizică necesită dispozitiv.

Componentele reutilizabile de profil sunt în `lib/features/common/`: previzualizările primesc date
și acțiuni de la rol, iar editorul comun gestionează formularul și salvarea. Payload-urile API rămân
în adaptoarele rolurilor, pentru a păstra contractele și secțiunile existente.

Atlasul local și rezultatele verificărilor pot fi regenerate astfel (din rădăcina repo-ului):

```bash
node mobile/tool/update-atlas.mjs                 # actualizează starea și manifestul rutelor
node mobile/tool/update-atlas.mjs /cale/atlas4    # opțional: importă capturi React existente
node mobile/tool/serve-atlas.mjs 8091             # http://127.0.0.1:8091/status.html
```

Sursa atlasului este în `.atlas-publish/` (exclusă local din Git). Pagina de stare afișează buildul
Flutter curent și distinge capturile istorice de verificările curente. Modificarea sursei locale nu
publică schimbările pe linkul Claude; acesta necesită acces la editorul artefactului.

## Fără internet, cache și mărimea aplicației

- **Banda „Nu ai internet”** (`lib/core/ui/connection_strip.dart`) apare în aplicație, sus, și împinge ecranul în jos. Telefonul anunță imediat când pică rețeaua; o cerere eșuată e verificată întâi cu `/health`. Când revine conexiunea, ecranele se recitesc singure.
- **Ce merge fără internet:** paginile deschise deja (`OfflineStore` din `lib/core/api/offline.dart`). Se păstrează doar căile din lista `_kept`: profilul propriu, evenimente, aplicări, salvate, credite, notificări, CV, hartă. Nu se păstrează date ale altora, contracte, date de identitate, coduri sau sesiuni. O cale nouă se adaugă în listă doar dacă răspunsul conține numai datele omului logat sau date publice.
- **Ce nu merge:** orice trimitere (aplicare, salvare, publicare). E refuzată pe loc, cu mesaj, iar banda se scutură.
- **Limite pe telefon:** 2 MB pentru pagini (14 zile), 12 MB pentru hartă (14 zile), 50 MB de memorie pentru imagini, cât aplicația e deschisă. Paginile se șterg la delogare și la schimbarea contului.
- **APK mic:** `node tool/build.mjs apk production` comprimă bibliotecile și scurtează numele din cod. Pentru Google Play se folosește `appbundle`, pe care Play îl comprimă singur la descărcare. Folderul `build/debug-info` al fiecărei versiuni publicate trebuie păstrat: fără el, rapoartele de erori nu se pot citi.

## Ce îți trebuie

- **Flutter 3.47.9** (canal `stable`, fixat în `.fvmrc`) — `flutter --version`
- **Android Studio** cu un emulator (sau un telefon Android cu depanare USB), JDK 17
- pentru iOS: un Mac cu Xcode
- **Node.js 24** (doar pentru serverul web local și testele UI)
- backend-ul pornit: din repo-ul CVisor, `docker compose up -d` (API pe `http://localhost:5000`)

## Pornire

```bash
flutter pub get --enforce-lockfile
flutter run --dart-define-from-file=config/development.json
```

Profilul de dezvoltare folosește API-ul de pe calculator prin `10.0.2.2:5000` pe emulatorul Android
și `127.0.0.1:5000` pe simulatorul iOS. Activează `FEATURE_VOLUNTEER_CONTRACTS=true` și în
stackul local CVisor ca să poți testa registrul.

Pentru un telefon din aceeași rețea Wi-Fi, setează `CVISOR_LAN_HOST` la IPv4-ul calculatorului și
pornește Compose în CVisor cu `docker compose -f docker-compose.yml -f docker-compose.phone.yml up -d`.
Override-ul publică API-ul la acel IP, pe portul 5001.

```bash
node tool/build.mjs apk development --device-host 192.168.1.10
# Pentru rulare directă pe un iPhone de pe Mac:
flutter run --dart-define-from-file=config/development.json --dart-define=API_BASE=http://192.168.1.10:5001 --dart-define=SITE_BASE=http://192.168.1.10:3000
```

Înlocuiește IP-ul din exemple cu cel setat în `CVISOR_LAN_HOST`. Pe iPhone, permite accesul la
rețeaua locală când îl cere iOS. Buildurile de distribuție
folosesc `config/production.json`, cu API la `https://api.cvisor.ro`. Accesul la registru rămâne
controlat de API pentru fiecare organizație.

Conturi de test (după scenariile din `backend/`): `student@cvisor.test`, `organizatie@cvisor.test`,
`facultate@cvisor.test`, `admin@cvisor.test` — parola `CvisorTest1!`.

### În browser

```bash
flutter build web --release --no-web-resources-cdn --dart-define-from-file=config/development-web.json
node tool/serve.mjs 8090          # http://localhost:8090 ; /api merge la backend-ul de pe :5000
```

`tool/serve.mjs` servește build-ul și trimite `/api` și `/uploads` la backend pe aceeași adresă, ca site-ul.

## Texte

Textele vin din dicționarele site-ului, copiate în `assets/i18n`. După ce schimbi un dicționar în frontend:

```bash
node tool/sync-i18n.mjs
python tool/sync-hero.py          # exportă vectorul existent din React după modificarea lui
```

`node tool/sync-i18n.mjs --check` verifică în CI că dicționarele Flutter coincid cu versiunea React folosită la test.

## Unelte de dev: schimbarea contului (`DEV_TOOLS`)

Ca la site (`DevRoleSwitcher`), un admin poate intra într-un cont de test (`@cvisor.test`: student, organizație, facultate) și se poate întoarce, fără deconectare.
În aplicație apare un buton mic **DEV** deasupra conținutului, cu lista conturilor.

| Unde | Ce trebuie |
|---|---|
| Aplicația | build făcut cu `--dart-define=DEV_TOOLS=true` (`config/development.json` și `development-web.json` îl au deja pe `true`) |
| API-ul | `DEV_IMPERSONATION=true` (implicit pornit doar în `docker-compose.yml` local; în producție e `false`, iar `/api/dev` nici nu există) |

Cum e ținut departe de producție:

- `DEV_TOOLS` e o constantă la compilare: un build fără el (Google Play; `config/production*.json` îl au pe `false`) nu conține codul.
- `AppEnvironment.validate()` refuză să pornească un build `APP_ENV=production` care îl are.
- API-ul răspunde 404 la `/api/dev` fără `DEV_IMPERSONATION`, 403 oricui nu e admin sau cont schimbat de un admin, și intră doar în conturi `@cvisor.test`.
- Butonul apare doar dacă `GET /api/dev/accounts` răspunde cu succes.

Pe telefon API-ul întoarce token-urile și un marcaj semnat (`devMarker`) în răspunsul `POST /api/dev/switch`; aplicația îl trimite înapoi în headerul `x-dev-imp`, ca să te poți întoarce la admin. Pe web le țin cookie-urile, ca la site.

```bash
flutter run --dart-define-from-file=config/development.json                 # cu unelte dev
flutter build appbundle --dart-define-from-file=config/production.json      # fără ele (Google Play)
```

## Teste

```bash
flutter analyze                 # analiză statică
flutter test                    # logica (comparată cu cea a site-ului), dicționarele, componente și ecrane

# testele UI (Playwright) pe build-ul web, cu API-ul simulat din tests/ui/mock (nu cer CVisor):
flutter build web --release --no-web-resources-cdn --dart-define=VERIFY=true --dart-define=FEATURE_VOLUNTEER_CONTRACTS=true
cd tests/ui && npm ci && npx playwright install chromium && npm test
```

`VERIFY=true` publică în pagină `window.cvisorTexts()` (unde e desenat fiecare text), din care testele citesc ecranul.
În CI, la fiecare push pe `dev` și `main`:

- `ci.yml`: contractul cu API-ul, analiza, testele (o dată în UTC și o dată pe ora României), buildul web și testele UI pe API-ul simulat din `tests/ui/mock`, fără secrete. Jobul „Copies from CVisor are current” compară textele, contractul și simularea cu repo-ul privat CVisor doar dacă există secretul `CVISOR_READ_TOKEN`; altfel afișează un avertisment;
- `mobile-android.yml` și `mobile-ios.yml`: aplicația pornită pe emulator și pe simulator, cu pluginurile native;
- `workflow-lint.yml`: verifică fișierele de CI. Unul greșit nu rulează deloc și nu spune de ce.

Comparația la pixel cu site-ul se pornește manual: Actions → Continuous Integration → Run workflow → `visual_parity`.
Runnerul `tests/ui/run.mjs` pornește și oprește direct serverele Node, inclusiv pe Windows. Porturile
4311 și 4320 trebuie să fie libere; runnerul nu oprește serverele altor sesiuni. Raportul JSON este
scris în `tests/ui/test-results/results.json` și este folosit de pagina de stare a atlasului.

`route-audit.spec.mjs` verifică deschiderea rutelor pentru vizitator și cele patru roluri.
Acesta înregistrează separat erorile de date ale fixture-ului; nu certifică toate butoanele,
stările sau comparația vizuală. `tool/audit-mobile.mjs` reunește rezultatele complete, logurile
curente de analiză/build și inspecția exporturilor, fără a redata verificările vechi de producție.

## Structură

- `lib/core` — temă (culorile și tipografia site-ului), componente, API, sesiune, router
- `lib/features` — ecranele, pe roluri (`student`, `organization`, `faculty`, `admin`, `settings`, `public`)
- `tool/` — serverul web local și sincronizarea dicționarelor
- `tests/ui` — testele UI Playwright
