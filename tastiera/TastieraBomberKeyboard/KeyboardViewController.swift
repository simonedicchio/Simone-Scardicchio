import UIKit

/// Tastiera Bomber — prototipo personale, italiano, stile comics.
/// Privacy: nessuna rete, nessuna chiave API, nessun invio automatico.
/// L'unica azione esterna possibile è copiare/incollare tramite pasteboard,
/// e avviene solo quando Simone tocca esplicitamente i pulsanti AI.
/// Per il pasteboard iOS richiede "Consenti accesso completo" (Full Access).
final class KeyboardViewController: UIInputViewController {

    private enum Page { case letters, numbers }
    private enum AIChoice: Int, CaseIterable {
        case muse, chatGPT, gemini
        var title: String {
            switch self {
            case .muse: return "Muse"
            case .chatGPT: return "ChatGPT"
            case .gemini: return "Gemini"
            }
        }
    }

    private var page: Page = .letters
    private var shifted = false
    private var capsLocked = false
    private var lastShiftTap = Date.distantPast
    private var lastSpaceTap = Date.distantPast
    private var deleteTimer: Timer?

    private let aiControl = UISegmentedControl(items: AIChoice.allCases.map(\.title))
    private let statusLabel = UILabel()
    private let accentStack = UIStackView()
    private let rowsStack = UIStackView()

