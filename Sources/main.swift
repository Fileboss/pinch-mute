// PinchMute — simple pinch sur Nothing Ear (3a) pendant un appel => mute/unmute Microsoft Teams.
//
// En appel (profil HFP), le simple pinch envoie "raccrocher" (AT+CHUP). macOS ne raccroche pas,
// mais bluetoothd le note dans le journal système : on suit ce journal et on clique le bouton
// micro de Teams via l'API d'accessibilité.
import AppKit
import Carbon
import ServiceManagement

let teamsBundleIDs = ["com.microsoft.teams2", "com.microsoft.teams"]

func log(_ s: String) { print("\(Date()) \(s)"); fflush(stdout) }

// MARK: - Accessibilité : trouver le bouton micro de Teams

func attr(_ el: AXUIElement, _ name: String) -> AnyObject? {
  var v: AnyObject?
  return AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success ? v : nil
}

func label(_ el: AXUIElement) -> String {
  [kAXTitleAttribute, kAXDescriptionAttribute, kAXHelpAttribute]
    .compactMap { attr(el, $0) as? String }.joined(separator: " | ")
}

func walk(_ el: AXUIElement, depth: Int = 0, _ visit: (AXUIElement, Int) -> Bool) -> Bool {
  if visit(el, depth) { return true }
  guard depth < 60, let kids = attr(el, kAXChildrenAttribute) as? [AXUIElement] else { return false }
  for k in kids where walk(k, depth: depth + 1, visit) { return true }
  return false
}

func teamsApp() -> NSRunningApplication? {
  NSWorkspace.shared.runningApplications.first { teamsBundleIDs.contains($0.bundleIdentifier ?? "") }
}

func teamsWindows(_ app: NSRunningApplication) -> [AXUIElement] {
  let ax = AXUIElementCreateApplication(app.processIdentifier)
  // Sans lecteur d'écran, Teams (Chromium / WebView) n'expose pas ses boutons.
  // AXManualAccessibility (Electron) et AXEnhancedUserInterface (Chromium) forcent l'arbre d'accessibilité.
  for a in ["AXManualAccessibility", "AXEnhancedUserInterface"] {
    AXUIElementSetAttributeValue(ax, a as CFString, kCFBooleanTrue)
  }
  return attr(ax, kAXWindowsAttribute) as? [AXUIElement] ?? []
}

// Bouton micro de la barre de réunion :
// nouveau Teams FR "Couper le micro" / "Réactiver le micro",
// ancien Teams FR "Désactiver le micro" / "Activer le micro", EN "Mute" / "Unmute" / "... mic ...".
let micPattern = try! NSRegularExpression(
  pattern: #"(couper|activer) le micro|^(un)?mute\b|\bmic\b"#, options: [.caseInsensitive])

func isMicButton(_ el: AXUIElement) -> Bool {
  guard (attr(el, kAXRoleAttribute) as? String) == kAXButtonRole else { return false }
  let l = label(el)
  return micPattern.firstMatch(in: l, range: NSRange(l.startIndex..., in: l)) != nil
}

func pressMicButton(_ app: NSRunningApplication) -> Bool {
  var pressed = false
  for w in teamsWindows(app) {
    _ = walk(w) { el, _ in
      guard isMicButton(el) else { return false }
      log("clic sur : \(label(el))")
      pressed = AXUIElementPerformAction(el, kAXPressAction as CFString) == .success
      return true
    }
    if pressed { break }
  }
  return pressed
}

// Code de la touche qui produit `char` avec la disposition de clavier actuelle
// (AZERTY, QWERTY… : la touche M n'est pas au même endroit).
func keyCode(for char: Character) -> CGKeyCode? {
  guard let src = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
        let ptr = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return nil }
  let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
  return data.withUnsafeBytes { raw -> CGKeyCode? in
    let layout = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress!
    for code in 0..<128 {
      var dead: UInt32 = 0, len = 0
      var chars = [UniChar](repeating: 0, count: 4)
      let err = UCKeyTranslate(layout, UInt16(code), UInt16(kUCKeyActionDown), 0, UInt32(LMGetKbdType()),
        OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &len, &chars)
      if err == noErr, len == 1, String(utf16CodeUnits: chars, count: 1) == String(char) { return CGKeyCode(code) }
    }
    return nil
  }
}

// Plan B : raccourci Cmd+Shift+M envoyé à Teams (fiable sur l'ancien Teams).
func sendMuteShortcut(_ app: NSRunningApplication) {
  let previous = NSWorkspace.shared.frontmostApplication
  app.activate()
  DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
    let src = CGEventSource(stateID: .hidSystemState)
    for down in [true, false] {
      let e = CGEvent(keyboardEventSource: src, virtualKey: keyCode(for: "m") ?? 46, keyDown: down)
      e?.flags = [.maskCommand, .maskShift]
      e?.post(tap: .cghidEventTap)
    }
    log("bouton micro introuvable : Cmd+Shift+M envoyé à Teams")
    NSSound(named: "Pop")?.play()
    if let previous, previous != app {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { previous.activate() }
    }
  }
}

func toggleTeamsMute() {
  guard let app = teamsApp() else { log("Teams n'est pas lancé"); NSSound(named: "Basso")?.play(); return }
  guard AXIsProcessTrusted() else { log("autorisation Accessibilité manquante"); NSSound(named: "Basso")?.play(); return }
  if pressMicButton(app) { NSSound(named: "Tink")?.play(); return }
  // L'arbre d'accessibilité de Teams peut se construire en différé : on réessaie une fois.
  DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
    if pressMicButton(app) { NSSound(named: "Tink")?.play() } else { sendMuteShortcut(app) }
  }
}

