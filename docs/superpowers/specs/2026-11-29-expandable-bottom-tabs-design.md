# Design Spec — Barre d’onglets extensible Liquid Glass (`ExpandableTabBar`)

**Date :** 2026-11-29  
**Statut :** En attente de validation  
**Référence visuelle et comportementale :** [rit3zh/expandable-bottom-tabs](https://github.com/rit3zh/expandable-bottom-tabs)

---

## 1. Intention et contexte

Intégrer dans Orvian (application 100 % native SwiftUI, cible iOS 26.0) l’équivalent exact de la barre de navigation inférieure `expandable-bottom-tabs` : une barre flottante Liquid Glass à trois segments (pilule d’onglets repliable à gauche + deux bulles circulaires extensibles à droite donnant accès à la carte *Workspace*, à la carte *Profil* et au menu *gooey* de statut), tout en conservant strictement l’ordre des 5 onglets protégés par `AGENTS.md` :

> **Réglages — Tags — Accueil — Favoris — Profil**

Ce changement s’appuie sur l’**Approche 1** choisie par l’utilisateur : `ExpandableTabBar` remplace la mise en scène visuelle de la barre flottante actuelle (`FloatingTabBar`) dans les coques flottantes existantes (`floatingPhoneNavigation` et `tabletBottomBarNavigation` de `MainTabView.swift`), en préservant la possibilité de basculer entre la barre système native (`PhoneTabView` / `IPadTabView`) et la barre flottante en verre via `Réglages → Apparence et navigation`.

---

## 2. Objectifs, hors-périmètre et anti-objectifs

### Objectifs
- Reproduire fidèlement en pur SwiftUI iOS 26 l’apparence, la géométrie, la physique à ressorts, les transitions `MorphBlur` / `blurPulse`, le repli de la pilule d’onglets sur l’icône de l’onglet actif, les cartes extensibles *Workspace* et *Profil*, et le menu flottant *gooey* de statut (*Online*, *Idle*, *Do Not Disturb*, *Invisible*).
- Conserver les 5 onglets d’Orvian dans l’ordre exact `Réglages — Tags — Accueil — Favoris — Profil` (`AppTab.presentationOrder`) ainsi que le comportement de réinitialisation au second appui (`onReselect`) et de glissement d’un onglet à l’autre.
- Respecter les contrats d’accessibilité (`Motion.animation` pour « Réduire les animations », `accessibilityReduceTransparency`, `dynamicTypeSize.isAccessibilitySize` avec repli vers un `Menu`, labels VoiceOver).
- Conserver intactes les coques natives (`PhoneTabView`, `IPadTabView`), le chrome de transfert (`TransferOverlayChrome`), et la mesure stable de `phoneBottomChromeHeight` dans `MainTabView`.

### Hors-périmètre (Non-goals)
- Aucune dépendance React Native, Expo, Reanimated ou Skia.
- Aucun nouvel endpoint réseau ni récupération d’avatar/statut serveur Infomaniak : les cartes *Workspace* et *Profil* utilisent l’état et les libellés d’origine en anglais de la démo de référence (avec option future d’y brancher des données kDrive si demandé ultérieurement).
- Aucune modification de l’ordre des onglets ou de la barre système `PhoneTabView` / `IPadTabView`.

### Anti-objectifs (Anti-goals)
- Ne jamais modifier la hauteur mesurée par `phoneBottomChromeHeight` lors de l’ouverture d’une carte ou du menu *gooey* (la grille et les boutons bas ne doivent pas sauter).
- Ne jamais tronquer ou rendre illisibles les 5 onglets sur iPhone standard (`375–430 pt`).
- Ne jamais contourner ou casser `Tests/test_protected_navigation.py`.

---

## 3. Contraintes du projet

1. **Navigation protégée (`AGENTS.md` & `Tests/test_protected_navigation.py`) :**
   - Ordre exact sur iPhone et iPad : `[.settings, .tag, .home, .favorites, .profile]`, avec `case .profile: return "Profil"`.
   - `Tests/test_protected_navigation.py` doit passer tel quel sans affaiblissement.
2. **Coques iPhone & iPad (`Tests/test_phone_bottom_chrome.py` & `Tests/test_ipad_navigation.py`) :**
   - `PhoneTabView` et `IPadTabView` restent inchangés dans `MainTabView`.
   - Les réglages `@AppStorage("iPhoneFloatingTabBar")` et `@AppStorage("iPadTabBarAtBottom")` dans `SettingsView` et `MainTabView` restent en place.
   - Sur iPad (`tabletBottomBarNavigation`), la barre reste bornée à `DS.maxTabBarWidth` (`560 pt`) et centrée.
   - `FloatingTabBar.swift` conserve les contrats structurants vérifiés par la suite Python (`AppTab.presentationOrder`, `ForEach(AppTab.presentationOrder)`, `dynamicTypeSize.isAccessibilitySize`, `GlassEffectContainer`, `.glassEffect(.regular.interactive(), in: Capsule())`, `.glassEffectID("activeTab", in: selectionGlass)`, `DragGesture(minimumDistance: 0)`, `.spring(response: 0.35, dampingFraction: 0.75)`, `.sensoryFeedback(.selection, trigger: selection)`).
3. **Accessibilité & système :**
   - Cible iOS 26.0 (`project.yml`), Swift 5.0.
   - Toute animation passe par `Motion.animation(...)` pour respecter « Réduire les animations ».
   - `accessibilityReduceTransparency` remplace les surfaces `.glassEffect` par un fond opaque lisible (`systemBackground` / `secondarySystemBackground`) avec bordure fine.

---

## 4. Approches envisagées et choix retenu

| Approche | Description | Avantages | Compromis | Décision |
| :--- | :--- | :--- | :--- | :--- |
| **Approche 1 (Retenue)** | Intégrer `ExpandableTabBar` en remplaçant le rendu de `FloatingTabBar` dans la coque flottante existante (`iPhoneFloatingTabBar` / `iPadTabBarAtBottom`), avec `iPhoneFloatingTabBar = true` par défaut sur iPhone tout en gardant le basculement vers la barre native iOS 26 dans Réglages. | Active la nouvelle barre dès le lancement sur iPhone, préserve la possibilité de revenir à `PhoneTabView` (`TransferBottomAccessory`, minimisation au scroll), préserve `MainTabShellState` et `phoneBottomChromeHeight`, et conserve les contrats tests existants. | L’option iPad (`iPadTabBarAtBottom`) reste `false` par défaut ; l’utilisateur peut désactiver « Barre flottante en verre » dans Réglages pour retrouver `PhoneTabView`. | **Retenue** |
| **Approche 2** | Remplacer directement `PhoneTabView` par `ExpandableTabBar` comme unique barre iPhone. | Zéro réglage à activer. | Supprime la barre native iOS 26 et ses avantages système, et casse les tests existants de `PhoneTabView`. | Écartée |

---

## 5. Spécification fonctionnelle et visuelle (équivalent SwiftUI exact)

### 5.1 Anatomie de la barre (3 segments dans un `GlassEffectContainer`)
La barre a une hauteur fixe de `62 pt`, un espacement inter-segments `gap = 10 pt`, un `GlassEffectContainer(spacing: 6)` et une marge horizontale de `16 pt` (centrée avec `maxWidth: DS.maxTabBarWidth` sur iPad) :

1. **Segment gauche — `NavigationSegment` (pilule d’onglets / bouton de repli) :**
   - **État replié (`mode == .collapsed`) :** occupe `tabStripWidth = rowWidth - gap - accessoryWidth`. Contient les 5 onglets dans l’ordre `Réglages — Tags — Accueil — Favoris — Profil` avec leurs icônes Tabler respectives (`settings`, `tags`, `home`, `bookmarks`, `user-circle`), la bulle de sélection interactive (`.glassEffect(.regular.interactive(), in: Capsule())` + `.glassEffectID("activeTab", in: selectionGlass)`), le glissement horizontal continu (`DragGesture`) et la réinitialisation au second appui (`onReselect`).
   - **État étendu (`mode == .workspace` ou `.profile`) :** se contracte à une pilule circulaire de `62 × 62 pt` affichant uniquement l’icône Tabler de l’onglet actif (`22 pt`). Un appui dessus déclenche `collapse`.
   - **Transition interne :** les 5 onglets et l’icône active effectuent un fondu croisé avec `MorphBlur` (rayon de flou max `18 pt` et mise à l’échelle `0.55 → 1.0` pour la bande d’onglets, `0.50 → 1.0` pour l’icône active).

2. **Segment droit groupé (replié) & cartes extensibles :**
   - **État replié (`mode == .collapsed`) :** une capsule `AccessoryGlass` (`accessoryWidth`) englobe les deux avatars circulaires côte à côte (logo *Workspace* à gauche, avatar *Profil* avec pastille de présence à droite). Un appui sur l’un ou l’autre ouvre le mode correspondant (`workspace` ou `profile`).
   - **État étendu (`mode == .workspace`) :**
     - `WorkspaceSegment` s’élargit à `pillWidth = rowWidth - 62 * 2 - 10 * 2` à la position `62 + 10`, affichant le logo circulaire local à gauche, le titre `"Expo"` avec badge vérifié (`checkmark.seal.fill`) et le sous-titre `"1.2k Members"` (libellés exacts de la démo). Un nouvel appui sur la carte déjà étendue est sans effet (`no-op`), comme dans la référence.
     - `ProfileSegment` glisse à droite sous forme de pilule circulaire (`62 × 62 pt`) affichant l’avatar local et la pastille de présence. Taper dessus bascule le focus vers `.profile`.
   - **État étendu (`mode == .profile`) :**
     - `WorkspaceSegment` se contracte en pilule circulaire (`62 × 62 pt`) à la position `62 + 10` (taper dessus bascule le focus vers `.workspace`).
     - `ProfileSegment` s’élargit à `pillWidth` à droite, affichant l’avatar local à gauche, le nom `"rit3zh"` et la légende de présence animée (*Online*, *Idle*, *Do Not Disturb*, *Invisible*) au centre, et un bouton circulaire de statut (`40 × 40 pt`) à droite qui ouvre/ferme le menu *gooey*. Un appui sur le corps de la carte déjà étendue (hors bouton `40 × 40`) est sans effet (`no-op`), comme dans la référence.

### 5.2 Icônes Tabler et adaptation des 5 onglets sur largeur iPhone
La référence affiche 3 onglets avec SF Symbols, alors qu’Orvian en impose 5 avec les icônes Tabler demandées :
- **Mapping exact des icônes Tabler (grille `24×24`, `stroke-width: 2`, en assets SVG vectoriels template dans `Orvian/Assets.xcassets`) :**
  - `Réglages` → `settings` (`outline` inactif / `filled` actif)
  - `Tags` → `tags` (`outline` inactif / `filled` actif)
  - `Accueil` → `home` (`outline` inactif / `filled` actif)
  - `Favoris` → `bookmarks` (`outline` inactif / `filled` actif)
  - `Profil` → `user-circle` (`outline`, seule variante existante dans Tabler)
- Note : `AppTab.symbol` / `AppTab.symbolFilled` (SF Symbols) restent conservés pour les coques natives (`PhoneTabView`, `IPadTabView`) et le `Menu` d’accessibilité `Dynamic Type`.
- **Proportions :** avec des avatars de `42 pt` (ou `44 pt`) et un rembourrage d’accessoire de `6 pt`, `accessoryWidth ≈ 100–104 pt`, ce qui laisse environ `244–248 pt` pour la pilule d’onglets sur un iPhone de `390 pt` (~`47–48 pt` par onglet).
- **Rendu des onglets :** chaque onglet affiche son icône Tabler (`18–20 pt`, teintée via `.foregroundStyle`) au-dessus de son titre français (`10 pt`, `lineLimit(1)`, `minimumScaleFactor(0.75)`) afin de préserver la fidélité visuelle *icône + libellé* de la référence sans troncature sur iPhone standard.
- **Très petits écrans ou `dynamicTypeSize.isAccessibilitySize` :**
  - Si `dynamicTypeSize.isAccessibilitySize` est actif, repli vers le `Menu` accessible existant (obligatoire selon `test_ipad_navigation.py`).
  - Sur largeur très étroite (`rowWidth < 330 pt`), masquage propre des libellés pour éviter toute collision.

### 5.3 Animations, physique et `MorphBlur`
- **Machine d’état (`ExpandableTabBarState`) :**
  - `mode`: `.collapsed`, `.workspace`, `.profile`
  - `presence`: `.online`, `.idle`, `.busy`, `.invisible` (état local `@State` éphémère initialisé à `.invisible`, fidèle à `BAR_INITIAL_STATE` dans la référence)
  - `isMenuOpen`: `Bool`
- **Ressorts :**
  - Ouverture/fermeture/changement de focus de la barre : ressort équivalent à `BAR_SPRING` (`damping: 20, mass: 0.9, stiffness: 260` → SwiftUI `.interpolatingSpring(mass: 0.9, stiffness: 260, damping: 20)`).
  - Ouverture du menu statut : `.interpolatingSpring(mass: 0.6, stiffness: 140, damping: 15)`.
  - Fermeture du menu statut : `.interpolatingSpring(mass: 0.6, stiffness: 150, damping: 22)`.
  - Surbrillance du menu : `.interpolatingSpring(mass: 0.7, stiffness: 380, damping: 26)`.
- **Effet `MorphBlur` & `blurPulse` :**
  - Un `Animatable` (ou `ViewModifier` animable sur `progress: CGFloat`) pilote en temps réel l’opacité, le `scaleEffect` et le `.blur(radius:)` des contenus pendant la transition, ainsi que le léger `blurPulse` (`sin(π * progress)`) sur les deux avatars durant le morphing des segments.

### 5.4 Menu de statut *gooey* (`StatusMenu` + `StatusGoo`)
- **Rendu metaball natif sans Skia :** un `Canvas` SwiftUI dessine dans une couche filtrée par :
  1. `context.addFilter(.alphaThreshold(min: 0.5, color: surfaceColor))` (équivalent exact de la matrice alpha Skia `[..., 24, -12]`)
  2. `context.addFilter(.blur(radius: 12))`
  les trois formes arrondies animées par le progrès `menuProgress` :
  - le bouton déclencheur qui gonfle légèrement (`resolveGooSwell`),
  - le col de liaison qui s’étire puis se détache (`resolveGooNeck`),
  - le panneau qui s’élève et s’élargit (`resolveGooRect`),
  le tout avec une ombre portée douce (`radius: 18, y: 8`).
- **Contenu & interaction :**
  - Largeur `228 pt`, 4 lignes de `44 pt` (`Online`, `Idle`, `Do Not Disturb`, `Invisible`) avec pastille animée (`PresenceGlyph` morphing entre plein, croissant, barre et anneau) et coche de sélection.
  - Prend en charge à la fois le **tap direct** sur une ligne et le **glissement continu du doigt** à travers les lignes avec surbrillance magnétique (`DragGesture`), puis validation au relâchement.

### 5.5 Intégration avec `MainTabView`, `phoneBottomChromeHeight` et `SettingsView`
- **Hauteur de layout stable :** le `Canvas` du menu *gooey* (`StatusMenu`) et la couche de fermeture au toucher extérieur (*backdrop*) sont placés en `.overlay` hors du flux de mesure de `FloatingTabBar`, afin que `onGeometryChange` sur `bottomNavigationChrome` continue de mesurer exactement la hauteur de la barre (`62 pt`) + `TransferOverlayChrome`.
- **Fermeture au toucher extérieur :** lorsque `mode != .collapsed`, un fond transparent intercepte le toucher au-dessus/autour de la barre :
  - si `isMenuOpen == true`, le premier appui ferme uniquement le menu ;
  - sinon, il replie la barre (`.collapsed`).
- **Point d’entrée `FloatingTabBar.swift` :**
  - `FloatingTabBar` reste le composant public appelé par `MainTabView`, conservant `AppTab`, `selection`, `onSelect`, `onReselect`, et les motifs inspectés par `test_protected_navigation.py`, `test_phone_bottom_chrome.py` et `test_ipad_navigation.py`.
  - L’implémentation interne est découpée proprement sous `Orvian/UI/ExpandableTabBar/` (modèle d’état, géométrie, `MorphBlur`, `StatusGoo`, `PresenceGlyph`, sous-segments).
- **Activation par défaut :** `iPhoneFloatingTabBar` passe à `true` par défaut sur iPhone dans `MainTabView` et `SettingsView` (`@AppStorage("iPhoneFloatingTabBar") = true`), tout en conservant `Toggle("Barre flottante en verre", isOn: $iPhoneFloatingTabBar)` (dont la description indique que la désactiver remet la barre native iOS 26) ; la signature publique de `FloatingTabBar(selection:onSelect:onReselect:)` reste inchangée. `iPadTabBarAtBottom` reste `false` par défaut sur iPad.

### 5.6 Ce qui est laissé au constructeur (Left to the builder)
- Découpage exact des fichiers Swift sous `Orvian/UI/ExpandableTabBar/` et `Orvian/UI/FloatingTabBar.swift`.
- Méthode exacte de pilotage `Animatable` / `AnimatablePair` entre SwiftUI springs et `Canvas` pour que `StatusGoo` et `MorphBlur` suivent image par image les ressorts sans saccade.
- Choix des visuels locaux pour le logo *Workspace* (ex. icône stylisée ou `AppMark` / symbole) et l’avatar *Profil* (monogramme / SF Symbol soigné) afin de ne dépendre d’aucune URL externe.
- Ajustements fins de typographie/padding entre `42–46 pt` d’avatar pour que les 5 libellés français restent nets sur iPhone 375–430 pt.
- Écriture et mise à jour des tests unitaires Swift (`Tests/iOS/`) et des contrats Python (`Tests/`).
