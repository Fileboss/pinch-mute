// PinchMute — simple pinch sur Nothing Ear (3a) pendant un appel => mute/unmute Microsoft Teams.
//
// En appel (profil HFP), le simple pinch envoie "raccrocher" (AT+CHUP). macOS ne raccroche pas,
// mais bluetoothd le note dans le journal système : on suit ce journal.
import AppKit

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
  AXUIElementSetAttributeValue(ax, "AXManualAccessibility" as CFString, kCFBooleanTrue)  // active l'arbre AX de la WebView
  return attr(ax, kAXWindowsAttribute) as? [AXUIElement] ?? []
}

// Bouton micro de la barre de réunion : "Couper le micro" / "Réactiver le micro" (FR), "Mute" / "Unmute" (EN).
func isMicButton(_ el: AXUIElement) -> Bool {
  guard (attr(el, kAXRoleAttribute) as? String) == kAXButtonRole else { return false }
  let l = label(el).lowercased()
  return l.hasPrefix("couper le micro") || l.hasPrefix("réactiver le micro") || l.hasPrefix("activer le micro")
    || l.hasPrefix("mute") || l.hasPrefix("unmute")
}

func toggleTeamsMute() {
  guard let app = teamsApp() else { log("Teams n'est pas lancé"); NSSound(named: "Basso")?.play(); return }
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
  if pressed { NSSound(named: "Tink")?.play() } else { log("bouton micro introuvable"); NSSound(named: "Basso")?.play() }
}

// MARK: - Mode diagnostic : PinchMute --dump liste les boutons de Teams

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

// MARK: - Démarrage

let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
if !AXIsProcessTrustedWithOptions(opts) {
  log("Autorise PinchMute dans Réglages > Confidentialité > Accessibilité, puis relance-le.")
}

if let app = teamsApp() { _ = teamsWindows(app) }  // prépare l'arbre AX de Teams dès le lancement

// Suivi du journal système : chaque AT+CHUP reçu par bluetoothd = un pinch.
let stream = Process()
stream.executableURL = URL(fileURLWithPath: "/usr/bin/log")
stream.arguments = ["stream", "--style", "compact", "--predicate",
  #"process == "bluetoothd" AND eventMessage CONTAINS "AT+CHUP""#]
let pipe = Pipe()
stream.standardOutput = pipe
var lastToggle = Date.distantPast
pipe.fileHandleForReading.readabilityHandler = { h in
  guard let text = String(data: h.availableData, encoding: .utf8), text.contains("(AT+CHUP)") else { return }
  DispatchQueue.main.async {
    guard Date().timeIntervalSince(lastToggle) > 0.5 else { return }  // anti-doublon
    lastToggle = Date()
    log("pinch (AT+CHUP)")
    toggleTeamsMute()
  }
}
stream.terminationHandler = { _ in log("log stream arrêté"); exit(1) }
try! stream.run()

// Arrêter le "log stream" enfant quand on quitte (pkill PinchMute).
signal(SIGTERM, SIG_IGN)
let term = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
term.setEventHandler { stream.terminate(); exit(0) }
term.resume()

NSApplication.shared.setActivationPolicy(.accessory)
log("PinchMute prêt")
NSApplication.shared.run()
