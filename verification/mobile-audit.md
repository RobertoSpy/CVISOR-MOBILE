# Audit mobile - 2026-11-16T13:13:31.978Z

**Nu este finalizat integral.**

Verificat acum:

- 92/92 rute React au corespondent Flutter.
- 109 navigări pe cele cinci grupuri, fără ecran generic, eroare JavaScript sau redirect neașteptat. Acțiunile și toate stările fiecărei pagini nu sunt acoperite de acest smoke.
- Dart: zero probleme; 68 teste Flutter trecute; 61 scenarii browser trecute, fără omise sau instabile. API-ul UI este simulat.
- 13 mostre PDF (42 pagini) și 3 coduri QR validate. Previewurile browser sunt verificate la 320, 390 și 1440 px.
- Build web de verificare și APK Android debug regenerate; fără testare pe dispozitiv.
- 1 pagini afișează un mesaj de eroare de date în fixture; vezi rândurile din JSON.

Rămâne de făcut:

- **missing**: Notificările push native nu sunt implementate; comutatorul este dezactivat. Sursă: `mobile/lib/features/settings/settings_home.dart:125`.
- **server-credentials-validated-awaiting-account-and-platforms**: Perechea client ID/secret a fost verificată direct la Google cu un cod invalid și un secret greșit de control. Backendul local pornește OAuth și refuză tokenurile native invalide. Producția nu expune încă providerul nativ și necesită deployul backendului actual. Loginul cu un cont real și clienții OAuth Android/iOS rămân de verificat. Sursă: `mobile/PRODUCTION.md`.
- **unverified**: Nu există o comparație curentă pentru fiecare pagină, rol și stare care să demonstreze diferență vizuală sub 1,5%. Capturile din atlas nu dovedesc acest prag.
- **simulator-passed-physical-hardware-unverified**: iOS a trecut pe macOS CI: build, pornire în simulator, Keychain, API public real și navigare login. Camera, uploadurile, partajarea, imprimanta și dispozitivele fizice rămân neverificate.
- **awaiting-user-planned-external-setup**: Configurațiile și variabilele sunt pregătite. Semnarea release, certificatele, Apple Team ID și activarea App Links/Universal Links așteaptă viitoarele identități de magazin, conform deciziei utilizatorului. Sursă: `mobile/PRODUCTION.md`.
- **prepared-not-deployed**: Deployul real și politica CORS a bucketului CDN nu au fost aplicate. Verificarea locală Docker/Nginx din checks.json are propriul timestamp; acest audit nu o redatează. Sursă: `mobile/PRODUCTION.md`.

Rezultatele locale de producție salvate anterior păstrează data lor. Configurația pregătită nu echivalează cu publicarea aplicației. Detaliile și fiecare navigare sunt în [mobile-audit.json](mobile-audit.json).

Implementat și verificat în această revizie:

- Observatorul UI exclude paginile păstrate în afara ecranului și elementele complet transparente; auditul rutelor așteaptă terminarea tranziției Cupertino înaintea capturării destinației.
- Reverificare registru: reîncărcarea formularului după o eroare funcționează; editarea păstrează rolul și departamentul ciornei; orele cu virgulă sunt trimise numeric (12,5 devine 12.5). Trei scenarii UI au reprodus problemele înaintea remedierii.
- Google Sign-In Android/iOS prin SDK, verificare criptografică pe backend, sesiune/referral comune, logout SDK și întoarcere OAuth în Flutter web.
- Registru activ: ciorne, editare, trimitere cu confirmare, import de pe hârtie, operații în masă, certificate, încetare și export PDF/CSV. Flag comun cu navigația; release necesită activare coordonată cu React și backend.
- Landing: tunel pe straturi, bec/vizor, povestea eveniment–CV, evantai, facultate pe straturi, parteneri animați, FAQ, revelări și valuri; mișcare redusă și oprire în fundal.

56 teste backend trecute pentru Google și contracte. Buildul Flutter web de producție este compilat pentru /mobile/, fără VERIFY. Imaginea Docker actuală și Nginx au trecut smoke-ul local; aplicația nu a fost publicată.

iOS simulator: [macOS CI trecut](https://github.com/RobertoSpy/CVisor/actions/runs/43864807878); 68 teste Flutter și 1 test nativ. Hardware fizic, Google interactiv și semnarea pentru magazin rămân în afara verificării.

Regresiile registrului: [reproducere înainte de remediere](register-regressions-before.json) și [aceleași scenarii după remediere](register-regressions-after.json).
