# Client Google OAuth pentru CVISOR iOS

Clientul Web și secretul server există în `.env.production` și au fost verificate direct la Google.
Nu modifica și nu înlocui acel client. Pentru aplicație creează încă un client, de tip iOS,
în același proiect Google Cloud, cu numărul **1033598176387**.

1. Deschide [Credentials în proiectul CVISOR](https://console.cloud.google.com/apis/credentials?project=1033598176387).
2. Alege **Create Credentials → OAuth client ID**; dacă interfața te duce în Google Auth Platform,
   folosește **Clients → Create client**.
3. Completează:

   | Câmp | Valoare |
   | --- | --- |
   | Application type | **iOS** |
   | Name | `CVISOR iOS` |
   | Bundle ID | `ro.cvisor.cvisor` |
   | App Store ID | Gol, aplicația nu este încă publicată |
   | Team ID | Gol deocamdată; completează identitatea Apple când există |

4. Apasă **Create** și copiază **Client ID**, care se termină în `.apps.googleusercontent.com`.
   ID-ul trebuie să fie diferit de clientul Web. Configurația iOS nu folosește secretul Web.
5. Adaugă în `.env.production`:

   ```dotenv
   GOOGLE_IOS_CLIENT_ID=<ID-ul clientului iOS>
   ```

6. Din rădăcina repositoryului rulează:

   ```powershell
   node mobile/tool/configure-ios-google.mjs --check
   node mobile/tool/configure-ios-google.mjs
   ```

Scriptul completează ID-ul public în `mobile/config/production.json` și cele două variabile Google
din `mobile/ios/Flutter/Signing.xcconfig`, păstrând eventualele setări Apple existente.
Schema URL inversată se calculează automat. Secretul server nu este copiat în Flutter.
`Signing.xcconfig` este ignorat de Git și trebuie generat și pe Mac/runner înainte de buildul Google.
După sincronizarea JSON-ului public, pe Mac/runner poți folosi fără `.env.production` și fără
dependențele backendului:

```bash
node mobile/tool/configure-ios-google.mjs --from-public-config
```

Doar adăugarea variabilei în `.env.production` nu schimbă o aplicație deja compilată.

7. Recompilează pe macOS cu `--dart-define-from-file=config/production.json`. Pentru simulator:

   ```bash
   flutter build ios --simulator --debug --no-codesign --dart-define-from-file=config/production.json
   ```

8. Înainte de loginul nativ, backendul de producție trebuie să ruleze codul actual din repository:
   `/api/auth/providers` trebuie să returneze `googleNative: true` și `googleServerClientId`, iar
   `POST /api/auth/google/native` trebuie să existe. La verificarea din 16 noiembrie, producția
   declara doar `google: true`; endpointurile noi sunt verificate pe backendul local și nu au fost
   publicate de această validare. Clientul Web/secretul nu trebuie schimbate la deploy.
9. Verificarea completă de login se face interactiv: alege un cont Google de test, confirmă
   revenirea în CVISOR și încărcarea sesiunii de student; apoi verifică logout și anularea loginului.
   Dacă Google Auth Platform are Audience în modul Testing, adaugă contul respectiv la Test users.

Buildul și testul nativ fără login Google au trecut deja pe
[macOS CI](https://github.com/RobertoSpy/CVisor/actions/runs/43864807878).
Acest rezultat nu validează alegerea interactivă a unui cont Google sau distribuirea în App Store.

Pașii pentru client și câmpurile opționale urmează [documentația Google](https://developers.google.com/identity/sign-in/ios/api-access).
Configurarea clientului și schemei URL urmează [Google Sign-In pentru iOS](https://developers.google.com/identity/sign-in/ios/start-integrating)
și [pluginul Flutter oficial](https://pub.dev/packages/google_sign_in_ios).
