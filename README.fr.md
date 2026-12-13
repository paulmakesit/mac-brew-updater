<p align="center">
  <img src="assets/icon.png" width="112" alt="Icône d’Updater">
</p>

<h1 align="center">Updater pour macOS</h1>

<p align="center">
  <b>Gardez toutes vos applications Mac à jour en un clic – ou automatiquement chaque semaine.</b><br>
  Une fenêtre légère pour Homebrew qui trouve aussi les applications installées manuellement et les reprend.
</p>

<p align="center">
  <a href="README.md">English</a> · <a href="README.de.md">Deutsch</a> · <b>Français</b>
</p>

<p align="center">
  <a href="#installation">Installation</a> ·
  <a href="#fonctionnalités">Fonctionnalités</a> ·
  <a href="#fonctionnement">Fonctionnement</a> ·
  <a href="#confidentialité--sécurité">Confidentialité</a> ·
  <a href="#questions-fréquentes">FAQ</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/screenshot-fr-dark.png">
    <img src="assets/screenshot-fr-light.png" width="820" alt="Capture d’écran de la fenêtre d’Updater">
  </picture>
</p>

---

## Pourquoi ?

Presque chaque Mac accumule des applications de toutes sortes de sources : DMG téléchargés, Homebrew, App Store.
Certaines se mettent à jour seules, d’autres jamais. Tout garder à jour, c’est passer par une douzaine de fenêtres
de mise à jour – ou taper des commandes Homebrew dans le Terminal.

**Updater** réunit tout cela :

- 📋 **Une seule liste** de toutes les mises à jour – avec le produit, une description et la commande exacte exécutée. Pas de magie, tout est transparent.
- 🔍 **Trouve les applications installées manuellement** qui existent aussi sur Homebrew et les reprend en un clic – réglages et données sont conservés.
- ⏰ **S’exécute automatiquement** chaque semaine, le jour et à l’heure de votre choix.
- 🌍 **Parle votre langue** : français, anglais et allemand – modifiable à tout moment dans la fenêtre.
- 🍎 **Éléments natifs du Mac** : notifications, fenêtre de mot de passe, icône sur le bureau, mode clair et sombre.
- 🔒 **Confidentialité intégrée** : pas de compte, pas de télémétrie, pas de cloud. Rien ne quitte votre Mac, à part les téléchargements de Homebrew lui-même.
- 🪶 **Aucune dépendance** : uniquement Bash et le Python fourni avec les Command Line Tools. Ni Electron, ni Node.

## Fonctionnalités

| | |
|---|---|
| **Rechercher des mises à jour** | Affiche « à jour » ou « Mise à jour : 3.0.6 → 3.0.8 » pour chaque application – et signale les applications Homebrew absentes de votre liste. Un clic suffit pour les ajouter. |
| **Mettre à jour la sélection / tout** | État en direct pour chaque ligne, plus un journal. Si une mise à jour nécessite les droits d’administrateur, la fenêtre de mot de passe habituelle de macOS s’affiche. |
| **Modifier la liste** | Ajouter, désactiver, réordonner et supprimer des entrées – ou simplement modifier le fichier texte. Modèles pour les applications Homebrew, les outils en ligne de commande, « tout à la fois » (`brew upgrade`) et l’App Store (`mas`). |
| **Rien n’est oublié** | Une entrée globale (`brew upgrade --cask`) met aussi à jour chaque application Homebrew sans ligne propre. |
| **Bilan de santé** | Un clic lance `brew doctor` et indique si Homebrew est bien configuré. Simple vérification – rien n’est modifié. |
| **Transférer des applications vers Homebrew** | Analyse `/Applications` et compare avec le catalogue Homebrew. Indique ce qui est **recommandé**, ce qui **se met à jour seul**, ce qui est un **paquet d’installation** et ce qui vient de l’**App Store**. Les applications ouvertes sont détectées et laissées intactes. |
| **Exécution automatique** | Choisissez le jour et l’heure dans la fenêtre. Fonctionne via `launchd`, même fenêtre fermée. Une notification en cas de succès, une fenêtre en cas d’erreur. |
| **Langues** | Français, English, Deutsch. L’installateur reprend la langue de votre Mac ; vous pouvez la changer en haut de la fenêtre. |
| **Journal** | Tout est écrit dans `~/Library/Logs/Updater.log`, lisible dans l’application Console. |

## Installation

