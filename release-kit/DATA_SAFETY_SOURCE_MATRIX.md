# Wonderlog — dati/SDK da sorgente

**SOURCE_ONLY_DATA_FLOW_INVENTORY / NOT APPROVED.** `riccardopinato/Wonderlog@e34a262ed6b39dd54206a2a74601f09ff69b5549`. Non è il modulo Data Safety depositato o una policy pubblica.

| N. | Flusso da verificare |
|---|---|
| 1 | Diario viaggi, foto, media, posizioni GPS e coordinate; retention, backup, accesso e cancellazione dei dati locali/remoti. |
| 2 | Supabase Auth/Storage e sincronizzazione potenziale: audit credenziali, RLS, bucket privati, trasferimenti e account deletion. |
| 3 | MapLibre, geocoding e provider di mappe/routing: coordinate, IP e termini commerciali da verificare sul traffico reale. |
| 4 | RevenueCat, Play Billing e backup Premium: account SDK, purchase tokens, refund/revoke e sincronizzazione di entitlement. |
| 5 | Life Bridge verso Anna's Diary: COPY/LINK differenziati e user choice, test disclosure e revoca. |

Fonti `README.md`, `ROADMAP.md`, `flutter/lib/main.dart`, `flutter/tool/prepare_generated_platforms.py`, `release-kit/PLAY_PREPARATION.md`.

- [ ] Traffico e SDK transitivi, dati su dispositivo e cloud, retention/cancellazione, consensi, merged manifest e provider sull'esatto AAB.
- [ ] Privacy HTTPS pubblicata e in-app, account deletion e trasferimenti dove applicabile; revisione legale e scelta di Play Console del titolare.
