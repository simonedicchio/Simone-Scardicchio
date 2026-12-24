# Pulisci Spazio Bomber — prototipo iPhone personale

App SwiftUI per Simone per trovare cosa occupa spazio in **Foto** e decidere a mano cosa eliminare.

## Cosa fa

- Chiede il permesso Foto (`readWrite`) e analizza **solo sul telefono**.
- Trova:
  - **duplicati esatti**: prima raggruppa per tipo/dimensioni/peso/durata, poi conferma con hash SHA-256 locale del contenuto;
  - **foto simili**: confronto percettivo base dHash tra foto scattate entro 15 minuti;
  - **screenshot**;
  - **video grandi** da almeno 50 MB;
  - **Live Photo** complete.
- Anteprima foto/video, selezione manuale, pulsanti “Seleziona suggeriti / Tutti / Nessuno”, stima MB/GB.
- I preferiti non vengono selezionati in blocco.
- Eliminazione solo dopo tua conferma nell'app **e** conferma iOS, tramite PhotoKit. Gli elementi vanno in **Eliminati di recente** per 30 giorni.
- Guida interna per Spazio iPhone, Foto iCloud, cache, WhatsApp e Messaggi.
- Nessun account, nessuna pubblicità, nessun upload, nessuna rete: le richieste PhotoKit hanno `isNetworkAccessAllowed = false`, quindi non scarica originali da iCloud per analizzarli.

## Limiti onesti

- **Non è un'IPA pronta.** Questo ambiente è Linux, senza Xcode/SDK iOS: il codice non è stato compilato né provato su iPhone. Possibili piccoli aggiustamenti alla prima build.
- **Non pulisce la cache delle altre app.** iOS lo vieta: nessuna app può svuotare cache di WhatsApp/Instagram/ecc. La guida spiega le strade vere.
- Le dimensioni sono **stime** dai file dell'asset. Con “Ottimizza spazio iPhone”, l'originale può stare su iCloud e lo spazio locale liberato può essere minore.
- Dopo l'eliminazione, lo spazio si libera subito solo svuotando **Foto > Album > Eliminati di recente**.
- Duplicati/similari con originali solo su iCloud possono non essere verificati, perché l'app non scarica nulla dalla rete.
- “Foto simili” è una base prudente, non magia: controlla sempre anteprima prima di eliminare.
- Con permesso Foto **limitato**, vede solo gli elementi che autorizzi.

## FlekDeck: verità

A differenza della tastiera, questa è un'app normale senza estensioni: **potrebbe aprirsi** dentro FlekDeck/LiveContainer. Ma dentro un container l'identità dell'app, i permessi Foto e PhotoKit possono non comportarsi come un'app installata davvero: il permesso potrebbe non comparire, vedere una libreria vuota/limitata o fallire in eliminazione.

Per usarla in modo affidabile serve **installazione reale firmata** fuori dal container: Xcode su Mac con il tuo Apple ID, oppure IPA firmata/installata con SideStore/AltStore o certificato che installa l'app davvero. Non inserire credenziali Apple in siti dubbi; certificati di terzi possono essere revocati.

## Strada A — Mac + Xcode (consigliata)

1. Installa XcodeGen: `brew install xcodegen`.
2. In questa cartella: `xcodegen generate`, poi apri `PulisciSpazioBomber.xcodeproj`.
3. Target **PulisciSpazioBomber** → Signing & Capabilities → Team = tuo Apple ID. Se il bundle ID è occupato, cambialo in `project.yml`.
4. Collega iPhone, scegli il tuo iPhone, premi Run.
5. Apri l'app, tocca **Analizza Foto**, concedi accesso a Foto.

Con Apple ID gratuito la firma scade in pochi giorni e va reinstallata; ci sono anche limiti sul numero di app. Non serve App Store per uso personale.

## Strada B — GitHub Actions + firma

1. Metti questa cartella in un tuo repository GitHub, anche privato.
2. GitHub → Actions → **Build IPA non firmato** → Run workflow.
3. Scarica l'artifact `PulisciSpazioBomber-non-firmato.ipa`.
4. Firma/installa come app reale con SideStore/AltStore o strumento fidato. Un IPA non firmato da solo non si installa su iPhone normale.
5. Se lo provi in FlekDeck, trattalo come test: verifica permesso Foto su pochi elementi prima di fidarti dell'eliminazione.

## Verifica locale

```bash
python3 scripts/verifica-progetto.py
```

Controlla file, plist, permesso Foto, assenza di rete/chiavi e presenza delle funzioni PhotoKit principali. Non sostituisce la compilazione Xcode.
