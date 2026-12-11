# PinchMute

Pendant une réunion **Microsoft Teams** (macOS), un **simple pinch** sur des
**Nothing Ear (3a)** coupe ou réactive le micro.

Petite app de barre de menus : icône ✋ pour mettre en pause / réactiver, lancer au démarrage, quitter.

## Installation

1. Télécharger `PinchMute-x.y.z.dmg` depuis les [Releases](https://github.com/Fileboss/pinch-mute/releases).
2. Ouvrir le .dmg et glisser **PinchMute** dans **Applications**.
3. L'app n'est pas notariée par Apple : au premier lancement macOS la bloque.
   Soit **Réglages Système > Confidentialité et sécurité > « Ouvrir quand même »**,
   soit dans un terminal :
   ```sh
   xattr -dr com.apple.quarantine /Applications/PinchMute.app
   ```
4. Lancer PinchMute, autoriser dans
   **Réglages Système > Confidentialité et sécurité > Accessibilité**, puis le relancer
   (menu ✋ > Quitter, puis rouvrir).
5. Optionnel : menu ✋ > **Lancer au démarrage**.

Prérequis : macOS 13+, Mac Apple Silicon, Teams (nouveau ou ancien « classic »).

## Principe

- En appel, les écouteurs passent en mode « mains libres » (HFP). Un simple pinch y envoie
  la commande « raccrocher » (`AT+CHUP`). macOS ne raccroche pas, mais `bluetoothd`
  l'écrit dans le journal système.
- PinchMute suit ce journal (`log stream`) et, à chaque `AT+CHUP`, clique le bouton
  micro de Teams (« Couper / Réactiver le micro », « Désactiver / Activer le micro »,
  « Mute » / « Unmute ») via l'API d'accessibilité, sans voler le focus.
  Si le bouton reste introuvable, il envoie le raccourci `Cmd+Shift+M` à Teams.
- Sons : « Tink » = bouton cliqué, « Pop » = raccourci envoyé (plan B),
  « Basso » = échec (Teams non lancé ou autorisation Accessibilité manquante).
- Hors appel, rien n'est intercepté : le pinch garde son comportement normal (lecture/pause).

## Compiler

```sh
./build.sh        # build/PinchMute.app (Apple Silicon)
./build.sh dmg    # + build/PinchMute-<version>.dmg
```

La signature ad hoc est liée à l'identifiant `local.pinchmute` : l'autorisation
Accessibilité survit aux recompilations.

## Publier une version

La CI (GitHub Actions) compile et publie le .dmg à chaque tag `v*` :

```sh
git tag v1.2.3 && git push origin v1.2.3
```

## Diagnostic

```sh
# Liste les boutons des fenêtres Teams (pour retrouver le libellé du bouton micro).
# Passer par `open` pour utiliser l'autorisation Accessibilité de PinchMute.
open -n -W --stdout /tmp/dump.txt /Applications/PinchMute.app --args --dump && cat /tmp/dump.txt
# Lancer avec les logs
open --stdout /tmp/pinchmute.log --stderr /tmp/pinchmute.log /Applications/PinchMute.app
```

## Limites

- Le bouton micro est trouvé par son libellé : une mise à jour de Teams (ou une autre langue)
  peut le changer → `--dump` pour le retrouver, puis adapter `micPattern` dans `Sources/main.swift`.
- Le bouton n'existe que si une réunion est ouverte (fenêtre normale ou compacte).
- Sur un Mac géré (MDM), l'autorisation Accessibilité ou la lecture du journal système
  peuvent être bloquées par l'administrateur.
