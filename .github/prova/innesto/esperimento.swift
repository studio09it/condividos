// Le correzioni per VoiceOver in più varianti (VARIANTE=0, 1, 2, 3), per capire quale serve: lo usano innesta.sh e tappe_ascolto.py
    /// CondividOS: a chi legge lo schermo il motore passa quello che si scrive così
    /// com'è, anche nei campi che a video hanno i pallini. Qui riceve i pallini, sia
    /// dal campo che legge VoiceOver sia dalla vista che prende i tasti quando è spento.
    private static let hidePasswords: Void = {
        let call = NSSelectorFromString("handleMethodCall:result:")
        let update = NSSelectorFromString("updateString:withSelection:")
        let set = #selector(setter: NSText.string)
        guard let input = NSClassFromString("FlutterTextInputPlugin"),
              let field = NSClassFromString("FlutterTextField"),
              let callMethod = class_getInstanceMethod(input, call),
              let updateMethod = class_getInstanceMethod(field, update),
              let setMethod = class_getInstanceMethod(input, set),
              class_getProperty(input, "client") != nil else { return }
        let variante = Int(ProcessInfo.processInfo.environment["VARIANTE"] ?? "0") ?? 0
        typealias Call = @convention(c) (NSTextView, Selector, FlutterMethodCall, AnyObject) -> Void
        typealias Update = @convention(c) (NSTextField, Selector, NSString, NSRange) -> Void
        typealias Set = @convention(c) (NSTextView, Selector, NSString) -> Void
        let oldCall = unsafeBitCast(method_getImplementation(callMethod), to: Call.self)
        let oldUpdate = unsafeBitCast(method_getImplementation(updateMethod), to: Update.self)
        let oldSet = unsafeBitCast(method_getImplementation(setMethod), to: Set.self)

        // la vista che prende i tasti (una per finestra) è «protetta» mentre si scrive una
        // password: VoiceOver allora non pronuncia i tasti
        let dots = { (view: NSTextView?, text: NSString) -> NSString in
            view?.accessibilitySubrole() == .secureTextField ? String(repeating: "•", count: text.length) as NSString : text
        }
        let newCall: @convention(block) (NSTextView, FlutterMethodCall, AnyObject) -> Void = { view, message, result in
            // le impostazioni del campo arrivano quando ci si entra e quando si preme l'occhio
            let config = (message.arguments as? [Any])?.last ?? message.arguments
            if let hidden = (config as? [String: Any])?["obscureText"] as? Bool {
                view.setAccessibilitySubrole(hidden ? .secureTextField : nil)
            }
            // cambiando campo il motore resta su quello di prima finché non si scrive:
            // gli si dice subito qual è quello nuovo, che sta dove si sta per scrivere
            if message.method == "TextInput.setClient" { view.setValue(nil, forKey: "client") }
            if message.method == "TextInput.setEditableSizeAndTransform", view.value(forKey: "client") == nil,
               let place = message.arguments as? [String: Any], let matrix = place["transform"] as? [Double],
               let width = place["width"] as? Double, let height = place["height"] as? Double {
                for page in NSApp.windows.compactMap({ $0.contentViewController?.view }) {
                    let middle = NSPoint(x: matrix[12] + width / 2, y: Double(page.bounds.height) - matrix[13] - height / 2)
                    for case let next as NSTextField in page.subviews
                    where next.cell?.fieldEditor(for: next) === view && next.frame.contains(middle) {
                        view.setValue(next, forKey: "client")
                    }
                }
            }
            oldCall(view, call, message, result)
            let cliente = view.value(forKey: "client") as? NSTextField
            fputs(String(format: "INNESTO %.3f", Date().timeIntervalSince1970) + " \(message.method) cliente \(cliente.map { "\($0.frame)" } ?? "-")\n", stderr)
            if message.method == "TextInput.show", variante > 0, let cell = cliente?.cell {
                let dillo = { NSAccessibility.post(element: cell, notification: .focusedUIElementChanged) }
                switch variante {
                case 1: dillo()
                case 2: DispatchQueue.main.async(execute: dillo)
                default: DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: dillo)
                }
            }
            // l'occhio non cambia il testo, quindi il motore non lo ripassa da solo
            if message.method == "TextInput.updateConfig", view.markedRange().location != NSNotFound {
                view.perform(NSSelectorFromString("updateTextAndSelection"))
            }
        }
        let newUpdate: @convention(block) (NSTextField, NSString, NSRange) -> Void = { field, text, selection in
            let view = field.cell?.fieldEditor(for: field)
            field.cell?.setAccessibilitySubrole(view?.accessibilitySubrole())
            oldUpdate(field, update, dots(view, text), selection)
        }
        let newSet: @convention(block) (NSTextView, NSString) -> Void = { view, text in
            oldSet(view, set, dots(view, text))
        }
        method_setImplementation(callMethod, imp_implementationWithBlock(newCall))
        method_setImplementation(updateMethod, imp_implementationWithBlock(newUpdate))
        class_replaceMethod(input, set, imp_implementationWithBlock(newSet), method_getTypeEncoding(setMethod))
    }()

    /// CondividOS: ogni finestra ha un motore suo, che comincia a dire i nomi a
    /// VoiceOver solo quando macOS avvisa che si è acceso. Se era acceso già da
    /// prima, macOS non avvisa più: lo si ripete quando la finestra viene davanti.
    private static let tellNewWindows: Void = {
        let name = NSNotification.Name("NSApplicationDidChangeAccessibilityEnhancedUserInterfaceNotification")
        let key = "AXEnhancedUserInterface"
        var on = false
        let center = NotificationCenter.default
        _ = center.addObserver(forName: name, object: nil, queue: nil) { on = $0.userInfo?[key] as? Bool ?? false }
        _ = center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: nil) { n in
            let c = (n.object as? NSWindow)?.contentViewController
            let e = c?.responds(to: NSSelectorFromString("engine")) == true ? c?.value(forKey: "engine") as? NSObject : nil
            fputs(String(format: "INNESTO %.3f", Date().timeIntervalSince1970) + " finestra attiva: motore partito \(e?.value(forKey: "running") ?? "-"), nomi accesi \(e?.value(forKey: "semanticsEnabled") ?? "-"), lettore \(on)\n", stderr)
            let avvisa = { if on { center.post(name: name, object: NSApp, userInfo: [key: true]) } }
            if ProcessInfo.processInfo.environment["VARIANTE"] ?? "0" == "0" { avvisa() } else { DispatchQueue.main.async(execute: avvisa) }
        }
    }()
