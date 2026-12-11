# PinchMute

Triple pinch sur des **Nothing Ear (3a)** → mute / unmute dans **Microsoft Teams** (macOS).

## Principe

- Le triple pinch des Ear (3a) envoie la commande média « piste précédente » (AVRCP).
- PinchMute se déclare comme lecteur « Now Playing » pour recevoir cette commande,
  puis active Teams et envoie `Cmd+Shift+M` (raccourci mute de Teams), avant de rendre
  le focus à l'app précédente. Un petit « Tink » confirme.

## Installation

```sh
./build.sh
cp -R build/PinchMute.app /Applications/
open /Applications/PinchMute.app
```

Au premier lancement, autoriser PinchMute dans
**Réglages Système > Confidentialité et sécurité > Accessibilité**, puis le relancer.

Lancement au démarrage : Réglages Système > Général > Ouverture > ajouter PinchMute.

Arrêt : `pkill PinchMute`.

## Limites

- Dans l'app Nothing X, le triple pinch doit rester sur « Piste précédente ».
- Si une autre app joue du son (Deezer…), elle reprend la main sur les commandes média
  et le triple pinch reviendra à la piste précédente au lieu de muter.

## Après une recompilation

La signature change à chaque build : l'autorisation Accessibilité devient caduque
(l'interrupteur reste bleu mais ne sert plus). Réinitialiser puis relancer :

```sh
tccutil reset Accessibility local.pinchmute
pkill PinchMute; open build/PinchMute.app
```
