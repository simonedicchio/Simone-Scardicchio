import SwiftUI
import UIKit

@main
struct TastieraBomberApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

struct ContentView: View {
    @State private var testText = "Ciao Bomber, prova qui la tastiera!"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Tastiera Bomber 🕶️")
                        .font(.system(size: 34, weight: .heavy, design: .rounded))

                    Text("Tastiera italiana stile comics con barra Muse / ChatGPT / Gemini. Nessuna rete, nessuna chiave API, nessun invio automatico.")
                        .font(.body)

                    GroupBox("1. Attivala") {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Impostazioni → Generali → Tastiera → Tastiere → Aggiungi nuova tastiera → Tastiera Bomber.")
                            Text("Poi tocca Tastiera Bomber e attiva “Consenti accesso completo” solo se vuoi usare Copia per AI / Incolla risposta. Senza, la tastiera scrive normalmente ma iOS blocca gli appunti.")
                            Button("Apri Impostazioni") {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    UIApplication.shared.open(url)
                                }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    GroupBox("2. Prova qui") {
                        TextEditor(text: $testText)
                            .frame(minHeight: 110)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(.secondary.opacity(0.35)))
                        Text("Tieni premuto il mappamondo nella tastiera di sistema, oppure tocca 🌐, per passare a Tastiera Bomber.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    GroupBox("3. Come funziona la barra AI") {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("1. Scrivi il testo.  2. Scegli Muse, ChatGPT o Gemini.  3. Tocca “Copia per AI”.  4. Apri tu l'app AI e incolla.  5. Copia la risposta, torna qui e tocca “Incolla risposta”.")
                            Text("Apple non permette a una keyboard extension di aprire direttamente altre app né di leggere tutto il documento: copia solo testo selezionato o contesto vicino al cursore. Nei campi password iOS usa sempre la tastiera Apple.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    GroupBox("Privacy") {
                        Text("Il codice non contiene rete, analytics o chiavi API. Il testo va negli appunti solo quando tocchi “Copia per AI”. Chiunque abbia accesso al telefono potrebbe incollare gli appunti: non copiare password o dati sensibili.")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding()
            }
            .navigationTitle("Bomber")
        }
    }
}
