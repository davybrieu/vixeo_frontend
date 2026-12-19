# Vixeo — appli Flutter (vixeo_frontend)

Appli **Vixeo** (media center) pour Android, Android TV / Google TV et Windows, puis iOS, avec
une seule base de code, plus une **version web** (`vixeo.app`) : supprimée le 20/11/2026 puis
**rétablie le 27/11/2026** (demande du développeur) : `flutter build web` par la CI, publié sur la
branche `web-dist` (dossier `web/` : `index.html`, `_redirects`, `.well-known/assetlinks.json`
des Android App Links) ; le code propre à une plateforme passe par des importations
conditionnelles (`*_io.dart`). L'API Laravel est dans
[`davybrieu/vixeo_backend`](https://github.com/davybrieu/vixeo_backend).

**Charte graphique : [`docs/charte-graphique.md`](docs/charte-graphique.md)** (couleurs, textes,
espacements, composants, focus) : à suivre pour tout écran ; valeurs dans `core/theme.dart` et
`core/design.dart`.
**Toute correction de design demandée par le développeur s'écrit dans la charte** (§ 13,
« Corrections du développeur : à ne pas refaire », et la section qu'elle concerne) **dans le même
commit** ; relire ce § 13 avant de toucher à un écran (demande du développeur, 02/12/2026).

**Lire d'abord [`docs/CONTEXT.md`](docs/CONTEXT.md)** (copie de celui de l'API) : décisions produit,
périmètre légal (§3 : ce qui est hors périmètre ne doit pas être implémenté), sécurité (§6).

**Écarté par le développeur** (ne pas proposer) : import IPTV / M3U / Xtream, radio, replays.

**Distribution Android** (décision du développeur, ne plus poser la question) : **pas de Play
Store**. L'appli Android (téléphones, tablettes, Android TV / Google TV) est distribuée en
**APK signé** publié dans les releases GitHub de ce dépôt (`android-<build>` ; plus de site
d'installation dans `vixeo_backend`). Conséquences :
- chaque version est signée avec la **même clé de release** (keystore hors du dépôt, dans les
  secrets) : sinon Android refuse d'installer la mise à jour par-dessus l'ancienne version ;
- les mises à jour passent par la vérification intégrée à l'appli (`GET /app/update`), pas par
  un store ;
- vérification des développeurs Android par Google : obligatoire hors Play Store dans 4 pays
  depuis le 30/09/2026, prévue partout en 2027 : enregistrer le développeur dans l'Android
  Developer Console avant.

**Distribution Windows** (demande du développeur, 20/11/2026) : **installateur Inno Setup**
(`windows/installer/vixeo.iss`, `vixeo-setup-<build>.exe`, pour l'utilisateur, sans droits
d'administrateur), publié en release GitHub `windows-<build>` par la CI et téléchargé depuis les
releases GitHub ; pas de Microsoft Store ; **non signé** pour l'instant (SmartScreen). Détails :
[`docs/windows-release.md`](docs/windows-release.md).

Design de référence (canevas) : https://claude.ai/artifact/ESe8nVYEhsSdPbzeV8UdNc
(écrans téléphone + TV, charte graphique).

## Le développeur

Débutant en Flutter / Dart, à l'aise en PHP / Laravel et JS / Vue : expliquer les concepts Flutter
quand ils apparaissent (widgets, état, focus, plateformes), avec des parallèles Vue / Laravel.

## Langue

- Échanges, textes de l'interface, documentation : **français**.
- Code, noms, messages de commit : anglais.

## Commandes

```bash
flutter pub get
flutter analyze                    # doit rester propre
flutter test                       # tests unitaires et de widgets
dart format lib test               # largeur 120 (analysis_options.yaml)

# Lancer contre une API locale (php artisan serve dans vixeo_backend)
flutter run -d windows --dart-define=API_URL=http://localhost:8000
flutter run -d <android> --dart-define=API_URL=http://10.0.2.2:8000   # émulateur Android
flutter build windows --release --dart-define=API_URL=https://api.<domaine> \
  --dart-define=PUBLISHER_NAME="…" --dart-define=SUPPORT_EMAIL=support@<domaine>
```

Une version Release refuse de démarrer sans `API_URL` en `https://`, ni sans `PUBLISHER_NAME` et
`SUPPORT_EMAIL` (`AppConfig.configurationError`).

Dans un conteneur Claude Code cloud, Flutter n'est pas préinstallé : voir le script de
`docs/CONTEXT.md` §7 (clone du canal stable dans `/opt/flutter`). Pas de SDK Android, ni de
Windows, ni de Xcode : seuls `flutter analyze` et les tests se vérifient dans le conteneur ; les
APK et l'installateur Windows sont compilés par la CI.

## Structure

```
lib/
  main.dart, app.dart, router.dart   entrée, thème, raccourcis télécommande, routes
  core/
    config.dart                      API_URL (--dart-define), contrôle de la configuration en Release
    legal.dart                       éditeur et adresse de support (--dart-define)
    theme.dart                       couleurs (VxColors), polices Sora / Inter (VxText)
    device/layout.dart               téléphone / tablette / grand écran, détection TV, échelle TV
    api/                             client HTTP (dio), erreurs en français, stockage du jeton,
                                     temps réel Reverb (realtime.dart : une WebSocket, un canal par sujet)
    widgets/                         VxFocusable (focus TV), boutons, images, états vides / erreur
  features/
    auth/        page d'accueil de l'appli (« Continuer avec Google / Apple / l'e-mail »), connexion par
                 lien envoyé par e-mail (email_link.dart), Google et Apple (social_sign_in.dart), changement
                 d'adresse (email_sign_in.dart), session,
                 connexion TV par code (device_login.dart : carte TV + page /tv)
    account/     Mon compte (adresse, suppression), appareils connectés, numéro vérifié par SMS
                 (`phone.dart`), importer / exporter ses données (`import_screen.dart`, `imports.dart`)
    updates/     vérification et installation des mises à jour Android / Windows (UpdateGate,
                 écrans, ApkInstaller : APK ou installateur Windows)
    profiles/    profil unique par compte, édition du profil social, avatars, photo et couverture
                 (profile_photo.dart : cadrage, covers.dart : couvertures dessinées)
    catalog/     modèles TMDb, accueil, fiche film / série (raccourcis : title_shortcuts.dart),
                 « Où regarder » (where_to_watch.dart), page personne, cartes et rangées
    cinemas/     « Sorties » : cinémas proches et leurs séances (cinemas_screen.dart), « Lieu »
                 (cinema_place_screen.dart), modèles et providers (cinemas.dart), position de
                 l'appareil (location.dart, geolocator)
    library/     synchro par profil (« À voir », J’aime ❤, vus, « Continuer à
                 regarder »), page « À voir » (aussi « Mes J’aime » et « Mes titres vus »),
                 bouton « Ajouter à une liste »
    search/      recherche (par texte, ou par filtres seuls), filtres (type, genre, années, note) et tri,
                 recherches récentes synchronisées (search_history.dart)
    playback/    lecteur (PlayerScreen, commun à toutes les plateformes), moteurs de lecture
                 (engine/ : natif Android / iOS, media_kit sur Windows), sous-titres WebVTT,
                 moments à passer (TheIntroDB) et sous-titres (OpenSubtitles) via l'API
    shell/       navigation : onglets en bas (téléphone), rail à gauche (TV, tablette, ordi)
    tmdb/        avis du profil (nom historique) : notes et commentaires (fenêtre,
                 boutons, onglet « Avis »)
    ratings/     notes IMDb (jeux de données importés par l'API) sinon TMDb ; fenêtre « Notes » :
                 charge aussi à l'ouverture les notes externes MDBList (Trakt, Letterboxd, Rotten
                 Tomatoes, Metacritic, MyAnimeList)
    notifications/  page « Notifications » de la navigation (`InboxScreen`, `inbox.dart` : demandes
                 d'abonnement, prochains épisodes, activité, pastille), notifications push (FCM) :
                 réglages (`NotificationsScreen`), inscription auprès de l'API (`PushRegistration`),
                 affichage et appui (`NotificationsGate`)
    social/      pages de profil (`ProfileView`), réseaux sociaux (`social_links.dart`), compte
                 privé et demandes d'abonnement, J'aime sur les avis (`review_likes.dart`),
                 « Retrouver mes amis » (`find_friends.dart` : contacts du téléphone hachés),
                 statistiques et personnalité (`profile_statistics.dart`), demandes d'abonnement
                 (`follow_requests_screen.dart`)
    messages/    messagerie : modèles, dépôt et providers (`messages.dart`, canal temps réel
                 `conversationChannel`), « Messages » (`conversations_screen.dart`), une conversation
                 (`conversation_screen.dart`), créer / gérer un groupe (`group_screen.dart`)
    network/     réseau social des films et séries : modèles, dépôt et providers (`network.dart`),
                 cartes (`widgets.dart`), menus (`actions.dart` : signaler, bloquer, masquer, listes,
                 envoyer à un ami), « Fil d'actualité » (`feed_screen.dart`), avis et commentaires
                 (`review_screen.dart`, `comments.dart`), listes (`list_screen.dart`), activité,
                 « À voir » (`profile_sections.dart`, `profile_pages.dart`), fiche sociale
                 (`title_social.dart`), image à partager (`share_image.dart`), premier lancement
                 (`onboarding_screen.dart`), note en fin de lecture (`rate_prompt.dart`)
```

## Captures d'écran (`screenshots/`)

Demande du développeur, 16/12/2026 : pour **vérifier visuellement chaque modification d'interface**.
`flutter test screenshots` lance l'appli entière (routeur, navigation, pages) sur une fausse API
(`screenshots/support/harness.dart`, réponses dans `fixtures.dart`), avec les vraies polices, et écrit
chaque page en PNG dans `build/screenshots/<page>-<appareil>.png` : téléphone (412 × 915), tablette
(800 × 1280), ordinateur / Chromebook (1366 × 768) et TV (960 × 540 dp, 1920 × 1080 pixels, focus
visible). `missing.txt` liste les appels de l'API sans réponse prévue (réponse vide). Le job
« Screenshots » de la CI les publie en artefact et sur la branche **`shots/<branche>`** (remplacée à
chaque passage) : `git clone -b shots/<branche> …` pour les regarder. Pas montrés : les images du
réseau (affiches et fonds gardent leur couleur d'attente), les animations, la vitesse d'un vrai
appareil. Une nouvelle page s'ajoute à `_pages` de `screenshots/screens_test.dart` (et ses réponses
à `defaultRoutes`). Ce n'est pas un test : rien n'est comparé, `flutter test` (dossier `test/`) ne
les lance pas.
## Skills de design (`.claude/skills/`)

Installés le 16/12/2026 (demande du développeur), copiés tels quels depuis leurs dépôts, à mettre à
jour de la même façon (ne pas les modifier à la main) :

- **UI UX Pro Max** (`nextlevelbuilder/ui-ux-pro-max-skill`, MIT, `npx ui-ux-pro-max-cli init --ai claude`,
  v2.15) : `ui-ux-pro-max` (recherche locale `python3 scripts/search.py "…" --stack flutter`, Python 3
  sans dépendance) et ses six compagnons `design-system`, `ui-styling`, `brand`, `design`,
  `banner-design`, `slides`.
- **Frontend Design** (`anthropics/skills`, `skills/frontend-design`, licence dans le dossier).
- **Emil Design Engineering** (`emilkowalski/skills`, MIT) : `emil-design-eng` et `choreograph`, auquel
  il renvoie.

**La charte (`docs/charte-graphique.md`, § 13 compris) et ce fichier passent avant ces skills** : ils
donnent des conseils génériques, souvent pour le web (CSS, React, Tailwind). Pour Vixeo, traduire en
Flutter (`AnimatedFoo`, `Curves`, `VxFocusable`…) et ne jamais changer la palette Jade, les polices
Sora / Inter, le logo (`brand/tools`) ni le fondu des pages pour suivre un skill. Sans objet ici :
`ui-styling` (shadcn / Tailwind), `slides`, `banner-design`, et la création de logos ou d'icônes de
`design` (clé Gemini).

## Conventions

- **Material** : `import 'package:material_ui/material_ui.dart'` (paquet `material_ui`), **jamais
  `package:flutter/material.dart`** (déprécié depuis Flutter 3.47, migré le 21/11/2026, demande du
  développeur) ; les traductions (`GlobalMaterialLocalizations`) viennent aussi de `material_ui`.
  go_router cherche le `MaterialApp` de `material_ui` pour bâtir ses pages.
- **État** : Riverpod 3 (`Provider`, `FutureProvider.family`, `Notifier`, `AsyncNotifier`), sans
  génération de code. La session charge automatiquement l'unique profil du compte ; les données
  sont synchronisées pour cette identité, sans sélection ni filtrage par âge.
- **Routes en anglais** (demande du développeur, 30/11/2026) : toute adresse de l'appli (chemins
  de go_router, sections, paramètres de requête et leurs valeurs) est **en anglais**, en minuscules,
  mots séparés par des tirets : `/home`, `/search`, `/title/:type/:id/where-to-watch`,
  `/member/:username/followers`, `/reviews/tv/1399`,
  `?title=`, `?kind=backdrop`. Les textes de l'interface restent en français. Toutes les adresses
  françaises ont été renommées le 30/11/2026 (ni redirection ni alias, voir ci-dessous), de même
  que les liens publics (`vixeo.app/member/pseudo`, `vixeo.app/title/movie/550`, filtres
  `pathPrefix` du manifeste Android) et les chemins des notifications envoyés par l'API. Une
  nouvelle page d'un seul mot est à réserver côté API (`Usernames::RESERVED`).
- **Jamais d'ancienne adresse** (demande du développeur, 23/11/2026) : quand une page change
  d'adresse ou disparaît, l'ancienne adresse est supprimée (ni redirection ni alias) ; supprimés
  le 23/11/2026 : `/@pseudo`, `/films`, `/series`, `/tv-live`, `/profils/gestion`,
  `/profil/avatar`, `/profil/controle-parental`, `/profil/code-pin`, `/profil/connexions`,
  `/profil/tmdb`, `/profil/notes`, `/profil/social/favoris`.
- **Navigation** : go_router. La connexion est la page d'entrée ; le routeur redirige vers
  `/sign-in` tant qu'on n'est pas connecté, puis vers `/home` après authentification.
  Le routeur n'écoute que le statut de connexion et la présence du profil unique : modifier le profil
  (avatar…) ne doit pas reconstruire les pages. Exception : `/tv` (« Connecter une TV ») ne
  demande pas de profil ; ouvert sans être connecté, il est mémorisé et rouvert juste après la
  connexion.
  `/auth/email?token=` est la page qu'ouvre le lien de connexion de l'e-mail (`EmailLinkScreen` ;
  plus de page `/sign-in/email` ; `/sign-up` mène à `/sign-in`) ; `/sign-up/profile` celle du profil
  d'un nouveau compte. **Plus d'accès invité** (supprimé le 25/11/2026, demande du
  développeur) : toute page demande un compte.
- **Page d'accueil (connexion)** (`/sign-in`, `LoginScreen`, demande du développeur, 25/11/2026,
  d'après une autre appli de films) : **fond animé d'affiches, comme bingers.com** (demande du
  développeur, 15/12/2026 ; `PosterWallBackground`, `auth/poster_wall.dart`, d'après une vidéo de la
  page de connexion de Bingers : grandes affiches (environ trois de front sur un téléphone, 200
  ailleurs, TV 280) inclinées de 6°, en colonnes qui **montent toutes** lentement (une affiche
  toutes les 20 s, colonnes décalées en hauteur, une seule horloge), **sur le haut de la page
  seulement** (60 %), assombries puis fondues dans le fond ; immobiles si le système demande moins
  d'animations ; les
  affiches sont les films et séries tendance de la semaine sur TMDb, `welcomePostersProvider`,
  `GET /welcome/posters` sans compte, en cache côté API ; aucune : le fond uni ; aussi sous la
  présentation et, plus sombre (`dim`), sous la connexion par e-mail), **texte aligné à gauche,
  comme Bingers** (demande du développeur, 15/12/2026) : **logo centré en haut** (16/12/2026), puis en bas
  l'accroche sur une ligne (« Regardez vos films et vos séries » ; plus de « Partagez vos avis avec la
  communauté » ni de titre « Connexion », 16/12/2026) et une introduction, plus petite et sans gras
  (`_Intro`), puis trois boutons arrondis (**48 de haut**, TV 68 ; 16/12/2026) : **« Continuer avec Google »** (blanc, « G » officiel),
  **« Continuer avec Apple »** et **« Continuer avec l’e-mail »**, qui **ouvre juste dessous** le
  champ « Adresse e-mail » et « Recevoir le lien » (`_EmailForm`, demande du développeur,
  16/12/2026 : **pas de page à part**, plus de `/sign-in/email`), puis « Lien envoyé à … » avec
  « Renvoyer le lien » et « Modifier l’adresse ». **Connexion par lien seulement, plus de code à
  taper** (même jour ; `email_link.dart`, API : `vixeo_backend/docs/compte.md`) : l'appli garde un
  secret PKCE (`vixeo.email-link.verifier`) et n'envoie que son empreinte ; le lien de l'e-mail ne
  marche que sur l'appareil qui l'a demandé. Android : `https://vixeo.app/auth/email?token=…` est un
  **Android App Link** (filtre `path="/auth/email"` du manifeste) qui ouvre l'appli sur
  `EmailLinkScreen` (`/auth/email`, le chargement de l'appli, puis l'accueil, le premier lancement ou
  le profil d'un nouveau compte ; ouvert ailleurs : « Ouvrez ce lien sur l’appareil où vous avez
  demandé la connexion. ») ; le web : la même page ; Windows : le lien passe par l'API, qui renvoie
  le navigateur au petit serveur de l'appli (`LoopbackAuthorizer.wait`, Vixeo doit rester ouvert).
  **Android TV** (on n'y ouvre pas de lien) : « Recevoir un code », puis le **code à 6 chiffres**
  tapé au même endroit ; **plus de phrase « Vixeo ne reçoit de Google ou
  d’Apple… »** en bas (16/12/2026). Fond d'affiches **plus sombre** (voile de 74 à 92 %, plus un
  assombrissement rond autour du logo, 16/12/2026). **Présentation de l'appli avant** (demande du développeur,
  11/12/2026 ; `IntroView`, `auth/intro_screen.dart`) : la première fois sur l'appareil
  (`introSeenProvider`, `vixeo.intro.seen`, lu dès le lancement par `VixeoApp`), quatre pages à faire
  glisser (Gauche / Droite sur TV) : « Bienvenue sur Vixeo », « Notez et partagez vos avis »,
  « Suivez vos amis », « Ne ratez plus rien » ; points de la page, « Passer » en haut à droite,
  « Suivant » puis « Commencer » ; ensuite la page de connexion. **Pas de ligne « vous acceptez nos Conditions… »** :
  ni conditions d'utilisation ni politique de confidentialité de l'appli pour l'instant. Grand
  écran : boutons à côté de `TvCodeCard` ; **TV : pas de Google ni d'Apple** (pas de navigateur),
  l'e-mail et le code. Logos : `brand/sign-in` → `assets/images/sign_in/` (`brand/tools/sign_in_logos.py`).
  **Connexion Google / Apple** (`social_sign_in.dart` ; API : `vixeo_backend/docs/connexion-sociale.md`) :
  **dans un navigateur**, l'API est le client OAuth (aucun identifiant Google ou Apple dans
  l'appli) ; secret PKCE gardé en mémoire (`pkceVerifier`, `pkceChallenge`), navigateur ouvert
  sur `/auth/social/{google|apple}`, retour avec `?code=` puis `POST /auth/social/token`.
  `BrowserAuthorizer` (`browserAuthorizerProvider`, null sur TV et dans les tests) : Android / iOS
  `CustomTabAuthorizer` (`flutter_web_auth_2`, onglet Chrome, retour par `app.vixeo://auth` :
  `CallbackActivity` du manifeste) ; Windows `LoopbackAuthorizer` (navigateur par défaut, petit
  serveur de l'appli sur `http://127.0.0.1:{port}/auth`, puis Vixeo revient devant ; la webview du
  paquet est remplacée par son stub, `third_party/`, `dependency_overrides`). `GET /auth/social`
  (`socialProvidersProvider`) : un fournisseur sans réglages sur le serveur le dit tout de suite
  (« La connexion avec Apple n’est pas encore disponible. »). Tous les comptes sont sans mot de passe.
  **Inscription** (27/11/2026, demande du développeur ; API : `vixeo_backend/docs/compte.md`) : une
  adresse inconnue (ou une identité Google / Apple nouvelle) ne crée pas de compte ; l'API rend un
  `registration_ticket`, passé à `/sign-up/profile` **avec la route (`extra`), jamais dans
  l'adresse** (secret), où `ProfileEditorScreen(registrationTicket:)` demande nom, pseudo, avatar et
  couverture puis appelle `POST /auth/register/profile` ; ensuite le premier lancement (`/welcome`).
  Tests :
  `test/login_screen_test.dart`, `test/account_test.dart`. **Pas encore essayé sur un appareil.**
