# Wonderlog — Google Play documentazione source-bound

PDF checklist App Factory 09/12/2026, sez. 1–12. Snapshot `main@85a6fbcc914224b6753d9e405cc8fbc2e4d40cc6`; **nessun gate PASS e nessuna release autorizzata**.

## Identità Android verificata da sorgente
- `flutter/tool/prepare_generated_platforms.py` preserva **`com.aistudio.wanderlogmemories.pqrzmx`** nel progetto Flutter generato.
- L'Android production workflow mantiene la stessa identità e richiede continuità del firmatario, controllo versionCode e snapshot Room prima della migrazione a Drift.
- **Mai sostituire il package legacy con un identificatore nuovo senza piano esplicito**: impedirebbe l'aggiornamento in-place e la migrazione dei dati utente. Non usare invece APK binari/donor della vecchia Kotlin come prova di QA Flutter.

## Obblighi specifici
- [ ] Verificare davvero la migrazione Room v6 → Drift schema attuale preservando viaggi, media e backup, con update signed e rollback sicuro.
- [ ] Cloud Supabase e Storage con RLS, backup/restore Premium e account: dati GPS/viaggi/foto/private media, retention, accesso, cancellazione e trasferimenti GDPR.
- [ ] RevenueCat `purchases_flutter` e Store Billing solo sul candidato reale; configurare prodotti, test sandbox, pending/restore/refund/revoke.
- [ ] MapLibre/offline, routing, Nominatim, map tile terms/attributions, chiamate per coordinate e provider; no promesse offline universali.
- [ ] Life Bridge Anna's Diary COPY/LINK e privacy cross-app: test di condivisione e revoca; nessuna duplicazione silenziosa media privata.
- [ ] Merged manifest generato: verificare accessi media/location, targetSdk 36, eventuali FGS SDK transitivi; lo stato dei gate non segue dalla sola pubspec.

## Standard generale
- [ ] Identità Play/trader/merchant, fiscalità e contatti approvati dal titolare.
- [ ] Privacy HTML HTTPS in-app, questionario Data Safety accurato per account/sync/terzi, cancellazione utente in-app e link esterno.
- [ ] Diritti asset/immagini/diario, listing e screenshot della candidata, firma permanente, SHA AAB, test fisici e Play Internal/closed se applicabile.

Flag dichiarati, non certificati: {"accounts":true,"ads":false,"in_app_purchases":true,"cloud_sync":true,"foreground_service":false,"sensitive_permissions":true}. Niente credenziali/URL inventati.