// MARK: - Mode diagnostic : PinchMute --dump [--all] liste les boutons (ou tout) des fenêtres Teams

if CommandLine.arguments.contains("--dump") {
  guard let app = teamsApp() else { log("Teams n'est pas lancé"); exit(1) }
  _ = teamsWindows(app); Thread.sleep(forTimeInterval: 1)  // laisse la WebView construire son arbre AX
  for w in teamsWindows(app) {
    log("FENÊTRE: \(attr(w, kAXTitleAttribute) as? String ?? "?")")
    _ = walk(w) { el, d in
      let role = attr(el, kAXRoleAttribute) as? String ?? "?"
      if role == kAXButtonRole || CommandLine.arguments.contains("--all") { log("\(d) \(role): \(label(el))") }
      return false
    }
  }
  exit(0)
}

// MARK: - Écoute des pinches (journal de bluetoothd)

final class PinchWatcher {
  private var stream: Process?
  private var lastToggle = Date.distantPast

  var isRunning: Bool { stream?.isRunning ?? false }

  func start() {
    guard !isRunning else { return }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/log")
    p.arguments = ["stream", "--style", "compact", "--predicate",
      #"process == "bluetoothd" AND eventMessage CONTAINS "AT+CHUP""#]
    let pipe = Pipe()
    p.standardOutput = pipe
    pipe.fileHandleForReading.readabilityHandler = { [weak self] h in
      guard let text = String(data: h.availableData, encoding: .utf8), text.contains("(AT+CHUP)") else { return }
      DispatchQueue.main.async { self?.pinched() }
    }
    do { try p.run(); stream = p; log("écoute active") } catch { log("log stream impossible : \(error)") }
  }

  func stop() {
    stream?.terminate(); stream = nil; log("écoute en pause")
  }

  private func pinched() {
    guard Date().timeIntervalSince(lastToggle) > 0.5 else { return }  // anti-doublon
    lastToggle = Date()
    log("pinch (AT+CHUP)")
    toggleTeamsMute()
  }
}

// MARK: - Icône de barre de menus

final class MenuBar: NSObject {
  let watcher = PinchWatcher()
  let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  let toggleItem = NSMenuItem(title: "Actif", action: #selector(toggleEnabled), keyEquivalent: "")
  let loginItem = NSMenuItem(title: "Lancer au démarrage", action: #selector(toggleLogin), keyEquivalent: "")
  let axItem = NSMenuItem(title: "⚠︎ Autoriser dans Accessibilité…", action: #selector(openAXSettings), keyEquivalent: "")

  var enabled: Bool {
    get { UserDefaults.standard.object(forKey: "enabled") as? Bool ?? true }
    set { UserDefaults.standard.set(newValue, forKey: "enabled") }
  }

  override init() {
    super.init()
    let menu = NSMenu()
    menu.delegate = self
    for i in [toggleItem, loginItem, axItem] { i.target = self }
    menu.addItem(toggleItem)
    menu.addItem(loginItem)
    menu.addItem(axItem)
    menu.addItem(.separator())
    menu.addItem(NSMenuItem(title: "Quitter PinchMute", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    item.menu = menu
    apply()
  }

  func apply() {
    enabled ? watcher.start() : watcher.stop()
    let symbol = enabled ? "hand.pinch.fill" : "hand.pinch"
    let img = NSImage(systemSymbolName: symbol, accessibilityDescription: "PinchMute")
      ?? NSImage(systemSymbolName: enabled ? "mic.fill" : "mic.slash", accessibilityDescription: "PinchMute")
    img?.isTemplate = true
    item.button?.image = img
    item.button?.appearsDisabled = !enabled
    item.button?.toolTip = enabled ? "PinchMute : actif" : "PinchMute : en pause"
  }

  @objc func toggleEnabled() { enabled.toggle(); apply() }

  @objc func toggleLogin() {
    do {
      if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
      else { try SMAppService.mainApp.register() }
    } catch { log("lancement au démarrage : \(error)") }
  }

  @objc func openAXSettings() {
    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
  }
}

extension MenuBar: NSMenuDelegate {
  func menuNeedsUpdate(_ menu: NSMenu) {
    toggleItem.state = enabled ? .on : .off
    loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    axItem.isHidden = AXIsProcessTrusted()
  }
}

// MARK: - Démarrage

let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
if !AXIsProcessTrustedWithOptions(opts) {
  log("Autorise PinchMute dans Réglages > Confidentialité > Accessibilité, puis relance-le.")
}
// Prépare l'arbre d'accessibilité de Teams dès maintenant, et à chaque lancement de Teams,
// pour que le premier pinch trouve directement le bouton.
if let app = teamsApp() { _ = teamsWindows(app) }
NSWorkspace.shared.notificationCenter.addObserver(
  forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
) { note in
  guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
        teamsBundleIDs.contains(app.bundleIdentifier ?? "") else { return }
  DispatchQueue.main.asyncAfter(deadline: .now() + 5) { _ = teamsWindows(app) }
}

NSApplication.shared.setActivationPolicy(.accessory)
let menuBar = MenuBar()

// Arrêter le "log stream" enfant quand on quitte (menu Quitter ou pkill PinchMute).
signal(SIGTERM, SIG_IGN)
let term = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
term.setEventHandler { NSApplication.shared.terminate(nil) }
term.resume()
NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: nil) { _ in
  menuBar.watcher.stop()
}

log("PinchMute prêt")
NSApplication.shared.run()