- **Connexion TV par code** (`features/auth/device_login.dart`, API : `vixeo_backend/docs/connexion-tv.md`) :
  sur grand écran, la page de connexion affiche `TvCodeCard` : **le code court seulement, aucun
  QR code nulle part** (demande du développeur, 20/11/2026 ; ne pas en réintroduire ; l'API ne
  renvoie plus de lien `verification_url*` ; code lu caractère par caractère par les lecteurs
  d'écran) et la marche à
  suivre (« Paramètres » → « Connecter une TV » dans l'appli du téléphone) ; elle interroge
  `/auth/device/token` toutes les `interval` secondes et demande un nouveau code sur un 410. Le
  téléphone (ou un PC Windows) valide sur `/tv` en tapant le code. Le `device_code` reste en
  mémoire, jamais dans une URL.
- **TV en direct : supprimée le 30/11/2026** (demande du développeur) : ni chaînes, ni guide des
  programmes, ni lecteur en direct, ni « Chaînes TV » (navigation, recherche, « À voir »,
  paramètres), ni `features/tv`, ni `liveTvProvider` (`core/features.dart`). Ne pas la
  réintroduire. Restent : Android TV comme plateforme, la connexion d'une TV par code (`/tv`) et
  le plein écran du lecteur (`features/playback/fullscreen/`).
- **Lecteur : un écran, plusieurs moteurs** (demande du développeur ; détails et matrice de tests :
  [`docs/lecteur.md`](docs/lecteur.md)) : `PlayerScreen` et ses commandes sont les mêmes partout
  et ne parlent qu'à un `PlayerEngine` (`features/playback/engine/`, obtenu par
  `playerEngineFactoryProvider`, choisi par `engine_factory_io.dart`). Android / iOS :
  `NativePlayerEngine` (`better_native_video_player`, ExoPlayer / AVPlayer). **Windows :
  `MediaKitPlayerEngine`** (`media_kit` + `media_kit_libs_windows_video`, libmpv : HLS, MP4,
  MPEG-TS, en-têtes HTTP de la source ; `MediaKit.ensureInitialized()` dans `main.dart`).
  Autres (tests) : `VideoPlayerEngine` (`video_player`). Ne jamais importer un plugin vidéo dans
  `PlayerScreen` : passer par le moteur. Erreurs : `PlayerError(kind)` (réseau, format, DRM) →
  une phrase par cause (`playerErrorMessage`). Sous-titres : WebVTT lu par `webvtt.dart`, dessiné
  par Flutter (même rendu partout). **DRM : pas implémenté** (un flux protégé est refusé avec une
  phrase) ; aucune clé dans Flutter. Tests : `test/player_engine_test.dart` (faux moteur) ; les
  appareils se testent à la main (matrice de `docs/lecteur.md`).
- **Commandes du lecteur** (demande du développeur, d'après un autre lecteur ; `docs/lecteur.md`) :
  retour **en haut à gauche** (`VxBackButton`, comme les autres pages) ; au milieu −10 s, lecture / pause (cercle de chargement à sa place),
  +10 s (J / L), toujours blancs (lecture ouvre les sources tant qu'aucune n'est choisie) ; en bas
  à gauche le titre, l'année ou l'épisode et « Via » la source, la barre de progression (toujours
  là pour un titre, à 0 avant la vidéo), puis les icônes (blanches, sans fond, petites ; curseur
  de volume seulement avec une souris, pas sur Android / iOS) et le temps à droite. **Pas de
  flèche** : trop d'icônes pour la largeur, la rangée **défile de gauche à droite**. **Pas de
  lecteur externe** (supprimé, demande du développeur). **Cadrage** (Ajuster / Remplir / Zoom,
  `VideoFit`, `_FramedVideo` : la vue posée à la forme de l'image, `PlayerEngineValue.aspectRatio`,
  puis agrandie par `FittedBox` ; même arbre, la vue native n'est jamais reconstruite). Tests :
  `test/player_engine_test.dart`.
- **Profil unique du compte** : chaque compte possède exactement un profil, créé à l'inscription
  et résolu automatiquement par l'API depuis l'utilisateur authentifié. Il n'existe plus de page
  « Qui regarde ? », de sélection, d'ajout, de changement ou de suppression de profil, de PIN,
  de profil enfant, de contrôle parental ni de restriction d'âge. L'ancien en-tête
  `X-Profile-Id` n'est plus envoyé ni interprété. Le backend garde le profil **dans la ligne du
  compte** (`users`, depuis le 28/11/2026 ; l'`id` du profil est celui du compte) et expose
  GET/POST /profiles et GET/PUT/PATCH /profiles/{id}. POST ne sert qu'à créer le profil
  initial d'un compte qui n'en aurait pas encore ; aucun endpoint de suppression ou de PIN.
  L'édition se fait depuis le menu « ⋮ » de la page « Profil » : nom, pseudo, biographie, réseaux,
  confidentialité, avatar, photo et couverture. Les préférences de lecture, la bibliothèque,
  les avis, les listes et les messages restent attachés à ce profil unique.
  Tests : `test/profile_screen_test.dart`, tests de session et de modèles.
- **Mises à jour** (`features/updates`, API : `vixeo_backend/docs/mise-a-jour.md`) : sur Android,
  Windows et iOS, `UpdateGate` (dans le `builder` de `MaterialApp.router`) interroge `GET /app/update` avec le
  **build** installé (`package_info_plus`) au lancement et au retour au premier plan (toutes les 6 h
  au plus). `update_required` → écran « Mise à jour nécessaire » à la place de l'appli ;
  `update_available` → barre `UpdateBanner` tout en haut des pages (« Une nouvelle mise à jour est
  disponible », bouton « Télécharger » à droite ; elle prend la marge de la barre d'état, les pages
  sont dessous). Pas de fenêtre ni de page « Mise à jour » dans les paramètres (demande du
  développeur). Une vérification qui échoue ne bloque jamais. Sur Android (pas de Play Store),
  « Télécharger » (barre) et « Mettre à jour » (écran bloquant, `UpdateButton`) téléchargent l'APK
  (`latest.download_url`, https uniquement, sans le jeton Vixeo), vérifient son SHA-256, puis
  ouvrent l'installateur d'Android (`ApkInstaller`, canal `app.vixeo/updates` dans `MainActivity.kt`,
  `FileProvider` sur `cache/updates`, permission `REQUEST_INSTALL_PACKAGES`), qui demande une
  confirmation ; la progression est partagée (`updateDownloadProvider`). **Une fois le fichier
  téléchargé et vérifié, le bouton devient « Installer »** et l'installateur s'ouvre **tout seul** ;
  si l'appli était en arrière-plan à ce moment (Android n'ouvre pas d'installateur), il s'ouvre dès
  son retour au premier plan (`AppLifecycleListener`), de même après l'autorisation « Installer des
  applis inconnues » ; le fichier gardé n'est jamais retéléchargé (`ApkInstaller.downloaded`, relu au
  lancement ; demande du développeur, 16/12/2026). **Sur Windows**, les
  mêmes boutons téléchargent l'installateur (`vixeo-setup-<build>.exe`), vérifient son SHA-256,
  le lancent en silencieux (`/SILENT /SUPPRESSMSGBOXES /NORESTART`, détaché) et ferment Vixeo,
  que l'installateur relance (« Installation de la nouvelle version : Vixeo se ferme, puis
  redémarre. »). Sans fichier, ou sur iOS, le bouton ouvre `update_url` (les releases GitHub).
  L'appli ne charge ni n'exécute de code tiers téléchargé. Publication :
  `docs/android-release.md`, `docs/windows-release.md`. Pour essayer les écrans d'une autre
  plateforme : version « profile » avec `--dart-define=UPDATE_PLATFORM=android`.
- **Version et signature** : `version: x.y.z+build` dans `pubspec.yaml` (`x.y.z` : version
  affichée). Les APK de la CI prennent comme build le numéro du run **+ 400** (`BUILD_OFFSET` de `build.yml` :
  le renommage du workflow, le 20/11/2026, a remis son compteur à 1 alors que le dernier APK était
  le build 367 ; ne jamais baisser ce décalage) (`--build-number`), toujours
  croissant ; un APK compilé à la main doit avoir un build plus grand que le dernier publié. La version Release est signée avec la clé de release
  (`android/key.properties` ou variables `VIXEO_KEYSTORE_*`, jamais dans le dépôt) ; sans clé, le
  build Release échoue. La CI publie chaque APK en release GitHub `android-<build>` (APK et
  SHA-256) et l'installateur Windows en release `windows-<build>` (même build ; `.exe` et
  SHA-256), **seule source** des mises à jour pour l'API (plus de commande `vixeo:release`) ;
  `[obligatoire]` dans le titre d'une release impose la mise à jour à sa plateforme. Pas d'appli
  iOS pour l'instant (l'API répond « à jour » pour iOS). Détails : `docs/android-release.md`,
  `docs/windows-release.md`. **Fenêtre Windows** (`main.dart`, `_setUpWindows`, `window_manager`) :
  titre « Vixeo », 1280×800, 960×600 au minimum, centrée, fond de la charte ; icône
  `windows/runner/resources/app_icon.ico` (tirée de `brand/icons/icon-rounded.svg`).
- **Chargement au démarrage** (demande du développeur : un seul chargement) : un seul
  chargement : `AppLoading` (`core/widgets/app_loading.dart`) : **le logo seul, en fondu**
  (demande du développeur, 30/11/2026 : plus de cercle ; il passe de 30 % à 100 % et revient,
  toutes les 1,6 s, sur une seule horloge pour tout le lancement ; immobile et entier quand le
  système demande moins d'animations), affiché par
  `AppShell` sur `/home` pendant que la session et le profil unique se chargent (plus de page
  `/splash` depuis le 02/12/2026 : le routeur garde `/home`, sans transition, et rouvre ensuite le
  lien demandé ; « Impossible de joindre le serveur » et « Réessayer » s'y affichent aussi), et par
  `AppShell` au premier chargement de l'accueil (sans la navigation, une seule fois par lancement).
  La carte TV de la connexion montre une forme vide, pas de cercle, en attendant son code. Ne pas
  ajouter d'autre indicateur au démarrage. Test : `test/app_loading_test.dart`.
- **Pas de fenêtre pour saisir ou relire quelque chose : une page dédiée** (demande du développeur,
  30/11/2026 : « supprime totalement les modales du style modifier mon adresse mail ») : adresse
  e-mail, suppression du compte, pays de « Où regarder »… Restent en fenêtre ou feuille du bas :
  les choix courts (`showVxChoice`), les confirmations d'une phrase (`showVxConfirm`), les menus et
  les fenêtres d'information (« Notes », « Infos » d'un message).
- **« Importer mes données » et « Exporter mes données »** (demande du développeur, 07/12/2026,
  comme Bingers ; groupe « Vos données » de « Paramètres » ; API : `vixeo_backend/docs/import.md`) :
  `ImportScreen` (`/settings/import`, `account/import_screen.dart`) liste les applis (`ImportSource` :
  Letterboxd, Trakt, TV Time, Simkl, BetaSeries, Refract, IMDb, « Autre appli ») et les derniers
  imports (`importsProvider`) ; chaque appli ouvre `ImportSourceScreen` (`/settings/import/:source`) :
  **le tutoriel pour exporter ses données depuis l'appli** (`ImportSource.steps`, étapes numérotées
  `ImportStep`), puis « Choisir le fichier » (`file_picker`, ZIP / CSV / TSV / JSON, 100 Mo au plus,
  `POST /me/imports` avec `source`), puis où en est l'import (`ImportStatusCard`, relu toutes les
  3 s, `GET /me/imports/{id}` ; fini : la bibliothèque est relue). Pas sur TV (une phrase).
  `ExportScreen` (`/settings/export`) : ce que contient le fichier et « Recevoir mes données »
  (`POST /me/export`, par e-mail ; plus dans « Mon compte »). Tests : `test/import_friends_test.dart`,
  `test/account_test.dart`.
- **Mon compte** (`/profile/account`, `AccountScreen`, « Paramètres » → « Compte » ; API :
  `vixeo_backend/docs/compte.md`) : « Modifier l’adresse e-mail » sans mot de passe (page
  `ChangeEmailScreen`, `/profile/account/email` ; l'adresse elle-même n'est plus affichée sur la page,
  demande du développeur, 01/12/2026), « Supprimer mon compte » (page `DeleteAccountScreen`, `/profile/account/delete` : ce qui sera
  effacé puis « Supprimer définitivement » ; à l'arrivée le focus est sur la flèche de retour, jamais
  sur le bouton). Aucun écran de mot de passe, mot de passe oublié ou changement de mot de passe.
  Test : `test/account_test.dart`.
- **Changement d'adresse e-mail** (`ChangeEmailScreen`, `email_sign_in.dart`, `changeEmailWithLink`) : un lien de
  confirmation envoyé à la nouvelle adresse, ouvert dans un navigateur, retour via
  `app.vixeo://auth` ou la boucle locale de Windows et échange PKCE (`/auth/email/token`). La
  connexion par lien n'existe plus (le code l'a remplacée). Tests : `test/account_test.dart`.