**Prérequis :** macOS 11 ou plus récent, [Homebrew](https://brew.sh).

```bash
curl -fsSL https://raw.githubusercontent.com/paulmakesit/mac-brew-updater/main/install.sh -o install.sh
bash install.sh
```

> 💡 N’hésitez pas à lire `install.sh` avant – c’est un seul fichier texte commenté.

Ensuite, **« Updater »** se trouve sur votre bureau et dans `~/Applications`. Un double-clic et c’est parti.

L’installateur n’écrit que dans votre dossier personnel et n’a pas besoin de `sudo`. Le relancer met l’application à jour ; votre liste et votre planification sont conservées.

Pour choisir la langue explicitement (`fr`, `en` ou `de`) :

```bash
bash install.sh --lang fr
```

### Désinstallation

```bash
bash install.sh --uninstall
```

Supprime l’application, les services d’arrière-plan et les scripts. Votre liste (`~/Updater/updates.conf`) est conservée au cas où.

## Fonctionnement

```
~/Updater/updates.conf       votre liste :  Produit | Ce que ça fait | Commande
~/Updater/updater.sh         exécute la liste (aussi pour l’exécution hebdomadaire)
~/Updater/adopt.sh           transfère les applications existantes vers Homebrew (brew install --cask --adopt)
~/Updater/askpass.sh         fenêtre de mot de passe macOS si Homebrew a besoin de sudo
~/Updater/gui/               la fenêtre : un petit serveur web Python + un fichier HTML
~/Applications/Updater.app   ouvre la fenêtre
~/Library/LaunchAgents/      de.local.updater (hebdomadaire) et de.local.updater.gui (fenêtre)
```

La liste est un simple fichier texte :

```text
Homebrew            | Mettre à jour les listes de Homebrew      | brew update
Outils Homebrew     | Tous les outils en ligne de commande      | brew upgrade --formula
iTerm2              | Terminal                                  | brew upgrade --cask iterm2
Applications Homebrew | Toutes les autres applications Homebrew | brew upgrade --cask
# App Store         | Apps de l’App Store (nécessite mas)       | mas upgrade
Homebrew            | Supprimer anciennes versions et fichiers  | brew cleanup
```

Les lignes commençant par `#` sont désactivées. Toute commande est autorisée – Updater ne se limite pas à Homebrew.

## Confidentialité & sécurité

- **Aucune collecte de données.** Updater n’a ni télémétrie, ni statistiques, ni compte, ni serveur propre. Le seul trafic réseau est celui de Homebrew lui-même.
- **Uniquement en local.** La fenêtre n’est accessible que sur votre propre Mac (`127.0.0.1`), pas depuis votre réseau.
- **Protégé.** Chaque requête exige une clé aléatoire stockée uniquement dans votre dossier personnel (droits `600`) ; d’autres sites web ne peuvent donc pas déclencher de commandes.
- **Les mots de passe ne sont jamais enregistrés.** Ils passent directement de la fenêtre macOS à `sudo`.
- **Vos données restent chez vous.** Votre liste, vos réglages et le journal se trouvent dans `~/Updater` et `~/Library/Logs` – nulle part ailleurs.

## Questions fréquentes

**Mes réglages sont-ils conservés lorsqu’une application est transférée vers Homebrew ?**
Oui. Les applications stockent leurs données dans `~/Library`, pas dans l’application elle-même. Homebrew reprend simplement l’application (`--adopt`) ou la remplace par la dernière version (`--force`). Exception : `brew uninstall --zap` supprime aussi les données – Updater ne l’utilise jamais.

**Pourquoi certaines applications ne sont-elles pas recommandées ?**
Les applications qui se mettent à jour seules de façon fiable (navigateurs, messageries) n’ont pas besoin de Homebrew. Les applications issues de paquets d’installation (p. ex. suites bureautiques, clients VPN) modifient des composants système ; les réinstaller comporte plus de risques que d’avantages. Vous pouvez quand même les sélectionner.

**Et les applications de l’App Store ?**
L’App Store s’en charge (Réglages → Mises à jour automatiques). Pour les inclure dans la liste : `brew install mas` et activer l’entrée `mas upgrade`.

**Que se passe-t-il si le Mac est en veille à l’heure prévue ?**
`launchd` lance la tâche au réveil. Si le Mac était éteint, l’exécution de la semaine est sautée.

**Quel navigateur est utilisé pour la fenêtre ?**
Si Chrome ou Brave est installé, la fenêtre s’y ouvre comme une application séparée sans barre d’adresse ; sinon dans votre navigateur par défaut.

## Contribuer

Idées, rapports de bugs, traductions et pull requests sont les bienvenus !

Les sources se trouvent dans [`src/`](src/). `install.sh` en est généré :

```bash
bash build.sh
```

Merci de ne pas modifier `install.sh` directement – modifiez les fichiers dans `src/` puis reconstruisez.

## Licence

[MIT](LICENSE) – libre d’utilisation, y compris commerciale.

Ce projet n’est affilié ni à Homebrew ni à Apple.
