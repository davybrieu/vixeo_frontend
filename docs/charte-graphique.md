# Charte graphique de Vixeo

Ce document décrit l'apparence de l'appli : couleurs, textes, espacements, composants et focus à
la télécommande. Il fait foi pour tout nouvel écran. Le design de référence est le canevas du projet
(planche « Charte ») : https://claude.ai/artifact/ESe8nVYEhsSdPbzeV8UdNc.

Les valeurs sont dans le code, et il faut s'en servir plutôt que d'écrire des nombres :

| Où | Quoi |
| --- | --- |
| `lib/core/theme.dart` | couleurs (`VxColors`), polices et styles de texte (`VxFonts`, `VxText`) |
| `lib/core/design.dart` | espacements (`VxSpace`), rayons (`VxRadius`), tailles (`layout.size`, `layout.space`, tailles de texte) |
| `lib/core/device/layout.dart` | téléphone, tablette ou grand écran ; marges de page (`gutter`) ; conversion TV (`tv`) |
| `lib/core/widgets/` | composants : boutons, puces, champs, cartes, en-tête de page, états vides, focus |

## 1. Principes

- **Jade très sombre, un seul vert.** Palette « Jade » (choix du développeur, 01/12/2026,
  d'après Bingers) : le fond est un jade presque noir, teinté de la couleur d'accent. Le jade Vixeo
  ne sert qu'à l'action principale, au focus, à la progression et à l'onglet actif. Il n'est
  jamais décoratif.
- **La même chose partout.** Un même élément (titre de page, champ de recherche, puce, carte) a la
  même taille et le même espacement sur toutes les pages. On passe donc par les composants communs
  (§ 7) plutôt que de refaire un bloc à la main. Les corrections déjà demandées par le développeur
  sont au § 13 : à relire avant tout changement de design.
- **Lisible à 3 mètres.** Sur TV, aucun texte n'est sous 18 px (sur un écran de 1920 × 1080), et un
  seul élément a le focus, bien visible.
- **Une base de code.** Une seule page sert le téléphone, la tablette et la TV. Seules les tailles
  changent, selon la règle du § 4.

## 2. Couleurs (`VxColors`)

| Nom | Code | Valeur | Usage |
| --- | --- | --- | --- |
| Fond | `background` | `#0C1B16` | fond de toutes les pages |
| Surface | `surface` | `#112620` | cartes, panneaux, fenêtres, listes |
| Champ | `field` | `#152C24` | champs de saisie |
| Surface haute | `surfaceHigh` | `#1C3A30` | puces, badges, boutons sombres, bordure des cartes |
| Ligne | `line` | `#25473B` | bordures fines, séparateurs |
| Ligne forte | `lineStrong` | `#2F5A4B` | contour des puces et des boutons « contour » |
| Jade Vixeo | `accent` | `#2AE0A4` | action principale, focus, progression, onglet actif, puce choisie (le jade du milieu du dégradé du logo, choix du développeur, 01/12/2026 ; avant : `#3CF54A`) |
| Dégradé jade | `accentGradient` | `#4AF5C0` → `#2AE0A4` → `#14BD87` | fond du bouton principal (de haut en bas) et des barres de progression (`accentGradientHorizontal`, de gauche à droite), comme le logo |
| Jade survol | `accentHover` | `#4AF5C0` | liens survolés |
| Texte sur jade | `onAccent` | `#041A13` | texte des boutons jade (10,6:1) |
| Texte | `text` | `#EEF8F4` | titres, texte principal |
| Texte doux | `textSoft` | `#C5D7D0` | résumés, informations (année, durée) |
| Texte secondaire | `textSecondary` | `#A2BCB2` | sous-titres, libellés, genres |
| Texte discret | `textMuted` | `#7F9A90` | aides, mentions, icônes inactives (5,8:1 sur le fond) |
| Erreur | `error` | `#FF7A7A` | champs en erreur, messages d'erreur |
| Danger | `danger` / `dangerText` | `#B42318` / `#EF4444` | actions destructives : bouton plein (supprimer), texte rouge (se déconnecter) |
| Voile | `scrim` | `#0C1B16` à 55 % | rond sombre des boutons posés sur une image ou une vidéo (retour, partage) |
| Groupe de réglages | `grouped` | `#142A22` | fond arrondi des groupes de réglages (`SettingsGroup`) |

Règles :
- **Exception à l'accent unique : les icônes des réglages** (`SettingsColors`, comme iOS) : une
  tuile de couleur (bleu, vert, rouge, orange, violet, indigo, rose, bleu clair, gris) et une icône
  blanche, dans « Paramètres » et ses pages seulement.
- Les tons des affiches sans image viennent de `VxColors.tone(id)` : toujours la même couleur pour
  un même titre.
- Une puce ou un bouton choisi prend le vert à 14 % d'opacité en fond, avec un texte vert.
- Contraste au moins AA (4,5:1 pour le texte courant). Le texte discret n'est jamais utilisé pour
  une information essentielle.

## 3. Textes (`VxText`)

Deux polices, livrées avec l'appli (`assets/fonts`, licence OFL, rien n'est téléchargé) : **Sora**
pour les titres (`VxText.title`, interligne 1,15) et **Inter** pour le texte (`VxText.body`,
interligne 1,45).

