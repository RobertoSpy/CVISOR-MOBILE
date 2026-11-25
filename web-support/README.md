# web-support: the website's half of the app links

These files were moved out of the CVisor repo (2026-11-25). They are NOT part of the Flutter app: they are
what the **website** (`cvisor.ro`) has to serve so Android App Links and iOS Universal Links open the app.
They were still untracked (never committed or deployed) when they were moved.

| File (same path in the CVisor repo) | Role |
|---|---|
| `frontend/src/app/.well-known/assetlinks.json/route.ts` | Android Digital Asset Links |
| `frontend/src/app/.well-known/apple-app-site-association/route.ts` | iOS Universal Links |
| `frontend/src/shared/lib/mobile-association.ts` | builds both documents from the environment |
| `frontend/tests/mobile-association.test.mjs` | tests for the above (`npm test` in `frontend/`) |

To serve them again, copy the four files back into the CVisor repo at the same paths and add these variables to the
`frontend` service in `docker-compose.prod.yml` (empty fingerprints/team id until the store accounts exist):

```yaml
      # Public App Links / Universal Links identities; leave empty until store accounts exist.
      - MOBILE_ANDROID_PACKAGE_ID=${MOBILE_ANDROID_PACKAGE_ID:-ro.cvisor.cvisor}
      - MOBILE_ANDROID_SHA256_CERT_FINGERPRINTS=${MOBILE_ANDROID_SHA256_CERT_FINGERPRINTS:-}
      - MOBILE_IOS_BUNDLE_ID=${MOBILE_IOS_BUNDLE_ID:-ro.cvisor.cvisor}
      - MOBILE_APPLE_TEAM_ID=${MOBILE_APPLE_TEAM_ID:-}
```

Not moved, because it is backend behaviour the app depends on: the Google sign-in return path for the hosted app
(`loginFailurePath('/mobile/#/...')` in `backend/src/modules/auth/google.oauth.js`, with its test in `backend/tests/unit/google-auth.test.js`).
