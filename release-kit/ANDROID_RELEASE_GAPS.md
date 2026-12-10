# Wonderlog — gap Android e Play per release finale

**SOURCE_ONLY_RELEASE_GAPS**, fonte `riccardopinato/Wonderlog@e34a262ed6b39dd54206a2a74601f09ff69b5549`, package storico `com.aistudio.wanderlogmemories.pqrzmx`. Nessuna firma o test fisico certificati.

- [ ] Android scaffold Flutter generato; package storico com.aistudio.wanderlogmemories.pqrzmx deve essere preservato in tutti gli artifact e nella firma.
- [ ] Migrazione Room legacy → Drift richiede fixture/schemi storici, QA aggiornamento in-place e prova recupero dati; non usare un APK debug nuovo come prova.
- [ ] Verificare targetSdk API 36 sul bundle generato, merged manifest, permessi media/location, SDK mappe/cloud e compatibilità 16KB.
- [ ] Testare Supabase/RLS/backup e trasferimenti cross-app e cloud in modo conservativo su account e dispositivi reali.
- [ ] Monetizzazione RevenueCat/Play Billing condizionata alla release attiva; prodotti e prezzi non autorizzati.

- [ ] Esatto AAB firmato: package, versionCode, targetSdk, merged manifest, certificate, SHA-256 e CI/provenienza; Play Internal se autorizzato.
- [ ] Collaudi su dispositivo Android con installazione, upgrade in-place, process death, backup, permessi negati/revocati e flussi privacy.
- [ ] Privacy HTTPS/app, Data Safety veritiera, target audience, tester, immagini originali e supporto reale approvati dal titolare.