- **Polices** : Sora et Inter sont dans `assets/fonts` (licence OFL) ; rien n'est téléchargé au
  lancement (pas de `google_fonts`). **Tout texte est dessiné à 90 % de la taille donnée**
  (demande du développeur, 30/11/2026 : « trop grosses, d'un ou deux pixels ») : `VxText.title` /
  `VxText.body` appliquent `VxText.scale` (0,9), les pages gardent les tailles de la charte (15 →
  13,5, 28 → 25,2) ; les styles de Material (`textTheme`) aussi ; une hauteur de ligne calculée à
  la main passe par `VxText.size(13) * 1.3`. Le logo n'est pas du texte (`VxLogo` : des formes).
- **En-tête des pages : le même partout** (demande du développeur, 30/11/2026, d'après les
  réglages d'iOS et de Bingers) : **`VxPageHeader`** (`core/widgets/page_header.dart`) sur une
  ligne : la flèche de retour à gauche (`back`, `VxBackButton` : une flèche simple, sans rond),
  **le titre juste à côté**, et à droite les actions de la page (**`VxHeaderAction`** : une
  icône, de la taille de la flèche, sans texte visible ; verte quand `active`) ; la flèche et les
  icônes sont dessinées sur les marges de la page. Puis, sur les pages principales, le champ de
  recherche et les filtres. Pages secondaires : `InfoPage` (même en-tête, `fallback` quand il n'y
  a rien dessous), `NetworkPage`, « Voir tout » du catalogue, « Où regarder » / « Vu par »,
  « Connecter une TV », connexion par e-mail, abonnés / abonnements. Plus d'`AppBar` de Material.
  Seules les pages dont le haut est une image (fiche, personne, profil et sa couverture) gardent
  des boutons ronds sur un fond sombre (`VxFloatingBar`, `VxBackButton(backdrop: true)`), comme le
  lecteur ; la conversation garde son en-tête (avatar et nom) aligné de la même façon. Test :
  `test/design_test.dart`.
- **Réglages façon iOS / Bingers** (demande du développeur, 30/11/2026) :
  `profiles/settings_rows.dart` : **`SettingsGroup`** (titre en petites capitales au-dessus, lignes
  sur un fond arrondi `VxColors.grouped` séparées par un trait qui commence sous le nom, phrase
  d'explication dessous `footer`, 24 (TV 36) entre deux groupes ; **compacts** depuis le 01/12/2026,
  demande du développeur : nom 15, sous-titre 12, valeur 14, ligne de 44, tuile 26, marges 14 × 8,
  interrupteur à 80 %, voir la charte), **`SettingsTile`** (icône blanche
  sur une tuile de couleur `SettingsColors`, nom, `subtitle`, valeur grise à droite, chevron ;
  `destructive` en rouge, `busy` : cercle ; sans `onPressed` : une valeur à lire, non focalisable ;
  lue « nom : valeur ») et **`SettingsSwitchTile`** (interrupteur, toute la ligne bascule ; lue
  « nom, activé »). Utilisés par « Paramètres », « Lecture », « Notifications », « Mon compte »,
  « Appareils connectés », « Rangées de l’accueil », « Confidentialité », « Qui peut m’écrire » et
  « Retrouver mes amis ».
  Les couleurs des icônes sont la seule exception à l'accent unique de la charte.
  **« Paramètres »** (`/settings`, `ProfileSettingsScreen`) : « Compte » (Compte,
  **Confidentialité** (une page, voir ci-dessous ; compte avec un pseudo), Appareils connectés,
  Connecter une TV), « Général » (Lecture, **sans valeur à droite**, Rangées de l’accueil,
  Notifications, **« Messages »** (une ligne sans valeur, qui ouvre sa page avec « Qui peut
  m’écrire », voir ci-dessous ; compte avec un pseudo) ; demande du développeur, 01/12/2026), « À propos » (Version seule,
  `appVersionProvider` ; **plus de « Licences »**, demande du développeur, 01/12/2026 : les textes
  des licences restent dans les fichiers de l'appli, `assets/licenses`, `assets/fonts/OFL-*.txt`).
  « Masquer les spoilers des épisodes » est dans « Lecture » (01/12/2026).
- **« Assistants IA »** (demande du développeur, 15/12/2026, d'après les captures de Bingers ; API :
  `vixeo_backend/docs/assistants-ia.md`) : le membre branche Vixeo à **son** assistant IA (Claude,
  ChatGPT, Gemini, Grok, Le Chat, autre) par le **serveur MCP** de l'API (`https://api.vixeo.app/mcp`,
  `mcpAddress`) ; Vixeo n'appelle aucun modèle d'IA. `features/assistants/` : ligne « Assistants IA »
  du groupe « Général » de « Paramètres » → `AssistantsScreen` (`/settings/assistants` : grande tuile
  en dégradé jade, une phrase centrée, groupe « Vos assistants » (une tuile de couleur par assistant,
  `Assistant`, `AssistantColors`, `AssistantLogo` : **le logo officiel s'il a été déposé dans `assets/images/assistants/<slug>.png`** (README du dossier ; `SettingsTile(leading:)`), sinon une icône générique), « Connectés à
  votre compte » (`GET /me/assistants`, « Déconnecter » après confirmation), « Ensuite, demandez par
  exemple » ; **aucun bouton fixé en bas**, demande du développeur, 15/12/2026) ; une page par
  assistant `AssistantScreen` (`/settings/assistants/claude|chatgpt|gemini|grok|le-chat|other` : sa
  tuile, « Connecter Claude », sa limite dans une carte ⓘ, « Comment ça marche » : étapes numérotées,
  la première « Copiez l’adresse de Vixeo : » avec l'adresse en chasse fixe et l'icône copier
  (`McpAddressField`), puis les exemples ; **pas de bouton « Ouvrir Claude »**, demande du développeur,
  15/12/2026 : l'adresse se copie d'un appui à l'étape 1). **« Autoriser l’accès »** (`AssistantAuthorizeScreen`, `/assistants/authorize?request=…`,
  hors de la navigation) : le navigateur de l'assistant y arrive par l'API (`/oauth/authorize`) ;
  connecté (sinon après la connexion, le lien est gardé), le membre voit le nom de l'assistant, son
  site et ce qu'il pourra faire, puis « Autoriser » / « Refuser » (`POST /assistants/authorizations/…`) ;
  le navigateur repart vers l'assistant (même onglet sur le web) ; expirée : « Demande expirée ».
  Test : `test/assistants_test.dart`.
- **« Messages » et « Qui peut m’écrire »** (demande du développeur, 01/12/2026 ; API :
  `vixeo_backend/docs/messagerie.md`, « Qui peut m'écrire ») : la ligne **« Messages »** du groupe
  « Général » de « Paramètres » ouvre **la page « Messages »** (`MessageSettingsScreen`,
  `/settings/messages`, `profiles/message_settings_screen.dart`), dont le groupe **« Qui peut
  m’écrire »** propose « Tout le monde » (**par défaut**), « Les personnes que je
  suis », « Personne » (`MessagesFrom`, `Profile.messagesFrom`, `messages_from` de l'API), une coche
  verte sur le choix ; un appui enregistre tout de suite (`saveProfile`). L'API l'applique au
  démarrage d'une conversation, à l'ajout dans un groupe et aux messages d'une demande pas encore
  acceptée (« Ce membre n’accepte pas de messages de votre part. ») ; une conversation acceptée
  continue. Tests : `test/profile_screen_test.dart`, `test/find_friends_test.dart`.
- **« Confidentialité »** (demande du développeur, 01/12/2026 ; API : `vixeo_backend/docs/social.md`) :
  **une page** (`PrivacySettingsScreen`, `/settings/privacy`, `profiles/privacy_settings_screen.dart`,
  ouverte par la ligne « Confidentialité » du groupe « Compte » de « Paramètres » ; demande du
  développeur, 01/12/2026 : plus un groupe de « Paramètres ») : groupe « Profil » puis « Amis » :
  **« Compte privé »** (sorti de « Modifier le profil »), **« Afficher mon profil dans les moteurs
  de recherche »** (`show_in_search_engines`, activé par défaut ; les pages de profil du web demandent
  encore d'être connecté : aucun moteur ne les voit), **« Retrouver mes amis »** et **« Laisser mes
  amis me retrouver »** (`discoverable_by_contacts`, activé par défaut : ceux qui ont votre adresse
  ou votre numéro dans leurs contacts vous trouvent), chacun enregistré tout de suite
  (`saveProfile`). **« Retrouver mes amis »** (`FindFriendsScreen`, `/settings/find-friends`) :
  « Votre numéro » (« Ajouter mon numéro », ou le numéro, « Modifier le numéro », « Retirer le
  numéro ») puis « Vos contacts » : « Rechercher dans mes contacts » demande la permission (Android :
  canal `app.vixeo/contacts` de `MainActivity.kt`, `READ_CONTACTS`, adresses et numéros seulement,
  jamais les noms ; refusée pour de bon : « Ouvrir les réglages »), hache chaque adresse (sans
  espaces, minuscules) et chaque numéro (E.164, `normalizePhone`, indicatif du numéro vérifié sinon
  +33) en SHA-256 (`contactHashes`) et les envoie par lots de 1 000 (`POST /social/contacts/match`) ;
  les membres trouvés avec « Suivre » (`FriendRow`). Ailleurs qu'Android (TV, Windows, web) : une
  phrase. **« Numéro de téléphone »** (`PhoneNumberScreen`, `/settings/phone`, `phone.dart`,
  `GET|POST|DELETE /me/phone`) : le pays (ceux où l'API envoie des SMS, drapeau et indicatif) et le
  numéro, « Recevoir le code », puis les 6 chiffres reçus par SMS (« Vérifier », « Renvoyer le code »,
  « Changer de numéro ») ; SMS pas configurés sur le serveur : « Bientôt disponible ». Test :
  `test/find_friends_test.dart`.
- **Dépendances** (mises à jour le 30/11/2026, demande du développeur) : toutes à leur dernière
  version, sauf **`window_manager`, gardé en 0.5** : à partir de la 0.6 il repose sur un cœur C++
  (`nativeapi`) compilé depuis les sources sur chaque plateforme (Android et le Linux des tests
  compris) et indisponible sur le web, ce qui casserait la version web ; y passer demande de
  sortir son import derrière une importation conditionnelle et un essai sur un vrai PC.
  `flutter_local_notifications` 23 est compilé pour Android 17 : `compileSdk` au moins 37
  (`android/app/build.gradle.kts`). Actions GitHub : `actions/checkout@v7`, `setup-java@v6`,
  `action-gh-release@v3`. pub.dev n'est pas joignable depuis le conteneur : les versions se lisent
  dans le journal de la CI (`flutter pub get` écrit « (x available) »).
- **API** : passer par `ApiClient` (jeton Bearer ajouté automatiquement, sans en-tête de profil,
  erreurs → `ApiException` avec le message français de l'API, 401 → session expirée).
- **Modèles** : écrits à la main d'après `vixeo_backend/docs/openapi.json` (seuls les champs
  utilisés). À chaque changement de l'API, mettre à jour le modèle et son test
  (`test/models_test.dart`). Piste à valider : générer le client depuis la spec.
- **Synchro** : ne jamais appeler `/profiles/{id}/sync` ailleurs que dans `LibraryController`
  (`features/library/library.dart`), qui suit `vixeo_backend/docs/synchronisation.md`.
- **TV / télécommande** :
  - tout élément sélectionnable passe par `VxFocusable` (anneau de focus vert, blanc sur un
    élément vert, léger zoom ; appui long ou touche menu = menu contextuel) ;
  - chaque écran donne le focus à un élément à l'arrivée (`autofocus: true` sur un seul élément) ;
    `VxFocusable` ne vole jamais le focus à un élément du même écran ou de la même fenêtre (champ
    de texte…), mais une fenêtre (choix, confirmation) le prend même si la page dessous l'avait ;
  - barre de mise à jour : flèche Haut en haut d'une page (rien au-dessus) → bouton « Télécharger »,
    flèche Bas → retour à l'élément de la page ; jamais depuis une fenêtre ou un menu ;
  - seul ce qui se presse prend le focus (`VxFocusable` sans `onPressed` ni `onLongPress` : non
    focalisable ; `InfoSection` est du texte simple) ;
  - touche Retour (`BackNavigationGuard`) : d'une sous-page vers l'accueil (ou vers la page
    d'accueil de la connexion depuis `/auth/email` et l'inscription) ; depuis l'accueil, la connexion ou
    confirmation avant de quitter l'appli depuis l'accueil ou la connexion ; sur TV, Retour pendant la saisie
    d'un champ de texte ne fait que quitter le champ (ce qui ferme le clavier), sans changer de
    page (`BackNavigationGuard.leaveTextField`) ;
  - **navigation au D-pad** (`core/widgets/focus_navigation.dart`, demande du développeur,
    21/11/2026) : `RemoteNavigation` (dans le `builder` de `MaterialApp.router`) pose **une seule
    règle de parcours** pour toute l'appli (`vxTraversalPolicy` : tout `FocusTraversalGroup` la
    reçoit, `policy: vxTraversalPolicy`, ne jamais en créer un sans) : Bas puis Haut revient sur la
    même carte d'une rangée à l'autre, et le déplacement du focus ne fait pas défiler lui-même.
    Sur TV, `RemoteNavigation` fait défiler **une fois, en douceur**, jusqu'à l'élément qui a le
    focus (tout élément, pas seulement `VxFocusable` ; un peu au-dessus du milieu de chaque liste,
    `RemoteNavigation.alignment`) : plus de saut suivi d'une animation. Touche maintenue
    (`RemoteKeys.repeating`) : défilement plus court, et la grande image attend que le focus
    s'arrête (`RepeatSettler` dans `HeroSelection`) au lieu de charger l'image de chaque carte
    traversée. Haut / Bas sortent d'un **champ d'une ligne** (Flutter y déplaçait le curseur et
    gardait le focus) ; Gauche / Droite y déplacent le curseur ; dans un champ de plusieurs lignes,
    Haut / Bas changent de ligne ;
  - **rail et pages** (`_LargeShell`, `shell/app_shell.dart`) : le rail et la page sont deux
    `FocusScope` ; Gauche au bord gauche d'une page → la destination **affichée** du rail (pas
    l'icône à la même hauteur) ; Droite depuis le rail → l'élément de la page qui avait le focus
    (sinon le premier) ; Haut / Bas ne passent jamais du rail à la page ni l'inverse ; un bord que
    le rail ou la page ne gère pas va à ce qui les entoure (`EdgeDirectionalFocusAction(outer:)` :
    Haut en haut d'une page → barre de mise à jour). Test : `test/dpad_test.dart` ;
  - les tailles TV sont celles du design 1920×1080, converties avec `Layout.of(context).tv(px)` ;
  - les rangées horizontales sont dans un `FocusTraversalGroup(policy: vxTraversalPolicy)` ;
  - accueil grand écran : la grande image et ses informations suivent la carte sélectionnée
    (focus : tout de suite) ou survolée à la souris (`onHovered`, après 150 ms), rangée
    « Continuer à regarder » comprise. Les titres de l'accueil et de la recherche arrivent avec
    leur résumé (`MediaItem.summary` : durée ou saisons, genres, âge conseillé) : tout s'affiche
    d'un coup (`TitleFacts`), sans requête de fiche. Seuls ceux de « Continuer à regarder » n'en ont
    pas : leur fiche (`titleProvider`) est lue quand la sélection reste 400 ms, et note, année,
    durée, âge et genres apparaissent ensemble (place réservée, rien ne bouge). À l'arrivée, la première
    carte de la première rangée (« Continuer à regarder » s'il y en a, sinon la première liste) a
    le focus et occupe la grande image : pas de « titre à la une » (`featured`) sur grand écran,
    ni de bouton « Plus d'infos » ; OK ou un clic sur la carte ouvre la fiche. Le carrousel du
    téléphone garde les titres à la une.
- **« Séries vues par tes amis » et « Films vus par tes amis »** (demande du développeur,
  07/12/2026) : deux rangées de l'accueil faites par l'appli (`friendsWatchedProvider`,
  `GET /social/friends/watched?type=`, clés `friends_movie` / `friends_tv`), **tout en haut**, avant
  les films tendances (films puis séries ; demande du développeur, 07/12/2026),
  seulement quand un compte suivi a vu quelque chose ; « Voir tout » : `TitleListScreen` avec la liste
  `friends` (`friendsWatchedList`) ; rangées à trier et masquer comme les autres. **Sous chaque affiche,
  les avatars des amis qui l'ont vu** (demande du développeur, 15/12/2026 ; `meta.watched_by` de l'API,
  `friendsWatched` du dépôt, `PosterExtras.watchers`, `CardWatchers` : 3 au plus, qui se chevauchent ;
  téléphone : **sur une ligne à part sous la date et la note, en 24** (demande du développeur,
  16/12/2026 : la date reste ; `PosterCard.watchersHeightOf`, ajouté à la hauteur de la rangée) ;
  tablette et TV : en bas de l'affiche).
- **Stories et « Listes en tendance » sur l'accueil** (demande du développeur, 11/12/2026 ;
  `network/home_social.dart` ; API : `vixeo_backend/docs/social.md`) : avec le réseau social
  (`socialAvailable`), **pas sur TV**. **Stories** (`HomeStoriesRow`, sous le carrousel du téléphone,
  en haut des rangées sur grand écran) : d'abord **« Retrouver »** (« Retrouver mes amis »,
  `FindFriendsScreen`), puis les comptes suivis actifs ces 7 derniers jours (`homeStoriesProvider`,
  `GET /social/stories`, `StoryAccount` : profil et `latest_activity_id`), anneau jade tant que cette
  dernière action n'est pas dans `seenStoriesProvider` ; un appui ouvre ses stories
  (`openActivityStory`). **« Listes en tendance »** (`TrendingListsRow`, `trendingListsProvider`,
  `GET /social/lists/trending`, 20 par page, `meta.total` → `Paged.totalResults`) : après les
  rangées des amis et du cinéma (sinon après la première rangée), pas dans « Rangées de l’accueil » ;
  cartes (affiches, titre, auteur, J'aime, commentaires), un appui ouvre la liste ; « Voir tout » :
  `TrendingListsScreen` (`/lists/trending`, `ListPost` 20 par 20) ; aucune : pas de rangée. Tirer
  l'accueil vers le bas relit les deux. Test : `test/home_social_test.dart`.
- **« Au cinéma près de chez vous »** (demande du développeur, 09/12/2026 ; API :
  `vixeo_backend/docs/cinemas.md`) : **une rangée de l'accueil** (`cinemasNearbyRowProvider`,
  `cinemas/cinemas.dart`, clé `cinemas_nearby`, après « vus par tes amis », à trier et masquer comme
  les autres) : les films passés **cette semaine** (aujourd'hui et les 6 jours suivants, pas
  seulement aujourd'hui) près de l'appareil (`GET /cinemas/nearby/movies`, ceux de plus de cinémas
  d'abord, 20 cartes par `titlesByIdProvider`) ; « Voir tout » : **la grille de toutes les « Voir tout »**
  (`TitleListScreen`, liste `cinemas`, `nearbyMoviesPageProvider` : 20 films à la fois dans l'ordre de la
  rangée, sans filtres ; plus « Sorties », demande du développeur, 10/12/2026). **Cartes de la rangée**
  (demande du développeur, 10/12/2026 ; `Section.extras` → `PosterExtras`, `nearbyMovieExtras`) : la
  prochaine séance à la place de la date (`next_showtime` de l'API, `nextShowtimeLabel` : « Auj. 20:30 »,
  « Demain 14:00 », « Sam. 09:05 », en vert), en bas de l'affiche « Nouveau » (sorti il y a moins de
  7 jours) et « 3 cinémas » ; un appui ouvre la fiche **en haut, sans défiler jusqu'aux séances** (demande du
  développeur, 10/12/2026).
  **Seulement avec la position de l'appareil déjà autorisée** (`devicePositionProvider`,
  `DeviceLocator.locateIfAllowed` : ne demande jamais rien ; sinon, ni rangée ni section). Sur la
  **fiche d'un film**, section du même nom (`FilmCinemasSection`, `cinemas/film_cinemas.dart`, avant
  la distribution) : en `VxTabs`, **les jours où il passe** près de l'appareil (aujourd'hui et les 6
  suivants, `meta.dates` de l'API, `CinemasPage.dates`), le premier choisi, puis chaque cinéma qui
  le passe ce jour-là (`filmShowtimesProvider`, `GET /cinemas/nearby?tmdb_id=`, le plus proche d'abord, 20) :
  logo (`CinemaLogo` ; un appui ouvre son site, pas sur TV), nom, distance et adresse, puis les
  séances (`ShowtimeChip`) ; rien s'il ne passe pas près de l'appareil cette semaine ; un jour qui n'a
  plus de séance : `EmptyState` « Aucune séance ». Test : `test/cinemas_test.dart`.
- **Rangées « légères » de l'accueil** (tendances du jour, plateformes, chaînes, studios,
  langues : l'API les donne sans logo ni `summary`) : `_HomeRow` (`home_screen.dart`) demande les
  titres qui n'en ont pas **en une requête par rangée** (`titlesByIdProvider`, API
  `/catalog/titles`), quand la rangée est construite (près de l’écran) ; les cartes ont alors leur
  note et la grande image (TV) son logo et son résumé tout d'un coup, comme les autres rangées. `MediaItem.withDetails`
  complète un titre. Test : `test/home_tv_test.dart`.
- **Transition entre les pages** (demande du développeur) : un **fondu enchaîné « fade
  through »** (300 ms, `vxPageFade`, `VxPageTransition` dans `core/theme.dart`), sans glissement :
  la page qui part s'efface d'abord (les premiers 40 %), puis la nouvelle apparaît (de 30 % à la
  fin) en grandissant un peu (96 % → 100 %). Les deux pages ne sont jamais visibles l'une sur
  l'autre (l'ancien fondu les superposait : effet « double image », peu naturel). Le retour a
  exactement le même rythme (courbes inverses dédiées, `reverseCurve`). Le thème le règle pour
  toutes les plateformes (`pageTransitionsTheme` → `VxFadePageTransitionsBuilder`) : toute route
  `builder:` de go_router et tout `MaterialPageRoute`. Les onglets passent par `tab(state, …)`
  dans `router.dart`, qui renvoie une **`MaterialPage`** : une `MaterialPageRoute` n'anime sa
  sortie que sous une autre `MaterialPageRoute` (avec une `CustomTransitionPage`, la page
  quittée restait visible dessous). Ne pas ajouter d'autre transition. Test :
  `test/page_transition_test.dart`.
- **Champs de saisie : un seul style, celui de « Modifier le profil »** (demande du développeur,
  16/12/2026) : `VxField(label:, child: TextField(decoration: vxFieldDecoration(context, hint:, error:,
  counter:)))` (`core/widgets/form_field.dart`) : le nom en petites capitales au-dessus, un fond plein
  sans bordure, contour jade au focus ; **jamais `labelText`** (étiquette dans la bordure ; un test de
  `test/design_test.dart` le vérifie). Le thème (`inputDecorationTheme`) donne le même fond sans
  bordure aux champs sans décoration propre. Profil, listes, connexion par e-mail, changement
  d'adresse, numéro et code SMS, message envoyé avec un titre, commentaire d'une note.
- **Onglets et boutons d'en-tête : les mêmes partout** (demande du développeur, 02/12/2026) :
  tout onglet est **`VxTabs`** (`core/widgets/tabs.dart`), fait des puces des jours de « Sorties »
  (`FilterChipButton`, `core/widgets/chips.dart`, avec `FilterBar` ; `search/filter_bar.dart` les
  réexporte) : page de profil, « Affiches / Arrière-plans / Logos ». L'action qui confirme une page en haut
  (« Publier », « Enregistrer », « Continuer ») est **une coche blanche seule, sans fond ni rond, comme la flèche de retour**
  (**`VxConfirmButton`**, `core/widgets/page_header.dart`, le mot pour les lecteurs d'écran ; demande
  du développeur, 10/12/2026 : plus de `VxButton(dense: true)` avec un mot), jamais un texte seul ;
  **le nombre de caractères s'affiche sous un champ limité** (« 42/160 », `counterStyle` du thème :
  bio, commentaire et avis, commentaire d'une note, description et commentaires d'une liste, message
  envoyé avec un titre) ; une action sans mot est une icône (`VxHeaderAction`). Charte, § 7 et § 13.
- **Filtres et tri : le même système partout** (demande du développeur, 09/12/2026 ;
  `core/widgets/filter_menu.dart`) : en haut à droite de la page, **`FilterAction`** (« Filtrer »,
  vert quand un filtre est actif) ouvre `showFilterMenu` (une ligne par filtre, `FilterMenuItem` :
  « Genre : Drame », un appui ouvre son choix ; « Réinitialiser les filtres », qui garde l'ordre ;
  **le menu reste ouvert** après un choix, avec les nouvelles valeurs : seul un appui à côté ou Retour
  le ferme, demande du développeur, 09/12/2026) et
  **`SortAction`** (« Trier : … », `showSortMenu`). Recherche (`SearchFilterButton`,
  `SearchSortButton` ; plus de puces de types : toujours « Tout » ; rien pour Personnes et
  Comptes), « À voir », J'aime et titres vus, les miens et ceux d'un membre (le type dans « Filtrer »,
  tri « Ajoutés récemment », « Titre (A–Z) » : `SearchSort.title`, `labelFor(saved:)`),
  « Commentaires et avis » (« Afficher : Avec avis / Sans avis », « Note minimale »), « Mes avis »,
  « Mes listes » / listes d'un membre (« Trier » seul : `ListSort`, `sortedListsProvider`, API
  `sort`), « Voir tout » des rangées de l'accueil et des recommandations, films et séries d'une
  personne (`_FilteredTitlesPage` de `catalog/list_screen.dart` : filtres et tri par l'API,
  `SearchFilters.listQuery`, `SearchSortButton(ownOrder:)` : l'ordre de la liste d'abord ; « vus par tes
  amis » aussi, par l'API, et « Au cinéma près de chez vous », par l'appli, depuis le 10/12/2026), la
  page d'une liste (`ListDetailsScreen` : par l'appli, `filterAndSortTitles` de `search_filters.dart`,
  « Ordre de la liste » par défaut, chaque titre garde son numéro, `NumberedPosters(ranks:)`). Plus de rangée de puces de filtres (`SearchFilterBar` supprimé). Une nouvelle page filtrée
  suit la même règle.
- **Page ou onglet vide** (demande du développeur, 23/11/2026 : le design du « Fil d'actualité »
  vide, en un seul composant) : toujours **`EmptyState`** (`core/widgets/common.dart` : icône,
  titre, phrase et bouton facultatif, centrés, tailles TV) : fil, « Notifications », onglets d'une
  page de profil, pages de listes… Ne pas écrire d'autre message de liste vide. **Toujours centré
  comme « Page introuvable »** (demande du développeur, 02/12/2026) : dans une page qui défile, il
  prend la place qui reste sous lui à l'écran et s'y centre (mesurée une fois posé) ; `fill: false`
  quand quelque chose le suit (suggestions du fil, commentaires d'une liste). « Vu par », recherche
  de comptes ou de membres, commentaires d'une liste, premier lancement : `EmptyState` aussi. Seule
  exception : la ligne « Aucune … » d'une section de « Tout » dans la recherche (d'autres résultats
  sont sur la page).
- **Rangées de l'accueil : « Voir tout »** (demande du développeur) : à droite du titre de chaque
  rangée, une flèche (`SectionHeader(onSeeAll:)`, sans cercle depuis le 30/11/2026) ouvre la liste entière
  (`TitleListScreen`, `catalog/list_screen.dart`, `/browse/:type/:list?title=…`) : bouton retour,
  titre de la rangée, grille qui charge la page suivante en arrivant à la fin (`PagedGrid`, le
  même que la recherche ; API `/catalog/{type}/lists/{list}`, `titleListProvider`).
- **Nombre à gauche de « Voir tout »** (demande du développeur, 30/11/2026) :
  `SectionHeader(count:)` écrit, juste à gauche de la flèche (14, TV 21, texte secondaire), le nombre
  de ce que la page ouvre, **« 99+ » au-delà de 99** (`SectionHeader.formatCount`) ; **le nombre et
  la flèche forment un seul bouton** (« Voir tout : … », un anneau de focus autour des deux, une
  flèche simple, sans cercle) : rangées de l'accueil (`Section.total`), distribution, équipe et recommandations
  (`castCount`, `crewCount`, `recommendedCount`), films et séries d'une personne, résultats de la
  recherche par texte, sections d'un profil (avis, J'aime, vus, listes), avis d'un titre ; rien
  quand l'API ne le donne pas.
