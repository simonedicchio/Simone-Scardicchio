# Tastiera Bomber — prototipo iPhone personale

Tastiera italiana stile comics con barra **Muse / ChatGPT / Gemini**, pulsante **Copia per AI** e **Incolla risposta**.

## Verità importante prima di iniziare

- **Non è un'IPA pronta da installare.** Qui siamo su Linux: non ci sono Xcode né SDK iOS, quindi il codice non è stato compilato né provato su iPhone.
- **Dentro FlekDeck-container non funzionerà come tastiera di sistema.** FlekDeck/LiveContainer esegue app ospiti senza installarle davvero in iOS; le app extension (tastiere incluse) devono essere registrate da iOS durante l'installazione reale dell'app contenitore. Se importi l'IPA solo dentro FlekDeck, potresti aprire l'app di istruzioni, ma la tastiera non comparirà in Impostazioni → Tastiere.
- Per usarla davvero serve **installazione reale firmata** sul tuo iPhone: Xcode su Mac con il tuo Apple ID, oppure IPA firmata/installata con SideStore/AltStore o servizio certificato che installa l'app fuori dal container, preservando l'estensione `.appex`.
- La firma deve coprire **app + keyboard extension**. L'estensione consuma un App ID aggiuntivo; con account sviluppatore gratuito ci sono limiti di App ID/app attive e scadenza breve. Con certificato a pagamento i limiti cambiano, ma revoche/scadenze restano possibili.
- **Full Access**: `RequestsOpenAccess=true` perché Copia/Incolla usano `UIPasteboard`. Devi attivare tu “Consenti accesso completo”. Senza, la tastiera scrive ma Copia/Incolla sono bloccati da iOS.
- **Niente apertura diretta AI**: una keyboard extension non ha un'API ufficiale per aprire Muse/ChatGPT/Gemini. Il flusso sicuro è copia → apri tu l'app AI → incolla → copia risposta → torna → “Incolla risposta”.
- **Niente lettura documento intero**: iOS dà solo testo selezionato e contesto limitato vicino al cursore. Nei campi password/secure iOS sostituisce la tastiera con quella Apple.
- **Privacy**: nessuna rete, nessuna chiave API, nessun analytics. Il testo entra negli appunti solo quando tocchi “Copia per AI”. Non usarlo con password/dati sensibili.

## Cosa contiene

- `TastieraBomber/` — app contenitore SwiftUI con istruzioni e campo di prova.
- `TastieraBomberKeyboard/KeyboardViewController.swift` — tastiera UIKit italiana:
  - QWERTY italiana, maiuscole, caps lock con doppio tocco shift;
  - numeri/simboli italiani (€, à è é ì ò ù);
  - tieni premuto a/e/i/o/u/c/n per accenti;
  - cancella con ripetizione, doppio spazio = punto;
  - barra AI con scelta salvata localmente, Copia per AI, Incolla risposta;
  - font Comic Neue se aggiungi i TTF, fallback Chalkboard SE/sistema.
- `project.yml` — progetto XcodeGen (app + keyboard extension).
- `.github/workflows/build-ipa-non-firmato.yml` — build macOS GitHub Actions per IPA non firmato, se metti il progetto in un tuo repo GitHub.
- `Fonts/LEGGIMI-FONT.md` — come aggiungere Comic Neue (OFL 1.1).
- `scripts/verifica-progetto.py` — controlli statici locali (plist, assenza rete/chiavi).

## Strada A — Mac + Xcode (consigliata)

1. Aggiungi i font in `Fonts/` come spiegato in `Fonts/LEGGIMI-FONT.md` (opzionale ma consigliato).
2. Installa XcodeGen sul Mac: `brew install xcodegen`.
3. In questa cartella: `xcodegen generate`, poi apri `TastieraBomber.xcodeproj`.
4. Seleziona target **TastieraBomber** → Signing & Capabilities → Team = tuo Apple ID. Ripeti per **TastieraBomberKeyboard**. Se i bundle ID sono occupati, cambiali in modo coerente: app `com.tuonome.tastierabomber`, tastiera `com.tuonome.tastierabomber.keyboard`.
5. Collega iPhone, scegli il tuo iPhone come destinazione, premi Run.
6. Su iPhone: Impostazioni → Generali → Tastiera → Tastiere → Aggiungi nuova tastiera → Tastiera Bomber. Toccala e attiva “Consenti accesso completo” se vuoi Copia/Incolla.
7. Apri l'app Tastiera Bomber e prova nel campo di testo; cambia tastiera con 🌐.

Con Apple ID gratuito la firma scade in pochi giorni e va reinstallata da Xcode. Non serve App Store per uso personale.

## Strada B — IPA non firmato + firma/installazione reale

1. Metti questa cartella in un repository GitHub tuo (privato va bene).
2. Aggiungi prima i TTF Comic Neue in `Fonts/` se li vuoi incorporati.
3. GitHub → Actions → “Build IPA non firmato” → Run workflow. Scarica l'artifact `TastieraBomber-non-firmato.ipa`.
4. Firma e installa l'IPA come **app reale** con strumento che preservi le estensioni (SideStore/AltStore o installazione diretta tramite certificato). Verifica dopo l'installazione che in Impostazioni → Tastiere compaia “Tastiera Bomber”: se non compare, lo strumento ha rimosso/non registrato l'estensione.
5. **Non** limitarti a importarla dentro FlekDeck-container: lì la tastiera di sistema non si registra. FlekDeck può restare per altre app; questa deve stare fuori.

Attenzione: certificati di terze parti possono essere revocati e dare accesso a dati dell'app contenitore; usa solo servizi di cui ti fidi e non inserire credenziali Apple in siti dubbi.

## Strada C — senza Mac e senza GitHub

Serve comunque un Mac (anche cloud) o un servizio di build macOS per compilare Swift/iOS. Da iPhone da solo, con FlekDeck, non si può compilare né registrare una keyboard extension nuova.

## Limiti del prototipo

- Niente autocorrezione/suggerimenti predittivi, dettatura, emoji picker, swipe typing.
- Niente invio diretto alle AI e niente risposte dentro la tastiera: per quello servirebbero API/chiavi e rete, esclusi per sicurezza/costi.
- Layout pensato iPhone portrait; landscape/iPad da rifinire.
- Icona app non inclusa (placeholder Xcode).
- Codice non compilato in questo ambiente: possibili piccoli aggiustamenti Xcode alla prima build.

## Verifica locale eseguita

`python3 scripts/verifica-progetto.py` controlla presenza file, plist validi, `RequestsOpenAccess`, assenza di `URLSession`/chiavi API nel codice Swift.
