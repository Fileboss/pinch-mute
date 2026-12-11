// PinchMute — triple pinch sur Nothing Ear (3a) => mute/unmute Microsoft Teams.
// Le triple pinch envoie la commande média "previous" (AVRCP -> MediaRemote).
// On se déclare "Now Playing" pour la recevoir, puis on envoie Cmd+Shift+M à Teams.
import AppKit
import MediaPlayer

let teamsBundleIDs = ["com.microsoft.teams2", "com.microsoft.teams"]
let kVK_ANSI_M: CGKeyCode = 46

func log(_ s: String) { print("\(Date()) \(s)"); fflush(stdout) }

func toggleTeamsMute() {
  guard let teams = NSWorkspace.shared.runningApplications.first(where: {
    teamsBundleIDs.contains($0.bundleIdentifier ?? "")
  }) else { log("Teams n'est pas lancé"); NSSound(named: "Basso")?.play(); return }

  let previous = NSWorkspace.shared.frontmostApplication
  teams.activate()
  DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
    let src = CGEventSource(stateID: .hidSystemState)
    for down in [true, false] {
      let e = CGEvent(keyboardEventSource: src, virtualKey: kVK_ANSI_M, keyDown: down)
      e?.flags = [.maskCommand, .maskShift]
      e?.post(tap: .cghidEventTap)
    }
    log("Cmd+Shift+M envoyé à Teams")
    NSSound(named: "Tink")?.play()
    if let previous, previous != teams {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { previous.activate() }
    }
  }
}

// Permission Accessibilité (nécessaire pour envoyer le raccourci clavier)
let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
if !AXIsProcessTrustedWithOptions(opts) {
  log("Autorise PinchMute dans Réglages > Confidentialité > Accessibilité, puis relance-le.")
}

let cc = MPRemoteCommandCenter.shared()
cc.previousTrackCommand.isEnabled = true
cc.previousTrackCommand.addTarget { _ in log("triple pinch"); toggleTeamsMute(); return .success }
// On accepte play/pause pour ne pas perdre le statut "Now Playing", sans rien faire.
for c in [cc.togglePlayPauseCommand, cc.playCommand, cc.pauseCommand] {
  c.isEnabled = true; c.addTarget { _ in .success }
}
MPNowPlayingInfoCenter.default().nowPlayingInfo = [MPMediaItemPropertyTitle: "PinchMute"]
MPNowPlayingInfoCenter.default().playbackState = .playing

NSApplication.shared.setActivationPolicy(.accessory)
log("PinchMute prêt")
NSApplication.shared.run()