- **« Voir tout » de la fiche et de la page d'une personne** (demande du développeur,
  20/11/2026) : la même flèche sur « Vous pourriez aussi aimer »
  (`RecommendationsScreen`, `/title/:type/:id/recommendations`, paginé,
  `recommendationsProvider`), « Distribution » et « Équipe technique » (`CreditsScreen`,
  `/title/:type/:id/cast` et `/crew`, grille de `PersonCard`), « Connu pour » et
  « Filmographie » (`PersonTitlesScreen`, `/person/:id/movies` et `/person/:id/shows`, tous les
  titres, `personCreditsProvider`). Mêmes pages que « Voir tout » de l'accueil (`_SeeAllPage` :
  retour, titre, grille `PagedGrid` : **20 d'abord, les suivants en défilant**, voir « Pages de
  20 »). **La filmographie est une rangée horizontale** comme les autres (`PosterRow`, les 20
  titres que donne la page d'une personne, plus de grille sur la page). Test :
  `test/see_all_test.dart`.
- **Pages de 20** (demande du développeur, 24/11/2026 : « éviter les trop grosses requêtes ») :
  **toute liste longue se lit 20 éléments à la fois**, la page suivante quand la fin approche en
  défilant (`catalog/paging.dart` : `pageSize`, un provider par page comme `PagedGrid`,
  `PagedBuilder` / `watchPages`, `PagedFooter` (cercle ou « Réessayer » sous la liste),
  `LoadMoreOnScroll` et `LoadMoreSentinel` pour une liste construite d'un coup ; jamais de bouton
  « Afficher plus ») : « Voir tout » du catalogue, distribution, titres d'une personne, pages d'un
  membre (« À voir », J'aime, vus, avis, abonnés, abonnements, listes), mes listes (et
  « Ajouter à une liste »), « Mes avis » (l'API filtre le type et trie, `myReviewsProvider`),
  notifications, activité d'un profil, fil, commentaires, messages. Mes « À voir », J'aime et vus
  viennent de la synchro (tous sur l'appareil) : leurs fiches (`/catalog/titles`) sont demandées
  **20 titres à la fois**, au fil du défilement. Une recherche, un filtre ou un tri que l'API ne
  fait pas lit toutes les pages, **l'une après l'autre** (20 par requête). Tests :
  `test/see_all_test.dart`, `test/profile_screen_test.dart`, `test/tmdb_test.dart`.
- **Rangées à trier et masquer** (demande du développeur) : « Paramètres » → « Rangées de
  l’accueil » (`/profile/rows/home`, `RowsSettingsScreen`) : chaque rangée a « monter »,
  « descendre » (des boutons, pas de glisser-déposer : ils marchent à la télécommande) et
  « afficher / masquer », plus « Réinitialiser ». Réglage `RowPreferences` (ordre + rangées
  masquées, par clé `Section.key`), **gardé sur l'appareil, par profil** (`row_preferences.dart`,
  stockage protégé `vixeo.rows.home.<profil>` ; pas synchronisé : il faudrait un champ de profil
  côté API). Une rangée jamais placée (nouvelle liste) vient après les autres, affichée. Appliqué
  par `HomeScreen` (`visible`). « Continuer à regarder » et le carrousel ne sont pas concernés.
  Test : `test/row_preferences_test.dart`. **Pas de bouton sur l'accueil** (demande du développeur,
  30/11/2026) : la tuile « Rangées de l’accueil » est dans « Paramètres » → « Général ».
- **Page « Notifications »** (`/notifications`, `InboxScreen`, `features/notifications/inbox_screen.dart`
  et `inbox.dart` ; demande du développeur, 21/11/2026 ; API : `vixeo_backend/docs/social.md`) :
  **plus dans la navigation** (demande du développeur, 25/11/2026 : ni onglet ni rail) : une
  **cloche en haut à droite de la page « Profil », juste avant « ⋮ »** (`ProfileScreen`,
  toutes les tailles d'écran ; uniquement si le compte possède un pseudo : `socialAvailable`, la route
  mène alors à l'accueil), avec une **pastille** du nombre de non lues (`NavigationBadge`, « 9+ »
  au-delà ; lue « Notifications, 3 notifications non lues ») ; la page a son bouton retour. Pastille : `unreadNotificationsProvider` (`GET /notifications/count`),
  relue à l'arrivée de la navigation, à chaque changement de page (30 s au plus entre deux,
  `_UnreadWatcher` d'`AppShell`), au retour au premier plan et à l'arrivée d'un push du canal
  `social` ; **pas de minuterie**. La page : **tout dans une seule liste, sans sections** (demande
  du développeur, 23/11/2026 : ne pas séparer activité et prochains épisodes) : d'abord les
  demandes d'abonnement (compte privé : `AccountTile`, « Accepter » ✓ et « Refuser » ✕,
  `followRequestsProvider`), puis les prochains épisodes des séries « À voir » (le plus proche
  d'abord ; `_EpisodeTile` : image, série, « Saison 2, épisode 5 · Titre », « Demain à 21:00 » en
  vert ; `episodeCalendarProvider`, `GET /notifications/episodes`), puis ce qui s'est passé, le plus
  récent d'abord : l'activité des membres (`activityFeedProvider`, 20 par page, chargées en défilant :
  avatar (**contre le bord gauche**, demande du développeur, 09/12/2026), « **Max** vous suit. »,
  « … aime votre avis sur Dune. », « il y a 5 min », point vert sur le coin de l'avatar tant que non lue ; les demandes n'y sont pas une deuxième fois) mêlée aux épisodes sortis cette
  semaine (« Sorti hier »). Rien : l'`EmptyState` du « Fil d'actualité » (« Aucune
  notification »). Un appui ouvre la page du membre, mon avis (`ReviewScreen`) ou la série. **Ouvrir la page lit tout** (`POST /notifications/read`, après le
  premier chargement ; les points restent jusqu'à la visite suivante). Dates en français :
  `episodeWhen`, `timeAgo`, `dayLabel`. Test : `test/inbox_test.dart`.
- **« Te suit »** (demande du développeur, 01/12/2026 ; API : `follows_you`) : un seul composant,
  **`FollowsYouBadge`** (`social/profile_view.dart` : petite pastille grise), après le @pseudo d'un
  membre qui suit le profil actif : en-tête d'un profil, comptes (`AccountTile` : abonnés,
  abonnements, recherche, via `FollowsYouLine` ; lu « Max, @max, te suit ») et « Vu par » de la
  fiche (**les mêmes `AccountTile`**, la note du membre à droite, `trailing` : « ★ 4/5 » ou « Vu » ;
  demande du développeur, 02/12/2026). Test : `test/profile_screen_test.dart`.
