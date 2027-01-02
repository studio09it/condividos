import Cocoa
import AVFoundation
import FlutterMacOS
import desktop_multi_window
// import bitsdojo_window_macos

import desktop_drop
import device_info_plus
import flutter_custom_cursor
import package_info_plus
import path_provider_foundation
import screen_retriever
import sqflite
// import tray_manager
import uni_links_desktop
import url_launcher_macos
import wakelock_plus
import window_manager
import window_size
import texture_rgba_renderer

// Global state for relative mouse mode
// All properties and methods must be accessed on the main thread since they
// interact with NSEvent monitors, CoreGraphics APIs, and Flutter channels.
// Note: We avoid @MainActor to maintain macOS 10.14 compatibility.
class RelativeMouseState {
    static let shared = RelativeMouseState()

    var enabled = false
    var eventMonitor: Any?
    var deltaChannel: FlutterMethodChannel?
    var accumulatedDeltaX: CGFloat = 0
    var accumulatedDeltaY: CGFloat = 0

    private init() {}
}

class MainFlutterWindow: NSWindow {
    private static let fullscreenWorkAreaSizes = NSMapTable<NSWindow, NSValue>(
        keyOptions: [.weakMemory, .objectPointerPersonality],
        valueOptions: .strongMemory
    )
    private static let fullscreenObserver = NotificationCenter.default.addObserver(
        forName: NSWindow.willEnterFullScreenNotification,
        object: nil,
        queue: .main
    ) { notification in
        guard let window = notification.object as? NSWindow,
              let screen = window.screen else {
            return
        }
        fullscreenWorkAreaSizes.setObject(
            NSValue(size: screen.visibleFrame.size),
            forKey: window
        )
    }

    #if arch(x86_64)
    /// CondividOS: sui Mac Intel c'è ancora Flutter 3.24, che cade quando
    /// VoiceOver, o un programma che legge le finestre, si spegne (i Mac con
    /// Flutter 3.44 no). Una volta accesa, l'accessibilità resta accesa.
    private static let keepSemantics: Void = {
        let name = NSSelectorFromString("setSemanticsEnabled:")
        guard let method = class_getInstanceMethod(FlutterEngine.self, name) else { return }
        typealias Setter = @convention(c) (FlutterEngine, Selector, Bool) -> Void
        let original = unsafeBitCast(method_getImplementation(method), to: Setter.self)
        let onlyOn: @convention(block) (FlutterEngine, Bool) -> Void = { engine, on in
            if on { original(engine, name, on) }
        }
        method_setImplementation(method, imp_implementationWithBlock(onlyOn))
    }()
    #endif

