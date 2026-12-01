# Logo Vixeo

Le logo (celui du développeur, 30/11/2026, en jade depuis le 01/12/2026) : un **V jade** dont la branche droite est un ruban
replié en triangle autour d'un **bouton lecture**, puis « **ixeo** » en blanc : le V sert de
première lettre. Il a été redessiné en formes géométriques d'après l'image de référence (mesurée
au pixel), pour rester net à toutes les tailles.

| Élément | Couleur |
| --- | --- |
| Ruban de droite et bouton lecture | dégradé de `#4AF5C0` (en haut à droite) à `#1BC994` (en bas) |
| Branche gauche du V (posée sur le ruban : le pli se devine) | dégradé de `#2AE0A4` (en haut) à `#14BD87` (en bas) |
| « ixeo » | `#FFFFFF` |
| Fond des icônes | `#0C1B16` (`VxColors.background`) sur les bords, éclairé au centre par un halo jade (`#15362C`, dégradé radial un peu sous le milieu), comme l'icône de Bingers (demande du développeur, 01/12/2026) |
| Fond du logo sur fond (`vixeo-logo-fond`) | `#0C1B16`, uni |

Palette « Jade » (choix du développeur, 01/12/2026 ; avant : lime `#80F82F` et vert `#3BF648` sur
`#070A08`). Les couleurs et le halo sont en tête de `tools/make_logo.py` (`BAND_GRADIENT`,
`ARM_GRADIENT`, `BG`, `GLOW`).

« ixeo » est écrit en **Poppins SemiBold** (`fonts/Poppins-SemiBold.ttf`, licence OFL,
`fonts/OFL-Poppins.txt`), en contours : ni l'appli ni les fichiers n'ont besoin de la police. Le
point du « i » est un rond aussi large que sa barre, au niveau du haut du V.

## Fichiers

| Fichier | Usage |
| --- | --- |
| `vixeo-logo.svg` / `.png` | logo complet (334 × 80), fond transparent, pour un fond sombre |
| `vixeo-logo-fond.svg` / `.png` | le même sur le fond de la charte (documents, réseaux sociaux) |
| `vixeo-mark.svg` / `.png` | le symbole seul (le V et son bouton lecture) |
| `icons/favicon.svg` (+ `favicon.ico`) | favicon : le symbole sur un carré arrondi |
| `icons/icon.svg` | icônes d'appli carrées (iOS) : le système arrondit les coins |
| `icons/icon-rounded.svg` | icône Android avant la version 8 et icône Windows (carré arrondi) |
| `icons/icon-maskable.svg` | icône « maskable » (symbole dans le cercle de sécurité) |

Proportions : le symbole fait 80 de haut et 111 de large ; le logo fait 334 × 80.

## Où il est utilisé

Le même logo et la même icône partout :

- **appli** : `VxLogo` (`lib/core/widgets/common.dart`) dessine les formes de
  `lib/core/widgets/logo_shapes.dart` (générées avec les SVG), net à toutes les tailles ; au
  démarrage, `AppLoading` le montre seul, en fondu ;
- **Windows** : `windows/runner/resources/app_icon.ico` (16 à 256, d'après `icons/icon-rounded.svg`),
  icône de `vixeo.exe`, de la fenêtre et de l'installateur ; `assets/images/app_icon.png` (192 px,
  même dessin) : icône des notifications Windows ;
- **Android** : icône adaptative (`mipmap-anydpi-v26/ic_launcher.xml` : le symbole
  `drawable/ic_launcher_foreground.xml`, avec ses dégradés, sur le fond éclairé
  `drawable/ic_launcher_background.xml` ; aussi pour les
  icônes à thème d'Android 13, qui n'en gardent que la forme), icônes PNG d'avant Android 8
  (`mipmap-*/ic_launcher.png`), petite icône des notifications (`drawable/ic_notification.xml` :
  le symbole en blanc), bannière Android TV (`drawable/tv_banner.xml` : le logo complet, sur le même fond éclairé) ;
- **iOS** : `ios/Runner/Assets.xcassets/AppIcon.appiconset` (toutes les tailles, sans transparence) ;
- **web** (`vixeo.app`) : `web/favicon.png`.

## Régénérer

Depuis la racine du dépôt :

```bash
pip install fonttools uharfbuzz pillow
python3 brand/tools/make_logo.py              # SVG, dessins Android (XML), formes de l'appli (Dart)
node brand/tools/raster.js brand/tools/icons.json   # PNG (Playwright)
python3 brand/tools/finish_icons.py           # favicon.ico, app_icon.ico (Windows), icônes sans transparence
```

Les mesures (bords du V, coins arrondis, dégradés, taille et place du mot) sont en tête de
`tools/make_logo.py`, en pixels de l'image de référence.

## Logos des sites de notes

Le logo d'IMDb affiché à côté de ses notes est dans `ratings/` (marque de son propriétaire ;
origine et régénération : `ratings/README.md`).
