# Orvian

Application iOS native pour parcourir, organiser et consulter vos fichiers, en Swift + SwiftUI.
Pensé pour une expérience « Apple Photos » : grilles de miniatures fluides,
visionneuse photos avec zoom, lecteur vidéo AVPlayer quasi instantané.


## Démarrage

### 1. Token API

L'app se configure avec un **token API** :

1. Connectez-vous au portail de gestion de votre service de fichiers.
2. Ouvrez Profil → Développeur → **Tokens API**.
3. Créez un token autorisant l’accès à vos fichiers ; les opérations d’import et de modification nécessitent les droits correspondants.
4. Au premier lancement d'Orvian, collez ce token — il est stocké dans le Keychain
   (repli automatique sur UserDefaults si le Keychain est indisponible, ex. LiveContainer)

Les comptes et drives accessibles sont découverts automatiquement
(`GET /1/account` puis `GET /2/drive?account_id=…`).

### 2. Build & installation via LiveContainer

Le dépôt ne contient **pas** de `.xcodeproj` : il est généré par [XcodeGen](https://github.com/yonaskolb/XcodeGen)
à partir de [project.yml](<project.yml>), aussi bien en local que dans la CI.
CocoaPods installe ensuite **MobileVLCKit 3.7.4**, version stable officielle de
VideoLAN, épinglée dans le [Podfile](<Podfile>). Ouvrir le workspace, pas le projet seul.
Voir les [notes de dépendance et de licence](<docs/vlckit-dependency.md>) avant toute redistribution.

**Via GitHub Actions (recommandé)** :

1. Poussez ce dépôt sur GitHub
2. Chaque push sur `main` produit un artefact **IPA non signé** (onglet Actions du repo)
3. Chaque push sur `main` crée aussi automatiquement la prochaine version, sa **Release** et met à jour la source LiveContainer. Numérotation : patch +1 à chaque push (`0.9.3` → `0.9.4`), minor +1 tous les 10 pushes (`0.9.9` → `0.10.0`). Série actuelle : `0.9.x`.
4. Téléchargez l'IPA sur l'iPhone → partagez-le vers **LiveContainer** → importez

**En local (macOS)** :

```bash
brew install xcodegen cocoapods
xcodegen generate
pod install
open Orvian.xcworkspace # puis Cmd+R avec son certificat de développement
```

### 3. Installation directe via la source LiveContainer

LiveContainer sait lire les sources de type AltStore (`repo.json`) : à chaque
push sur `main`, la CI publie la prochaine version et met automatiquement le JSON à jour.

1. Dans LiveContainer : onglet **Sources → Add Source**
2. Collez : `https://raw.githubusercontent.com/Leboxis/Orvian-IOS/refs/heads/main/repo.json`
3. Appuyez sur **Install** sur l'app Orvian — pas de téléchargement IPA manuel

Lien direct (si votre version de LiveContainer le supporte) :
`livecontainer://source?url=https%3A%2F%2Fraw.githubusercontent.com%2FLeboxis%2FOrvian-IOS%2Frefs%2Fheads%2Fmain%2Frepo.json`

### 4. CI

`.github/workflows/build.yml` (runner `macos-26`) :

```
checkout → xcodegen → pod install → xcodebuild -workspace (unsigned, generic/platform=iOS)
        → packaging Payload/Orvian.app en IPA → artefact → Release si tag
```

Ce workflow sert aussi de **vérification de compilation** : le code est développé
hors Mac, la CI valide chaque push.

`.github/workflows/checks.yml` exécute les vérifications statiques et les tests
hébergés iPhone / iPad, mais uniquement sur les **pull requests** : `main` ne
paye plus que la production de l'IPA.

## Architecture

### Interface iPad

Sur iPad, les cinq onglets utilisent la barre native du système et des piles
de navigation indépendantes. Les galeries adaptent leur densité à la largeur
du panneau. Tag et Réglages disposent de colonnes internes ; le Profil affiche
jusqu'à six uploads récents depuis les données déjà chargées.

Les couleurs, les matières et les cartes restent celles de l'application.
Sur iPhone, les cinq onglets utilisent la barre native iOS 26 : verre système,
réduction au défilement et accessoire de transfert intégré. Un réglage
« Navigation iPhone » permet de la remplacer par une barre flottante en verre,
avec bulle de sélection glissable et retour haptique. Sur iPad, le réglage
« Barre de navigation » propose la barre native ancrée en bas (par défaut,
comme sur iPhone) ou cette même barre flottante en verre.

```
View (SwiftUI) → ViewModel (@MainActor @Observable) → Repository
                                                        → APIClient (actor, URLSession)
                                                        → API de fichiers v2/v3
```

```
Orvian/
├── App/            OrvianApp, RootView, MainTabView (onglets natifs iPhone/iPad, barre basse optionnelle sur iPad)
├── Core/
│   ├── API/        APIClient (actor), Endpoints, Repository, APIError
│   ├── Auth/       TokenStore (Keychain + repli), SessionStore (session @Observable)
│   ├── Cache/      ThumbnailProvider (mémoire→disque→réseau), DiskImageCache (LRU)
│   ├── Media/      MediaURLCache (URLs temporaires), HiresImageStore (ImageIO)
│   └── Utils/      ByteFormatter, FileKind (icône + teinte par type)
├── Models/         Drive, DriveFile (FileV3/DirectoryV3), CursorPage
├── Features/       Onboarding, Home, Files, Favorites, Media, More, Viewer, Shared
└── UI/             DesignSystem (géométrie, typographie), Palette (surfaces, statuts), FloatingTabBar
```

Points clés :

- **Aucun appel réseau ni décodage d'image sur le MainActor** ; les vues-modèles sont
  `@MainActor`, tout le reste vit dans des actors (`APIClient`, `ThumbnailProvider`,
  `MediaURLCache`, `HiresImageStore`).
- **Pagination curseur** de l'API v3 (`cursor` / `has_more`) gérée par `FileGridViewModel`.
- Les couleurs par type de fichier sont **discrètes** : icône teintée, fond à 10 %
  d'opacité, bordure légère — la miniature domine toujours.

## Sécurité

- `.env.local` (token, IDs) est **exclu du dépôt** via `.gitignore` — aucun secret n'est commité.
- Le token est envoyé uniquement aux hôtes HTTPS autorisés de l’API et des
  sessions d’upload de votre service de fichiers. Toute autre destination,
  y compris après redirection, est refusée.
- La spécification OpenAPI officielle (licence MIT) est conservée dans le dépôt comme référence.

## Compatibilité

- iOS 26.0+, iPhone & iPad
- Conçu pour **LiveContainer** : aucun entitlement exotique, pas de BGTaskScheduler,
  Keychain avec repli UserDefaults, IPA non signé produit par la CI.


## Sous-titres automatiques

Dans le menu **CC**, choisissez d’abord la **langue parlée**, puis la transcription
originale ou **Français (traduction automatique)**. Langues proposées : anglais,
français, espagnol, allemand, italien et portugais ; leur disponibilité est
vérifiée sur l’appareil. Les modèles nécessaires peuvent demander un téléchargement.
Pour une vidéo déjà en français, le mode français affiche la transcription sans
passer par une traduction.

Les fragments définitifs sont regroupés jusqu’à une fin de phrase, avec une
limite de longueur/durée et un délai de 1,2 seconde sans nouveau fragment.
Une traduction en cours va jusqu’au bout ; quatre phrases peuvent attendre.
En surcharge, les plus anciennes phrases encore en attente sont écartées afin
de limiter le retard. Le mode français ne remplace plus une traduction par du
texte original. La traduction reste locale, sans service externe ajouté.

Les sous-titres restent limités à la lecture locale à 1× et aux sources audio
compatibles. Ils arrivent après la parole ; le regroupement privilégie le
contexte au prix d’un délai supplémentaire. La qualité linguistique et la
synchronisation sont à vérifier sur iPhone avec des vidéos représentatives.


### Préférences des sous-titres

**Réglages → Sous-titres** permet de choisir le mode préféré, la langue parlée,
la taille du texte (14–28 pt), l’opacité du fond (60–95 %) et la durée maximale
d’affichage (3–10 s). Ces choix sont conservés après fermeture de l’application.
Le menu CC mémorise également le mode et la langue choisis pour les vidéos
suivantes. La langue parlée doit correspondre à l’audio de la vidéo.

En mode français, le lecteur affiche uniquement la traduction française (ou la
transcription si l’audio est déjà en français). Pendant la préparation ou en cas
d’échec, il affiche un message au lieu de repasser sur le texte original.