    /// CondividOS: a chi legge lo schermo il motore passa quello che si scrive così
    /// com'è, anche nei campi che a video hanno i pallini. Qui riceve i pallini, sia
    /// dal campo che legge VoiceOver sia dalla vista che prende i tasti quando è spento.
    private static let hidePasswords: Void = {
        let call = NSSelectorFromString("handleMethodCall:result:")
        let update = NSSelectorFromString("updateString:withSelection:")
        let names = NSSelectorFromString("updateSemantics:")
        let set = #selector(setter: NSText.string)
        guard let input = NSClassFromString("FlutterTextInputPlugin"),
              let field = NSClassFromString("FlutterTextField"),
              let callMethod = class_getInstanceMethod(input, call),
              let updateMethod = class_getInstanceMethod(field, update),
              let namesMethod = class_getInstanceMethod(FlutterViewController.self, names),
              let setMethod = class_getInstanceMethod(input, set),
              class_getProperty(input, "client") != nil else { return }
        typealias Call = @convention(c) (NSTextView, Selector, FlutterMethodCall, AnyObject) -> Void
        typealias Update = @convention(c) (NSTextField, Selector, NSString, NSRange) -> Void
        typealias Names = @convention(c) (FlutterViewController, Selector, UnsafeRawPointer) -> Void
        typealias Set = @convention(c) (NSTextView, Selector, NSString) -> Void
        let oldCall = unsafeBitCast(method_getImplementation(callMethod), to: Call.self)
        let oldUpdate = unsafeBitCast(method_getImplementation(updateMethod), to: Update.self)
        let oldNames = unsafeBitCast(method_getImplementation(namesMethod), to: Names.self)
        let oldSet = unsafeBitCast(method_getImplementation(setMethod), to: Set.self)

        // la vista che prende i tasti (una per finestra) è «protetta» mentre si scrive una
        // password: VoiceOver allora non pronuncia i tasti
        let dots = { (view: NSTextView?, text: NSString) -> NSString in
            view?.accessibilitySubrole() == .secureTextField ? String(repeating: "•", count: text.length) as NSString : text
        }
        // quello che si sta scrivendo il motore lo ripassa solo quando cambia; prima di
        // avere un testo non si può chiederglielo
        let again = { (view: NSTextView) in
            if view.markedRange().location != NSNotFound { view.perform(NSSelectorFromString("updateTextAndSelection")) }
        }
        let middles = NSMapTable<NSTextView, NSValue>.weakToStrongObjects() // dove si sta scrivendo
        // se nessun campo legge quello che si scrive, si passa a quello che sta lì. Il
        // motore i campi li crea quando qualcuno gli chiede che cosa c'è nella finestra,
        // perciò si chiede tutto
        let follow = { (page: NSView) in
            guard let view = page.subviews.first(where: { $0.isKind(of: input) }) as? NSTextView,
                  let middle = middles.object(forKey: view)?.pointValue else { return }
            var all = page.subviews.flatMap { $0.accessibilityChildren() ?? [] }
            while let next = all.popLast() {
                if let node = next as? NSAccessibilityElement { all += node.accessibilityChildren() ?? [] }
            }
            let here = NSPoint(x: middle.x, y: page.bounds.height - middle.y)
            guard let next = page.subviews.last(where: { $0.isKind(of: field) && $0.frame.contains(here) }) else { return }
            next.perform(NSSelectorFromString("startEditing"))
            fputs("SPIA \(Date().timeIntervalSince1970 - 1798000000) entrato in \(next.frame)\n", stderr)
            again(view)
        }
        let newCall: @convention(block) (NSTextView, FlutterMethodCall, AnyObject) -> Void = { view, message, result in
            // le impostazioni del campo arrivano quando ci si entra e quando si preme l'occhio
            let config = (message.arguments as? [Any])?.last ?? message.arguments
            if let hidden = (config as? [String: Any])?["obscureText"] as? Bool {
                view.setAccessibilitySubrole(hidden ? .secureTextField : nil)
            }
            // cambiando campo il motore resta su quello di prima finché non si scrive, e
            // VoiceOver con lui: lo si stacca subito, a quello nuovo ci pensa follow
            if message.method == "TextInput.setClient" { view.setValue(nil, forKey: "client") }
            if message.method == "TextInput.setEditableSizeAndTransform",
               let place = message.arguments as? [String: Any], let matrix = place["transform"] as? [Double],
               let width = place["width"] as? Double, let height = place["height"] as? Double {
                middles.setObject(NSValue(point: NSPoint(x: matrix[12] + width / 2, y: matrix[13] + height / 2)), forKey: view)
            }
            oldCall(view, call, message, result)
            if !message.method.contains("Rect") && !message.method.contains("Style") { fputs("SPIA \(Date().timeIntervalSince1970 - 1798000000) \(message.method) dentro \(view.superview.map { String(describing: type(of: $0)) } ?? "-") finestra \(view.window != nil) primo \(view.window?.firstResponder.map { String(describing: type(of: $0)) } ?? "-")\n", stderr) }
            if message.method == "TextInput.updateConfig" { again(view) } // l'occhio non cambia il testo
            if message.method == "TextInput.show", let page = view.superview { follow(page) }
        }
        // arriva solo con VoiceOver acceso, a ogni cambio nella finestra: un campo appena
        // comparso quando si comincia a scrivere non c'è ancora. Quello che cambia posto
        // nell'elenco il motore lo butta e lo rifà, e con lui la vista che prende i tasti:
        // la si rimette nella finestra, se no quello che si scrive va perso
        let newNames: @convention(block) (FlutterViewController, UnsafeRawPointer) -> Void = { page, changes in
            let view = page.isViewLoaded ? page.view.window?.firstResponder as? NSTextView : nil
            let prima = page.view.subviews.filter { $0.isKind(of: field) }
            oldNames(page, names, changes)
            let dopo = page.view.subviews.filter { $0.isKind(of: field) }
            fputs("SPIA \(Date().timeIntervalSince1970 - 1798000000) nomi: campi \(prima.count) -> \(dopo.count), tolti \(prima.filter { !dopo.contains($0) }.count), primo \(page.view.window?.firstResponder.map { String(describing: type(of: $0)) } ?? "-")\n", stderr)
            guard page.isViewLoaded else { return }
            if let view = view, view.isKind(of: input), view.window == nil {
                fputs("SPIA \(Date().timeIntervalSince1970 - 1798000000) RIMESSA nella finestra\n", stderr)
                page.view.addSubview(view)
                page.view.window?.makeFirstResponder(view)
            }
            follow(page.view)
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
        method_setImplementation(namesMethod, imp_implementationWithBlock(newNames))
        class_replaceMethod(input, set, imp_implementationWithBlock(newSet), method_getTypeEncoding(setMethod))
    }()

    /// spia: clic, tasti e cambi di finestra
    private static let spia: Void = {
        _ = NotificationCenter.default.addObserver(forName: NSApplication.didFinishLaunchingNotification, object: nil, queue: nil) { _ in
            _ = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .keyDown]) { e in
                let w = e.window, sotto = e.type == .keyDown ? nil : w?.contentView?.superview?.hitTest(e.locationInWindow)
                let che = e.type == .keyDown ? "tasto \(e.keyCode)" : e.type == .leftMouseDown ? "clic giu" : "clic su"
                fputs("SPIA \(Date().timeIntervalSince1970 - 1798000000) \(che) in \(w?.title.suffix(24) ?? "-") tasti qui \(w?.isKeyWindow ?? false) app davanti \(NSApp.isActive) punto \(Int(e.locationInWindow.x)),\(Int(e.locationInWindow.y)) sotto \(sotto.map { String(describing: type(of: $0)) } ?? "-") primo \(w?.firstResponder.map { String(describing: type(of: $0)) } ?? "-")\n", stderr)
                return e
            }
        }
        for n in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification, NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification] {
            _ = NotificationCenter.default.addObserver(forName: n, object: nil, queue: nil) { a in
                fputs("SPIA \(Date().timeIntervalSince1970 - 1798000000) \(n.rawValue) \((a.object as? NSWindow)?.title.suffix(24) ?? "")\n", stderr)
            }
        }
    }()

    /// CondividOS: ogni finestra ha un motore suo, che di VoiceOver sa solo quando
    /// macOS avvisa che si accende o si spegne. Se era acceso già da prima non
    /// glielo dice nessuno e la finestra resta muta: lo si fa appena il motore parte.
    private static let tellNewWindows: Void = {
        let run = #selector(FlutterEngine.run(withEntrypoint:))
        let tell = NSSelectorFromString("setSemanticsEnabled:")
        guard let runMethod = class_getInstanceMethod(FlutterEngine.self, run),
              let tellMethod = class_getInstanceMethod(FlutterEngine.self, tell) else { return }
        typealias Run = @convention(c) (FlutterEngine, Selector, NSString?) -> Bool
        typealias Tell = @convention(c) (FlutterEngine, Selector, Bool) -> Void
        let oldRun = unsafeBitCast(method_getImplementation(runMethod), to: Run.self)
        let oldTell = unsafeBitCast(method_getImplementation(tellMethod), to: Tell.self)
        var on = false
        _ = NotificationCenter.default.addObserver(
            forName: NSNotification.Name("NSApplicationDidChangeAccessibilityEnhancedUserInterfaceNotification"),
            object: nil, queue: nil
        ) { on = $0.userInfo?["AXEnhancedUserInterface"] as? Bool ?? false }
        let newRun: @convention(block) (FlutterEngine, NSString?) -> Bool = { engine, entrypoint in
            let started = oldRun(engine, run, entrypoint)
            // un avviso arrivato prima della partenza il motore se lo segna senza
            // sentirlo, e poi non ascolta più gli altri: si ricomincia da spento
            if on { oldTell(engine, tell, false); oldTell(engine, tell, true) }
            return started
        }
        method_setImplementation(runMethod, imp_implementationWithBlock(newRun))
    }()

    override func awakeFromNib() {
        rustdesk_core_main();
        _ = MainFlutterWindow.fullscreenObserver
        _ = MainFlutterWindow.hidePasswords
        _ = MainFlutterWindow.tellNewWindows // prima di keepSemantics, che poi non lascia più spegnere
        #if arch(x86_64)
        _ = MainFlutterWindow.keepSemantics
        #endif
        let flutterViewController = FlutterViewController.init()
        let windowFrame = self.frame
        self.contentViewController = flutterViewController
        self.setFrame(windowFrame, display: true)
        // register self method handler
        let registrar = flutterViewController.registrar(forPlugin: "RustDeskPlugin")
        setMethodHandler(registrar: registrar)

        RegisterGeneratedPlugins(registry: flutterViewController)
        if CommandLine.arguments.contains("--cm") {
            MainFlutterWindow.acceptFirstClick(in: flutterViewController.view)
        }

        FlutterMultiWindowPlugin.setOnWindowCreatedCallback { controller in
            // Register the plugin which you want access from other isolate.
            // DesktopLifecyclePlugin.register(with: controller.registrar(forPlugin: "DesktopLifecyclePlugin"))
            // Note: copy below from above RegisterGeneratedPlugins
            self.setMethodHandler(registrar: controller.registrar(forPlugin: "RustDeskPlugin"))
            DesktopDropPlugin.register(with: controller.registrar(forPlugin: "DesktopDropPlugin"))
            DeviceInfoPlusMacosPlugin.register(with: controller.registrar(forPlugin: "DeviceInfoPlusMacosPlugin"))
            FlutterCustomCursorPlugin.register(with: controller.registrar(forPlugin: "FlutterCustomCursorPlugin"))
            FPPPackageInfoPlusPlugin.register(with: controller.registrar(forPlugin: "FPPPackageInfoPlusPlugin"))
            PathProviderPlugin.register(with: controller.registrar(forPlugin: "PathProviderPlugin"))
            SqflitePlugin.register(with: controller.registrar(forPlugin: "SqflitePlugin"))
            // TrayManagerPlugin.register(with: controller.registrar(forPlugin: "TrayManagerPlugin"))
            UniLinksDesktopPlugin.register(with: controller.registrar(forPlugin: "UniLinksDesktopPlugin"))
            UrlLauncherPlugin.register(with: controller.registrar(forPlugin: "UrlLauncherPlugin"))
            WakelockPlusMacosPlugin.register(with: controller.registrar(forPlugin: "WakelockPlusMacosPlugin"))
            WindowSizePlugin.register(with: controller.registrar(forPlugin: "WindowSizePlugin"))
            TextureRgbaRendererPlugin.register(with: controller.registrar(forPlugin: "TextureRgbaRendererPlugin"))
        }

        super.awakeFromNib()
    }

    override public func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) {
        super.order(place, relativeTo: otherWin)
        hiddenWindowAtLaunch()
    }

    /// CondividOS: i semafori al centro della barra alta 52 punti. Li sposta una
    /// barra strumenti vuota; a schermo intero macOS la mostrerebbe sopra la
    /// finestra, quindi lì si toglie.
    @available(macOS 11.0, *)
    private static func centerTrafficLights(_ window: NSWindow) {
        guard window.toolbar == nil else { return }
        let add = { [weak window] in
            window?.toolbar = NSToolbar()
            window?.toolbarStyle = .unified
        }
        add()
        let center = NotificationCenter.default
        center.addObserver(forName: NSWindow.willEnterFullScreenNotification, object: window, queue: .main) { [weak window] _ in
            window?.toolbar = nil
        }
        center.addObserver(forName: NSWindow.didExitFullScreenNotification, object: window, queue: .main) { _ in
            add()
        }
    }

    /// CondividOS: la finestra di chi riceve sta sopra a quelle delle altre app,
    /// e «Rifiuta» o «Scollega» devono rispondere al primo clic, non al secondo.
    /// Flutter lo accetterebbe, ma desktop_drop lo copre con una vista che no; e
    /// su macOS 15 copre la striscia anche la barra strumenti dei semafori.
    private static func acceptFirstClick(in view: NSView) {
        let name = #selector(NSView.acceptsFirstMouse(for:))
        guard let method = class_getInstanceMethod(NSView.self, name) else { return }
        let yes: @convention(block) (NSView, NSEvent?) -> Bool = { _, _ in true }
        let toolbar = [NSClassFromString("NSToolbarView") as? NSView.Type].compactMap { $0 }
        for cover in view.subviews.map({ type(of: $0) }) + toolbar {
            class_replaceMethod(cover, name, imp_implementationWithBlock(yes), method_getTypeEncoding(method))
        }
    }

    /// Override window theme.
    public func setWindowInterfaceMode(window: NSWindow, themeName: String) {
        window.appearance = NSAppearance(named: themeName == "light" ? .aqua : .darkAqua)
    }

    private func enableNativeRelativeMouseMode(channel: FlutterMethodChannel) -> Bool {
        assert(Thread.isMainThread, "enableNativeRelativeMouseMode must be called on the main thread")
        let state = RelativeMouseState.shared
        if state.enabled {
            // Already enabled: update the channel so this caller receives deltas.
            state.deltaChannel = channel
            return true
        }

        // Dissociate mouse from cursor position - this locks the cursor in place
        // Do this FIRST before setting any state
        let result = CGAssociateMouseAndMouseCursorPosition(0)
        if result != CGError.success {
            NSLog("[RustDesk] Failed to dissociate mouse from cursor position: %d", result.rawValue)
            return false
        }

        // Only set state after CG call succeeds
        state.deltaChannel = channel
        state.accumulatedDeltaX = 0
        state.accumulatedDeltaY = 0

        // Add local event monitor to capture mouse delta.
        // Note: Local event monitors are always called on the main thread,
        // so accessing main-thread-only state is safe here.
        state.eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]) { [weak state] event in
            guard let state = state else { return event }
            // Guard against race: mode may be disabled between weak capture and this check.
            guard state.enabled else { return event }
            let deltaX = event.deltaX
            let deltaY = event.deltaY

            if deltaX != 0 || deltaY != 0 {
                // Accumulate delta (main thread only - NSEvent local monitors always run on main thread)
                state.accumulatedDeltaX += deltaX
                state.accumulatedDeltaY += deltaY

                // Only send if we have integer movement
                let intX = Int(state.accumulatedDeltaX)
                let intY = Int(state.accumulatedDeltaY)

                if intX != 0 || intY != 0 {
                    state.accumulatedDeltaX -= CGFloat(intX)
                    state.accumulatedDeltaY -= CGFloat(intY)

                    // Send delta to Flutter (already on main thread)
                    state.deltaChannel?.invokeMethod("onMouseDelta", arguments: ["dx": intX, "dy": intY])
                }
            }

            return event
        }

        // Check if monitor was created successfully
        if state.eventMonitor == nil {
            NSLog("[RustDesk] Failed to create event monitor for relative mouse mode")
            // Re-associate mouse since we failed
            CGAssociateMouseAndMouseCursorPosition(1)
            state.deltaChannel = nil
            return false
        }

        // Set enabled LAST after everything succeeds
        state.enabled = true
        return true
    }

    private func disableNativeRelativeMouseMode() {
        assert(Thread.isMainThread, "disableNativeRelativeMouseMode must be called on the main thread")
        let state = RelativeMouseState.shared
        if !state.enabled { return }

        state.enabled = false

        // Remove event monitor
        if let monitor = state.eventMonitor {
            NSEvent.removeMonitor(monitor)
            state.eventMonitor = nil
        }

        state.deltaChannel = nil
        state.accumulatedDeltaX = 0
        state.accumulatedDeltaY = 0

        // Re-associate mouse with cursor position (non-blocking with async retry)
        let result = CGAssociateMouseAndMouseCursorPosition(1)
        if result != CGError.success {
            NSLog("[RustDesk] Failed to re-associate mouse with cursor position: %d, scheduling retry...", result.rawValue)
            // Non-blocking retry after 50ms
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                let retryResult = CGAssociateMouseAndMouseCursorPosition(1)
                if retryResult != CGError.success {
                    NSLog("[RustDesk] Retry failed to re-associate mouse: %d. Cursor may remain locked.", retryResult.rawValue)
                }
            }
        }
    }

    public func setMethodHandler(registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(name: "org.rustdesk.rustdesk/host", binaryMessenger: registrar.messenger)
        channel.setMethodCallHandler({
            (call, result) -> Void in
                switch call.method {
                case "setWindowTheme":
                    let arg = call.arguments as! [String: Any]
                    let themeName = arg["themeName"] as? String
                    guard let window = registrar.view?.window else {
                        result(nil)
                        return
                    }
                    self.setWindowInterfaceMode(window: window,themeName: themeName ?? "light")
                    result(nil)
                    break;
                case "centerTrafficLights":
                    if #available(macOS 11.0, *), let window = registrar.view?.window {
                        MainFlutterWindow.centerTrafficLights(window)
                    }
                    result(nil)
                case "terminate":
                    NSApplication.shared.terminate(self)
                    result(nil)
                case "canRecordAudio":
                    switch AVCaptureDevice.authorizationStatus(for: .audio) {
                    case .authorized:
                        result(1)
                        break
                    case .notDetermined:
                        result(0)
                        break
                    default:
                        result(-1)
                        break
                    }
                case "requestRecordAudio":
                    AVCaptureDevice.requestAccess(for: .audio, completionHandler: { granted in
                        DispatchQueue.main.async {
                            result(granted)
                        }
                    })
                    break
                case "bumpMouse":
                    var dx = 0
                    var dy = 0

                    if let argMap = call.arguments as? [String: Any] {
                        dx = (argMap["dx"] as? Int) ?? 0
                        dy = (argMap["dy"] as? Int) ?? 0
                    }
                    else if let argList = call.arguments as? [Any] {
                        dx = argList.count >= 1 ? (argList[0] as? Int) ?? 0 : 0
                        dy = argList.count >= 2 ? (argList[1] as? Int) ?? 0 : 0
                    }

                    var mouseLoc: CGPoint

                    if let dummyEvent = CGEvent(source: nil) { // can this ever fail?
                        mouseLoc = dummyEvent.location
                    }
                    else if let screenFrame = NSScreen.screens.first?.frame {
                        // NeXTStep: Origin is lower-left of primary screen, positive is up
                        // Cocoa Core Graphics: Origin is upper-left of primary screen, positive is down
                        let nsMouseLoc = NSEvent.mouseLocation

                        mouseLoc = CGPoint(
                            x: nsMouseLoc.x,
                            y: NSHeight(screenFrame) - nsMouseLoc.y)
                    }
                    else {
                        result(false)
                        break
                    }

                    let newLoc = CGPoint(x: mouseLoc.x + CGFloat(dx), y: mouseLoc.y + CGFloat(dy))

                    CGDisplayMoveCursorToPoint(0, newLoc)

                    // By default, Cocoa suppresses mouse events briefly after a call to warp the
                    // cursor to a new location. This is good if you want to draw the user's
                    // attention to the fact that the mouse is now in a particular location, but
                    // it's bad in this case; we get called as part of the handling of edge
                    // scrolling, which means the mouse is typically still in motion, and we want
                    // the cursor to keep moving smoothly uninterrupted.
                    //
                    // This function's main action is to toggle whether the mouse cursor is
                    // associated with the mouse position, but setting it to true when it's
                    // already true has the side-effect of cancelling this motion suppression.
                    //
                    // However, we must NOT call this when relative mouse mode is active,
                    // as it would break the pointer lock established by enableNativeRelativeMouseMode.
                    if !RelativeMouseState.shared.enabled {
                        CGAssociateMouseAndMouseCursorPosition(1 /* true */)
                    }

                    result(true)

                case "enableNativeRelativeMouseMode":
                    let success = self.enableNativeRelativeMouseMode(channel: channel)
                    result(success)

                case "disableNativeRelativeMouseMode":
                    self.disableNativeRelativeMouseMode()
                    result(true)

                case "getMacOSWorkAreaSize":
                    guard Thread.isMainThread,
                          let window = registrar.view?.window,
                          let size = MainFlutterWindow.fullscreenWorkAreaSizes
                            .object(forKey: window)?.sizeValue else {
                        result(nil)
                        break
                    }
                    result([Double(size.width), Double(size.height)])

                default:
                    result(FlutterMethodNotImplemented)
                }
        })
    }
}