    private var aiChoice: AIChoice {
        get { AIChoice(rawValue: UserDefaults.standard.integer(forKey: "aiChoice")) ?? .muse }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "aiChoice") }
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.07, green: 0.10, blue: 0.28, alpha: 1)
        buildLayout()
        rebuildKeys()
        updateStatus("Scegli AI, poi tocca Copia")
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        aiControl.selectedSegmentIndex = aiChoice.rawValue
        if !hasFullAccess {
            updateStatus("Per Copia/Incolla attiva Accesso completo")
        }
    }

    // MARK: - Layout

    private func buildLayout() {
        let height = view.heightAnchor.constraint(equalToConstant: 318)
        height.priority = .defaultHigh
        height.isActive = true

        aiControl.selectedSegmentIndex = aiChoice.rawValue
        aiControl.selectedSegmentTintColor = UIColor(red: 1.0, green: 0.80, blue: 0.10, alpha: 1)
        aiControl.backgroundColor = UIColor.white.withAlphaComponent(0.14)
        aiControl.setTitleTextAttributes([
            .font: comicsFont(size: 15, bold: true),
            .foregroundColor: UIColor.white
        ], for: .normal)
        aiControl.setTitleTextAttributes([
            .font: comicsFont(size: 15, bold: true),
            .foregroundColor: UIColor.black
        ], for: .selected)
        aiControl.addTarget(self, action: #selector(aiChanged), for: .valueChanged)

        let copyButton = actionButton(title: "Copia per AI", action: #selector(copyForAI))
        let pasteButton = actionButton(title: "Incolla risposta", action: #selector(pasteAnswer))

        let aiBar = UIStackView(arrangedSubviews: [aiControl, copyButton, pasteButton])
        aiBar.axis = .horizontal
        aiBar.spacing = 6
        aiBar.distribution = .fill
        aiControl.widthAnchor.constraint(greaterThanOrEqualToConstant: 150).isActive = true

        statusLabel.font = comicsFont(size: 13, bold: false)
        statusLabel.textColor = .white
        statusLabel.textAlignment = .center
        statusLabel.adjustsFontSizeToFitWidth = true
        statusLabel.minimumScaleFactor = 0.75

        accentStack.axis = .horizontal
        accentStack.spacing = 6
        accentStack.distribution = .fillEqually
        accentStack.isHidden = true

        rowsStack.axis = .vertical
        rowsStack.spacing = 7
        rowsStack.distribution = .fillEqually

        let main = UIStackView(arrangedSubviews: [aiBar, statusLabel, accentStack, rowsStack])
        main.axis = .vertical
        main.spacing = 6
        main.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(main)

        NSLayoutConstraint.activate([
            main.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 6),
            main.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -6),
            main.topAnchor.constraint(equalTo: view.topAnchor, constant: 6),
            main.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -6),
            aiBar.heightAnchor.constraint(equalToConstant: 42),
            statusLabel.heightAnchor.constraint(equalToConstant: 20),
            accentStack.heightAnchor.constraint(equalToConstant: 40)
        ])
    }

    private func rebuildKeys() {
        rowsStack.arrangedSubviews.forEach {
            rowsStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        switch page {
        case .letters:
            let upper = shifted || capsLocked
            addRow("qwertyuiop".map { letterKey(String($0), upper: upper) })
            addRow("asdfghjkl".map { letterKey(String($0), upper: upper) }, sidePadding: true)

            var third: [UIView] = [specialKey(title: capsLocked ? "⇪" : "⇧", action: #selector(shiftTapped), width: 52)]
            third += "zxcvbnm".map { letterKey(String($0), upper: upper) }
            third.append(deleteKey())
            addRow(third)

        case .numbers:
            addRow("1234567890".map { characterKey(String($0)) })
            addRow(["-", "/", ":", ";", "(", ")", "€", "&", "@", "\""].map { characterKey($0) })
            var third: [UIView] = [specialKey(title: "#+=", action: #selector(toggleSymbols), width: 52)]
            third += [".", ",", "?", "!", "'", "à", "è", "é", "ì", "ò", "ù"].map { characterKey($0) }
            third.append(deleteKey())
            addRow(third)
        }

        var bottom: [UIView] = [
            specialKey(title: page == .letters ? "123" : "ABC", action: #selector(togglePage), width: 58)
        ]
        if needsInputModeSwitchKey {
            bottom.append(specialKey(title: "🌐", action: #selector(nextKeyboard), width: 48))
        }
        bottom.append(spaceKey())
        bottom.append(specialKey(title: "invio", action: #selector(returnTapped), width: 76))
        addRow(bottom, equalWidths: false)
    }

    private func addRow(_ keys: [UIView], sidePadding: Bool = false, equalWidths: Bool = true) {
        let row = UIStackView(arrangedSubviews: keys)
        row.axis = .horizontal
        row.spacing = 5
        row.distribution = equalWidths ? .fillEqually : .fill
        if sidePadding {
            row.isLayoutMarginsRelativeArrangement = true
            row.layoutMargins = UIEdgeInsets(top: 0, left: 18, bottom: 0, right: 18)
        }
        rowsStack.addArrangedSubview(row)
    }

    // MARK: - Keys

    private func comicsFont(size: CGFloat, bold: Bool) -> UIFont {
        let names = bold
            ? ["ComicNeue-Bold", "ChalkboardSE-Bold"]
            : ["ComicNeue-Regular", "ChalkboardSE-Regular"]
        for name in names {
            if let font = UIFont(name: name, size: size) { return font }
        }
        return UIFont.systemFont(ofSize: size, weight: bold ? .heavy : .semibold)
    }

    private func baseButton(title: String, fill: UIColor, text: UIColor = .black) -> UIButton {
        var config = UIButton.Configuration.filled()
        config.title = title
        config.baseBackgroundColor = fill
        config.baseForegroundColor = text
        config.cornerStyle = .medium
        config.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 2, bottom: 4, trailing: 2)

        let button = UIButton(configuration: config)
        button.titleLabel?.font = comicsFont(size: 20, bold: true)
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.titleLabel?.minimumScaleFactor = 0.65
        button.layer.borderColor = UIColor.black.cgColor
        button.layer.borderWidth = 1.6
        button.layer.cornerRadius = 10
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOffset = CGSize(width: 0, height: 2)
        button.layer.shadowOpacity = 0.55
        button.layer.shadowRadius = 0
        return button
    }

    private func letterKey(_ letter: String, upper: Bool) -> UIButton {
        let shown = upper ? letter.uppercased() : letter
        let button = baseButton(title: shown, fill: .white)
        button.accessibilityLabel = shown
        button.addAction(UIAction { [weak self] _ in self?.insert(shown) }, for: .touchUpInside)

        let variants: [String: [String]] = [
            "a": ["à", "á", "â", "ä"], "e": ["è", "é", "ê", "ë"],
            "i": ["ì", "í", "î", "ï"], "o": ["ò", "ó", "ô", "ö"],
            "u": ["ù", "ú", "û", "ü"], "c": ["ç"], "n": ["ñ"]
        ]
        if let options = variants[letter] {
            let values = upper ? options.map { $0.uppercased() } : options
            let press = UILongPressGestureRecognizer(target: self, action: #selector(accentLongPress(_:)))
            press.minimumPressDuration = 0.35
            button.addGestureRecognizer(press)
            button.accessibilityHint = "Tieni premuto per \(values.joined(separator: " "))"
            // Valori associati tramite tag non bastano: li ricaviamo dal titolo in accentLongPress.
        }
        return button
    }

    private func characterKey(_ character: String) -> UIButton {
        let button = baseButton(title: character, fill: .white)
        button.addAction(UIAction { [weak self] _ in self?.insert(character) }, for: .touchUpInside)
        return button
    }

    private func specialKey(title: String, action: Selector, width: CGFloat) -> UIButton {
        let button = baseButton(
            title: title,
            fill: UIColor(red: 0.78, green: 0.86, blue: 1.0, alpha: 1)
        )
        button.titleLabel?.font = comicsFont(size: 16, bold: true)
        let widthConstraint = button.widthAnchor.constraint(equalToConstant: width)
        widthConstraint.priority = .defaultHigh
        widthConstraint.isActive = true
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    private func actionButton(title: String, action: Selector) -> UIButton {
        let button = baseButton(
            title: title,
            fill: UIColor(red: 1.0, green: 0.80, blue: 0.10, alpha: 1)
        )
        button.titleLabel?.font = comicsFont(size: 14, bold: true)
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    private func deleteKey() -> UIButton {
        let button = baseButton(
            title: "⌫",
            fill: UIColor(red: 0.78, green: 0.86, blue: 1.0, alpha: 1)
        )
        let widthConstraint = button.widthAnchor.constraint(equalToConstant: 52)
        widthConstraint.priority = .defaultHigh
        widthConstraint.isActive = true
        button.addTarget(self, action: #selector(deleteDown), for: .touchDown)
        button.addTarget(self, action: #selector(deleteUp), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        return button
    }

    private func spaceKey() -> UIButton {
        let button = baseButton(title: "spazio", fill: .white)
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        button.titleLabel?.font = comicsFont(size: 16, bold: true)
        button.addTarget(self, action: #selector(spaceTapped), for: .touchUpInside)
        return button
    }

    // MARK: - Typing actions

    private func insert(_ text: String) {
        hideAccents()
        textDocumentProxy.insertText(text)
        if shifted && !capsLocked {
            shifted = false
            rebuildKeys()
        }
    }

    @objc private func shiftTapped() {
        let now = Date()
        if now.timeIntervalSince(lastShiftTap) < 0.35 {
            capsLocked.toggle()
            shifted = false
        } else if capsLocked {
            capsLocked = false
        } else {
            shifted.toggle()
        }
        lastShiftTap = now
        rebuildKeys()
    }

    @objc private func togglePage() {
        page = page == .letters ? .numbers : .letters
        hideAccents()
        rebuildKeys()
    }

    @objc private func toggleSymbols() {
        // Prototipo: la pagina numeri contiene già i simboli più usati in italiano.
        updateStatus("Simboli già in questa pagina")
    }

    @objc private func nextKeyboard() {
        advanceToNextInputMode()
    }

    @objc private func returnTapped() {
        textDocumentProxy.insertText("\n")
    }

    @objc private func spaceTapped() {
        let now = Date()
        if now.timeIntervalSince(lastSpaceTap) < 0.35 {
            textDocumentProxy.deleteBackward()
            textDocumentProxy.insertText(". ")
        } else {
            textDocumentProxy.insertText(" ")
        }
        lastSpaceTap = now
    }

    @objc private func deleteDown() {
        textDocumentProxy.deleteBackward()
        deleteTimer?.invalidate()
        deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            self?.deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.07, repeats: true) { [weak self] _ in
                self?.textDocumentProxy.deleteBackward()
            }
        }
    }

    @objc private func deleteUp() {
        deleteTimer?.invalidate()
        deleteTimer = nil
    }

    @objc private func accentLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began,
              let button = gesture.view as? UIButton,
              let title = button.configuration?.title else { return }

        let base = title.lowercased()
        let variants: [String: [String]] = [
            "a": ["à", "á", "â", "ä"], "e": ["è", "é", "ê", "ë"],
            "i": ["ì", "í", "î", "ï"], "o": ["ò", "ó", "ô", "ö"],
            "u": ["ù", "ú", "û", "ü"], "c": ["ç"], "n": ["ñ"]
        ]
        guard var options = variants[base] else { return }
        if title == title.uppercased() { options = options.map { $0.uppercased() } }

        accentStack.arrangedSubviews.forEach {
            accentStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        for option in options {
            let accent = baseButton(
                title: option,
                fill: UIColor(red: 1.0, green: 0.80, blue: 0.10, alpha: 1)
            )
            accent.addAction(UIAction { [weak self] _ in self?.insert(option) }, for: .touchUpInside)
            accentStack.addArrangedSubview(accent)
        }
        accentStack.isHidden = false
    }

    private func hideAccents() {
        accentStack.isHidden = true
    }

    // MARK: - AI bar (solo azioni esplicite dell'utente)

    @objc private func aiChanged() {
        aiChoice = AIChoice(rawValue: aiControl.selectedSegmentIndex) ?? .muse
        updateStatus("AI scelta: \(aiChoice.title)")
    }

    @objc private func copyForAI() {
        guard hasFullAccess else {
            updateStatus("Attiva Accesso completo nelle Impostazioni")
            return
        }

        // iOS non consegna alla tastiera l'intero documento: solo selezione
        // e contesto limitato prima/dopo il cursore. Lo dichiariamo all'utente.
        let selected = textDocumentProxy.selectedText ?? ""
        let context = (textDocumentProxy.documentContextBeforeInput ?? "")
            + (textDocumentProxy.documentContextAfterInput ?? "")
        let text = selected.isEmpty ? context : selected

        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            updateStatus("Scrivi o seleziona prima il testo")
            return
        }

        UIPasteboard.general.string = text
        updateStatus("Copiato per \(aiChoice.title): apri l'app e incolla")
    }

    @objc private func pasteAnswer() {
        guard hasFullAccess else {
            updateStatus("Attiva Accesso completo nelle Impostazioni")
            return
        }
        guard let text = UIPasteboard.general.string, !text.isEmpty else {
            updateStatus("Appunti vuoti: copia prima la risposta AI")
            return
        }
        textDocumentProxy.insertText(text)
        updateStatus("Risposta incollata")
    }

    private func updateStatus(_ text: String) {
        statusLabel.text = text
    }
}