- **Compte privé, réseaux sociaux, J'aime** (`features/social`, demande du développeur,
  21/11/2026, comme Twitter ; API : `vixeo_backend/docs/social.md`) : **« Biographie »** (160
  caractères au plus), **« Réseaux sociaux »** (un champ par réseau, `SocialNetwork` : Instagram, Facebook, X,
  TikTok, YouTube, site web ; **plus de Letterboxd** (supprimé le 11/12/2026, demande
  du développeur), **ni de Threads ni de Bluesky** (16/12/2026) ; ne pas les réintroduire ; les notes Letterboxd de « Notes » restent) ; le pseudo ou l'adresse, l'API garde le
  pseudo ; champ vidé = retiré) sont dans **« Modifier le profil »** (**« Compte privé »** dans
  « Paramètres » → « Confidentialité » depuis le 01/12/2026)
  (`ProfileEditorScreen`, « ⋮ » → « Modifier mon profil » de la page « Profil » ; demande du
  développeur, 25/11/2026 : plus de pages à part dans « Paramètres »), envoyés avec le reste par
  `PUT /profiles/{id}` (`bio`, `social_links`, `is_private`). En-tête du profil (`ProfileHeader`) : cadenas
  après le nom d'un compte privé, puis les réseaux en bas de l'en-tête (`SocialLinkChip` : **l'icône
  seule** dans un rond, **à la ligne quand la place manque** (`Wrap`, plus de défilement, 10/12/2026), lue « Instagram : @pseudo » ; demande du
  développeur, 01/12/2026 ; ouvre la page dans le navigateur ; sur TV, affichés seulement). Page d'un membre
  privé qu'on ne suit pas (`can_view` faux) : en-tête et compteurs seulement, carte « Ce compte est
  privé », abonnés / abonnements non cliquables, aucune liste demandée. Bouton (`_FollowButton`,
  `FollowStatus`) : « Suivre » → abonné tout de suite (compte public) ou **demande** (« Demande
  d'abonnement envoyée à @max ») ; **comme Twitter** (demande du développeur, 07/12/2026) :
  « Suivre en retour » quand le membre me suit (`followsYou`), « Abonné » une fois abonné (un appui
  demande « Ne plus suivre @max ? »), « Demande envoyée » (un appui la retire). **Mes demandes
  d'abonnement** : une ligne en haut de mes « Abonnés » (`_MyConnectionsActions`, avec leur nombre)
  ouvre `FollowRequestsScreen` (`/profile/follow-requests`, ✓ / ✕ : `FollowRequestRow`, la même ligne
  que « Notifications ») ; en haut de mes « Abonnements » : « Retrouver mes amis »
  (`FindFriendsScreen`) ; **pas de « Inviter des amis »** (retiré, demande du développeur, 07/12/2026). **J'aime** : cœur à droite de l'avis d'un autre membre
  (`ReviewLikeButton`, `reviewLikesProvider` : affiché tout de suite, gardé par id d'avis, remis
  en cas d'échec), avec le nombre ; mes avis montrent leur nombre
  de J'aime (pas de cœur). Push : réglage « Activité » (`SocialAlertsSetting`, activé par défaut,
  par profil sur l'appareil, `social` de `PUT /push/device`), canal Android `social`. Tests :
  `test/profile_screen_test.dart`, `test/notifications_test.dart`, `test/inbox_test.dart`.
- **Notifications** (`features/notifications`, « Paramètres » → « Notifications »,
  `/profile/notifications` ; API : `vixeo_backend/docs/notifications.md` ; demande du développeur :
  **un serveur de push**, l'appli ne programme rien) : **Firebase Cloud Messaging**
  (`firebase_messaging`, `PushMessaging` / `FirebasePushMessaging`). Firebase est configuré par
  les ressources Android écrites au build depuis les secrets `FIREBASE_*` (`build.gradle.kts`,
  `docs/android-release.md` § 6 ; **pas de `google-services.json`** dans le dépôt ; il faut les
  quatre, la CI nomme ceux qui manquent) ; sans eux, pas de jeton : la page dit « Cette version de
  l'appli ne reçoit pas encore les notifications… » ; serveur sans `FCM_CREDENTIALS` : « Le
  serveur n'envoie pas encore de notifications. ».
  **Identifiant d'installation Firebase** (FID, firebase_messaging 17, le 23/11/2026 : `getToken` /
  `onTokenRefresh` dépréciés et retirés) : `FirebasePushMessaging.installationId()` écoute
  `onRegistered` **avant** d'appeler `register()` (la réponse arrive par ce flux, comme chaque
  changement : `installationIdChanges` → inscription forcée) ; Android a besoin du meta-data
  `firebase_messaging_installation_id_enabled` du manifeste ; le serveur envoie avec
  `message.fid`. **Pas encore essayé sur un appareil.**
  `PushRegistration` donne le FID à l'API (`PUT /push/device` : `fid`, profil actif, réglages
  « Nouveaux épisodes » et « Activité », `utc_offset`) au lancement, au retour au premier plan (6 h
  au plus entre deux envois identiques), quand la session, le profil, un réglage ou le FID change
  (`NotificationsGate`, dans le `builder` de `MaterialApp.router`, sous `UpdateGate`) ; la
  déconnexion supprime l'inscription côté serveur. Réglage « Nouveaux épisodes » par profil **sur
  l'appareil** (`EpisodeAlertsSetting`, `LocalStore`, désactivé par défaut) ; l'activer pose la
  question du système (Android 13+) ; refusé : carte « Notifications bloquées » et « Ouvrir les
  réglages ». « Envoyer une notification de test » : le serveur l'envoie
  (`POST /push/device/test`). **Pas de liste des prochaines alertes** (demande du développeur).
  Une notification reçue appli ouverte est affichée par l'appli (`flutter_local_notifications`,
  `SystemNotifications`, canaux Android `episodes` et `general` créés au lancement) ; un appui
  ouvre `data.path` (aussi quand la notification lance l'appli). Icône
  `drawable/ic_notification.xml` (gardée par `raw/keep.xml`), couleur `values/colors.xml`,
  désucrage Java activé (`build.gradle.kts`). **Windows (pas de FCM) : canal temps réel**
  (demande du développeur, 23/11/2026) : `PushTransport` (`pushTransportProvider` : `firebase`,
  `realtime` sur Windows avec une clé Reverb, sinon `none` → une phrase) ; l'appli s'inscrit avec
  `platform: windows` sans FID, garde l'`id` de la réponse (`pushDeviceProvider`) et écoute
  `private-push-devices.{id}` (`realtimeNotificationsProvider`, ouvert tant que l'appli tourne) ;
  chaque événement `notification` (`PushNotification.fromRealtime`) est affiché comme un push reçu
  appli ouverte (notification Windows : `PluginNotifications`, AppUserModelID `Vixeo.Vixeo`,
  icône `assets/images/app_icon.png` ; un clic ramène la fenêtre devant) ; la page dit « Sur
  Windows, les notifications arrivent tant que Vixeo est ouvert. ». Rien appli fermée (pas de
  MSIX). Les tests passent par `FakePush`, `FakeNotifications` et `FakeSocket`
  (`test/notifications_test.dart`, `test/realtime_fakes.dart`).
- **Plug-ins façon Nuvio** : supprimés le 27/11/2026 (page, dépôts, moteur JavaScript, sandbox, exécution et tests). Ne pas les réintroduire. Le catalogue TMDb en est indépendant.

- **Messagerie** (`features/messages`, le développeur, 22/11/2026, comme Instagram ; API :
  `vixeo_backend/docs/messagerie.md`) : **une entrée à part de la navigation** (demande du
  développeur, 23/11/2026 : pas dans le « Fil d'actualité »), onglet du téléphone et entrée du rail
  **« Messages »** après « Recherche » (`ConversationsScreen`, `/messages` ; uniquement si le compte possède un pseudo :
  `socialAvailable`, la route mène à l'accueil) : `VxPageHeader` avec « Créer un groupe » à droite
  du titre (`VxHeaderAction`) et « Écrire à un membre… » (recherche des comptes,
  `MemberSearchResults`), les
  **demandes reçues** (« Accepter » ✓ / « Refuser » ✕) puis les conversations (avatar ou icône du
  groupe, « Vous : … », date, pastille des non lus). **Pastille de la navigation** sur « Messages »
  (onglet et rail, comme « Notifications » : `NavigationBadge`, « 9+ » au-delà de 9, lue
  « Messages, 12 messages non lus ») : `unreadMessagesProvider` (`GET /messages/count` : messages
  des autres non lus dans toutes les conversations, demandes reçues comprises), relue avec celle
  des notifications (`_UnreadWatcher` : arrivée de la navigation, changement de page à 30 s au
  plus, retour au premier plan), à l'arrivée d'un push du canal `social`, après la lecture d'une
  conversation et le refus d'une demande ; pas de minuterie. Une conversation (`ConversationScreen`,
  `/messages/:id`, sans la barre d'onglets) : en-tête (retour, nom : la page du membre ou
  « Gérer le groupe », focus à l'arrivée ; options : « Voir le profil », « Bloquer » /
  « Débloquer »), messages (liste inversée, les plus anciens chargés en remontant, jour au-dessus
  du premier message d'un jour, nom de l'expéditeur dans un groupe, mes bulles à droite en vert à
  16 %, ✓ / ✓✓ lu), photo (téléchargée avec le jeton, `attachmentBytesProvider`, gardée 5 min ;
  un appui l'ouvre en plein écran) ou vidéo (icône et taille) ; **appui long ou touche menu** sur un
  message : **« Infos »** (le mien : quand il a été envoyé, distribué et lu, demande du développeur,
  30/11/2026 ; `showMessageInfo`, `message_info.dart`, `messageInfoProvider`,
  `GET /messages/{id}/{message}/info`, relu à chaque changement de la conversation : « Envoyé »,
  « Distribué », « Lu » avec « Aujourd’hui à 14:05 » (`receiptTime`) ou « Pas encore » ; un groupe :
  « Lu par », « Distribué à », « Pas encore distribué », chaque membre avec son heure ; feuille du
  bas sur téléphone, fenêtre ailleurs ; un message distribué quand l'appli du destinataire lit ses
  conversations), « Copier le texte », « Supprimer pour tout le monde » (le mien), « Signaler le
  message » (celui d'un autre) ; en bas, le champ,
  le trombone (photo / vidéo, `file_picker`, 100 Mo au plus ; pas avant l'acceptation d'une
  demande) et « Envoyer » ; une demande reçue : « Accepter » / « Refuser » à la place. Groupes :
  `NewGroupScreen` (`/messages/new-group` : nom, membres cherchés et choisis) et
  `GroupSettingsScreen` (`/messages/:id/group`, `InfoPage` : nom, membres, transmettre
  l'administration, retirer, ajouter, « Quitter le groupe »). Page d'un membre : bouton rond
  « Envoyer un message » à côté du bouton principal (`ProfileHeader(onMessage:)`). État :
  `ConversationController` (`conversationProvider(id)`, relu à chaque changement annoncé, messages
  marqués lus quand ils s'affichent), `inboxProvider` (invalidé après une lecture, un envoi, une
  réponse). **Temps réel : `Realtime`** (`core/api/realtime.dart`, `realtimeProvider` de
  `auth/session.dart`, un par session et profil) : **une seule** WebSocket vers Laravel Reverb
  (protocole Pusher, `REVERB_*` de `--dart-define`, variables de la CI), ouverte tant qu'un canal
  est écouté, un canal privé par sujet (`events(canal)`, autorisé par
  `ApiClient.authorizeBroadcasting`) : une conversation affichée (`conversationChannel(id)` =
  `private-messages.{id}`) ou les notifications de Windows (`private-push-devices.{id}`, voir
  « Notifications ») ; reconnexion (1 s, 2 s… 30 s) puis `resync` ; sans clé Reverb, rien ne
  s'ouvre (la page relit la conversation après chaque action). Dates de l'API en ISO 8601 avec fuseau, affichées en heure
  locale. Confirmations : `showVxConfirm` (`core/widgets/choice.dart`). Test : `test/messages_test.dart`.
- **Réseau social des films et séries** (`features/network`, demande du développeur, 23/11/2026 :
  « comme Twitter mais sans tweet de texte » ; API : `vixeo_backend/docs/social.md`,
  `docs/moderation.md`) : **toute publication porte sur une œuvre** (avis, visionnage, J'aime,
  liste), la conversation est dans les commentaires.
  - **Navigation du téléphone** : Accueil · Sorties · Fil d'actualité · Recherche · Messages · Profil
    (icônes seules ; « Notifications » (cloche) et « ⋮ » (dont « Paramètres ») en haut de la page
    « Profil », boutons ronds). Tablette, ordinateur et TV : le rail, avec « Paramètres » en plus.
    **Pas de « Fil d'actualité » ni de « Messages » sur TV** (la TV sert à regarder ; ce qui aide à
    choisir est sur la fiche).
  - **« Fil d'actualité »** (renommé de « Fil » le 23/11/2026, demande du développeur ; **plus d'onglets** : « Filtrer » en haut à droite, « Afficher : Pour toi / Abonnements », vert sur « Abonnements », 09/12/2026 ;
    `FeedScreen`, adresse `/feed`) : il montre **les avis, les titres vus, les J'aime et les listes**
    (demande du développeur, 23/11/2026) ; **deux fils** (choisis par « Filtrer ») :
    **« Pour toi », par défaut** (`feedProvider(FeedTab.forYou)`, `GET /social/feed/for-you?page=` :
    avis et listes de tout le réseau, titres vus et aimés des comptes suivis, classés par l'API) et
    **« Abonnements »** (`feedProvider(FeedTab.following)`, `GET /social/feed?before=` : avis
    (`ReviewPost`), listes (`ListPost`), titres vus et aimés regroupés (`TitlePost`, `FeedTitle` =
    `FeedWatched` / `FeedLiked`) des comptes suivis ; **toutes au format d'une liste** (demande du
    développeur, 16/12/2026) : le membre et la date en haut (`MemberLine`), la grande image du titre
    (image de fond, sinon affiche, `SlantedImages`, format `ListCardFrame.aspectRatio`), son nom, une
    ligne « Aimé · Film · 10 déc. 2026 » / « Vu par Léa et Max · Série · … », **sans cœur ni commentaires**
    (16/12/2026) ; un avis y montre le texte de son commentaire noté et ouvre ce commentaire (`titleCommentId`) ; un avis : même image, puis étoiles et texte) ; la page suivante en arrivant à la fin ; « Comptes à suivre » (`SuggestionCard`,
    `GET /social/suggestions`, « 82 % de goûts en commun ») après le 3ᵉ élément, ou seuls quand
    l'onglet est vide. Pas de bouton « Messages » (il a son onglet).
  - **Avis** : un avis a sa page (`ReviewThreadScreen`, `/reviews/:id`) avec ses **commentaires**,
    **les mêmes que ceux d'un titre** (`CommentsFeed`, voir « Commentaires façon Bingers » ; l'avis
    en tête de la page ; `CommentsSection` ne sert plus qu'aux listes) ; un avis ou un commentaire avec spoilers est caché derrière « Contient des spoilers ·
    Afficher » (`SpoilerText`), sauf pour son auteur ; la page de note a aussi
    « Contient des spoilers » (`MyRating.spoilers`, `contains_spoilers`). **Plus de page « Avis »
    d'un titre** (`TitleReviewsScreen`, `/title/:type/:id/reviews` supprimés, demande du développeur,
    09/12/2026) : « Commentaires et avis » la remplace (voir « Commentaires façon Bingers »).
  - **Listes** (demande du développeur, 23/11/2026 : « À voir » et les listes fusionnées) :
    **« À voir »** (anciennement « À voir » : le groupe `favorite` de la synchro,
    `LibraryState.toWatch`) est **la première des listes**, **jamais supprimée**, sans titre ni
    description à choisir, triée par date d'ajout (`WatchlistCard`, `profile_sections.dart` ; page
    `MyListScreen`, **`/lists/watchlist`**, celle d'un membre `/member/:username/watchlist`). Les autres listes (`ListDetailsScreen`, `/lists/:id` ;
    `ListEditorScreen`, `/lists/new?item=movie:550`, `/lists/:id/edit`) : **un titre et
    une description**, jusqu'à 100 titres **dans l'ordre choisi**, numérotés (idées : « Top 10 de
    2026 »… ; **plus de type « top 10 » / « liste »** : un « Top 10 » est une liste comme les
    autres), titres choisis par `pickTitle` et rangés avec « monter » / « descendre » / « retirer »
    (des boutons : télécommande) ; J'aime (`ListLikeButton`), commentaires.
  - **Listes façon Bingers** (demande du développeur, 15/12/2026 ; API : `vixeo_backend/docs/social.md`) :
    carte `ListCard` / `ListCardFrame` (`network/widgets.dart`) = bannière `ListBanner` (`banner_url`
    choisie, sinon `SlantedImages` : les images de fond `backdrops` des 3 premiers titres coupées en biais,
    `SlantClipper`, aussi dans les stories), nom, « 5 séries • 1 film » (`listCount`, `movies_count` /
    `shows_count`) ; page de profil : une rangée de cartes (`ProfileListsSection`, « À voir » d'abord,
    `WatchlistCard`, puis un « + » en pointillés pour moi) ; « Mes listes » : grandes cartes l'une sous
    l'autre ; « Listes en tendance » : les mêmes cartes avec l'auteur ; le fil : `ListPost` avec la
    bannière. **Page d'une liste** (`ListDetailsScreen`) : `VxFloatingBar` (retour, « Filtrer », « Trier »,
    « ⋮ »), bannière, nom en grand, résumé (« Ouverte aux ajouts de tous »), auteur, description, J'aime,
    titres numérotés, commentaires ; vide : « Pas encore de titre dans cette liste. » au milieu ;
    **« + Ajouter des titres »** (bouton blanc fixé en bas, `SocialList.canAdd` : la mienne, ou ouverte à
    tous) ouvre `ListAddTitlesScreen` (recherche, filtres et tri, seulement le type de titres de la liste ;
    « + » ou coche par titre, envoyé tout de suite, retrait de ce que je peux retirer, `removable`).
    **« Créer une liste » / « Modifier la liste »** (`ListEditorScreen`) : « BANNIÈRE » (crayon :
    « Automatique », « Depuis un film ou une série » puis une de ses images de fond (`BannerImagePicker`,
    `banner` + `banner_image`) ou « Importer une photo » (`chooseProfileImage(FramingShape.banner)`, 1,8:1,
    envoyée après l'enregistrement, `uploadListBanner` ; retirée par `deleteListBanner`)), « NOM »,
    « DESCRIPTION », coche en haut à droite (`VxConfirmButton`) ; en modifiant, les titres à ranger ; **plus
    de type de titre ni d'« ajouts de tous »** dans l'appli (demande du développeur, 15/12/2026 ; l'API les
    garde). **Page d'une liste, suite** (même jour) : en-tête « Liste » (`VxPageHeader`) avec Modifier,
    Partager (`ListShareButton` : Partager via…, Envoyer à un ami, Copier le lien `share_url`
    `vixeo.app/lists/12`, Partager en image) et Supprimer (`deleteList`), « ⋮ » pour la liste d'un autre ;
    le nom puis la description ; « Filtrer » / « Trier » au-dessus des titres. « Mes listes » : « + » à
    gauche de « Trier ». Tests : `test/network_test.dart`,
    `test/profile_screen_test.dart`.
  - **« Ajouter à une liste »** (demande du développeur, 23/11/2026 : choisir la liste) : le bouton
    marque-page d'un titre (`FavoriteButton`, fiche, grande image, appui long sur une carte :
    `addToList`) ouvre `showAddToList` : **« À voir » en tête** puis mes listes (une coche par liste
    qui a le titre, `GET /social/lists?item=`), et « Nouvelle liste » ; alertes « Ajouté à « À
    voir » », « Retiré de « Mon top » »… Sans listes à soi (pas encore de pseudo :
    `listsAvailable`), le bouton ajoute à « À voir » ou en retire directement. Fiche : aussi
    « Envoyer à un ami » (`recommendToFriend` : une conversation ou un membre, `share` de
    `POST /messages/{id}` ; la bulle montre la carte, `SharedCard`, un appui l'ouvre).
  - **Stories de l'activité, comme Instagram** (demande du développeur, 10/12/2026 : à la place de
    l'onglet « Activité ») : un appui sur l'avatar d'un profil (`ProfileHeader(onAvatarPressed:,
    hasStory:)`, anneau en dégradé jade quand `activityProvider` a quelque chose ; membre privé qu'on
    ne suit pas : rien) ouvre `ActivityStoryScreen` (`network/activity_story.dart`,
    `openActivityStory`, poussée par le `Navigator` **racine** : par-dessus la barre d'onglets, sans
    adresse ; ✕ (une croix blanche seule, ni rond ni fond) sur la ligne de l'avatar, du nom et de la date, tout à droite ; un bouton de la page ferme les stories puis
    ouvre la page) ; **vues gardées dans le compte** (demande du développeur, 19/12/2026 :
    `POST /social/stories/seen` à chaque story montrée, `story_seen` de l'« Activité » et `seen` de
    `GET /social/stories` ; `seenStoriesProvider` garde en plus ce que l'appareil a montré,
    `vixeo.stories.seen.<profil>.<pseudo>`, les 300 dernières) : anneau vert seulement s'il reste une
    action pas vue (`hasUnseenStoriesProvider`), et les stories reprennent **là où on s'était arrêté** :
    la plus ancienne pas encore vue (depuis le début quand tout est vu) ; une action par page (liste créée,
    avis, titre vu, titre aimé), **dans l'ordre où elles ont eu lieu : la dernière est la plus récente**
    (demande du développeur, 19/12/2026, comme Instagram ; `storyItems` : les 20 dernières actions,
    la plus ancienne d'abord), 6 s chacune (barres en haut) ; appui à droite
    ou Droite : la suivante, à gauche ou Gauche : la précédente, appui long : pause, glisser vers le bas
    ou ✕ : fermer ; fond flouté de l'image ; « A CRÉÉ UNE LISTE » / « A VU » / « AIME » / « A DONNÉ SON
    AVIS » (« Vous avez… » pour moi), le titre, l'image (une liste : ses couvertures coupées en biais),
    la description, les étoiles ou la date (avis avec spoilers : `SpoilerBlur`), un bouton blanc
    (« Ouvrir la liste », « Voir l’avis », « Voir la fiche »). Chez un membre (pas sur TV) : « Écrire à
    … » (message avec la carte de l'action, `share`) et le cœur (J'aime de la liste, de l'avis ou du
    titre).
  - **Page de profil** (`ProfileView`) : **plus d'onglets** (demande du développeur, 16/12/2026) :
    sous l'en-tête, **une carte « Statistiques » compacte** (`ProfileStatsCard`, `profile_statistics.dart` ;
    une rangée depuis le 16/12/2026, « trop grande » : l'emoji du premier style dans un rond jade, puis
    « 3 mois 21 j 9 h de visionnage », « 96 films · 52 séries · 1 214 épisodes », « Cinéphile · Top 3 % »,
    une flèche ; depuis toujours ; rien pour un membre qui n'a rien vu ; TV : le focus d'arrivée de ma page), qui ouvre **la page des statistiques** (`StatisticsScreen`,
    `/profile/statistics`, `/member/:username/statistics` ; « Mes statistiques » / « Statistiques ») :
    en haut à droite **« Filtrer »** (le système commun : « Période » : depuis toujours par défaut,
    cette semaine, ce mois-ci, cette année, une des 4 années passées ; « Contenu » : films et séries
    par défaut, films, séries ; API `period`, `type`, `year`), puis la carte de la période (temps de
    visionnage, films, séries, épisodes du contenu choisi), les styles, « En chiffres », « Jour par
    jour » ou « Mois par mois » (`timeline` de l'API), genres, jours, heures, décennies, notes, séries
    les plus regardées ; ensuite les sections du profil l'une sous l'autre. Avant : deux onglets « Profil · Statistiques » (l'onglet
    « Activité » remplacé par les stories, 10/12/2026 ; avant : trois onglets « Profil · Activité · Statistiques »**
    (demande du développeur, 07/12/2026 : « des sections plutôt que des onglets » ; avant : cinq
    onglets Activité · Listes · Avis · Aimés · Vus). **Profil** : les sections l'une sous l'autre :
    listes (« À voir » puis les listes), les 3 derniers avis, la rangée des J'aime et celle des titres
    vus (`ProfileTitlesSection` / `ProfileReviewsSection(compact: true)` : une section vide montre son
    titre et une phrase). **Statistiques** (`ProfileStatisticsSection`, `profile_statistics.dart`,
    `GET /social/profiles/{pseudo}/statistics?year=`) : **un bouton pour filtrer** (`FilterChipButton`
    « Depuis toujours », par défaut, ou une des 5 dernières années, `showVxChoice` « Période » ; plus
    d'onglets d'années, demande du développeur, 07/12/2026) ; **les styles du spectateur, comme
    Bingers** (« Mes styles » : `ViewerStyle`, `styles` de l'API : « Cinéphile » quand on regarde plus de
    films que de séries, « Oiseau de nuit »… chacun avec **« Top 3 % des utilisateurs de Vixeo »**,
    `_StyleCard`, le mieux placé en dégradé jade), les chiffres (temps de visionnage, films, séries,
    épisodes, avis, note moyenne sur 5, revus, J'aime ; **plus de jours actifs ni de jours de suite**),
    mois par mois, genres, jours de la semaine, heures, décennies, notes données, séries les plus
    regardées ; **plus de « Mes mieux notés » ni de bilan de l'année** (`YearStatsScreen`,
    `/profile/year-review` et l'image « Mon année » supprimés, 07/12/2026) ; rien : `EmptyState`. Plus bas,
    l'ancienne description des onglets : **plus de « Journal »**
    (supprimé le 23/11/2026, ni page ni adresse). **Activité** (`ProfileActivitySection`,
    `activityProvider`, `GET /social/profiles/{pseudo}/activity`) : « la liste de tes actions avec
    la date » : avis, listes, titres vus et aimés sous leur jour (« Aujourd’hui », « Mercredi
    12 mars 2025 »), chacun avec son heure (`ActivityRow`), 20 par page en défilant. **Listes** :
    « À voir » puis les listes (`ProfileListsSection`, « Nouvelle liste »). **Avis** : les 10
    derniers. **Aimés** : grille des J'aime (`ProfileTitlesSection(grid: true)`). **Vus** : « Mon année 2026 » et grille des titres vus (`LibraryState.watched`, un
    membre : `socialWatchedProvider`, `GET /social/profiles/{pseudo}/watched` ; le bouton de l'année
    seulement s'il y a des titres vus). **Un onglet vide** montre l'`EmptyState` du « Fil
    d'actualité » (icône, titre, phrase ; demande du développeur, 23/11/2026). **Plus de « Mes 4
    favoris »** (supprimé le 23/11/2026, et `pinned_titles` côté API) ; un membre : « ⋮ » (liste
    déroulante `showVxMenu` : masquer du fil, bloquer, signaler : `showMemberMenu`) et « 82 % de goûts en commun »
    (`ProfileHeader(compatibility:)`).
    **Plus de bilan de l'année** (supprimé le 07/12/2026) ; **« Partager en image »** d'un avis ou d'une liste
    (`StoryScreen`, format story 1080 × 1920 : feuille de partage d'Android, dossier
    Téléchargements sur Windows ; pas sur TV).
  - **Commentaires façon Bingers** (demande du développeur, 30/11/2026 puis 01/12/2026 d'après des
    captures de Bingers ; `title_comments.dart`, `title_comments_screen.dart`,
    `comment_composer_screen.dart` ; API : `vixeo_backend/docs/social.md`) : **le même système pour
    un film ou une série et pour un avis** (`CommentsFeed(target: CommentTarget.title / .review)`).
    **« Commentaires et avis »** (demande du développeur, 09/12/2026 : la ligne « Avis » et sa page
    supprimées) sous le résumé de la fiche (avec leur nombre, `TitleSocial.commentsCount`)
    ouvre `TitleCommentsScreen` (titre « Commentaires et avis » ; **une note facultative** dans la page
    pour écrire, `_RatingPicker` : « Votre note (facultatif) », 5 étoiles par demi-étoiles, « Retirer »,
    sur un commentaire du titre seulement, ni réponse ni commentaire d'avis ; l'API en fait aussi la
    note de mon avis, `TmdbRatings.refreshAfter` ; les étoiles sur le commentaire, `rating`, `StarRow` ;
    dans « Filtrer », **« Afficher : Les deux » (par défaut, demande du développeur, 09/12/2026) / « Avec avis » / « Sans avis »** (`CommentReviews`, `reviews` de
    l'API) et, avec avis, **« Note minimale »** (1 à 5 étoiles, `min_rating`) ; le tri ajoute
    « Meilleures notes » et « Moins bonnes notes » avec avis, `CommentSort` ; **la première étoile
    collée à gauche**, `RatingStars(alignment:)`. **Ces avis remplacent les anciens** (même jour) :
    le bouton « Noter » de la fiche (`RateTitleButton`) ouvre cette page pour écrire, ma note déjà
    choisie (`openCommentComposer(rating:)`, « Avis publié » ; sans pseudo ou sur TV : la page
    « Noter » d'avant) ; « Mes avis » / « Ses avis » de la page de profil et leurs pages (`/reviews`,
    `/member/:username/reviews`) montrent **les commentaires notés** (`member_reviews.dart` :
    `ProfileTitleReviewsSection`, `MemberReviewsScreen`, `ReviewCommentRow` : affiche **de la hauteur du texte à côté** (16/12/2026), titre, étoiles,
    le texte **sur une ligne** puis « … » (10/12/2026 ; sans texte : « Aucun commentaire » en gris, 17/12/2026), **ses commentaires, J'aime et vues** (`_ReviewCounts`), un appui ouvre le commentaire ; **en haut à droite de la page, « + »** (mes avis seulement : noter un film ou une série, `AddTitlesScreen` « review », 19/12/2026), **« Filtrer »** (type, genre parmi `meta.genres`, note, années ; `ReviewFilters`) **et « Trier »** (`ReviewSort` : récents, anciens, notes, date de sortie, commentaires, J'aime, vues ; demande du développeur, 09/12/2026) ; `memberReviewsProvider`, API
    `/social/profiles/{pseudo}/title-reviews`). **L'ancien système d'avis n'existe plus pour les
    films et séries** (demande du développeur, 09/12/2026) : l'API a recopié les anciens avis en
    commentaires notés ; **une note seule suffit à publier** ; **un seul avis par titre, modifiable** (demande du développeur, 09/12/2026) : « + » demande « Un avis » ou « Un commentaire » (`showVxChoice`) ; un avis demande sa note, un commentaire n'en a pas ; « Un avis », « Noter », la fin de lecture et le premier lancement passent par `openReviewComposer` (`GET …/my-review` : le mien est modifié, `CommentComposerScreen(editing:)`, `PUT /social/title-comments/{id}`, « Enregistrer » ; sinon écrit) ; « … » de mes commentaires : « Modifier mon avis » / « Modifier le commentaire » (pas de nouvelle photo en modifiant, un GIF oui) ; la fin de lecture (film, série) et le
    premier lancement ouvrent aussi la page pour écrire ; la page « Mes avis » à filtres
    (`ReviewsScreen`, `reviews_screen.dart`) et `ProfileReviewsSection` sont supprimées. Restent :
    sans pseudo ou sur TV, la page « Noter » d'un titre ; plus de notes d'épisodes depuis le 19/12/2026.) (`/title/:type/:id/comments?title=`, **sans le nom du titre**, demande
    du développeur, 02/12/2026 ; les GIF **s'animent tout seuls**, `NetImage(animated: true)`) ; la page d'un avis montre
    l'avis puis ses commentaires. En-tête « Commentaires » avec **le tri à droite** (icône filtre,
    `showVxChoice` : « Populaires » / « Récents »), puis, dans « Filtrer » (plus d'onglets, demande du
    développeur, 09/12/2026), **« Comptes : Tous / Abonnements »** (« Abonnements » = les comptes suivis
    et les miens, `filter=following`), les
    commentaires 20 par 20 **l'un sous l'autre, séparés par un trait** (`CommentPost` : avatar, nom
    et date, « … », le texte avec ses **mentions** « @pseudo » en vert (`MentionText`, un appui ouvre
    la page du membre ; l'API notifie le membre mentionné, `title_comment_mention`) ; **« Traduit depuis l’anglais · Afficher l’original »** quand l'API l'a
    traduit (DeepL, `translation`, `language`, `translatedFrom`) ; **la photo ou le GIF**
    (`CommentMedia`, coins arrondis, sa forme gardée, « GIF » dans un coin ; un appui l'ouvre en
    grand sur le fil, `openCommentMedia`) ; avec spoilers, texte et image derrière « Contient des
    spoilers · Afficher » sauf pour l'auteur (**floutés**, « Spoiler · Afficher » par-dessus, un appui les montre : `SpoilerBlur`, demande du développeur, 10/12/2026) ; puis le cœur et ses J'aime, « Répondre » **avec le
    nombre de réponses** et **les vues** (`viewsCount`, icône de graphique ; demande du développeur,
    09/12/2026, comme Twitter ; **« 0 » écrit aussi**, `CountAction(showZero: true)`), et
    **« Partager »** (feuille : « Partager le lien » `share_url` `vixeo.app/comments/{id}`,
    « Envoyer à un ami » (carte `comment` dans les messages, `SharedCard`) et « Partager la carte »
    (`StoryContent.comment`) ; pas sur TV)). **« … »** (feuille sans titre, comme Bingers) :
    « Masquer le commentaire » (pour moi seulement, `PUT /social/title-comments/{id}/hide`),
    « Signaler », « Bloquer l’utilisateur » (rouge, `blockMember` : tous ses commentaires partent) ;
    le mien, ou un commentaire de mon avis : « Supprimer le commentaire ». **« + »** en bas à droite
    (`WriteCommentButton`, dégradé jade ; pas sur TV) ouvre **une page pour écrire**
    (`CommentComposerScreen`, `openCommentComposer`, poussée par le `Navigator` : pas d'adresse) :
    « ✕ » et « Publier » (actif dès qu'il y a un texte, une photo ou un GIF) en haut, **plus de
    carte sur les spoilers** (demande du développeur, 02/12/2026), le texte (500 caractères ; en
    tapant « @le », les comptes à mentionner au-dessus des outils, `_MentionSuggestions`,
    `mentionQueryAt`), la photo ou le GIF choisi (« ✕ » pour le retirer), et en bas la photo
    (`file_picker`, JPEG / PNG / WebP, 8 Mo au plus ; pas sur TV), **« GIF »** (`GifPickerScreen` :
    tendances puis recherche dans GIPHY **par l'API** `GET /social/gifs`, grille 24 par 24,
    « Powered by GIPHY » en bas, exigé par GIPHY) et « Spoilers » ; partir avec un brouillon
    demande **« Abandonner le commentaire ? »** (« Votre brouillon et vos pièces jointes seront
    perdus. », « Abandonner » / « Continuer à écrire », `showVxConfirm(cancel:)`). Un appui sur un
    commentaire ouvre son fil (`CommentThreadScreen`, `/comments/:id`) : **ni le nom du titre ni
    « 1 réponse »** (demande du développeur, 07/12/2026) ; en haut à droite, « Commentaires et avis »
    (tous ceux du titre) et « Voir la fiche » (09/12/2026) : les commentaires auxquels il répond, le
    commentaire, un trait, ses réponses et, en bas,
    « Répondre à … » qui ouvre la même page pour écrire (« En réponse à @max »). Notifications
    `title_comment_reply`, `title_comment_like` et `review_comment` (ouvrent le fil ; « Photo » /
    « GIF » pour un commentaire sans texte). Test : `test/title_comments_test.dart`.
  - **Fiche** : `TitleSocialSection` (`GET /social/titles/{type}/{id}`) : abonnés qui l'ont vu,
    leur moyenne, avis populaires, listes qui l'ont ; rien pour un titre sans activité.
  - **Note en fin de lecture** (demande du développeur, 23/11/2026) : dans les derniers 8 % d'un
    film ou d'un épisode (5 min au plus, `atTheEnd`), le lecteur marque le titre vu (film :
    « Vu » ; épisode : synchro `episode:…` et visionnage, `POST /profiles/{id}/diary`) puis, si le profil a gardé
    **« Proposer de noter à la fin »** (« Paramètres » → « Lecture » → « Après la lecture »,
    `rate_after_watching`, activé par défaut) et n'a pas encore noté le titre, une carte
    (`RateAfterWatchingCard`) : « Noter », « Plus tard » et le lien **« Désactiver dans les
    paramètres »**, qui remplace le lecteur par `/profile/preferences?setting=rate`
    (`ProfilePreferencesScreen.rateAfterWatchingLocation` : le réglage a le focus). « Noter »
    remplace aussi le lecteur, par la page de note (retour : la fiche).
  - **Premier lancement** (`OnboardingScreen`, `/welcome`, ouvert après l'authentification quand
    `onboarded` est faux ; pas sur TV ; refait le 11/12/2026, demande du développeur) : **cinq
    étapes** (`OnboardingStep`), en haut le retour (étape précédente, aussi la touche Retour), une
    barre par étape et **« Passer » qui saute l'étape affichée** ; en bas « Continuer » (avec le
    nombre choisi) puis « Terminer » (`PUT /profiles/{id}` `onboarded: true`) : 1. **le profil**
    (aperçu couverture, avatar, nom, biographie, « Modifier mon profil » ouvre `/profiles/edit/:id`),
    2. **les titres vus** et 3. **les J'aime** (une grille des plus populaires ou cherchés,
    `addTitlesPageProvider` ; un appui marque ou démarque tout de suite, `setWatched` / `setLiked`),
    4. **retrouver ses amis** (« Rechercher dans mes contacts » sur Android, `findContactFriends` de
    `find_friends.dart`, et la recherche de membres, `FriendRow` avec « Suivre »), 5. **des comptes
    pour vous** (`suggestionsProvider` relu en arrivant : l'API propose aussi les membres qui ont vu
    ou aimé les mêmes titres, « 12 titres en commun », **grille de 3 colonnes** de `SuggestionCard(compact: true)` avec « Suivre »). Test :
    `test/onboarding_test.dart`. Un nouveau compte a
    `onboarded` faux (l'API ne le marque pas fait à l'inscription) : la page revient à chaque
    lancement tant qu'elle n'est ni finie ni passée (confirmé par le développeur, 30/11/2026).
  - **Signaler, bloquer, masquer** partout (profil, avis, liste, commentaire, message : `report`,
    raisons de `GET /social/report-reasons`) ; « ⋮ » de la page « Profil » → **« Comptes bloqués »**
    et **« Comptes masqués »**, deux pages (demande du développeur, 30/11/2026 ;
    `HiddenAccountsScreen(blocked:)`, `/profile/blocked-accounts` (« Débloquer ») et
    `/profile/muted-accounts` (« Réafficher »), `EmptyState` sans compte ; plus dans « Paramètres »,
    demande du développeur, 25/11/2026 ; plus de `/profile/hidden-accounts`). Notifications : `review_comment`,
    `list_like`, `list_comment`, `moderation` (« Modération »).
  - Mots d'une page de l'appli réservés côté API (`Usernames::RESERVED`) : `home`, `feed`,
    `lists`, `welcome`, `messages`, `description`, `search`, `reviews`, `profile`, `settings`…
    (anciens mots français gardés). Tests : `test/network_test.dart`,
    `test/profile_screen_test.dart`.
- **Sections vides du profil** (demande du développeur, 11/12/2026, d'après une autre appli) : sur
  **ma** page, une section sans rien (« Mes listes », « Mes avis », « Mes J’aime », « Mes titres vus »)
  n'a **plus de phrase** : son titre puis **un cadre en pointillés de la taille d'une affiche avec un
  « + »** (`VxAddSlot`, `core/widgets/add_slot.dart` ; `ProfileAddSection` de `profile_view.dart`) ;
  de même les pages vides « À voir », J'aime, titres vus et « Mes avis » (plus un « + » en haut à droite
  des trois premières). Le « + » ouvre **`AddTitlesScreen`** (`library/add_titles_screen.dart`,
  `/profile/add/watchlist|liked|watched|review`, `AddTitlesKind`) : recherche, « Filtrer » et « Trier »
  (le système commun ; type, genre, années, note, votants), les titres 20 par 20 de chaque type
  (`addTitlesPageProvider` : `titlesProvider`, films et séries mêlés ; sans texte : le catalogue
  parcouru, les plus populaires d'abord), une ligne par titre (affiche, nom, type et date, note IMDb
  sinon TMDb ; un appui ouvre la fiche) et **le bouton d'ajout à droite** (cœur, vu, marque-page
  « À voir », étoile : `openReviewComposer`) ; « Mes listes » vide : le cadre crée une liste.
  **Page d'un membre : une section vide n'est pas affichée du tout** (ses listes : seulement sans
  liste ni « À voir »). Test : `test/add_titles_test.dart`.
- **Page d'une personne** (`PersonScreen`, `catalog/person_screen.dart`) : **la photo en bannière**
  (demande du développeur, 19/12/2026 ; `_PersonBanner`) : TMDb n'a que des portraits (2:3, `original`
  par `PersonDetails.photo`) ; téléphone : toute la largeur, en 4:5 (70 % de l'écran au plus), le visage
  gardé près du haut (`NetImage(alignment:)`) ; tablette et TV : le portrait à droite, fondu à gauche dans
  sa copie floutée ; dans les deux cas un dégradé vers le fond de la page et, en bas à gauche, le nom,
  le métier en vert et la naissance ; puis la biographie, les films et les séries. **« Personnaliser »** en haut à droite
  (icône palette, comme la fiche ; demande du développeur, 19/12/2026) : `PersonPortraitsScreen`
  (`/person/:id/portraits`, `artwork_screen.dart`) : « Par défaut » puis les portraits de TMDb (TMDb n'a
  que des portraits pour une personne), anneau vert sur le choisi, un appui le garde
  (`choosePersonPortrait`, `PUT /profiles/{id}/artwork/person/{id}`) ; la page de la personne le montre.
- **Résumé et biographie** (`DescriptionLink`, `catalog/description_screen.dart`) : sur la fiche et
  la page d'une personne, les 5 premières lignes puis, **seulement si le texte est plus long**,
  « Lire la suite », qui ouvre le texte entier sur une page à part (`DescriptionScreen`,
  `/description`, texte passé avec la route, jamais dans l'adresse ; `VxPageHeader(back:)` ; Haut /
  Bas de la télécommande font défiler le texte, Haut en haut revient à « Retour »). Test :
  `test/description_test.dart`.
- **Pas de page « Avancé »** (supprimée, demande du développeur, 25/11/2026 : ni `/profil/avance`,
  ni « Mémoriser le dernier profil », ni « Vider le cache ») : l'unique profil du compte est
  automatiquement restauré au lancement. Lignes des réglages communes :
  `profiles/settings_rows.dart` (`SettingsGroup`, `SettingsTile`, `SettingsSwitchTile`, voir
  « Réglages façon iOS / Bingers »).
- **Rail de navigation sur un écran bas** : icônes et marges rétrécissent selon la hauteur
  (40 au minimum), puis le rail défile avec une barre (`_Rail`, `shell/app_shell.dart`). Test :
  `test/profile_features_test.dart`.
- **Pas de pages « Films » ni « Séries »** (supprimées, demande du développeur) : ni route, ni
  onglet, ni entrée du rail. `HomeScreen` et
  `homeProvider` n'ont plus de paramètre `type`. Pour ne voir que les films ou les séries : le
  filtre de type de la recherche. Ne pas les réintroduire.
- **« J'aime » ❤** (demande du développeur, 20/11/2026 ; **le cœur est un J'aime, pas des
  favoris**, précisé le 23/11/2026 : « J’aime » / « Je n’aime plus », « Ajouté à vos J’aime », « Mes
  J’aime », « Ses J’aime ») : groupe `liked` de la synchro (`LibraryController.setLiked`, API :
  `vixeo_backend/docs/synchronisation.md`), indépendant de « À voir ». Cœur `LikedButton` sur la
  fiche (films, séries ; pas sur les épisodes), après « Ajouter à une liste » ; un J'aime va au fil
  d'actualité des abonnés. Alertes : « Ajouté à vos J’aime », « Retiré de vos J’aime ». Page
  « Profil », onglet « Aimés » : « Mes J’aime » (grille d'affiches) ; « Voir tout » :
  `/profile/social/liked` (`MyListScreen(collection: TitleCollection.liked)`, recherche et filtres
  de « À voir »). Page d'un membre : « Ses J’aime » (`socialLikedProvider`, API
  `/social/profiles/{username}/liked`). **Plus de personnes suivies** (acteurs, réalisateurs… :
  supprimées le 25/11/2026, demande du développeur : ni « Suivre » sur la page d'une personne, ni
  groupe `followed`, ni « Personnes suivies ») ; ne pas les réintroduire. Tests :
  `test/profile_features_test.dart`, `test/profile_screen_test.dart`, `test/models_test.dart`.
- **Actions sur un titre** (Ajouter à une liste, J'aime ❤, Vu / non vu, Noter, Envoyer à un ami) : toujours le même bouton
  rond **icône seule** (`VxIconAction`, `FavoriteButton`, `LikedButton`, `WatchedButton`, `RateTitleButton`), sans
  texte visible (libellé pour les lecteurs d'écran uniquement). Le même bouton ajoute et retire
  (« Ajouter à une liste » : il ouvre le choix des listes, voir « Listes »).
  Chaque action se confirme par une alerte (`showVxSnack`) : « Ajouté à « À voir » », « Retiré
  de « À voir » », « Marqué comme vu », « Marqué comme non vu » (`features/library/actions.dart`),
  « Note enregistrée : 4/5 », « Note supprimée ». **Noter un film, une série ou un épisode le
  marque vu** (l'API le fait pour un nouvel avis, demande du développeur, 23/11/2026 ;
  `TmdbRatings` relit la bibliothèque juste après : « Vu » s'affiche tout de suite).
- **Avis** (`features/tmdb`, nom historique ; API : `vixeo_backend/docs/avis.md`) : tout profil
  connecté note, modifie et supprime ses avis (`canRateProvider` = connecté avec un profil),
  **gardés par Vixeo seulement**. **Plus de liaison d'un compte TMDb ni de synchronisation**
  (supprimées, demande du développeur, 20/11/2026 : ni page ni tuile « Connexions » ; ne pas les
  réintroduire).
  **Films et séries seulement : plus d'avis d'épisodes** (supprimés pour de bon le 19/12/2026,
  demande du développeur : ni étoile sur les cartes d'épisode, ni « Ma note » sur leur image, ni note
  proposée à la fin d'un épisode, ni adresse `/reviews/tv/…?season=&episode=` ; ne pas les
  réintroduire). Bouton
  « Noter » sur la fiche (film, série). **Noter se fait sur une page, jamais dans une fenêtre**
  (demande du développeur, 23/11/2026) : **« Noter » / « Mon avis »** (`ReviewScreen`,
  `/reviews/movie/550`, `editRating(context, target:, subject:)`, `RatingSubject` passé en `extra` :
  titre, ligne, image, note connue ; sans lui, la page demande la note, `myRatingProvider`, et
  le titre) : `RatingForm` (`tmdb/rating_form.dart` : **5 étoiles par demi-étoiles** ; télécommande :
  ← →, chiffres 1 à 5, OK ; **commentaire facultatif**, « Contient des spoilers »), « Enregistrer » et,
  noté, « Supprimer » (confirmation) ; la page se ferme en rendant `(note,)`, `(null,)` ou rien.
  Fiche, épisodes, fin de lecture, premier lancement et « Mes avis » l'ouvrent. La page ne parle
  pas de TMDb et le bouton s'appelle « Supprimer » (demande du développeur). **« Mes avis »** (`/reviews`,
  `ReviewsScreen`, ouverte depuis la page « Profil » ; « Ses avis » pour un membre,
  `ReviewsScreen(username:)`) : en-tête commun avec recherche (titre, commentaire, sans
  accents ni casse) et, comme la recherche (demande du développeur), filtres Tout (par défaut) /
  Films / Séries, « Années », « Note » (note de l'avis ; tous deux au curseur à deux poignées) et « Tri » (`ReviewSort` : plus
  récents par défaut, plus anciens, meilleures / moins bonnes notes, titre), « Réinitialiser ». Chaque avis montre ses étoiles (`StarRow`) et **aucun bouton** (demande
  du développeur) : un appui ouvre « Mon avis » (`ReviewScreen`, `/reviews/movie/550`,
  `/reviews/tv/1399`), où l'on change les étoiles et le commentaire (`RatingForm`,
  la même page que « Noter », `RatingSubject.of(item)`) ; « Enregistrer » et « Supprimer »
  (confirmation) ramènent à la liste, « Voir la fiche » ouvre le titre. Les avis arrivent 20 par
  20 en défilant (`myReviewsProvider` : type et tri par l'API ; recherche, années, note et tri par
  titre : toutes les pages, l'une après l'autre). Toute écriture passe par `TmdbRatings`, qui
  rafraîchit la fiche et « Avis ». **Notes des avis sur 5** (demande du développeur, 01/12/2026) :
  l'API les garde de 0,5 à 10, l'appli montre la moitié, par demi-étoiles (`formatReviewScore` : 8 →
  « 4/5 », un ancien 7,5 → « 4/5 » ; une moyenne garde une décimale, `average: true` ; `StarRow` :
  5 étoiles) et enregistre le double (une demi-étoile = 1 point) ; « Note » de « Mes avis » de 0 à 5
  (`RangeStops.reviewRatings`). Les notes IMDb / TMDb des titres restent sur 10.
- **Notes des titres : IMDb, sinon TMDb** (`features/ratings`, demande du développeur,
  21/11/2026 ; API : `vixeo_backend/docs/notes.md`). **Plus de « Source des notes »** (supprimé le
  21/11/2026 : réglage `rating_source`, `RatingSource`, `RatingsLoader`). **Les autres sites
  reviennent dans « Notes » seulement** (le développeur, 22/11/2026) : à l'ouverture de la fenêtre
  d'un film ou d'une série (`RatingButton(title:)` sur la fiche, la note d'un film de « Sorties au
  cinéma » ; jamais pour un épisode ni par carte), `externalRatingsProvider` demande
  `GET /catalog/ratings` (MDBList côté API) : Trakt,
  Letterboxd, Rotten Tomatoes (critiques et public), Metacritic, MyAnimeList, sous IMDb et TMDb,
  chacun sur son échelle (`RatingSite.scale`, `RatingSite.format` : « 79 / 100 », « 4,3 / 5 »),
  chacun avec son logo (`RatingLogo`, `RatingSite.logoAsset` : `assets/images/ratings/<site>.png`,
  tirés de `brand/ratings` : Simple Icons CC0, popcorn de Lucide ISC pour le public de Rotten
  Tomatoes, licence dans `assets/licenses`) ; un site sans note n'apparaît pas ;
  `externalRatingsFromJson`. L'API importe chaque
  jour les jeux de données d'IMDb et donne `ratings` = `{imdb: {id, rating, votes} | null, tmdb:
  {rating, votes}}` avec la fiche (`TitleDetails.ratings`), chaque épisode d'une saison
  (`Episode.ratings`) et **toutes les listes de titres** (`MediaItem.ratings`, complété par
  `withDetails` ; demande du développeur, 21/11/2026 : la note IMDb partout, TMDb seulement en
  secours). Sans `ratings` (rangée légère de l'accueil pas encore complétée, titre que TMDb n'a pas
  pu donner) : **aucune note** (`MediaItem.shownRating` null), jamais `vote_average` seul, qui
  passerait pour la note choisie. Modèles `TitleRatings`, `SiteRating`, `RatingSite`
  (`catalog/models.dart`) ; aucune requête de note par carte (les films de « Sorties au cinéma » :
  `/catalog/titles` par 20 cinémas). Affichage (`TitleRatings.shown`,
  `MediaItem.shownRating`) : **la note d'IMDb, sinon celle de TMDb**, chacune avec son logo
  (`RatingLabel` : étoile verte, « 8,8 », `RatingLogo` : `assets/images/ratings/imdb.png`, tiré de
  `brand/ratings/imdb.svg` par `brand/tools/rating_logos.py`, Simple Icons CC0 ; taille et forme
  par site : `RatingSite.logoHeight` / `logoAspect` ; TMDb : son logo officiel, `TmdbRating`), lu « Note IMDb : 8,8 sur 10 ». Cartes du téléphone (`CardRating`),
  grande image et carrousel (`TitleFacts`, avec le reste : rien ne bouge), fiche, épisodes.
  **Fiche : un appui sur la note** (`RatingButton`, petite flèche, focalisable à la télécommande)
  ouvre **« Notes »** (`showAllRatings`, `ratings_sheet.dart` : feuille du bas sur téléphone,
  fenêtre avec « Fermer » ailleurs) : **un tableau** (demande du développeur, 30/11/2026) sous
  l'en-tête « PLATEFORME · VOTANTS · NOTE » (`_RatingsTableHeader`, colonnes `_RatingsColumns`) :
  IMDb puis TMDb, logo, nombre de votants seul (« 2 400 000 », `formatCount`, sans le mot
  « votants ») et note « 8,8 / 10 » ; **un site sans note n'a pas de ligne** (demande du développeur, 11/12/2026 :
  plus de « – » ; « – » reste pour des votants inconnus). **Épisode** :
  sa note **juste à droite de la durée**, avec le logo du site (demande du développeur,
  21/11/2026) ; un appui dessus (ou appui long / touche menu sur la carte, à la télécommande)
  ouvre « Notes » ; rien en No spoil. Logo TMDb :
  `assets/images/tmdb_short.png` (« Primary short » de themoviedb.org converti en PNG sans
  modification). Pas de page de confidentialité ni de mention TMDb dans l'appli (décision du
  développeur). **Pas de nom du titre sous « Notes »** (demande du développeur, 07/12/2026).
  **Dans « Notes », seul le logo nomme le site** (demande du développeur, 30/11/2026 :
  ni nom ni « Note MDBList ») ; nombre de votants (aussi des autres sites, `votes` de l'API) ; lu
  « IMDb : 8,8 sur 10, 2 400 000 votants » ; **un appui sur une ligne ouvre la page du titre sur le site** (`links` de l'API, sinon
  IMDb / TMDb par leurs identifiants, sinon une recherche du titre sur le site ; pas sur TV ;
  `SiteRating.url`). Tests : `test/ratings_test.dart`, `test/details_people_test.dart`.
- **Recherche** (`features/search`, API : filtres de `/catalog/{type}/discover` et `/catalog/search`) :
  **toujours « Tout »** (plus de puces Tout / Films / Séries / Personnes / Comptes, demande du
  développeur, 09/12/2026 ; « Voir tout » d'une section montre ce type seul, en-tête à son nom et
  flèche de retour vers « Tout ») ; « Filtrer » (genre,
  années, tri) ; `SearchFilters` donne les paramètres de l'API.
  **« Années », « Note » et « Votants » : des intervalles choisis avec un curseur à deux poignées**
  (demande du développeur, 21/11/2026 ; `VxRangeSlider` / `showVxRange`, `core/widgets/range_slider.dart` :
  feuille du bas sur téléphone, fenêtre ailleurs, « Réinitialiser » et « Appliquer » ; télécommande :
  Gauche / Droite déplacent la poignée active, OK passe à l'autre ; positions de `RangeStops` :
  années de 1900 à cette année, notes de 0 à 10 par demi-points, votants de 0 à 1 000 000 et plus ;
  une poignée au bout de la piste = pas de limite ; puces « Depuis 2010 », « 2010–2019 »,
  « Note 6–8,5 », « Votants ≥ 10 000 » : `yearRangeLabel`, `ratingRangeLabel`, `votesRangeLabel` ;
  `pickYearRange`, `pickRatingRange`, `pickVotesRange` dans `filter_bar.dart`, aussi pour « Années »
  et « Note » de « Mes avis »). **« Note » et tri « Mieux notés »** (rétablis le 21/11/2026,
  `SearchFilterBar(withRating: true)`) et **« Votants »** portent sur **la note que montre chaque
  carte : IMDb, sinon TMDb**, et ses votants : la recherche les demande à l'API (`year_from` /
  `year_to`, `min_rating` / `max_rating`, `min_votes` / `max_votes`, `sort=rating`,
  `vixeo_backend/docs/notes.md`) ; « À voir », qui filtre et trie elle-même, les applique de la
  même façon (`SearchFilters.yearWithin`, `ratingWithin` : un titre sans note est écarté par une
  borne). **« Personnes » toujours proposé**, avec ou sans texte
  (demande du développeur) : dans « Tout », **Films, Séries, Personnes et Comptes toujours affichés**
  (demande du développeur, 16/12/2026 : même vides, une ligne « Aucune série ne correspond à « … ». » ;
  Personnes et Comptes masqués avec un
  filtre genre / années, qui ne s'applique qu'aux titres). **Sans texte** : champ vide → les
  recherches récentes ; **avec un filtre (genre, années, note) ou un tri choisi, les films et
  séries qui y répondent** (demande du développeur, 21/11/2026 : « les films d'horreur depuis
  2010 notés 8 et plus » ; `SearchFilters.canBrowse`, API `/catalog/discover` et
  `/catalog/discover/{type}` via `searchProvider` / `titlesProvider` avec un texte vide ; ni
  personnes, ni comptes ; pas de « Pertinence »). Avec une borne de note ou de
  votants, une page de l'API peut
  être courte ou vide : `PagedGrid` lit les suivantes (10 pages vides au plus) avant « Aucun
  résultat ». Un texte en cours de saisie (ou d'une seule lettre) → rien, ni récentes ni « Aucun
  résultat » ; « Aucun résultat » uniquement quand une recherche ne trouve rien (dans « Tout » :
  ni titre, ni personne, ni compte). Sur TV, le
  champ ne prend pas le focus à l'arrivée (il ouvrirait le clavier).
  « À voir » reprend la barre sans « Personnes » ni « Comptes » (`kinds`). Avec un texte : l'API filtre et trie les premiers résultats (une
  recherche filtrée ne renvoie pas de personnes). « Tout » = une rangée Films et une rangée
  Séries, puis Personnes et Comptes, chacune avec la **flèche « Voir tout »** à droite de son
  titre (demande du développeur, 21/11/2026 ; `SectionHeader(onSeeAll:)`) : il choisit ce type,
  comme sa puce (`filtersOfKind`, même texte et mêmes filtres, page remise en haut) ; un type choisi = une grille qui charge la page suivante en arrivant à la fin
  (`_PagedGrid`). Téléphone : pas de carrousel ni de grande image (demande du développeur) ;
  grand écran : la grande image (`catalog/hero.dart`, partagée avec l'accueil) montre le premier
  résultat, puis suit la carte sélectionnée ou survolée. Un genre absent du type choisi est
  retiré. Recherches récentes synchronisées entre les appareils du profil
  (`RecentSearches`, API `/profiles/{id}/searches`) : affichées tout de suite, enregistrées en
  arrière-plan, 8 visibles sur 20 gardées ; « orbi » puis « orbite » ne garde que « orbite » (même
  règle que l'API). Pas de page par genre : on filtre par genre dans la recherche.
- **Fiche : « Distribution » et « Équipe technique »** (demande du développeur, 25/11/2026 :
  deux rangées) : « Distribution » (les acteurs, leur personnage) puis « Équipe technique » (tous
  les autres, une fois chacun avec **leurs métiers en français** : « Réalisation, Scénario »,
  « Musique »… ; `TitleDetails.crew`, `crew` de l'API, les plus importants d'abord, création d'une
  série en tête), 20 chacune, chacune avec son « Voir tout » (`CreditsScreen`,
  `/title/:type/:id/cast` et `/title/:type/:id/crew`, `titleCreditsProvider` /
  `titleCrewProvider`, API `credits` et `credits?group=crew`). Pas de ligne « Avec … · Réalisation :
  … » sous le résumé (demande du développeur). Les cartes de personnes passent toutes par
  `PersonCard` (`catalog/widgets.dart`, fiche et recherche) : nom et rôle sur deux lignes au plus,
  pour ne pas les couper.
- **Logo du titre** (`TitleLogo`, `catalog/widgets.dart`) : fiche, grande image (accueil et
  recherche) et carrousel du téléphone écrivent le titre avec le logo TMDb (`logo_url`),
  dimensionné avant son chargement (`logo_aspect_ratio`) ; sans logo, ou s'il ne se charge pas, le
  nom est écrit. L'accueil et la recherche donnent le logo avec chaque titre (logo tout de suite) ;
  pour « Continuer à regarder », il vient de la fiche quand la sélection s'arrête, dans une
  place de hauteur fixe (rien ne bouge). Carrousel du téléphone : pleine largeur, image de fond
  (`backdrop`), logo, informations données avec le titre et bouton « Voir la fiche ». Fond de
  la fiche : l'image sans texte
  (`textless_backdrop_url`, via `TitleDetails.background(size)`), sinon `backdrop_url`. Le lecteur
  d'écran lit toujours le nom.
- **« Lecture »** (« Paramètres » → « Général », `/profile/preferences`, `ProfilePreferencesScreen`,
  API : `vixeo_backend/docs/lecture.md`) : langue audio préférée (null = version originale), langue
  des sous-titres (null = désactivés ; noms dans `profiles/languages.dart`, mêmes codes que l'API),
  « Passer automatiquement » le générique de début, le résumé « Précédemment », le générique de
  fin, l'aperçu de l'épisode suivant (sinon le lecteur montrera un bouton « Passer ») et « Après
  la lecture ». **« Masquer les spoilers des épisodes »** (No spoil, `no_spoiler`, groupe
  « Épisodes », demande du développeur, 01/12/2026). Champs du profil unique : synchronisés. Le lecteur n'existe pas encore : `features/playback` (`PlaybackRepository`,
  `SkipSegments.at`, `SkipKind.autoFor`) prépare ce qu'il utilisera. Les applis ne parlent jamais
  à OpenSubtitles ni à TheIntroDB : tout passe par l'API (clé Vixeo commune).
- **En haut à droite de la fiche : « Partager » puis « Personnaliser »** (demande du développeur,
  30/11/2026 ; pas de bouton « Envoyer à un ami » à côté de « Noter ») : « Partager » (`_ShareButton`,
  pas sur TV) ouvre une liste déroulante : « Partager via… » (feuille de partage d'Android,
  `LinkSharer.hasShareSheet`), « Envoyer à un ami » (messagerie, `recommendToFriend`) et « Copier le
  lien » (`TitleDetails.link` : `share_url` de l'API, `vixeo.app/title/{type}/{id}`, ouvert par
  l'appli Android : `pathPrefix="/title/"` du manifeste). « Personnaliser » (icône palette) est
  l'ancien « ⋮ » ci-dessous. **Sur téléphone, les deux restent sur l'affiche et défilent avec elle** (demande du développeur, 09/12/2026 ; seul le retour reste fixé en haut). Tests : `test/tmdb_test.dart`.
- **Affiches, arrière-plans et logos** (demande du développeur, 25/11/2026, d'après une autre appli
  de films ; API : `vixeo_backend/docs/images-des-titres.md`) : le bouton **« Personnaliser »** en haut à droite
  de la fiche (`_CustomizeButton`, connecté avec un profil) ouvre **directement** `ArtworkScreen` sur
  l'onglet « Affiches » (demande du développeur, 01/12/2026 : plus de liste déroulante) ; chaque
  onglet a son adresse dans `ArtworkScreen` (`/title/:type/:id/images?kind=poster|backdrop|logo`,
  `ArtworkKind.slug`, `catalog/artwork_screen.dart`) : en-tête au nom de l'onglet, `VxTabs`
  Affiches / Arrière-plans / Logos, grille (`imageGridDelegate`) avec **« Par défaut »** (l'image de
  TMDb) en premier puis les images de TMDb (`titleImagesProvider`, `GET /catalog/{type}/{id}/images`) ;
  l'image choisie a un anneau vert ; **un appui choisit tout de suite** (`chooseTitleImage`,
  `PUT /profiles/{id}/artwork/{type}/{id}`, remis en cas d'échec). **L'API applique le choix**
  partout où elle donne le titre au profil (listes, recherche, accueil, fiche) : après un choix,
  `catalogEpochProvider` monte et tous les providers du catalogue relisent (ils surveillent
  `_catalogKeyProvider` : profil actif + époque). Test : `test/artwork_test.dart`.
- **Pas de section « Sources »** sur la fiche (demande du développeur).
- **« Lecture » désactivé** (demande du développeur, 16/12/2026) : le serveur ne fournit aucune source,
  donc le bouton reste à sa place mais estompé (`playbackAvailable = false` de `details_screen.dart`,
  à passer à `true` quand l'API annoncera des sources) ; grand écran : le focus d'arrivée va à
  « Ajouter à une liste ». **Fiche grand écran** (lot 1 de la revue de design, même jour) : titre,
  note et infos, **puis les actions**, puis le résumé et les raccourcis, comme sur téléphone ; un
  fondu sous « Retour » (ce qui défile dessous s'efface). Grande image : un nom sans logo sur deux
  lignes au plus, réduit plutôt que coupé (`TitleLogo(shrinkToFit: true)`).
- **Raccourcis de la fiche** (`TitleShortcuts`, `catalog/title_shortcuts.dart`, demande du
  développeur, 28/11/2026 : des lignes à la place des sections) : sous le résumé, « Où regarder »
  (logos des plateformes du pays choisi), « Voir la bande-annonce » (icône, pas de flèche),
  « Commentaires et avis » (leur nombre ; plus de ligne « Avis », 09/12/2026) et « Vu par » (avatars), chacune avec son aperçu et une
  flèche à droite. **Des lignes simples, comme Bingers** (demande du développeur, 30/11/2026) : ni
  fond ni bordure, le texte aligné sur le résumé (posé dans la colonne de la page, sans marge en
  plus), un trait entre deux lignes, aucun au-dessus de la première (`_ShortcutRow`, l'anneau de
  focus un peu au-delà, `OverflowBox`). « Où regarder » et « Vu par »
  ouvrent `TitleInfoScreen` (`/title/:type/:id/where-to-watch`, `/watched-by`).
- **« Où regarder »** (`WhereToWatchSection`, `catalog/where_to_watch.dart`, 25/11/2026 ; API
  `/catalog/{type}/{id}/watch-providers?country=`, `watchProvidersProvider`) : les plateformes par
  sorte (abonnement, gratuit, avec publicité, location, achat ; lignes séparées par un trait, logo
  `logo_url` de l'API par `NetImage`, rien à ouvrir) ; « Données fournies par JustWatch » ouvre leur
  page (pas sur TV) ; aucune : **« Streaming ailleurs »** (demande du développeur, 01/12/2026,
  comme Bingers ; `elsewhere` de l'API, donné seulement quand le pays n'a aucune plateforme) :
  « Aucune plateforme dans ce pays (France). » puis un groupe de réglages (`SettingsGroup`) des
  autres pays où le titre est en streaming (abonnement, gratuit, avec publicité), dans l'ordre
  alphabétique, chacun avec son drapeau, son nom et les logos de ses plateformes (trois au plus,
  puis « +2 ») ; un appui choisit ce pays, comme son drapeau (`_ElsewhereRow`) ; nulle part :
  l'`EmptyState` « Aucune plateforme ». **Le pays** (demande du
  développeur, 30/11/2026) : **son drapeau en haut à droite de l'en-tête** (`WatchCountryButton`,
  `VxHeaderAction(child:)`), qui ouvre **« Pays »** (`WatchCountryScreen`, `/watch-country`, comme
  Bingers : « Rechercher un pays » (sans accents ni casse, `foldCountryName`), « Automatique
  (France) » = le pays de l'appareil (`automaticCountryProvider`, sinon la France), puis **les
  249 pays** d'ISO 3166-1 avec leur drapeau (`CountryFlag`), un trait entre deux, coche verte sur le
  choisi ; la liste s'ouvre sur lui) ; un appui choisit et revient. Choix gardé sur l'appareil
  (`watchCountrySettingProvider`, `vixeo.watch.country`), aussi pour la ligne de la fiche
  (`watchCountryProvider`). Noms français (CLDR) et drapeaux (flag-icons, MIT, licence dans `assets/licenses`) :
  `lib/core/countries.dart` et `assets/images/flags/`, générés par `brand/tools/country_flags.py`.
  Test : `test/where_to_watch_test.dart`.
- **« Sorties au cinéma » : les séances des cinémas proches** (`CinemasScreen`, `/releases`, onglet
  et entrée du rail « Sorties » après « Accueil », icône de salle de cinéma ; **titre de la page
  « Sorties au cinéma »**, demande du développeur, 07/12/2026 ; API : `vixeo_backend/docs/cinemas.md`,
  copie de **MesSéances** faite par l'API toutes les 30 min, l'appli ne parle jamais à MesSéances) :
  `VxPageHeader` avec, **en haut à droite, « Filtres »** (`VxHeaderAction`, vert quand un filtre ou
  un autre jour que aujourd'hui est choisi ; demande du développeur, 05/12/2026 : plus de puces des
  jours ni de bouton du lieu dans l'en-tête) : `showCinemaFilters` (`cinema_filters_sheet.dart`,
  feuille du bas) : **seulement le lieu, le rayon et la date** (demande du développeur, 07/12/2026 :
  plus de choix des cinémas, du genre ni de note minimale) : « Lieu » (le lieu choisi, « Modifier le
  lieu » ouvre `/releases/place`), rayon (1 à 100 km, 20 par défaut), date (aujourd'hui et les 6
  jours suivants) ; puis les cinémas, **le plus proche d'abord, 20 par 20 en défilant**
  (`nearbyCinemasProvider`, `GET /cinemas/nearby?lat=&lng=&date=&page=&radius_km=` ; `CinemasPage` :
  `available`, `synced_at`) : `CinemaCard` =
  logo (`logo_url` : l'icône du site du cinéma, **seule, sans fond ni coins arrondis**, 07/12/2026 ; sinon ses initiales), nom et
  adresse (sans distance) ; **repliée au départ, un appui sur la carte déplie ou replie ses films et séances** (flèche à droite, `expandedCinemasProvider`, gardé tant que l'appli tourne), **un appui sur le logo ouvre son site** (pas sur TV ; demande du développeur, 07/12/2026) ; puis chaque film (affiche, titre,
  année, note IMDb sinon TMDb, durée, genres et âge : `TitleFacts` ; un appui sur le titre ouvre sa
  fiche `/title/movie/{tmdb_id}`, un appui sur la note ouvre « Notes », `showAllRatings`, qui
  demande alors seulement les autres sites à MDBList, **jamais par carte**), puis les séances du
  jour sous l'affiche (`ShowtimeChip` : l'heure, la version « VF », « VO », « VOSTFR », « VF SME »,
  « VFSTF » et la salle « IMAX », « 3D », « Dolby »… en vert ; un appui ouvre la réservation, pas sur
  TV). Les notes des films : `titlesByIdProvider` **une requête par 20 cinémas** (celles des pages
  déjà lues restent quand la suivante arrive). En bas : « Horaires fournis par les cinémas, via
  MesSéances · mis à jour à 14:05 ». **Le lieu** (`cinemaOriginProvider`) : par défaut **la position
  exacte de l'appareil** (`DeviceLocator` / `GeolocatorLocator`, `location.dart`, paquet
  `geolocator` : la permission est demandée à l'ouverture de la page ; Android
  `ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION`, matériel de localisation facultatif ; iOS
  `NSLocationWhenInUseUsageDescription`), relue en tirant la page vers le bas ; sans position
  (refusée, désactivée, introuvable, TV) : l'`EmptyState` « Où êtes-vous ? » avec « Choisir un
  lieu » et « Autoriser » / « Ouvrir les réglages » / « Activer la localisation » / « Réessayer ».
  **« Lieu »** (`CinemaPlaceScreen`, `/releases/place`) : « Ma position », puis une ville, une
  adresse ou un code postal cherchés par l'API (`cinemaPlacesProvider`, `GET /cinemas/places?q=`,
  3 lettres au moins, après une pause de la saisie) ; un appui choisit et revient ; choix gardé sur
  l'appareil (`cinemaPlaceSettingProvider`, `vixeo.cinemas.place`). Aucune séance : `EmptyState`
  « Aucun résultat » (« Aucun film ne correspond à ces filtres. Modifiez-les avec le bouton en haut
  à droite. », demande du développeur, 07/12/2026) ; serveur sans séances : « Séances bientôt disponibles ». Test : `test/cinemas_test.dart`.
- **Page d'un cinéma** (demande du développeur, 19/12/2026 : « le plus d'informations possible » et
  « une carte iframe Google Maps avec ma localisation et celle du cinéma » ; API :
  `vixeo_backend/docs/cinemas.md`, `GET /cinemas/{id}`) : `CinemaScreen` (`/cinemas/:id`,
  `cinemas/cinema_screen.dart`, `cinemaDetailsProvider`, `CinemaDetails`), ouverte par l'icône ⓘ d'une
  `CinemaCard` de « Sorties au cinéma » et par le nom d'un cinéma dans « Au cinéma » d'une fiche ;
  bannière (photo de MesSéances, sinon dégradé et logo), logo, nom, chaîne, « Art et essai », adresse et
  distance (lieu choisi, sinon position déjà autorisée : rien n'est demandé), **« Itinéraire »**
  (Google Maps, `/maps/dir/`) et « Site du cinéma » (pas sur TV), « Équipements » (`cinemaFormatName`),
  « Cartes et abonnements acceptés », **« Plan »** : la carte de Google Maps **sans clé**
  (`maps.google.com/maps?saddr=…&daddr=…&output=embed`, le chemin du lieu au cinéma ; sans lieu, le
  cinéma seul) dans une web view sur Android et iOS (`webview_flutter`, `map_embed_io.dart` ; un lien de
  la carte s'ouvre dans Google Maps) et dans une iframe sur le web (`map_embed_web.dart`, importation
  conditionnelle) ; Windows et TV : une carte « Ouvrir » ; puis « Séances » (`VxTabs` des jours de la
  semaine, `CinemaFilmShowtimes(showEnd: true)` : « Salle 1 · fin 23:05 » sous chaque séance) et
  « Cinémas à proximité ». **Pas encore essayé sur un appareil** (la carte). Test :
  `test/cinema_page_test.dart`.
- **« Bandes-annonces »** (demande du développeur, 25/11/2026 : une rangée comme la filmographie,
  **plus de bouton « Bande-annonce »**) : sur la fiche, après les épisodes, une rangée de toutes
  les bandes-annonces et teasers (`TitleDetails.trailers`, `trailers` de l'API, le meilleur
  d'abord ; une API d'avant ne donnait que `trailer`) : `_TrailersRow`, cartes `_TrailerCard`
  (image 16:9 de YouTube recadrée, rond « lecture », badge « Teaser », nom sur deux lignes ; 240
  téléphone, 280 tablette, 440 TV ; lues « Bande-annonce : … » / « Teaser : … ») ; un appui
  l'ouvre sur YouTube (`launchUrl`, application externe). **« Voir la bande-annonce »** (sous le
  résumé, `TitleShortcuts`) ouvre **directement la vidéo** (la meilleure, `openTrailer`,
  `externalLinksProvider` de `core/links.dart`), sans page ni fenêtre (demande du développeur,
  30/11/2026 ; plus d'adresse `/titre/:type/:id/bandes-annonces`) ; la ligne n'existe pas sans
  bande-annonce.
- **Bouton retour toujours visible** (demande du développeur, 25/11/2026) : sur une page dont le
  haut est une image et dont le contenu défile dessous (fiche, page d'une personne, pages de
  profil), le retour (et les boutons de droite : « ⋮ », partage…) reste en haut quand on fait
  défiler : `VxFloatingBar` (`core/widgets/page_header.dart`), dernier enfant d'un `Stack`
  au-dessus de la page (`Positioned(top: 0, left: 0, right: 0)`), place laissée en haut de la page
  (`VxFloatingBar.heightOf`) ; chaque bouton sur un rond sombre (`VxColors.scrim`). Fiche grand
  écran : « Retour » avec son mot (`_LargeBack`). Toutes les autres pages ont l'en-tête fixe
  `VxPageHeader` (voir « En-tête des pages »). Test : `test/tmdb_test.dart`.
- **Épisodes d'une série** (`_Episodes`, `_EpisodeCard`, `catalog/details_screen.dart` ; demande
  du développeur) : sous les puces des saisons, une **rangée horizontale** de grandes cartes
  (largeur 300 téléphone, 340 tablette, 520 TV) qui défile de gauche à droite. Carte : image 16:9
  avec le badge « Épisode 3 » en haut à gauche ; **le texte est sur l'image, en bas**, sur un
  dégradé sombre (demande du développeur) : le titre (1 ligne), le résumé (**2 lignes au plus**,
  pour laisser voir l'image) et, sur la dernière ligne, la durée puis juste à sa droite la note
  (IMDb, sinon TMDb, avec le logo du site, qui ouvre « Notes » : voir « Notes des titres ») à
  gauche, la date de diffusion à droite ; ni durée, ni date, ni note en No spoil. En haut à
  droite, rien (plus d'avis d'épisodes depuis le 19/12/2026). Hauteur de carte fixe (`_EpisodeCard.heightOf` : 16:9, plus haute
  seulement si le texte du système est très grand). Changer de saison revient au premier épisode. Test :
  `test/details_people_test.dart`. **Saisons : « Texte » ou « Affiches »** (demande du développeur,
  30/11/2026) : à droite de « Épisodes », un interrupteur à deux choix (`_SeasonViewToggle`) montre
  les saisons en puces (« Saison 1 », et dessous en plus petit le nombre d'épisodes, « 10 épisodes » ;
  `_SeasonChip`, demande du développeur, 01/12/2026) ou en affiches 2:3 avec le nombre d'épisodes
  (`_SeasonPoster`, `SeasonSummary.posterUrl`, anneau vert sur la saison choisie) ; choix gardé sur
  l'appareil (`seasonPostersProvider`, `vixeo.seasons.posters`). **Statut d'une série** : badge
  « En cours », « Terminée », « Annulée »… (`TitleDetails.statusLabel`) puis les années
  « 2011 – 2019 » une fois finie, « 2019 – » sinon (`TitleDetails.years`). Tests :
  `test/models_test.dart`.
- **Date de sortie** (demande du développeur, 08/12/2026) : partout où l'année d'un titre
  s'écrivait (sous les affiches, fiche d'un film, grande image, « Sorties au cinéma », titres à
  choisir, page de note), la date avec le mois abrégé : « 10 déc. 2026 » (`MediaItem.released` :
  `date` de l'API, sinon l'année ; `TitleDetails.releaseDate`, `formatShortDate`). La fiche d'une
  série donne ses dates exactes de début et de fin (« 17 avr. 2011 – 19 mai 2019 », « 3 oct. 2019 – »
  en cours ; `TitleDetails.years`).
- **Affiches : format vertical seulement** (demande du développeur, 25/11/2026 : plus de réglage
  « Format des affiches », `PosterFormat` et `poster_format` supprimés, ni de carte horizontale ;
  l'affiche porte déjà le titre, **aucun logo à charger pour une carte**, `cardLogoUrl` et
  `ImagesTogether` supprimés). `PosterRow` / `PosterGrid`, `PosterCard` (2:3). **Sur téléphone**
  (demande du développeur), sous chaque affiche : le titre sur une ligne, puis l'année à gauche et
  la note (IMDb, sinon TMDb) avec le logo du site à droite (`CardRating` ; hauteur
  `PosterCard.captionHeightOf(context)`, que les rangées et les grilles ajoutent à l'image ;
  grilles : `posterGridDelegate(…, captionHeight:)`) ; **la date et la note dans la même taille** (11),
  jamais de « … » : la ligne entière est réduite quand elles ne tiennent pas (`_CardFacts`), le logo du site jamais plus large que 22 (`RatingLabel(logoMaxWidth:)`,
  demande du développeur, 10/12/2026). **Tablette et TV : pas de nom sur les
  affiches** (l'image suffit) ; le nom n'est écrit que pour un titre sans aucune image, et reste
  dans le libellé pour les lecteurs d'écran. **Jamais de requête de fiche par carte**
  (`titleProvider` dans `PosterCard` = une requête par titre affiché, au-delà de la limite de
  l'API). « À voir » demande ses titres 20 à la fois, au fil du défilement (`titlesByIdProvider`,
  API `/catalog/titles`). Badge « Ma liste » sur l'affiche, « vu » dans le libellé. Titre de rangée
  et lien « Voir tout » : `SectionHeader(title, onSeeAll: …)`. Pages principales (Recherche,
  « À voir », Avis) : même en-tête `VxPageHeader` (titre, recherche, `FilterBar`) et
  `pageContentPadding` (charte, § 6).
- **Avatars** : galerie `GET /avatars` regroupée par licence (`features/profiles/avatars.dart`,
  pixel art dessiné par `PixelAvatarPainter`, ou `image_url`) ; `ProfileAvatar` partout où le
  profil apparaît. Uniquement des avatars originaux, ou de licences dont on a les droits. L'avatar
  se choisit à l'inscription (`/sign-up/profile`) puis dans « Modifier le profil » (« ⋮ » de la
  page « Profil », voir ci-dessous) : **plus de page ni de tuile « Avatar » dans les paramètres**
  (demande du développeur). L'initiale reste affichée pour un ancien profil sans avatar.
  **« Modifier le profil »** (`ProfileEditorScreen`, `/profiles/edit/:id`, et l'inscription
  `/sign-up/profile` « Complétez votre profil » ; demande du développeur, 30/11/2026, d'après la vidéo
  d'une autre appli, **sans « Mes personnages » ni « Sections du profil »**) : `VxPageHeader` avec
  **« Enregistrer »** à droite (`_SaveAction` : **le même bouton que « Publier » d'un commentaire**, un
  `VxButton` dense principal, demande du développeur, 02/12/2026 ; « Continuer » à l'inscription ;
  estompé tant que le nom manque, cercle pendant l'envoi ; plus de grand bouton en bas) ; en haut **la couverture et
  l'avatar comme sur la page du profil** (`_EditableTop` : couverture sur toute la largeur du
  téléphone, avatar à moitié dessus ; un voile et un appareil photo sur chacun) ; **un appui sur
  l'avatar ou la couverture propose le choix** (`showVxMenu`, placé à côté) : « Choisir ma propre
  photo » / « Choisir ma propre image » (fichier puis cadrage), **« Choisir dans la liste »** (une
  page : `AvatarPickerScreen` / `CoverPickerScreen`, `profile_image_pickers.dart`, poussées par
  `pickAvatar` / `pickCover` comme la page de cadrage, par licence ou par style, le choix actuel
  entouré de vert et focalisé, un appui choisit et revient) et « Retirer la photo » / « Retirer
  l’image » quand il y en a une ; sans import possible (inscription, TV) et sans image : la liste
  tout de suite. Puis les champs sous leur nom en petites capitales (`_Field`, champs pleins sans
  bordure, vert au focus, `_fieldDecoration`) : « NOM AFFICHÉ », « IDENTIFIANT » (« @ »), « BIO »,
  « RÉSEAUX SOCIAUX » (un champ par réseau avec son icône) ; plus de « Confidentialité » (dans
  « Paramètres » depuis le 01/12/2026). À l'inscription, un avatar et une couverture sont tirés au hasard
  dans les listes tant qu'on n'en a pas choisi (l'API demande les deux). Test :
  `test/profile_editor_test.dart`.
  **Photo de profil** (demande du développeur, 23/11/2026 : « pour laisser le choix » ; API :
  `vixeo_backend/docs/social.md`) : un appui sur l'avatar de « Modifier le profil » (« Choisir ma
  propre photo », « Choisir une autre photo », « Retirer la photo » ; pas d'import sur TV,
  `canChooseProfilePhoto`) ; la photo choisie (`FilePicker`, image) s'ouvre sur **« Cadrer la
  photo »** (`PhotoFramingScreen`, `profiles/profile_photo.dart` : carré avec un rond-guide,
  déplacer au doigt ou à la souris, zoomer en pinçant, à la molette ou avec « Zoomer » /
  « Dézoomer » ; photo décodée à 2 048 px au plus) ; « Utiliser cette photo » rend un carré PNG de
  512 px, envoyé à l'enregistrement (`uploadProfilePhoto`, `POST /profiles/{id}/photo` ; retrait :
  `DELETE`). **Choisir un avatar retire la photo** (aucun avatar marqué tant qu'il y a une
  photo). Affichage : `AvatarTile(photoUrl:)` (la photo, sinon l'avatar, sinon l'initiale ;
  l'avatar sous la photo pendant son chargement), `photoUrl` dans `Profile`, `SocialProfile` et
  `ChatMember` (`photo_url` de l'API) : **tout `AvatarTile` d'un profil reçoit sa photo**. Tests :
  `test/profile_screen_test.dart`, `test/models_test.dart`.
  **Couverture** (demande du développeur, 24/11/2026 ; API : `vixeo_backend/docs/social.md`) : la
  bannière 3:1 en haut de la page d'un profil. Une couverture du catalogue (`GET /covers`, par
  style : Dégradés, Lumières, Motifs, Cinéma ; `coverCatalogProvider`, `coverByIdProvider`) n'est
  pas une image : un motif et ses couleurs **dessinés par l'appli** (`profiles/covers.dart`,
  `CoverPainter` : `linear`, `glow`, `stripes`, `dots`, `waves`, `grid`, `film`, `spotlight`,
  `curtain`, `stars` ; motif inconnu : dégradé de ses couleurs ; sans couverture : « Aurore »,
  `CoverDef.fallback`), ou **son image** (`cover_url`, `ProfileCover(imageUrl:)` : la couverture du
  catalogue dessous pendant le chargement). **Le profil initial reçoit une couverture au hasard à l'inscription.** Un
  appui sur la couverture de « Modifier le profil » : « Choisir ma propre image » / « Choisir une
  autre image » / « Retirer l’image » (pas d'import sur TV) ou « Choisir dans la liste » (les
  couvertures par style, vignettes 3:1, anneau vert) ; **choisir une couverture retire l'image** ; l'image choisie s'ouvre
  sur **« Cadrer la couverture »** (`PhotoFramingScreen(shape: FramingShape.cover)`, la même page que
  la photo : cadre 3:1, PNG 1 500 × 500), envoyée à l'enregistrement (`uploadProfileCover`,
  `POST /profiles/{id}/cover` ; retrait : `DELETE`). `cover` / `coverUrl` dans `Profile` et
  `SocialProfile`. Tests : `test/covers_test.dart`, `test/profile_screen_test.dart`.
- **Pages de profil** (demande du développeur) : « Profil » (onglet `/profile`, `ProfileScreen`)
  et la page d'un membre (`/member/:username`, `PublicProfileScreen`) sont **la même page** :
  le composant `ProfileView` (`features/social/profile_view.dart`) et ses morceaux
  `ProfileHeader`, `ProfileStats`, `ProfileTitlesSection`, `ProfileReviewsSection`,
  `ProfileSectionMessage` / `ProfileSectionLoading`. **Modifier la page = modifier ce fichier**
  (pas de copie dans les écrans) ; chaque écran ne donne que ses données et son bouton. **Mise en
  page d'après Bingers** (demande du développeur, 25/11/2026). En haut, **la couverture**
  (`ProfileView(cover: ProfileCover(…))`, 3:1, 200 de haut au plus (TV 340) : toute la largeur sur
  téléphone, dans la colonne aux coins arrondis ailleurs ; voir « Avatars ») et dessus, **sur la
  bannière, qui défilent avec elle** (`VxFloatingBar` dans la bannière ; demande du développeur,
  09/12/2026 : plus fixes en haut de l'écran), le retour (un membre), **« Partager le profil »**,
  puis, pour le mien, la cloche « Notifications » et **« ⋮ »** (« Plus d’options », toutes les
  tailles d'écran ; plus de bouton « Paramètres »), pour un membre **« ⋮ »** (masquer, bloquer,
  signaler), sur une ombre légère. **« ⋮ » ouvre une liste
  déroulante** sous le bouton (`showVxMenu`, `core/widgets/menu.dart` : une route transparente
  placée à côté du bouton, alignée à droite, au-dessus faute de place ; lignes `VxFocusable`, la
  première a le focus ; Retour ou un appui à côté la ferme) : **« Modifier mon profil »**
  (`/profiles/edit/:id`), **« Paramètres »** (`/settings`),
  **« Comptes bloqués »** (`/profile/blocked-accounts`), **« Comptes masqués »**
  (`/profile/muted-accounts`), **« Se déconnecter »** (rouge).
  **En-tête aligné à gauche** : l'avatar à gauche, à moitié sur la couverture (anneau de la
  couleur de la page) et, à sa droite sous la couverture, les boutons d'un membre (« Envoyer un
  message » rond **juste à gauche** de « Suivre » / « Suivre en retour » / « Abonné », focus à
  l'arrivée ; plus de bouton « message » en haut, 07/12/2026) ; dessous le nom, @pseudo et, **sur
  la même ligne, « Te suit »** (`FollowsYouBadge`, petite pastille), **la biographie juste dessous**
  (**160 caractères au plus**, demande du développeur, 21/11/2026 : `bioMaxLength`, même limite dans
  l'API ; rien quand il n'y en a pas ; avant les abonnés, demande du développeur, 01/12/2026), « 82 %
  de goûts en commun », **« 3 Abonnements », « 12 Abonnés »** (nombre en gras ; chacun ouvre sa
  liste ; lus « 12 abonnés ») et les réseaux (icônes seules, une ligne). **Pas de bouton sur ma page**
  (biographie, réseaux et compte privé dans « Modifier mon profil » ; l'onglet affiché prend le
  focus à l'arrivée, `ProfileView(focusTabs:)`). **Plus de cartes de chiffres en haut** (demande du
  développeur, 07/12/2026 : dans l'onglet « Statistiques »). Avant : **les chiffres** (`ProfileStats`, une carte
  chacun, libellé en capitales au-dessus de la valeur) : **« Temps de visionnage »**
  (`watch_minutes` de l'API, `watchTimeLabel` : « 3 mois 21 j 9 h », « 5 h 12 min », un mois =
  30 jours ; lu « 3 mois, 21 jours et 9 heures »), « Films et séries vus », « Épisodes vus »
  (`episodes_count`), « Avis », « À voir » ; **téléphone : ils défilent de gauche à droite** (deux
  cartes et le bord de la troisième) ; tablette et TV : ils se partagent la largeur de la colonne
  (rien à faire défiler à la télécommande). Puis les cinq onglets (voir « Page de profil » du réseau social :
  Activité, Listes, Avis, Aimés, Vus ; grilles d'une seule requête `titlesByIdProvider` via
  `withCatalogDetails`) ; la flèche « Voir tout » ouvre `/lists/watchlist`, `/reviews`,
  `/profile/social/liked|watched` (le mien) ou `/member/:username/watchlist|reviews|liked|
  watched|followers|following` (**adresses en anglais**, demande du développeur,
  30/11/2026 ; une autre section affiche « Page introuvable ») : **les mêmes pages** « À voir »,
  J'aime, titres vus (`MyListScreen(username:, collection:)`) et « Ses avis »
  (`ReviewsScreen(username:)`), avec recherche, filtres et tri (demande du développeur) ;
  `SocialCollectionScreen` n'affiche lui-même que les abonnés / abonnements (`AccountTile` sur les
  marges de la page, sans marge en plus ; **en haut à droite, « Abonnés » et « Abonnements »**,
  deux icônes, celle de la liste affichée en vert, l'autre la remplace : demande du développeur,
  01/12/2026). Ouvertes par-dessus une autre page, elles ont le bouton retour de
  `VxPageHeader(back:)` (`VxBackButton`) ; pas les onglets. Un avis d'un membre (`ReviewRow(mine: false)`) ouvre la fiche du
  titre, pas « Mon avis ». Le mien : liste de la synchro (`libraryProvider`) et première page de
  mes avis (`myReviewsProvider`). Un membre (première page de chacun) :
  `socialProfileProvider`, `socialTitlesProvider`, `socialWatchedProvider`, `socialReviewsProvider` (API
  `/social/profiles/{username}…` ; les avis ont les champs de « Mes avis »). Le profil unique est la page publique du compte dès qu'un pseudo est défini. **Comptes** (recherche, abonnés) : `AccountTile` = avatar, nom, @pseudo, **sans le
  nombre d'abonnés** (demande du développeur). **La recherche ne montre jamais le profil actif
  lui-même** (demande du développeur, 20/11/2026 : on ouvre son profil par la navigation,
  « Profil ») : l'API le retire et `socialSearchProvider` aussi. **« Partager le profil »**
  (`ProfileShareButton`, depuis le 07/12/2026 **la même liste que « Partager » de la fiche** :
  « Partager via… », « Envoyer à un ami » (carte `profile` dans les messages, `SharedCard`, « Voir le
  profil »), « Copier le lien »)
  (demande du développeur, 21/11/2026 ; **en haut à droite, à côté de « Paramètres »** depuis le
  23/11/2026) : bouton rond des `actions` de `ProfileView` (mon profil et celui d'un membre ; **pas
  sur TV**, `canShareLinks`),
  qui envoie la page du profil (`share_url` de l'API, `vixeo.app/member/pseudo`, la version web de
  l'appli) :
  feuille de partage d'Android (`LinkSharer`, `core/share.dart`, canal `app.vixeo/share` de
  `MainActivity.kt`), sinon (Windows) lien copié et « Lien copié ». **Lien d'un profil** :
  Android ouvre `https://vixeo.app/member/pseudo` (et l'ancienne forme `vixeo.app/pseudo`) dans l'appli (Android App Links, `assetlinks.json` du
  site avec l'empreinte du certificat de release, `flutter_deeplinking_enabled`) : alias
  `.ProfileLinkActivity` du manifeste (`pathAdvancedPattern="/[A-Za-z0-9_]+"`, **Android 12 et
  plus** seulement, `values-v31/bools.xml` : avant, l'attribut serait ignoré et toutes les pages du
  site s'ouvriraient dans l'appli ; ces versions ouvrent la page du site), plus `/member/pseudo`, la
  page de l'appli (filtre `pathPrefix`, toutes versions, utilisée par « Ouvrir dans Vixeo » du site).
  Le routeur en fait `/member/pseudo` (`memberOfLink`), ou `/profile` pour mon propre profil :
  `/pseudo` est **la dernière route** (`profileLinkRoute`, `profileLinkPath`), donc seulement un
  mot qui n'est aucune page de l'appli (l'API réserve ces mots : `Usernames::RESERVED`, à compléter
  pour toute nouvelle page d'un seul mot). Test : `test/profile_screen_test.dart`.
- **Espacements** (charte, § 5) : les écarts d'une page ont un nom dans `core/design.dart`
  (`layout.sectionGap`, `titleGap`, `introGap`, `listGap`, `cardGap`) et le bas d'une page qui
  défile passe par `pageBottomPadding(context)` (place de la barre d'onglets comprise). Pages
  secondaires : `InfoPage` / `InfoBody` (colonne de 720, TV 1200, **à gauche sous le titre de l'en-tête**, 16/12/2026), `InfoIntro`, `InfoSection`,
  `VxCard`, tout aligné sur la colonne (pas de retrait) ; **une rangée de liste n'ajoute aucune
  marge à gauche ni à droite** (demande du développeur, 01/12/2026 : comptes, notifications,
  conversations, avis, titres à choisir : `EdgeInsets.symmetric(vertical: …)`, l'anneau de focus
  est dessiné autour), et une liste déjà dans `pageContentPadding` ne remet pas `ProfileColumn` ; les réglages : `SettingsGroup` (titres,
  lignes et phrases à 16 (TV 28) du bord du groupe). « Paramètres » (onglet) a le `VxPageHeader`
  des pages principales. Tests : `test/design_test.dart`.
- **Palette « Jade »** (demande du développeur, 01/12/2026, d'après Bingers) : fond jade très
  sombre (`#0C1B16`), accent jade (`#2AE0A4`), dégradé jade (`VxColors.accentGradient`) sur le
  bouton principal et les barres de progression ; valeurs : charte, § 2.
- **Logo** (`brand/README.md` ; celui du développeur depuis le 30/11/2026, en jade depuis le
  01/12/2026) : un V jade en dégradé dont la branche droite est un ruban replié autour d'un bouton
  lecture, puis « ixeo » en blanc (Poppins SemiBold en contours, `brand/fonts`), **le même partout** (demande du développeur) :
  `VxLogo` dans l'appli (formes de `core/widgets/logo_shapes.dart`, générées par
  `brand/tools/make_logo.py` avec `brand/vixeo-logo.svg` ; `size` garde le sens d'avant : 1,05 ×
  `size` de haut, environ 4,4 × `size` de large), icône Android adaptative
  (`mipmap-anydpi-v26`, `drawable/ic_launcher_foreground.xml`, dégradés `aapt:attr`) et PNG d'avant
  Android 8, petite icône des notifications (`drawable/ic_notification.xml`), bannière Android TV
  (`drawable/tv_banner.xml`), icône Windows (`windows/runner/resources/app_icon.ico`), icônes iOS
  (`AppIcon.appiconset`), favicon du web (`web/favicon.png`). Tout est généré par `brand/tools` :
  changer le logo là (mesures en tête de `make_logo.py`), jamais à la main.
- **Images** : `NetImage` (cache, couleur de remplacement). Tailles TMDb via
  `MediaItem.poster('w780')` / `backdrop('original')`, dérivées des URL renvoyées par l'API.
  **Décodées à la taille affichée** (`NetImage.decodeWidth` : largeur de la place × densité,
  arrondie à 128, assez large pour une image qui couvre une place haute) et non à celle du
  fichier (une image de fond TMDb fait jusqu'à 3840 pixels : mémoire et lenteur sur TV).
- Tests : `flutter test` ne charge pas les polices (texte de remplacement), sans réseau.
- **CI** (`.github/workflows/build.yml`) : `flutter analyze` (les erreurs bloquent) et
  `flutter test` d'abord ; puis, sur `main`, APK signé publié en release GitHub `android-<n>` et
  installateur Windows (`windows-latest`, Inno Setup) publié en release `windows-<n>` (lues par
  l'API pour les mises à jour) ; build web (`flutter build web`) publié sur la branche `web-dist`
  (servie par `vixeo.app`). Pas de déploiement Forge depuis ce dépôt (28/11/2026). Couleurs
  des actions destructives : `VxColors.danger` / `dangerText`, `VxButtonKind.danger`.

## Branches

- Le travail se fait **directement sur `main`** (demande du développeur).

## État actuel

- Fait : connexion (code e-mail, Google et Apple dans un navigateur), inscription (profil d'abord), session persistante (jeton chiffré), connexion TV par code
  (tapé dans l'appli du téléphone), profil unique résolu automatiquement après la connexion, accueil (carrousel / grande image, « Continuer à regarder », rangées),
  fiche film et série (saisons, épisodes avec date de diffusion, distribution, recommandations,
  bande-annonce, « À voir » et listes, Vu, avis sur le film et la série, raccourcis « Où regarder »,
  « Commentaires », « Avis », « Vu par »), « Sorties au cinéma » (séances des cinémas proches, filtres lieu, rayon et date), page personne (`/person/:id` :
  biographie, « Connu pour », films et séries à part ; ouverte depuis
  la distribution et la recherche), recherche (filtres type / genre / années, tri, grande image
  sur grand écran, résultats groupés, recherches récentes synchronisées), notes IMDb (jeux de
  données importés par l'API) sinon TMDb, avec leurs votants (« Notes »), sur les titres et les épisodes,
  « À voir », « Avis » (notes et commentaires), « Paramètres » façon iOS (No spoil, « Lecture » :
  langues et lecture automatique,
  connecter une TV, Notifications (nouveaux épisodes, activité ; Windows par le
  canal temps réel, appli ouverte),
  déconnexion, mon compte : export et suppression, appareils connectés),
  vérification des
  mises à jour (Android / Windows, installées depuis l'appli), lecteur à
  moteurs par plateforme (natif sur Android / iOS, media_kit sur Windows : `docs/lecteur.md`),
  appli Windows (fenêtre, plein écran, installateur), mises en page téléphone et TV / grand
  écran, navigation à la télécommande.
- Fait aussi : messagerie (conversations directes et demandes, groupes, photos et vidéos, accusés
  de lecture, blocage) en temps réel (Reverb), page « Lire la suite » des résumés et biographies,
  notes des autres sites dans « Notes » (MDBList).
- Fait aussi : page « Notifications » de la navigation (demandes d'abonnement, prochains épisodes
  de « À voir », activité, pastille des non lues), compte privé et demandes d'abonnement,
  réseaux sociaux du profil, J'aime sur les avis des autres membres, push « Activité ».
- Fait aussi (23/11/2026) : réseau social des films et séries (fil d'actualité avec avis, vus,
  J'aime et listes, avis et commentaires avec spoilers, listes ordonnées avec « À voir » en tête,
  choix de la liste au marque-page, page de profil (aujourd'hui deux onglets : Profil,
  Statistiques ; l'activité en stories sur l'avatar),
  partage en image, fiche sociale, goûts en commun, premier lancement, signaler /
  bloquer / masquer, note proposée en fin de lecture avec son réglage). **Pas encore vérifié sur un
  appareil** (la CI compile et teste).
- Fait aussi (01/12/2026) : « Confidentialité » des paramètres (compte privé, moteurs de recherche,
  numéro vérifié par SMS, « Retrouver mes amis » par les contacts du téléphone, « Laisser mes amis me
  retrouver »), réglages plus compacts. **Pas encore essayé sur un appareil** (contacts, SMS).
- Vérifié de bout en bout (ancienne version web) contre l'API Laravel locale avec un faux TMDb.
- Pas encore vérifié sur un vrai PC Windows : lecture (media_kit), mise à jour par l'installateur,
  notifications (canal temps réel) ; la CI ne fait que compiler (matrice de
  `docs/lecteur.md`, `docs/windows-release.md`).
- Pas encore fait : appli iOS ; moments à passer et langues préférées du profil pas encore
  utilisés par le lecteur (les sous-titres de l'API, si) ; signature de l'installateur Windows.
