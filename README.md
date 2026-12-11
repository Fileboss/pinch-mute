# PinchMute

Pendant une réunion **Microsoft Teams** (macOS), un **simple pinch** sur des
**Nothing Ear (3a)** coupe ou réactive le micro.

## Principe

- En appel, les écouteurs passent en mode « mains libres » (HFP). Un simple pinch y envoie
  la commande « raccrocher » (`AT+CHUP`). macOS ne raccroche pas, mais `bluetoothd`
  l'écrit dans le journal système.
- PinchMute suit ce journal (`log stream`) et, à chaque `AT+CHUP`, clique le bouton
  « Couper le micro » / « Réactiver le micro » de Teams via l'API d'accessibilité
  (sans voler le focus). Un « Tink » confirme ; un « Basso » signale un échec.
- Hors appel, rien n'est intercepté : le pinch garde son comportement normal (lecture/pause).

## Installation

```sh
./build.sh
cp -R build/PinchMute.app /Applications/
open /Applications/PinchMute.app
```

Au premier lancement, autoriser PinchMute dans
**Réglages Système > Confidentialité et sécurité > Accessibilité**, puis le relancer.
L'autorisation survit aux recompilations (signature liée à l'identifiant `local.pinchmute`).

Lancement au démarrage : Réglages Système > Général > Ouverture > ajouter PinchMute.

Arrêt : `pkill PinchMute`.

## Diagnostic

```sh
# Liste les boutons des fenêtres Teams (pour retrouver le libellé du bouton micro)
open -n -W --stdout /dev/stdout build/PinchMute.app --args --dump
# Logs de PinchMute
open --stdout /tmp/pinchmute.log --stderr /tmp/pinchmute.log build/PinchMute.app
```

## Limites

- Le bouton micro est trouvé par son libellé (FR « Couper / Réactiver le micro »,
  EN « Mute / Unmute ») : une mise à jour de Teams peut le changer.
- Le bouton n'existe que si une réunion est ouverte (fenêtre normale ou compacte).
