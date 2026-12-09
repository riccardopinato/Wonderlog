# Wonderlog — pre-onboarding Play senza falsa certificazione

Snapshot `85a6fbcc914224b6753d9e405cc8fbc2e4d40cc6`, checklist App Factory Google Play 09/12/2026, sez. 1–12. **FLUTTER_MIGRATION_NATIVE_UNRESOLVED:** Flutter attivo in flutter/, donor Kotlin storico; android/ non verificato come release source committata della Flutter corrente

## Specificità
- [ ] Viaggi, foto, geotag, diario e Life Bridge con Anna's Diary: dati condivisi solo con consenso, COPY vs LINK e gestione cancellazione tra le app.
- [ ] Google Play RevenueCat presente in pubspec della nuova Flutter: confermare prodotti/mapping e privacy provider solo sulla candidata con SDK reale.
- [ ] Verificare licenza delle mappe e dati GPS, backup/cloud opzionali, cronologia e file GPX/media; generare AAB della linea Flutter, non usare l'identità del donor Kotlin.

## Checklist comune finché non è definita una vera release Android
- [ ] Fissare package ID, targetSdk e build di release verificabile, versione, firma e SHA AAB.
- [ ] Inventariare SDK e merged manifest, consenso, rete, dati privati, backup, dati di localizzazione, cloud, annunci e Billing realmente presenti.
- [ ] Scrivere/ospitare privacy policy HTTPS per app, accesso dentro l'app, Data Safety nel portale e cancellazione account dove applicabile.
- [ ] Definire trader/merchant/fiscalità/contatti/paesi/prezzo tramite titolare e professionista.
- [ ] Store listing veritiero, contenuti licenziati, icona e screenshot reali, test su device e Internal Testing / closed test secondo account.
- [ ] Solo quando package e AAB diventano verificabili adottare Release Kit v1 con 14 gate senza promozioni PASS.

La registrazione STAGING.json NON è un manifest Release Kit, Play Console e signing non sono stati toccati.