**Les textes sont dessinés à 90 % des tailles ci-dessous** (`VxText.scale`, demande du
développeur, 30/11/2026 : « trop gros d'un ou deux pixels ») : on écrit la taille du tableau
(`VxText.body(15)`), l'appli dessine 13,5. Les styles de Material (`textTheme` : fenêtres, listes)
suivent la même règle ; une hauteur de ligne calculée à la main passe par `VxText.size(…)`.

| Rôle | Téléphone | TV (1920 × 1080) | Graisse | Dans le code |
| --- | --- | --- | --- | --- |
| Titre de la grande image | 32–36 | 88–100 | 800 | `VxText.title(…, weight: w800)` ; sans logo, sur **deux lignes** au plus et réduit (jusqu'à la moitié) plutôt que coupé (`TitleLogo(shrinkToFit:)`) |
| Titre de page (Recherche, Ma liste, Mes avis), titre de l'en-tête | 22 | 44 | 700 | `layout.pageTitleSize` (plus petit depuis le 01/12/2026, demande du développeur ; avant : 28, TV 56) |
| Titre de rangée ou de section | 18 | 30 | 700 | `layout.sectionTitleSize`, `SectionHeader` |
| Corps (résumé, commentaire) | 15–16 | 22–24 | 400 | `layout.bodySize` |
| Légende (date, durée) | 13 | 18 | 400–600 | `layout.captionSize` |
| Bouton | 16 | 24 | 600 | `VxButton` |
| Puce | 14 | 24 | 500–600 | `FilterChipButton` |

Sur TV, jamais moins de 18 px dans le tableau (16 une fois dessiné).

## 4. Tailles sur chaque écran

- **Téléphone et tablette** : les valeurs sont en pixels logiques.
- **Grand écran et TV** : les valeurs sont celles du design 1920 × 1080, converties à la taille réelle
  de l'écran par `layout.tv(px)`, qui vaut `px × largeur / 1920`.
- Quand un élément a une taille TV à lui, on écrit `layout.size(16, tv: 24)` (16 sur téléphone, 24
  sur TV). C'est ce que font `VxButton`, `VxIconAction`, `FilterChipButton` et les tailles de texte
  ci-dessus.
- Un **espacement** de l'échelle s'écrit `layout.space(VxSpace.m)` : la même marche, multipliée par
  1,5 sur TV (16 → 24, 24 → 36).
- Formats d'écran (`Layout.of(context)`) :
  - téléphone, moins de 600 px ;
  - tablette, de 600 à 1199 px ;
  - grand écran, à partir de 1200 px ou sur une TV détectée.

> Ancienne règle, à faire disparaître : certaines pages (informations du compte, fenêtres)
> multiplient encore les tailles du téléphone par `uiScale(context)` (1,6 × l'échelle) ou par
> `layout.scale * 2`. On les passe à `layout.size` et `layout.space` quand on les retouche.

## 5. Espacements (`VxSpace`)

Une seule échelle : **4 · 8 · 12 · 16 · 24 · 32 · 48 · 64** (`xxs`, `xs`, `s`, `m`, `l`, `xl`,
`xxl`, `xxxl`).

Les écarts d'une page ont un nom (`design.dart`, extension `VxSizes`) : on écrit le nom, jamais le
nombre.

| Usage | Téléphone | TV | Dans le code |
| --- | --- | --- | --- |
| Marge de page | 20 (tablette 32) | 96, soit 5 % de marge de sécurité | `layout.gutter` |
| Entre deux rangées ou deux sections | 24 | 36 | `layout.sectionGap` |
| Sous un titre de rangée ou de section | 12 | 22 | `layout.titleGap` (`SectionHeader`) |
| Sous le texte d'introduction d'une page | 16 | 24 | `layout.introGap` (`InfoIntro`) |
| Entre deux lignes d'une liste (avis, appareils, profils) | 12 | 18 | `layout.listGap` |
| Entre deux cartes d'une rangée ou d'une grille (affiches, épisodes, personnes, avatars) | 10 | 28 | `layout.cardGap` |
| Entre deux puces | 8 | 14 | `FilterBar.gapOf` |
| Entre des puces et ce qu'elles filtrent | 16 | 24 | `layout.space(VxSpace.m)` |
| Entre une image et son texte | 12 | 18 | `layout.space(VxSpace.s)` |
| Bas d'une page qui défile | 32 + barre d'onglets | 48 | `pageBottomPadding(context)` |

- **Bas de page** : `pageBottomPadding` ajoute la place de la barre d'onglets du téléphone
  (`MediaQuery.padding.bottom`) : le dernier élément n'est jamais caché dessous. Une `ListView` à
  qui l'on donne un `padding` n'ajoute plus cette place toute seule : il faut passer par
  `pageBottomPadding` (ou `pageContentPadding`).
- **Formulaires** (connexion, inscription, mot de passe oublié, connexion d'une TV) : 8 entre le
  titre et sa phrase, 24 avant les champs et avant le bouton, 16 entre deux champs, 12 entre deux
  boutons.
- À l'intérieur d'un bloc (titre, note et genres d'une grande image, contenu d'une carte), les
  petits écarts entre deux lignes d'un même texte (2 à 10) suivent le texte, pas ce tableau.

- **Marges gauche et droite : une seule fois** (demande du développeur, 01/12/2026). La marge de
  page (`layout.gutter`) est posée **par la page** (`pageContentPadding`, `InfoBody`,
  `ProfileColumn`), jamais en plus par ce qu'elle contient :
  - une ligne de liste (compte, notification, conversation, avis, titre à choisir) n'a **aucune
    marge à gauche ni à droite** : `EdgeInsets.symmetric(vertical: …)`, jamais
    `EdgeInsets.all(…)` ; l'anneau de focus est dessiné autour, il n'a pas besoin de place ;
  - une liste déjà dans `pageContentPadding` ne remet pas `ProfileColumn` (ni un `Padding` de
    `gutter`) autour de ses lignes ;
  - un `ListTile` de Material ajoute 16 de chaque côté : `contentPadding: EdgeInsets.zero` ;
  - repère : le premier avatar ou la première icône d'une liste est **aligné sur la flèche de
    retour** de l'en-tête.
  Seuls les blocs à fond coloré (`VxCard`, carte d'une liste en cours de modification, pastille,
  bulle de message, feuille du bas) ont une marge intérieure.

À ne pas faire : des marges au hasard (14, 18, 22, 28…) dans une page. Si une valeur manque, on
l'ajoute à l'échelle ici et dans `design.dart`. Des tests vérifient les valeurs et les alignements
(`test/design_test.dart`).

## 6. Pages principales

### En-tête de page (`VxPageHeader`)

**Toutes les pages** commencent par le même en-tête (demande du développeur, 30/11/2026, comme les
réglages d'iOS) : sur une ligne, la flèche de retour à gauche (pages ouvertes par-dessus une
autre : `back`), **le titre juste à côté**, et à droite les actions de la page (`VxHeaderAction` :
une icône de 24 (TV 40) dans un bouton de 44 (TV 76), sans texte, verte quand elle est active).
La flèche et les icônes sont dessinées sur les marges de la page ; le titre est à la même hauteur
avec ou sans flèche. Les onglets n'ont pas de flèche. Un test le vérifie (`test/design_test.dart`) :

```
↕ 8 (TV 12)
← Titre de page              ⋮ +   ligne de 44 (TV 76) ; titre 22 (TV 44), Sora 700
↕ 16 (TV 24)
[ Champ de recherche ]             largeur max. 720 (TV 1100), pleine largeur sur téléphone
↕ 12 (TV 18)
( Tout ) ( Films ) ( Séries ) …    FilterBar : défile à l'horizontale, avec la marge de page
↕ 16 (TV 24)
Contenu                            pageContentPadding(context)
```

- Marges à gauche et à droite : `layout.gutter`.
- Le contenu sous l'en-tête (grille, liste) prend `pageContentPadding(context)` : la marge de page
  sur les côtés, rien en haut (16 sur TV, pour le zoom du focus) et, en bas, 32 plus la place de la
  barre d'onglets.

### Navigation

- **Téléphone** : une barre d'onglets flottante en bas (pilule de 50 px de haut, flou), avec
  Accueil, Sorties, Fil d’actualité, Recherche, Messages et Profil (icônes seules). Le contenu passe dessous :
  `MediaQuery.padding.bottom` comprend les 66 px de la barre.
- **Tablette, ordinateur, TV** : un rail à gauche, avec l'avatar puis les icônes (Accueil,
  Sorties, Fil d’actualité, Recherche, Messages, Profil, Paramètres ; sur TV, ni Fil ni Messages).
  L'icône active est verte sur fond vert à 12 %.

- **Rail sur un écran bas** (téléphone tenu à l'horizontale, petite tablette) : les icônes et les
  marges rétrécissent pour que tout reste visible (icône de 40 au minimum) ; si cela ne suffit
  pas, le rail défile, avec une barre de défilement (`_Rail`, `app_shell.dart`).
- **Titre de rangée** (`SectionHeader`) : avec `onSeeAll`, à droite du titre, le nombre de ce
  qu'il ouvre (14, TV 21, texte secondaire, « 99+ » au-delà de 99) puis une flèche simple, sans
  cercle (26, TV 42) : **un seul bouton** de 28 (TV 48) de haut, qui ouvre la liste entière
  (libellé « Voir tout : … » pour les lecteurs d'écran, anneau de focus autour des deux).
- **Changement de page** : un **fondu enchaîné** (« fade through », 300 ms, sans glissement) :
  la page qui part s'efface d'abord, puis la nouvelle apparaît en grandissant légèrement (96 % →
  100 %) ; jamais les deux pages l'une sur l'autre. Même rythme au retour ; onglets compris.
  Réglé une fois pour toutes dans le thème (`VxFadePageTransitionsBuilder`, `VxPageTransition`,
  `core/theme.dart`).

Seules les pages dont le haut est une image (fiche, personne, profil et sa couverture) posent
leurs boutons sur un rond sombre (`VxFloatingBar`, `scrim`), comme le lecteur.

### Pages principales sans recherche

« Paramètres » (onglet du profil) commence par le même `VxPageHeader` (titre seul), puis
`pageContentPadding` : son titre est à la même place que celui de Recherche, Ma liste et Mes avis.

### Pages secondaires

Les pages secondaires (Lecture, compte, appareils, Mon avis…) utilisent `InfoPage`, ou `InfoBody`
sous leur `VxPageHeader` :
- l'en-tête de page, avec la flèche de retour ;
- une colonne de lecture (720 au plus, TV 1200), **à gauche, sous le titre de l'en-tête**, aux marges
  de page (jamais centrée : elle commencerait plus à droite que le titre) ;
- **tout est aligné sur les bords de la colonne** : texte d'introduction (`InfoIntro`), titres
  de section (`InfoSection`), cartes. Pas de retrait de 12 pour les textes ;
- des cartes `VxCard` (marge intérieure 20, TV 30), espacées comme des sections (24, TV 36) ou
  comme des lignes de liste (12, TV 18) quand elles se répètent.

### Réglages (`SettingsGroup`, `SettingsTile`, `SettingsSwitchTile`)

« Paramètres » et ses pages (Lecture, Notifications, Mon compte, Confidentialité, Qui peut
m’écrire, Appareils connectés, Rangées de l'accueil) ressemblent aux réglages d'iOS (demande du développeur, 30/11/2026, d'après Bingers) :

```
TITRE DU GROUPE                     12 (TV 18) capitales, textMuted, à 14 (TV 24) du bord
↕ 8 (TV 12)
╭──────────────────────────────╮    fond `grouped`, rayon 20 (TV 28)
│ [■] Nom              Valeur › │    ligne de 44 (TV 76), marges 14 × 8 ; tuile 26 (TV 44), rayon 7 ;
├──────────────────────────────┤    nom 15 (TV 23), sous-titre 12, valeur 14 ; trait `line`, depuis le nom
│ [■] Nom                  (●) │    interrupteur à 80 % : toute la ligne bascule
╰──────────────────────────────╯
↕ 8 (TV 12)
Phrase qui explique le groupe.      12,5 (TV 18), textMuted, à 14 (TV 24) du bord
↕ 24 (TV 36) avant le groupe suivant
```

Plus serrés depuis le 01/12/2026 (demande du développeur : textes et marges trop grands).

- Sans icône, le nom et le trait commencent à 14 (TV 24) du bord.
- Une ligne qui détruit (« Supprimer mon compte ») a son nom en rouge, sans chevron.
- Une ligne sans action (« Version ») n'a pas de chevron et ne prend pas le focus.

## 7. Composants

| Composant | Taille | Forme | Notes |
| --- | --- | --- | --- |
| Bouton `VxButton` | haut. 52 (TV 76) ; dense 40 (TV 56) | rayon 12 (TV 18) | principal (dégradé jade), secondaire (blanc 14 %), contour, danger ; **le seul bouton** : pas d'`OutlinedButton` ni de `FilledButton` (un bouton à côté d'un autre a la même forme, 07/12/2026) |
| Bouton rond `VxIconAction` | 52 (TV 76) ; dense 40 (TV 56) | cercle | icône seule, libellé pour les lecteurs d'écran ; vert quand actif (Ma liste, Vu, Noter) |
| Retour `VxBackButton` et action d'en-tête `VxHeaderAction` | bouton 44 (TV 76), icône 24 (TV 40) | — (anneau rond au focus) | à gauche et à droite du titre de `VxPageHeader` ; sur une image : rond sombre `scrim` |
| Puce `FilterChipButton` | haut. 36 (TV 60) | pilule | contour `lineStrong` ; choisie : fond vert 14 %, texte vert ; flèche si elle ouvre une liste |
| Onglets `VxTabs` | puces `FilterChipButton`, 8 (TV 14) entre deux | pilules | **les mêmes onglets partout**, ceux des jours de « Sorties » : l'onglet choisi en vert (fond vert 14 %), les autres en contour ; défilent à l'horizontale ; lus « Sorties au cinéma, onglet 1 sur 7 » ; jamais de barre segmentée ni de pilules à soi |
| Action d'une page avec un mot | `VxButton(dense: true)` principal | rayon 10 (TV 14) | « Publier », « Enregistrer », « Continuer » : **toujours un bouton**, jamais un simple texte vert ; à droite de l'en-tête ; estompé quand on ne peut pas encore, cercle pendant l'envoi |
| Barre de filtres `FilterBar` | — | — | puces espacées de 8 (TV 14), défile à l'horizontale |
| Curseur à deux poignées `VxRangeSlider` | haut. 48, poignées de 22, piste de 4 (TV × 1,6) | cercles | piste `lineStrong`, intervalle et poignées verts ; ouvert par `showVxRange` (feuille du bas / fenêtre : titre, intervalle choisi en vert, bornes de la piste, « Réinitialiser » et « Appliquer ») ; télécommande : un seul arrêt du focus, Gauche / Droite déplacent la poignée active (anneau blanc), OK passe à l'autre |
| Champ de recherche `VxSearchField` | texte 16 (TV 24) | pilule (rayon 28) | loupe à gauche, croix pour effacer |
| Champ de saisie `VxField` + `vxFieldDecoration` (`core/widgets/form_field.dart`) : **le seul champ de l'appli**, celui de « Modifier le profil » | nom en petites capitales 13 (TV 20) `textSecondary` **au-dessus**, 8 (TV 12) d'écart ; texte 16 (TV 26) ; un exemple en gris dans le champ vide (`hint`) | rayon 12 (TV 18) | fond `field`, **sans bordure**, contour jade au focus, rouge en erreur, message d'erreur dessous ; « 42/160 » dessous pour un champ limité ; une icône de réseau devant le texte pour les réseaux sociaux. **Jamais de nom dans la bordure** (`labelText`, l'étiquette flottante de Material) |
| Carte `VxCard` | marge intérieure 20 (TV 30) | rayon 20 (TV 28) | fond `surface`, bordure `surfaceHigh` |
| Fenêtre (`Dialog`) | largeur max. 480 | rayon 28 | fond `surface`, boutons en colonne sur téléphone ; **jamais pour saisir ou relire quelque chose** (adresse e-mail, suppression du compte, pays) : une page dédiée (demande du développeur, 30/11/2026) ; seulement choix courts, confirmations d'une phrase, menus et informations |
| Lignes de la fiche `TitleShortcuts` | texte 16 (gras), hauteur min. 60 (TV 88) | aucun | sans fond ni bordure, texte aligné sur le résumé (aucune marge en plus), un trait `line` entre deux lignes, aucun au-dessus de la première ; aperçu (logos 30, nombre `textSecondary`, avatars 28) et flèche `textMuted` à droite |
| Drapeau `CountryFlag` | 28 de large (TV 44), 4:3 | 10 % de la largeur | en haut à droite de « Où regarder » (`WatchCountryButton`) et devant chaque pays de « Pays » (`WatchCountryScreen` : recherche, « Automatique (…) », lignes de 56 (TV 84) séparées par un trait, pays choisi en vert avec une coche) |
| Cinéma `CinemaCard` (« Sorties ») | marge intérieure 14 (TV 22), logo 44 (TV 68) | rayon 20 (TV 28), logo 10 (TV 16) | fond `surface`, bordure `surfaceHigh` ; logo seul, sans fond ni coins arrondis (initiales sans logo), nom 16 (TV 26), adresse en légende, sans distance ; un trait `line` avant chaque film (affiche 56 (TV 92), titre 15 (TV 24), année, note IMDb sinon TMDb (un appui ouvre « Notes »), durée et genres `textSecondary` : `TitleFacts` ; séances en dessous de l'affiche) |
| Séance `ShowtimeChip` | largeur min. 64 (TV 104), heure 15 (TV 24) en gras | rayon 10 (TV 14) | fond `surfaceHigh` ; dessous la version et la salle (« VOST · IMAX ») 11 (TV 17) en `accent` ; un appui ouvre la réservation |
| « Te suit » `FollowsYouBadge` | texte 11 (TV 18), semi-gras | rayon 6 (TV 10) | fond `surfaceHigh`, texte `textSecondary`, marges 6 × 1,5 ; **toujours sur la ligne du @pseudo, juste après lui** (`FollowsYouLine`), jamais sur une ligne à part : en-tête de profil, comptes (`AccountTile`), « Vu par » |
| Réseau social `SocialLinkChip` | rond 36 (TV 56), icône 46 % | cercle | **icône seule** (blanc à 8 %), le @pseudo seulement pour les lecteurs d'écran et l'infobulle ; tous sur **une ligne** qui défile au besoin |
| Étoiles d'un avis `StarRow`, `RatingStars` | — | — | **5 étoiles, par demi-étoiles** (les avis sont sur 5 ; l'API les garde sur 10) ; note écrite « 4/5 », « 3,5 / 5 » (`formatReviewScore`) ; les notes IMDb / TMDb des titres restent sur 10 |
| Badge `VxBadge` | texte 12 (TV 18) | rayon 0,4 × texte | contour pour l'âge (« 12+ »), plein pour « Nouveau » |
| Alerte `showVxSnack` | — | — | confirme chaque action (« Ajouté à votre liste », « Note enregistrée : 4/5 ») |
| État vide `EmptyState` | icône 44, titre 20 | — | une phrase qui dit quoi faire, et un bouton si une action existe ; **centré comme « Page introuvable »**, aussi dans une page qui défile (la place qui reste sous lui à l'écran) ; `fill: false` quand autre chose le suit |
| Note TMDb `TmdbRating` | taille du texte autour | — | étoile verte, note, petit logo TMDb (0,7 × la taille du texte) |
| Note IMDb `RatingLabel` | taille du texte autour | — | étoile verte, note sur 10 (« 8,8 »), logo d'IMDb (`RatingLogo`, `brand/ratings`, 0,95 × la taille du texte) ; sans note IMDb, celle de TMDb (`TmdbRating`, logo à 0,7 × la taille du texte) ; fiche : appui → « Notes » (IMDb et TMDb, votants) |
| Toutes les notes `showAllRatings` | lignes 16, note 20 (TV × 1,6) | feuille du bas / fenêtre | ouverte par un appui sur la note de la fiche (`RatingButton`, petite flèche) : un tableau, en-tête « PLATEFORME · VOTANTS · NOTE » (12, capitales, `textMuted`), puis IMDb et TMDb, puis pour un film ou une série les autres sites : logo, nombre de votants seul (« 2 400 000 »), note sur son échelle (« 79 / 100 »), « – » quand l'un manque |
| Confirmation `showVxConfirm` | fenêtre | rayon 28 | titre, phrase, « Annuler » (contour) et l'action (verte, ou rouge `danger`) ; focus sur l'action, ou sur « Annuler » pour une action qui détruit |
| Barre fixe `VxFloatingBar` | boutons ronds 44 (TV 76) | cercles | en haut d'une page dont le haut est une image (fiche, personne, profil) : retour à gauche, « ⋮ » et autres actions à droite (`VxHeaderAction`), chacun sur un rond sombre (`scrim`) ; ne bouge pas au défilement |
| Liste déroulante `showVxMenu` | largeur 240–320 (TV 420–560), lignes : icône 22 (TV 34) et texte courant | rayon 16 (TV 22) | ouverte sous son bouton (« ⋮ »), alignée sur lui, au-dessus faute de place ; fond `surfaceHigh`, ombre ; une ligne rouge pour ce qui détruit (« Se déconnecter », « Bloquer ») ; focus sur la première ligne, Retour ou un appui à côté la ferme |
| Statistiques d'un profil (`ProfileStatisticsSection`, onglet « Statistiques ») | chiffre 20 (TV 36), libellé en légende | rayon de `VxCard` | une `VxCard` par chiffre (icône verte, valeur, libellé), deux par ligne (TV cinq) ; personnalité : carte en dégradé jade (emoji 44 (TV 72), « VOTRE PERSONNALITÉ » 11 (TV 18) vert, nom 22 (TV 38)) ; barres horizontales en dégradé `accentGradientHorizontal`, colonnes vertes (la plus haute pleine, les autres à 35 %). **Plus de cartes de chiffres en haut de la page** (07/12/2026). |
| Bulle de message | texte 15–16 (TV 22–24) | rayon 18 (TV 28) | la mienne à droite, vert à 16 % ; les autres à gauche, `surfaceHigh` ; 80 % de la largeur au plus (60 % sur grand écran) ; heure et ✓ / ✓✓ (vert : lu) sous la dernière d'une suite |
| Infos d'un message `showMessageInfo` | titre 20, lignes 14 (TV × 1,6) | feuille du bas / fenêtre | appui long sur un de mes messages → « Infos » : la bulle, puis « Envoyé », « Distribué » (✓✓ gris) et « Lu » (✓✓ vert), l'heure à droite (« Aujourd’hui à 14:05 ») ou « Pas encore » ; un groupe : « LU PAR », « DISTRIBUÉ À », « PAS ENCORE DISTRIBUÉ » (12, capitales), un membre par ligne (avatar 36, nom, heure dessous) |

## 8. Cartes de titres, rangées et grilles

- **Affiche** : 2:3, rayon 8,6 % de la largeur (10 px environ). **Seul format des cartes**
  (demande du développeur, 25/11/2026 : plus d'image horizontale ni de réglage « Format des
  affiches » ; l'affiche porte déjà le titre, aucun logo à charger pour une carte).
- **Largeur** d'une carte dans une rangée (`rowCardWidth`) : 116 (tablette 140, TV 220).
- **Grilles** (`posterGridDelegate`) : 10 entre les cartes (TV 28).
- **Pas de nom sur l'image des cartes** : l'image suffit. Le nom n'est écrit que pour un titre sans
  image ; il reste dans le libellé pour les lecteurs d'écran.
- **Sur téléphone**, sous chaque affiche (rangées et grilles) : le titre sur une ligne (13,
  semi-gras), puis sur la ligne suivante l'année à gauche et la note de la source choisie par le
  profil avec son badge à droite (11, texte secondaire ; `CardRating`). Tablette et TV : l'image seule.
- Les titres d'une page arrivent avec leurs informations (accueil, recherche) ou en une seule
  requête (`/catalog/titles` : « À voir »), jamais avec une requête de fiche par carte.
- **Tailles TMDb à demander** :
  - affiche : w342 ;
  - grande image et fiche : w1280 ou `original` ;
  - logo : w500 dans la grande image (jamais sur une carte) ;
  - image d'épisode : w300.

## 9. Focus et télécommande (`VxFocusable`)

- Tout ce qui se presse passe par `VxFocusable`, et seul ce qui se presse prend le focus.
- Le focus se voit par un anneau de 3,5 px (vert, ou blanc sur un élément vert) et un léger zoom :
  1,06 sur une carte, 1,04 sur un bouton.
- Chaque écran donne le focus à un seul élément à l'arrivée (`autofocus`).
- Les rangées et les barres de filtres sont dans un `FocusTraversalGroup`.
- Sur Android TV, `VxFocusable` recentre automatiquement l'élément sélectionné dans ses zones de défilement (rangée horizontale et page verticale), avec une animation courte. Le même comportement s'applique aux paramètres, listes, grilles et rangées sans logique propre à chaque écran.
- Sur TV, la place du zoom est prévue au-dessus des grilles (16 en haut) et autour des rangées.

## 10. Logo

- Le V en dégradé jade (clair en haut à droite, profond en bas), sa branche droite repliée en triangle
  autour d'un bouton lecture, puis « ixeo » en blanc (Poppins SemiBold, en contours) :
  `VxLogo(size: …)` dans l'appli (1,05 × `size` de haut, environ 4,4 × `size` de large). Fichiers,
  couleurs, proportions et icônes : `brand/README.md`.
- Toujours sur un fond sombre (`background` ou `surface`). Le symbole seul sert d'icône : favicon,
  icônes de l'appli (web, Android, iOS, Windows) ; la bannière Android TV montre le logo complet.
- **Fond des icônes, comme Bingers** (demande du développeur, 01/12/2026) : le fond `#0C1B16` sur
  les bords, éclairé au centre par un halo jade (`#15362C`, un peu sous le milieu), derrière le V
  jade.
- Chargement au démarrage (`AppLoading`) : le logo seul, au centre, en fondu (30 % → 100 % → 30 %,
  1,6 s), sans cercle ; immobile si le système demande moins d'animations.

## 11. Icônes et images

- **Icônes** : Material « rounded ». Contour quand l'élément est inactif, plein quand il est actif
  (`bookmark_add_outlined` puis `bookmark_added_rounded`).
- **Images** : `NetImage` (cache, couleur de remplacement `VxColors.tone(id)` pendant le chargement,
  repli si l'image manque).

## 12. Accessibilité

- Chaque bouton à icône seule a un libellé (`semanticLabel`).
- Les blocs d'informations ont un libellé complet, par exemple `TmdbRating` lu « Note TMDb : 7,1
  sur 10 », `RatingLabel` lu « Note IMDb : 8,8 sur 10 » ou le code de connexion d'une TV lu
  caractère par caractère.
- Les zones tactiles font au moins 44 px.
- Les couleurs qui doivent se distinguer diffèrent aussi par leur clarté.

## 13. Corrections du développeur : à ne pas refaire

Chaque fois que le développeur corrige un design, la règle est ajoutée ici (et à l'endroit de la
charte qu'elle concerne) : c'est la liste à relire avant de toucher à un écran.

| Date | Règle |
| --- | --- |
| 16/12/2026 | **Page de connexion, suite** : **le logo centré** en haut (le texte reste à gauche) ; l'accroche sur **une seule ligne** (« Regardez vos films et vos séries ») ; **plus de titre « Connexion »** (juste la phrase d'introduction) ; **plus de phrase « Vixeo ne reçoit de Google ou d'Apple… »** en bas ; **boutons plus petits** (48 de haut, texte 15 ; TV 68 / 22) ; **le fond d'affiches plus sombre**, encore plus autour du logo, pour qu'il ressorte. |
| 16/12/2026 | **Un seul style de champ : celui de « Modifier le profil »** (`VxField` + `vxFieldDecoration`) : le nom en petites capitales **au-dessus** du champ, un fond plein sans bordure, contour jade au focus. **Plus jamais de nom dans la bordure** du champ (étiquette flottante de Material, `labelText`) : adresse e-mail (connexion, changement), code de vérification, numéro et code SMS, message envoyé avec un titre, commentaire d'une note ; le thème donne le même fond sans bordure aux autres champs. |
| 16/12/2026 | **« Lecture » désactivé** tant que le serveur ne donne rien à lire (aucune source) : le bouton reste à sa place, estompé, et ne mène plus au lecteur « Aucune source disponible. » ; sur grand écran, le focus d'arrivée va au premier bouton d'action (« Ajouter à une liste »). Lot 1 de la revue de design (même jour) : **sur grand écran, les actions de la fiche suivent les infos du titre** (titre, note et infos, actions, puis résumé et raccourcis), comme sur téléphone ; ce qui défile sous « Retour » **s'efface en fondu** au lieu d'être écrit par-dessus ; **un nom de titre sans logo n'est jamais coupé** dans la grande image (deux lignes, taille réduite) ; **la colonne des pages secondaires et de « Paramètres » est à gauche**, sous le titre de l'en-tête. |
| 16/12/2026 | **Mise à jour** : une fois le téléchargement fini, le bouton de la barre (et de l'écran bloquant) devient **« Installer »** et l'installation s'ouvre tout de suite (ou au retour dans l'appli) ; jamais « Télécharger » une seconde fois pour un fichier déjà téléchargé. |
| 16/12/2026 | **Connexion par e-mail sans page** : « Continuer avec l’e-mail » **ouvre juste dessous**, sur la page de connexion, le champ « Adresse e-mail » (style de « Modifier le profil ») et « Recevoir le lien » (le bouton principal), en glissant (220 ms) ; puis une boîte « Lien envoyé à … » (icône d'e-mail jade) avec « Renvoyer le lien » et « Modifier l’adresse ». **Plus de page « Connexion par e-mail » ni de code à taper** : le lien de l'e-mail connecte (Android TV seule garde le code, tapé au même endroit). |
| 16/12/2026 | **Plus d'onglets « Profil · Statistiques » sur la page d'un profil** : les statistiques sont **une carte sous l'en-tête** (temps de visionnage en grand, films, séries, épisodes, le premier style avec son « Top 3 % », « Tout voir »), qui ouvre **leur page** (« Mes statistiques ») ; la période (cette semaine, ce mois-ci, cette année, depuis toujours par défaut, une année passée) et le contenu (films, séries, les deux par défaut) se choisissent avec « Filtrer », en haut à droite, comme ailleurs. |
| 16/12/2026 | **Carte « Statistiques » du profil compacte** (« trop grande ») : **une rangée** : l'emoji du premier style dans un rond jade à gauche, puis trois lignes courtes (« 3 mois 21 j 9 h de visionnage », « 96 films · 52 séries · 1 214 épisodes », « Cinéphile · Top 3 % » en jade), une flèche à droite. Plus de grand chiffre, de titre « STATISTIQUES » ni de « Tout voir ». |
| 16/12/2026 | Fil d'actualité : **plus de cœur ni de bouton commentaires** sous un titre vu ou aimé (un appui ouvre la fiche). Les avis y montrent leur texte. « Mes avis » / « Ses avis » : **l'affiche a la hauteur du texte à côté** (format 2:3). |
| 17/12/2026 | « Mes avis » / « Ses avis » : un avis sans texte affiche **« Aucun commentaire »** en gris à la place du texte. |
| 19/12/2026 | Page d'une personne : **la photo en bannière**, le nom (puis le métier et la naissance) **en bas de la bannière**, sur un dégradé vers le fond ; plus de vignette à gauche du nom. Téléphone : photo sur toute la largeur (4:5) ; tablette et TV : portrait à droite sur sa copie floutée. |
| 19/12/2026 | « Mes avis » : un **« + »** en haut à droite, avant « Filtrer » et « Trier », comme « À voir », J'aime et titres vus ; il ouvre les titres à noter. |
| 19/12/2026 | Page d'une personne : **« Personnaliser »** (palette) en haut à droite, comme la fiche d'un titre ; il ouvre « Portraits », la même grille que « Affiches » (« Par défaut » d'abord, anneau vert sur le choisi). |
| 19/12/2026 | **Plus de note d'épisode** : ni étoile en haut à droite des cartes d'épisode, ni badge « Ma note » à côté de « Épisode 3 », ni carte « Noter » à la fin d'un épisode. Ne pas les remettre. |
| 19/12/2026 | **Stories dans l'ordre où les actions ont eu lieu** : la plus ancienne des 20 dernières d'abord, **la dernière est la plus récente** (comme Instagram) ; rouvertes, elles reprennent à la première pas encore vue. Ne pas remettre la plus récente en premier. |
| 19/12/2026 | **Page d'un cinéma** (`/cinemas/:id`) : photo en bannière (sinon dégradé jade et logo), logo, nom, chaîne et distance ; « Itinéraire » (principal) et « Site du cinéma » ; puces des équipements (IMAX, Dolby…), cartes acceptées ; **carte Google Maps dans la page** (chemin depuis le lieu jusqu'au cinéma ; Windows et TV : une carte « Ouvrir ») ; jours en `VxTabs`, films et séances avec « Salle 1 · fin 23:05 » sous la séance ; cinémas à proximité. Ouverte par l'icône ⓘ d'une carte de « Sorties au cinéma » et par le nom d'un cinéma dans « Au cinéma » d'une fiche. |
| 16/12/2026 | **Plus de Threads ni de Bluesky** dans les réseaux sociaux du profil (« Modifier le profil » et en-tête) : Instagram, Facebook, X, TikTok, YouTube, site web. Ne pas les remettre. |
| 16/12/2026 | **Fil d'actualité : toutes les publications au format d'une liste** : en haut le membre (avatar, nom, @pseudo · date), puis **la grande image** (l'image de fond du titre, sinon son affiche, coins arrondis, format de la bannière d'une liste), le nom du titre, une ligne d'infos (« Aimé · Film · 10 déc. 2026 », « Vu par Léa et Max · Série · … »), puis les actions (cœur, commentaires). Plus de petite affiche à gauche avec « Lola aime … » ; un avis du fil a la même grande image, puis ses étoiles et son texte. |
| 16/12/2026 | **« Films / Séries vus par tes amis »** : sous chaque affiche, **la date de sortie et la note restent** sur leur ligne ; les avatars des amis qui l'ont vu sont **sur une ligne à part, en dessous, plus gros** (24). Jamais à la place de la date. |
| 16/12/2026 | **Recherche** : les sections **Films, Séries, Personnes et Comptes sont toujours affichées**, même vides (une ligne « Aucune série ne correspond à « … ». ») ; seul un résultat vide partout donne « Aucun résultat ». |
| 15/12/2026 | **Listes (suite)** : « Mes listes » : le « + » **à gauche** de « Trier ». Page d'une liste : en-tête **« Liste »** (`VxPageHeader`) avec à droite **Modifier, Partager, Supprimer** (une liste d'un autre : Partager et « ⋮ ») ; dessous la bannière, **le nom puis la description**, le résumé, puis « Filtrer » et « Trier » au-dessus des titres. « Créer une liste » : **plus de type de titre ni d'« ajouts de tous »** ; la bannière : « Automatique », « Depuis un film ou une série » (puis une de ses images de fond) ou « Importer une photo » (cadrée en 1,8:1). |
| 15/12/2026 | **Listes comme Bingers** : une carte de liste = sa **bannière** (image d'un titre choisi, sinon les images de fond de ses 3 premiers titres côte à côte, coupées en biais, coins arrondis), son nom dessous, puis « 5 séries • 1 film » en gris ; sur la page de profil, une rangée qui défile (« À voir » d'abord, un « + » en pointillés à la fin) ; « Mes listes » : les grandes cartes l'une sous l'autre. Page d'une liste : boutons ronds retour et « ⋮ » en haut, bannière, **nom en grand**, une liste vide dit « Pas encore de titre dans cette liste. » au milieu, et **« + Ajouter des titres » : grand bouton blanc fixé en bas**. « Créer une liste » : BANNIÈRE (« Automatique », crayon), NOM, DESCRIPTION « (facultatif) », TYPE DE TITRE (Les deux / Séries TV / Films, coche verte), « Autoriser les ajouts de tous » ; la coche en haut à droite enregistre. |
| 15/12/2026 | **« Films / Séries vus par tes amis »** : sous l'affiche, les avatars (ou photos) des amis qui l'ont vu, qui se chevauchent, le plus récent devant, à la place de la date ; sur tablette et TV, en bas de l'affiche. |
| 15/12/2026 | **Page de connexion : texte à gauche, comme Bingers** : logo en haut à gauche ; en bas, alignés à gauche, l'accroche (première ligne blanche, seconde grise), un titre « Connexion » et une introduction **plus petits et sans gras**, puis les boutons ; jamais de texte centré sur cette page. |
| 15/12/2026 | **Pages de connexion : fond animé d'affiches comme bingers.com** (présentation, accueil, connexion par e-mail) : grandes affiches tendance (TMDb, trois de front sur un téléphone) inclinées de 6°, qui montent toutes lentement (une affiche toutes les 20 s, colonnes décalées), sur le haut de la page seulement, assombries puis fondues dans le fond (plus sombres sous un formulaire), d'après une vidéo de la page de Bingers ; immobile si le système demande moins d'animations. |
| 15/12/2026 | **« Assistants IA » comme Bingers** : en haut une grande tuile arrondie (dégradé jade sur la liste, couleur de l'assistant sur sa page) puis une phrase centrée ; les assistants en `SettingsGroup` (tuile de couleur, nom, chevron) ; « Comment ça marche » en étapes numérotées dans un rond gris, l'adresse en chasse fixe dans un champ arrondi avec l'icône copier ; « Ensuite, demandez par exemple » et trois questions entre guillemets ; **aucun bouton fixé en bas** (ni « Connecter un assistant IA », ni « Ouvrir Claude » : l'adresse se copie d'un appui). Logos officiels des assistants déposés à la main dans `assets/images/assistants/` (voir son README), sinon une icône générique sur la couleur de l'assistant. |
| 11/12/2026 | **Accueil : stories et « Listes en tendance »** (avec le réseau social, pas sur TV) : sous le carrousel, une rangée de ronds comme Instagram : d’abord **« Retrouver »** (rond vide, icône d’ajout verte : « Retrouver mes amis »), puis les comptes suivis actifs cette semaine (avatar 64, anneau en dégradé jade tant que leur dernière action n’a pas été vue, gris sinon, nom 11 dessous) ; puis, après les rangées des amis et du cinéma, **« Listes en tendance »** : des cartes de 196 (affiches de la liste, titre sur deux lignes, auteur et nombre de titres, J’aime et commentaires), « Voir tout » vers toutes les listes en tendance. |
| 11/12/2026 | **Premier lancement, « Des comptes pour vous »** : une grille de **3 colonnes** (`SuggestionCard(compact: true)` : avatar 52, textes 13 / 11), pas une carte par ligne. |
| 11/12/2026 | **Page de connexion (téléphone)** : le logo n’est plus collé en haut (40 sous la barre d’état, logo plus petit, `size` 32) et l’accroche est plus petite (24 au lieu de 30). |
| 11/12/2026 | **Présentation de l’appli** avant la connexion (une fois par appareil : 4 pages, points, « Passer » en haut à droite, « Suivant » / « Commencer ») et **premier lancement en 5 étapes** (profil, titres vus, J’aime, amis, comptes suggérés) : une barre par étape, **« Passer » saute seulement l’étape affichée**, retour à l’étape précédente. |
| 11/12/2026 | **« Notes » : un site sans note (IMDb, TMDb…) n’a pas de ligne**, plus de « – ». |
| 11/12/2026 | **Section vide de mon profil** (« Mes listes », « Mes avis », « Mes J’aime », « Mes titres vus ») et page vide de « À voir », J’aime, titres vus, « Mes avis » : **plus de phrase**, un **cadre en pointillés de la taille d’une affiche avec un « + »** (`VxAddSlot`), qui ouvre la page pour en ajouter (`AddTitlesScreen` : recherche, « Filtrer » et « Trier » en haut à droite, une ligne par titre avec affiche, nom, type et date, note, et **le bouton d’ajout à droite** : cœur, vu, « À voir » ou étoile). **Profil d’un membre : une section vide n’est pas affichée du tout.** |
| 11/12/2026 | **Plus de Letterboxd dans les réseaux sociaux** d'un profil (ni champ dans « Modifier le profil », ni icône sur la page). |
| 10/12/2026 | **Plus d'onglet « Activité » sur un profil** : l'activité se voit en **stories, comme Instagram**, en appuyant sur l'avatar (anneau en dégradé jade quand il y a quelque chose à voir) : une action par page, barres en haut, avatar, nom, date et ✕, « A CRÉÉ UNE LISTE » / « A VU » / « AIME » / « A DONNÉ SON AVIS », le titre en grand, l'image, une ligne, un grand bouton blanc (« Ouvrir la liste », « Voir la fiche », « Voir l’avis ») ; en bas, chez un membre, « Écrire à … » et le cœur (`openActivityStory`). |
| 10/12/2026 | **Cartes** : la date et la note **dans la même taille** (11), **plus jamais de « … »** : quand la date et la note ne tiennent pas côte à côte, toute la ligne est réduite (les deux restent de la même taille), le logo du site **jamais plus large que 22** (le logo TMDb, très large, ne déborde plus sur la date). **« Mes avis »** : le texte d'un avis sur **une ligne** puis « … » (la suite : un appui ouvre l'avis). **Réseaux du profil** : plus de défilement, les icônes passent **à la ligne** quand la place manque. |
| 10/12/2026 | **« Publier » / « Enregistrer » / « Continuer » en haut d'une page : **une coche blanche seule**, sans fond ni rond, comme la flèche de retour** (`VxConfirmButton`, un `VxHeaderAction`), plus le bouton vert avec un mot. **Le nombre de caractères s'affiche sous les champs limités** (« 42/160 » : bio, commentaire et avis, commentaire d'une note, description d'une liste, commentaires d'une liste, message envoyé avec un titre). |
| 10/12/2026 | Stories : **✕ sur la ligne de l'avatar, du nom et de la date, tout à droite, une croix blanche seule (ni rond ni fond)** (barres et en-tête près des bords, la page plus en retrait) ; **par-dessus la navigation** (barre d'onglets cachée) ; l'anneau vert seulement s'il reste une action **pas encore vue** (gardé sur l'appareil), et les stories **reprennent à la première pas vue**. |
| 10/12/2026 | Une carte de « Au cinéma près de chez vous » ouvre la fiche **en haut**, sans défiler jusqu'aux séances. |
| 10/12/2026 | **Spoilers floutés** : un commentaire, un avis ou une note avec spoilers est flouté (texte, photo, GIF) avec « Spoiler · Afficher » par-dessus ; un appui le montre (`SpoilerBlur`). Plus de bandeau « Contient des spoilers · Afficher » à la place du texte. |
| 10/12/2026 | **« Filtrer » et « Trier » aussi** sur « Voir tout » de « Films / Séries vus par tes amis » et de « Au cinéma près de chez vous », et sur la page d'une liste (« Ordre de la liste » par défaut, chaque titre garde son numéro). |
| 10/12/2026 | Cartes du téléphone : **la date se rétrécit, jamais la note** (date à 10,5, réduite au besoin ; la note garde sa taille). « Au cinéma près de chez vous » : **la prochaine séance** à la place de la date (« Auj. 20:30 », « Demain 14:00 », en vert), sur l'affiche en bas **« Nouveau »** (sorti cette semaine, en vert) et **« 3 cinémas »** ; un appui ouvre la fiche **sur ses séances**. |
| 10/12/2026 | « Au cinéma près de chez vous » : la flèche « Voir tout » ouvre **la grille de la rangée**, comme les autres rangées (plus la page « Sorties »). |
| 09/12/2026 | « Au cinéma près de chez vous » : **les films de la semaine**, pas seulement ceux d'aujourd'hui (accueil) ; sur la fiche, **les onglets sont les jours où le film passe** près de l'appareil (aujourd'hui et les 6 suivants), le premier choisi ; la section existe s'il passe dans la semaine. |
| 09/12/2026 | « Commentaires et avis » : sous chaque commentaire, **le nombre est écrit même à 0** (« 0 » J'aime, réponses et vues ; `CountAction(showZero: true)`). |
| 09/12/2026 | Accueil : rangée **« Au cinéma près de chez vous »** (après les rangées des amis), seulement quand la position de l'appareil est déjà autorisée (jamais demandée depuis l'accueil) ; « Voir tout » ouvre « Sorties ». Fiche d'un film : section **« Au cinéma près de chez vous »** (les jours en onglets, puis chaque cinéma : logo, nom, distance et adresse, et les séances du film), seulement s'il passe aujourd'hui près de l'appareil. |
| 09/12/2026 | **« Filtrer » reste ouvert** après un choix (la ligne montre sa nouvelle valeur) ; seul un appui à côté ou Retour le ferme. « Commentaires et avis » : **plus d'onglets « Tous » / « Abonnements »** : dans « Filtrer » (« Comptes »), avec « Afficher : **Les deux** » (par défaut) / « Avec avis » / « Sans avis ». |
| 09/12/2026 | **Recherche : plus de puces Tout / Films / Séries / Personnes / Comptes**, toujours « Tout » ; « Voir tout » d'une section montre ce type seul, sous un en-tête à son nom avec la flèche de retour vers « Tout ». **« Fil d'actualité » : plus d'onglets « Pour toi » / « Abonnements »** : « Filtrer » en haut à droite (« Afficher : Pour toi / Abonnements », vert sur « Abonnements »). |
| 09/12/2026 | « Voir tout » (rangées de l'accueil, « Vous pourriez aussi aimer ») et films / séries d'une personne : **« Filtrer » et « Trier » en haut à droite**, comme les autres pages ; « Trier » propose d'abord l'ordre de la liste (« Ordre de la liste », « Recommandés d’abord », « Les plus connus »). Pas pour « vus par tes amis ». |
| 09/12/2026 | **Filtres et tri : le même système partout** (`core/widgets/filter_menu.dart`) : en haut à droite de la page, **« Filtrer »** (icône réglages, verte quand un filtre est actif ; une liste « Genre : Drame », « Années : toutes »…, chaque ligne ouvre son choix, puis « Réinitialiser les filtres ») et **« Trier »** (verte quand l'ordre n'est pas celui par défaut). Recherche (les types restent en puces), « À voir », J'aime, titres vus (le type est dans « Filtrer »), « Commentaires et avis », « Mes avis », « Mes listes » (« Trier » seul). Plus de rangée de puces de filtres. |
| 09/12/2026 | « Fil d'actualité » : **« Pour toi » / « Abonnements » contre le bord gauche** de la colonne, avec un espace avant le contenu. « Mes avis » : chaque avis montre **ses commentaires, J'aime et vues** (icônes) ; **en haut à droite, « Filtrer »** (type, genre, note, années ; vert quand un filtre est actif) **et « Trier »** (récents, anciens, notes, date de sortie, commentaires, J'aime, vues). |
| 09/12/2026 | Fiche (téléphone) : **« Partager » et « Personnaliser » restent en haut à droite de l'affiche** et défilent avec elle ; seul le retour reste fixé en haut de l'écran. |
| 09/12/2026 | **Un seul avis par titre, modifiable** : « + » demande d'abord **« Un avis » ou « Un commentaire »** ; un avis demande sa note (plus « facultatif » ni « Retirer »), un commentaire n'a pas d'étoiles ; « Un avis » (et « Noter ») **modifie le mien** quand il existe (« Enregistrer » à la place de « Publier ») ; « … » d'un de mes commentaires : « Modifier mon avis » / « Modifier le commentaire ». |
| 09/12/2026 | Page d'un profil : **les boutons du haut (partager, notifications, « ⋮ ») restent sur la bannière** et défilent avec elle (plus fixes en haut de l'écran). « Notifications » : **aucune marge avant l'image ou l'avatar** (le point « non lue » est posé sur le coin de l'avatar). |
| 09/12/2026 | Un commentaire montre **son nombre de réponses** (à côté de « Répondre ») **et ses vues** (icône de graphique), comme Twitter ; la page d'un commentaire a, en haut à droite, « Commentaires et avis » du titre et « Voir la fiche ». |
| 09/12/2026 | **Plus d'ancien système d'avis** pour les films et séries : les avis sont les commentaires notés (une note seule suffit) ; « Noter », la fin de lecture et le premier lancement ouvrent la page pour écrire ; plus de page « Mes avis » à filtres. |
| 09/12/2026 | Note d'un commentaire : **la première étoile collée à gauche**, alignée sur le texte. Les avis sont les commentaires notés : « Noter » ouvre la page pour écrire, et la page de profil montre les commentaires notés (affiche, titre, étoiles, texte), plus les anciens avis. |
| 09/12/2026 | Fiche : **« Commentaires et avis »**, une seule ligne (plus de ligne ni de page « Avis »). Sa page : une note facultative en écrivant (étoiles au-dessus du texte), les étoiles sur chaque commentaire noté, sous les onglets les puces « Avec avis » (par défaut) / « Sans avis » et, avec avis, « Note minimale » ; tri « Meilleures notes » / « Moins bonnes notes ». |
| 08/12/2026 | **La date de sortie, pas l'année seule** : « 10 déc. 2026 », mois abrégé (`formatShortDate`, `MediaItem.released`), sous les affiches, sur la fiche d'un film, la grande image, « Sorties au cinéma »… Fiche d'une série : ses dates exactes de début et de fin (« 17 avr. 2011 – 19 mai 2019 », « 3 oct. 2019 – » en cours). |
| 07/12/2026 | « Sorties au cinéma » : **les cinémas sont repliés au départ** ; un appui sur la carte les déplie. |
| 07/12/2026 | « Sorties au cinéma » : **un appui sur la carte d'un cinéma replie ou déplie ses films et séances** (flèche à droite) ; **le logo seul ouvre le site** du cinéma. « Paramètres » → « Importer mes données » : **pas de sous-titre** (« Letterboxd, Trakt… »). |
| 07/12/2026 | Accueil : **« Films vus par tes amis » puis « Séries vues par tes amis » tout en haut**, avant les films tendances. |
| 07/12/2026 | Logo d'un cinéma (« Sorties au cinéma ») : **l'image seule**, ni fond blanc ni coins arrondis (`NetImage(plain: true)`). |
| 07/12/2026 | Onglet « Statistiques » : **un bouton pour filtrer** la période (puce `FilterChipButton` « Depuis toujours », pas d'onglets « 2026 / 2025 / Depuis toujours ») ; **les styles comme Bingers** (« Cinéphile », « Top 3 % des utilisateurs de Vixeo ») à la place de la carte de personnalité ; **ni « Mes mieux notés », ni « Jours actifs », ni « Jours de suite », ni bilan de l'année** (page supprimée). |
| 07/12/2026 | Page d'un commentaire (`CommentThreadScreen`) : **ni « Sur <titre> » en haut, ni « 1 réponse » / « Aucune réponse »** : le commentaire, un trait, puis ses réponses. Mes « Abonnements » : « Retrouver mes amis » seulement, **pas de « Inviter des amis »**. |
| 07/12/2026 | **Deux boutons côte à côte ont la même forme** : toujours `VxButton` (« Réinitialiser » en `outline`, « Appliquer » en principal, coins arrondis 12, même hauteur), jamais un `OutlinedButton` en pilule à côté d'un `VxButton` ; les confirmations passent par `showVxConfirm` (« Annuler » et l'action, deux `VxButton`). Vu dans les filtres de « Sorties au cinéma ». |
| 07/12/2026 | Page d'un profil : **plus de cartes de chiffres en haut** (temps de visionnage…) ; **trois onglets « Profil », « Activité », « Statistiques »**, l'onglet « Profil » fait de **sections l'une sous l'autre** (listes, avis, J'aime, titres vus ; une section vide : son titre et une phrase, pas d'`EmptyState`). Les chiffres et la personnalité sont dans « Statistiques ». |
| 07/12/2026 | Bouton d'abonnement **comme Twitter** : « Suivre », « Suivre en retour » (le membre me suit), « Abonné » (un appui propose de ne plus suivre), « Demande envoyée » ; **« Envoyer un message » juste à gauche** de ce bouton, plus en haut de la page. |
| 07/12/2026 | « Partager le profil » est **la même liste que « Partager » de la fiche** (« Partager via… », « Envoyer à un ami », « Copier le lien »). |
| 07/12/2026 | Fenêtre « Notes » : **pas de nom du titre** sous « Notes ». |
| 07/12/2026 | « Filtres » de « Sorties au cinéma » : **seulement le lieu, le rayon et la date** ; pas de choix des cinémas, du genre ni de note minimale. Sans séance : `EmptyState` « Aucun résultat » (« Aucun film ne correspond à ces filtres… »), plus « Aucune séance à proximité ». |
| 07/12/2026 | Le titre de la page des séances est **« Sorties au cinéma »** (l'onglet et le rail gardent « Sorties ») ; ses filtres sont dans la feuille « Filtres » en haut à droite (plus de puces des jours ni de bouton du lieu dans l'en-tête, 05/12/2026). |
| 02/12/2026 | **Une page ou une liste vide montre toujours `EmptyState`** (icône, titre, phrase), **centré comme « Page introuvable »**, jamais une ligne de texte en haut de la page (« Vu par », recherche de comptes ou de membres, commentaires d'une liste…). Seule exception : la ligne « Aucune … » d'une section de « Tout » dans la recherche. |
| 02/12/2026 | **Les GIF bougent tout seuls** (`NetImage(animated: true)` : jamais une image fixe), dans les commentaires et le choix des GIF. |
| 02/12/2026 | Pas de nom du film en titre ou sous l'en-tête des pages « Commentaires » et « Avis » d'un titre : « Commentaires », « Avis ». |
| 02/12/2026 | Page pour écrire un commentaire : **pas de carte sur les spoilers** (l'interrupteur « Spoilers » en bas suffit). |
| 02/12/2026 | Un commentaire dans la liste : **pas de nombre de réponses** à côté de « Répondre » ; les mentions « @pseudo » en vert. |
| 02/12/2026 | Une liste de membres (abonnés, abonnements, recherche, **« Vu par »**…) est toujours faite d'`AccountTile` (une valeur à droite avec `trailing`), jamais d'un `ListTile` ou d'une ligne à soi. |
| 02/12/2026 | **Mêmes onglets partout** : les puces des jours de « Sorties » (`VxTabs`) pour le fil, le profil, les images d'un titre, les commentaires ; jamais une barre segmentée ou des pilules propres à une page. |
| 02/12/2026 | Une action de page écrite avec un mot (« Enregistrer », « Publier ») est **un bouton** (`VxButton` dense), jamais un texte seul. |
| 01/12/2026 | **Pas de marge en plus** à gauche et à droite : une ligne de liste n'a qu'une marge verticale, la page pose seule `layout.gutter` ; le premier avatar est aligné sur la flèche de retour (§ 5). Vu sur « Abonnements », « Notifications », « Messages », « Mes avis », « Vu par ». |
| 01/12/2026 | Page d'un profil : **@pseudo puis « Te suit » sur la même ligne** (petite pastille), **la biographie juste dessous**, avant « Abonnements » / « Abonnés » ; les réseaux sociaux en **icônes seules sur une ligne**. |
| 01/12/2026 | Un même petit élément utilisé à plusieurs endroits est **un composant** (`FollowsYouBadge`), jamais recopié. |
| 01/12/2026 | Avis **sur 5** (étoiles par demi-étoiles) partout où une note d'avis s'affiche ou se saisit. |
| 01/12/2026 | Un bouton qui n'a qu'une destination l'ouvre **directement**, sans liste déroulante (« Personnaliser » de la fiche). |
| 01/12/2026 | « Abonnés » / « Abonnements » : passer de l'un à l'autre **en haut à droite** de la page (deux `VxHeaderAction`, l'affichée en vert). |
| 01/12/2026 | Réglages plus compacts (§ 6) ; titre de page plus petit ; pas de ligne « Licences ». |
| 30/11/2026 | Pas de fenêtre pour saisir ou relire quelque chose : une page dédiée (§ 7, « Fenêtre »). |
| 30/11/2026 | Même en-tête partout (`VxPageHeader`) : flèche simple, titre juste à côté, actions en icônes à droite. |
| 30/11/2026 | Texte dessiné à 90 % de la taille de la charte (`VxText.scale`). |

## 14. Ajouter un écran : la liste à vérifier

1. Page principale : `VxPageHeader` (titre, actions, recherche, `FilterBar`), puis
   `pageContentPadding`. Page secondaire : `InfoPage` (le même en-tête, avec la flèche) et `VxCard`,
   ou les groupes de réglages (`SettingsGroup`).
2. Aucune couleur écrite en dur : `VxColors`. Aucune marge hors de l'échelle : `layout.space`.
3. Les tailles ont leur valeur TV : `layout.size(téléphone, tv: …)`.
4. Composants communs (`VxButton`, `VxIconAction`, `FilterChipButton`, `VxSearchField`, `EmptyState`)
   plutôt qu'une version à soi.
5. Un élément a l'`autofocus`, et tout ce qui se presse passe par `VxFocusable`.
6. Vérifier sur téléphone (390 × 844) et sur grand écran (1920 × 1080).
7. Marges : la page pose la marge, rien ne la répète ; le premier élément d'une liste est aligné
   sur la flèche de retour (§ 5).
8. Relire le § 13 (corrections du développeur) et, après une nouvelle correction, l'y ajouter.
