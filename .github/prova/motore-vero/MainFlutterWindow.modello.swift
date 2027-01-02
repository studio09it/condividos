import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
//CORREZIONI

  override func awakeFromNib() {
    if ProcessInfo.processInfo.environment["QUALE"] != "vecchio" { MainFlutterWindow.correzioni() }
    contaCambi()
    let vista = FlutterViewController()
    contentViewController = vista
    setFrame(NSRect(x: 40, y: 40, width: 700, height: 400), display: true)
    // non si vede, non prende i clic e sta dietro a tutto
    alphaValue = 0; ignoresMouseEvents = true; level = NSWindow.Level(rawValue: -1000)
    FlutterMethodChannel(name: "nomi", binaryMessenger: vista.engine.binaryMessenger).setMethodCallHandler { c, rendi in
      switch c.method {
      case "scrivi": self.editor?.insertText(c.arguments as! String, replacementRange: NSRange(location: NSNotFound, length: 0)); rendi(nil)
      case "segnato": self.editor?.setMarkedText(c.arguments as! String, selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0)); rendi(nil)
      case "incolla": let b = NSPasteboard.withUniqueName(); b.setString(c.arguments as! String, forType: .string); rendi(self.editor?.readSelection(from: b)); b.releaseGlobally()
      case "tasto": self.editor?.doCommand(by: NSSelectorFromString(c.arguments as! String)); rendi(nil)
      case "seconda": self.apriSeconda(c.arguments as! Bool); rendi(nil)
      case "chiudi": (self.seconda?.contentViewController as? FlutterViewController)?.engine.shutDownEngine(); self.seconda?.close(); self.seconda?.contentViewController = nil; self.seconda = nil; self.corrente = self; rendi(nil)
      case "premi": self.premi(c.arguments as! String); rendi(nil)
      case "clic": let p = c.arguments as! [Double]; self.clic(p[0], p[1]); rendi(nil)
      case "vo": self.cerca(c.arguments as! String)?.setAccessibilityFocused(true); rendi(nil)
      case "voPremi": rendi(self.cerca(c.arguments as! String)?.accessibilityPerformPress() ?? false)
      case "cambi": rendi(self.cambi)
      case "via": self.corrente.orderOut(nil); rendi(nil)
      case "torna": self.corrente.orderBack(nil); rendi(nil)
      case "lettore": self.lettore(c.arguments as! Bool); rendi(nil)
      case "fuoco": rendi(self.fuoco())
      case "stacca": self.editor?.removeFromSuperview(); rendi(nil)
      default: rendi(self.campi())
      }
    }
    super.awakeFromNib()
    // quello che fa macOS quando si accende VoiceOver
    if ProcessInfo.processInfo.environment["LETTORE"] != "spento" {
      Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { _ in
        NotificationCenter.default.post(name: NSNotification.Name("NSApplicationDidChangeAccessibilityEnhancedUserInterfaceNotification"),
                                        object: NSApp, userInfo: ["AXEnhancedUserInterface": true])
      }
    }
  }
  func lettore(_ v: Bool) {
    NotificationCenter.default.post(name: NSNotification.Name("NSApplicationDidChangeAccessibilityEnhancedUserInterfaceNotification"),
                                    object: NSApp, userInfo: ["AXEnhancedUserInterface": v])
  }
  /// Una finestra aperta quando il lettore è già acceso, col suo motore: nessuno la avvisa, oppure l'avviso arriva prima che il motore parta.
  var seconda: NSWindow?
  lazy var corrente: NSWindow = self
  func apriSeconda(_ avvisoPresto: Bool) {
    let p = FlutterDartProject(); p.dartEntrypointArguments = ["seconda"]
    let w = NSWindow(contentRect: NSRect(x: 60, y: 60, width: 700, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
    w.alphaValue = 0; w.ignoresMouseEvents = true; w.level = NSWindow.Level(rawValue: -1000); w.isReleasedWhenClosed = false
    w.contentViewController = FlutterViewController(project: p)
    if avvisoPresto { lettore(true) }
    w.setContentSize(NSSize(width: 700, height: 400)); w.orderBack(nil); seconda = w; corrente = w
  }
  /// Tasti veri, uno per lettera: passano dalla finestra e da chi li riceve, come quando si scrive.
  func premi(_ t: String) {
    for c in t { for tipo in [NSEvent.EventType.keyDown, .keyUp] {
      corrente.sendEvent(NSEvent.keyEvent(with: tipo, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: corrente.windowNumber, context: nil, characters: String(c), charactersIgnoringModifiers: String(c), isARepeat: false, keyCode: 0)!)
    } }
  }
  /// Un clic vero, nel punto contato dall'alto come in Flutter.
  func clic(_ x: Double, _ y: Double) {
    let p = NSPoint(x: x, y: Double(corrente.contentView!.bounds.height) - y)
    for tipo in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
      corrente.sendEvent(NSEvent.mouseEvent(with: tipo, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: corrente.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: tipo == .leftMouseDown ? 1 : 0)!)
    }
  }
  /// Il pezzo dove va il cursore di VoiceOver: «campo N», contando i campi di testo, oppure un nome.
  func cerca(_ chi: String) -> NSAccessibilityProtocol? {
    var campi = 0, trovato: NSAccessibilityProtocol?
    func giu(_ e: Any, _ d: Int) {
      guard d < 60, trovato == nil, let a = e as? NSAccessibilityProtocol else { return }
      if let t = (a as? NSCell)?.controlView as? NSTextField ?? a as? NSTextField {
        if chi == "campo \(campi)" { trovato = t }
        campi += 1
      } else if !chi.hasPrefix("campo "), a.accessibilityLabel() == chi { trovato = a }
      for c in a.accessibilityChildren() ?? [] { giu(c, d + 1) }
    }
    giu(corrente, 0); return trovato
  }
  /// Quante volte il motore ha portato la scrittura in un campo: ogni volta VoiceOver lo annuncia.
  var cambi = 0
  func contaCambi() {
    let nome = #selector(NSTextField.selectText(_:)), campo: AnyClass = NSClassFromString("FlutterTextField")!
    let m = class_getInstanceMethod(campo, nome)!
    let prima = unsafeBitCast(method_getImplementation(m), to: (@convention(c) (NSTextField, Selector, Any?) -> Void).self)
    let dopo: @convention(block) (NSTextField, Any?) -> Void = { [weak self] c, da in self?.cambi += 1; prima(c, nome, da) }
    class_replaceMethod(campo, nome, imp_implementationWithBlock(dopo), method_getTypeEncoding(m))
  }
  /// Chi riceve i tasti adesso.
  var editor: NSTextView? { corrente.firstResponder as? NSTextView }

  /// Il testo chiesto a pezzi, come fa VoiceOver leggendo lettera per lettera.
  func aPezzi(_ a: NSAccessibilityProtocol) -> String {
    let n = a.accessibilityNumberOfCharacters()
    let tutto = NSRange(location: 0, length: n)
    return "pezzi «\(n > 0 ? a.accessibilityString(for: tutto) ?? "nil" : "")» ricchi «\(n > 0 ? a.accessibilityAttributedString(for: tutto)?.string ?? "nil" : "")» scelto «\(a.accessibilitySelectedText() ?? "nil")» lungo \(n)"
  }

  func campi() -> [String] {
    var r: [String] = []
    var i = 0
    func giu(_ e: Any, _ d: Int) {
      guard d < 60, let a = e as? NSAccessibilityProtocol else { return }
      let nome = String(describing: type(of: a))
      if let t = (a as? NSCell)?.controlView as? NSTextField ?? a as? NSTextField {
        r.append("campo \(i) valore «\(a.accessibilityValue() as? String ?? "nil")» | \(nome) \(a.accessibilityRole()?.rawValue ?? "-") \(a.accessibilitySubrole()?.rawValue ?? "-") nome «\(a.accessibilityLabel() ?? "")» selezione \(a.accessibilitySelectedTextRange()) \(aPezzi(a)) | cella «\(t.stringValue)» editor «\(t.currentEditor()?.string ?? "-")»\(t.currentEditor() != nil ? " FUOCO" : "")")
        i += 1
      } else if let t = a as? NSTextView {
        r.append("vista di scrittura \(nome) valore «\(a.accessibilityValue() as? String ?? "nil")» | \(a.accessibilityRole()?.rawValue ?? "-") \(a.accessibilitySubrole()?.rawValue ?? "-") elemento \(a.isAccessibilityElement()) testo «\(t.string)»")
      }
      for c in a.accessibilityChildren() ?? [] { giu(c, d + 1) }
    }
    giu(corrente, 0)
    if let e = editor { r.append("chi riceve i tasti: \(type(of: e)) dentro \(e.superview.map { String(describing: type(of: $0)) } ?? "-") testo «\(e.string)»") }
    if let f = fuoco() { r.append(f) }
    return r
  }
  /// Solo il campo col cursore, senza chiedere che cosa c'è nella finestra: VoiceOver fermo sul gruppo fa così.
  func fuoco() -> String? {
    guard let f = corrente.perform(NSSelectorFromString("accessibilityFocusedUIElement"))?.takeUnretainedValue() else { return nil }
    return "elemento col fuoco: \(type(of: f)) \((f as? NSAccessibilityProtocol)?.accessibilitySubrole()?.rawValue ?? "-") valore «\((f as? NSAccessibilityProtocol)?.accessibilityValue() as? String ?? "nil")» \((f as? NSTextView).map { aPezzi($0) } ?? "")"
  }
  override func makeKeyAndOrderFront(_ sender: Any?) { orderBack(nil) }
}
