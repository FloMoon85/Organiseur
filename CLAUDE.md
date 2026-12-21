# Organiseur personnel — contexte du projet

Organiseur quotidien personnel : tableau de bord (météo, lune, horoscope), calendrier, séries
d'activité (sport/danse) avec planification hebdomadaire, tâches, repas avec planification,
mot du jour + dictionnaire, fun facts, wishlist, recommandations (films/séries/livres/musique)
avec import CSV/TXT, vêtements, plantes.

Prototype web avant portage Android. Stockage 100% local (`localStorage`), aucun backend,
aucun compte.

## Fichier et exécution

Tout est dans **`organiseur.html`** : un seul fichier HTML/CSS/JS, aucune dépendance externe,
aucun build. À ouvrir via un petit serveur local (`npx serve .`, `python -m http.server`, ou
Live Server) plutôt qu'en `file://` direct, pour que `fetch()` (météo, géocodage, import
`habits_seed.json`) fonctionne sans restriction CORS/sécurité navigateur. **Cas réel confirmé** :
en `file://`, Chrome envoie `Origin: null` sur les requêtes `fetch()` ; Open-Meteo et TMDB
répondent quand même avec `Access-Control-Allow-Origin` (donc météo/géocodage/films/séries
fonctionnent même sans serveur), mais **iTunes Search refuse spécifiquement `Origin: null`**
(aucun `Access-Control-Allow-Origin` dans sa réponse, vu dans l'onglet Réseau — la requête
échoue silencieusement, remontée par `searchItunesMusic` comme `null`/indisponible) — c'est la
cause réelle d'un essai récent où « Récupérer les jaquettes manquantes » ne trouvait aucune
jaquette pour aucun vinyle, alors que films/séries fonctionnaient très bien dans la même session
ouverte en double-clic. Toujours démarrer un serveur local avant d'utiliser la Collection
(onglet Vinyles en particulier), pas seulement pour l'import `habits_seed.json`. Même chose pour les
notifications des rappels : en `file://`, Chrome ferme la demande d'autorisation sans réponse.
**`Ouvrir organiseur.bat`** (double-clic) lance `py -m http.server 8000 --bind 127.0.0.1` dans une
fenêtre réduite (réutilisé s'il écoute déjà) puis ouvre `http://localhost:8000/organiseur.html`
**dans Chrome** s'il est installé (le navigateur par défaut de Windows est Edge sur cette machine). Le
port reste **fixe** : `localStorage` est lié à l'origine exacte (port compris), changer de port
ferait repartir de données vides.

À côté : `habits/<type>/<sous-catégorie>/*.jpg` (photos de vêtements classées à la main par
l'utilisateur, source de l'import initial de la garde-robe) et `habits_seed.json` (version
compressée/base64 générée hors-ligne, consommée par le bouton d'import dans l'appli — voir
la section Modèle de données). `listes/` contient des exports CSV ponctuels (films/livres/
musique), sans lien avec le code.

Le fichier est organisé en sections repérées par des commentaires `/* ===== NOM ===== */` :
UTILITAIRES, DONNEES STATIQUES, BASE DE DONNEES, MODALES, DASHBOARD, MOT DU JOUR, FUN FACTS,
CALENDRIER, SPORT (bibliothèque de séries), TACHES, WISHLIST, PROGRESSION, RECOMMANDATIONS,
GARDE-ROBE, PLANTES, REPAS, REGLAGES, RENDU GLOBAL, EVENEMENTS (delegation), INIT.

## Modèle de données

Racine `state`, persistée telle quelle en JSON sous la clé localStorage `organiseur_db`
(voir `defaultDB()` et `loadDB()` pour les valeurs par défaut / migration à l'ouverture). La
migration (valeurs par défaut pour les champs manquants d'une version antérieure) vit dans
`migrateDB(data)`, factorisée hors de `loadDB()` pour être réutilisée aussi par l'import de
sauvegarde (voir plus bas, section Réglages → Général) — un fichier exporté avec une ancienne
version du code doit pouvoir être réimporté sans planter sur des champs absents.

**Transfert entre appareils** (`exportDatabase`/`handleDatabaseImportFile`, Réglages → Général,
section « Sauvegarde / transfert ») : `localStorage` est isolé par appareil/navigateur — copier
juste `organiseur.html` sur un autre appareil (ex. portage Android) ne transfère aucune donnée.
Export : `JSON.stringify(state)` en `Blob` téléchargé via une balise `<a download>` temporaire
(pas de backend, aucun envoi réseau) — `downloadBlob(filename, content, mime)` factorise ce
téléchargement, réutilisé aussi par l'export CSV de la Collection (voir plus bas). Import : lit
le fichier via `FileReader` (pas `fetch()`, même raison que `habits_seed.json` — compatible
`file://`), passe les données par `migrateDB()`, puis **remplace entièrement** `state` après
confirmation explicite (`window.confirm`, action irréversible) — jamais une fusion avec les
données déjà présentes sur l'appareil cible. **Exhaustivité** : `state` est la racine *unique* de
tout ce qui est persisté — toute la codebase n'appelle jamais `localStorage` ailleurs que sur
`DB_KEY` (vérifié : deux appels au total, un `getItem` dans `loadDB`, un `setItem` dans
`saveDB`) — donc `JSON.stringify(state)` capture par construction tout (historique de suivi des
tâches, photos base64 des plantes et de la garde-robe, Collection, réglages...) sans case
possible d'oubli ; pas besoin de maintenir une liste de champs à exporter qui risquerait de se
désynchroniser à chaque nouvelle fonctionnalité.

- `settings` — `ville` (nom/lat/lon), `signeAstro`, `weatherCache` (résultat Open-Meteo du jour),
  `tmdbApiKey` (recherche films/séries), `groqApiKey` (horoscope + suggestions, voir
  Intégrations externes), `horoscopeCache` (`{date, signe, text}` — horoscope Groq du jour,
  régénéré si le jour ou le signe change).
- `calendar.events[]` — événements ponctuels : `id, title, date, category, note, linkedType,
  linkedId`. `category` référence `CAL_CATEGORIES` (anniversaire, rdv, concert, voyage, pro,
  `serie_sport`, `repas`, autre). `linkedType`/`linkedId` optionnels : `"serie"` → id dans
  `sport.series`, `"repas"` → id dans `meals.list` (permet de lier un événement ponctuel à une
  activité ou un repas de la bibliothèque, sans passer par la planification récurrente).
- `sport.series[]` — bibliothèque d'activités : `id, nom, categorie` (`SPORT_CATEGORIES` :
  haut_du_corps, bas_du_corps, cardio, mobilite, danse, autre — chacune a une couleur fixe,
  réutilisée pour les barres du calendrier), `exercices[]` (`id, ordre, nom, typeMesure`
  ("repetitions"|"duree"|"distance"), `series, repetitions, duree, dureeUnite`
  ("sec"|"min"|"heure" — unité d'affichage/saisie ; `duree` est toujours stocké en secondes),
  `distance, poids, reposSec, note`).
- `tasks.recurring[]` — tâches quotidiennes simples : `id, label, active`. `label` modifiable
  directement dans la liste (`renameRecurringTask`) : le libellé de chaque tâche est un
  `<input data-action="rec-rename">` plutôt qu'un texte statique, câblé via le listener `change`
  délégué global (comme `rec-toggle-active`) plutôt qu'un `addEventListener` local — évite de
  re-câbler après chaque re-rendu de `renderTasksManagerModal()`/`renderSettingsTasksInline()`
  (les deux affichent la même liste). Un renommage vide est ignoré (revient à l'ancien libellé
  affiché) plutôt que d'enregistrer un libellé vide.
- `tasks.scheduled[]` — tâches conditionnelles : `id, label, active, regle, action`.
  `regle` = `{type:"jourFixe", jours:[...]}` ou `{type:"alternance", cycle:[...]}` (rotation
  quotidienne par index de date). `action` = `{type:"texte", texte}` ou
  `{type:"serie", serieId}` (jourFixe) / rien, le `serieId` du jour venant alors de
  `regle.cycle` (alternance).
- `history[dateISO]` — suivi par jour : `dayDisabled, disabledReason, tasksDone{id:bool},
  seriesDone{serieId:{exId:bool}}, mealsDone{mealPlanId:bool}, mealsChoice{mealPlanId:mealId}`
  (le repas effectivement choisi quand une planification de repas propose plusieurs options).
  Créé à la volée (`getDayHistory(dateISO, createIfMissing)`), jamais pré-rempli pour tous les
  jours. **`dayDisabled`/`disabledReason` modifiables rétroactivement** : `setDayDisabled(disabled,
  dateISO=todayISO())`/`setDayDisabledReason(reason, dateISO=todayISO())` prennent un `dateISO`
  optionnel (même convention que `toggleTaskDone` etc., voir Conventions du code) — la case
  « Objectifs du jour » du tableau de bord (`#chk-day-disabled`, toujours aujourd'hui) et un
  second réglage identique dans la vue détaillée d'un jour du calendrier (`openDayModal`,
  `data-action="day-modal-toggle-disabled"` + `#day-modal-disabled-reason`, datés via
  `data-date`) partagent les mêmes fonctions. Bug réel corrigé : avant, impossible de marquer
  après coup une journée passée (ex. un déplacement oublié la veille) comme désactivée — seul le
  jour courant était modifiable, la vue détaillée d'un jour ne faisait qu'afficher un texte
  statique si `dayDisabled` était déjà vrai. Cocher la case dans la vue d'un jour réouvre cette
  même vue (`openDayModal(ui.dayModalDate)`, comme les autres actions de cette modale) pour
  afficher/masquer le champ raison selon le nouvel état.
- `wordOfDay.history[dateISO]` — `{fr:{mot,def}, ar:{mot,phon,trad}, es:{mot,trad}}`,
  enregistré une fois par jour réellement ouvert (pas rétroactif). Les mots eux-mêmes viennent
  de listes statiques (`WORDS_FR/AR/ES`), sélection déterministe par `daysSinceEpoch(date)`
  (`renderWordOfDay` : `WORDS_FR[seed % WORDS_FR.length]`, `WORDS_AR[(seed+7) % ...]`,
  `WORDS_ES[(seed+13) % ...]` — les décalages +7/+13 évitent juste que les 3 langues changent de
  mot le même jour civil, ils ne changent rien à la fréquence de répétition). **Bug réel
  remonté par l'utilisateur** : `WORDS_AR`/`WORDS_ES` ne comptaient à l'origine que 20 entrées
  chacune (vs 24 pour `WORDS_FR`) — un simple modulo sur une liste courte boucle forcément tous
  les *N* jours (*N* = longueur de la liste), donc deux dates espacées d'exactement 20 jours (ou
  d'un multiple de 20) retombaient sur le même mot arabe ET le même mot espagnol — constaté entre
  le 24 septembre et le 14 octobre 2026 (écart de 20 jours pile), alors que le mot français ne se
  répétait pas (24 ne divise pas 20). Pas un bug de logique, juste des listes trop courtes.
  Corrigé en étoffant les trois listes à 339 (FR), 294 (AR) et 292 (ES) entrées (plus aucune
  répétition perceptible avant environ 10-11 mois) — vérifié par un script de test injecté
  (`new Set(arr.map(w=>w.mot)).size === arr.length` sur les trois tableaux) qu'aucun doublon de
  `mot` ne s'est glissé dans l'ajout en masse (deux doublons réels trouvés et corrigés lors de
  cette vérification : "Ineffable" et "Sibyllin" avaient été réintroduits par erreur dans
  `WORDS_FR` alors qu'ils existaient déjà dans les 24 mots d'origine). Si le besoin revient
  (vraiment zéro répétition sur plusieurs années), il faudrait soit rallonger encore les listes,
  soit changer d'algorithme pour piocher sans remise en s'appuyant sur `wordOfDay.history` déjà
  persisté (liste des mots déjà tirés) plutôt que sur un simple modulo — pas fait ici, le
  gain List vs effort ne le justifiait pas pour un cycle de ~10 mois.
- `wishlist.categories[]` — `{id, label}`, catégories créées/renommées par l'utilisateur
  (« ⚙ Catégories » dans la carte « Liste de choses à faire ») ; seed par défaut achat/action/
  autre, mais **entièrement dynamique** ensuite — pas de liste figée dans le code. Renommer une
  catégorie (`openWishCategoryManagerModal`, input inline par catégorie, `change` déclenche la
  sauvegarde) ne change que `label`, jamais `id` : les `items[].categorie` qui référencent cet id
  restent valides après renommage. `wishlist.items[]` — `id, label, categorie` (id d'une entrée
  de `wishlist.categories`, modifiable après coup via l'éditeur d'item — `openWishAddModal`
  accepte un id existant, même modale que l'ajout), `done, doneAt, note, createdAt`.

  **Filtre par catégorie** (`renderWishlist`, chips `#wish-filters`) : pas de chip « Toutes »
  (retiré explicitement — demandé par l'utilisateur) — `ui.wishFilter` vaut `null` par défaut,
  et **aucune catégorie sélectionnée affiche une liste vide** (`<div class="empty-hint">
  Sélectionnez une catégorie ci-dessus pour afficher les éléments.</div>`), pas tout le contenu
  — changement demandé explicitement après coup (la toute première version, une fois le chip
  « Toutes » retiré, affichait tout par défaut ; comportement inversé sur retour direct de
  l'utilisateur). Cliquer un chip de catégorie filtre dessus ; recliquer le **même** chip déjà
  actif (`"wish-filter"` : si `ui.wishFilter===dataset.cat` alors `null`, sinon `dataset.cat`) le
  désélectionne et revient à la liste vide — il n'y a donc jamais de vue "tout confondu", une
  seule catégorie à la fois ou rien. Liste **triée par ordre alphabétique du libellé**
  (`localeCompare` fr, même principe que `recommendations.*`/`wardrobe.articles`/`plants.items`)
  — demandé explicitement pour rester cohérent avec la Collection, qui triait déjà ainsi.

**Progression** (carte « Progression » sur le tableau de bord, `renderProgress` — pas de
donnée persistée dédiée, tout est recalculé à la volée depuis `history`/`tasks`/`mealPlanning`/
`wishlist` existants) : score quotidien en % = points des éléments faits ce jour ÷ points
possibles ce jour-là, plus un bonus qui peut dépasser 100%. Barème **modifiable par
l'utilisateur** (`state.settings.points = {recurring, scheduled, meal, wishBonus}`, défauts
2/5/3/1 — valeurs d'origine quand c'étaient des constantes top-level `POINTS_RECURRING`/
`POINTS_SCHEDULED`/`POINTS_MEAL`/`POINTS_WISH_BONUS`, retirées lors du passage en réglage ;
migration crée `settings.points` et chaque sous-champ manquant avec ces mêmes défauts si absent)
via Réglages → Général (champs `#settings-points-*`, wirés comme les autres champs de cet onglet
— `change` direct après `openModal()`, pas le listener délégué global) : saisie invalide ou
négative clampée à 0, jamais de `NaN` stocké ; chaque changement appelle `renderProgress()` pour
recalculer le graphe immédiatement. `computeDayScore(dateISO)` recompte
le dénominateur pour CE jour précis (tâches récurrentes actives, tâches planifiées dues ce
jour via `isTaskDue`, repas dus via `getTodayMealPlans`) — une tâche planifiée liée à une série
touche un **crédit partiel** proportionnel aux exercices cochés (`points.scheduled *
doneCount/total`), pas un tout-ou-rien comme `computeStats` : bug réel corrigé, cocher un seul
exercice d'une série à plusieurs exercices ne changeait rien au score (donc au graphe) tant que
tous les exercices n'étaient pas cochés, ce qui donnait l'impression que le graphe ne se
mettait pas à jour à chaque case cochée. Le bonus compte les `wishlist.items` dont `doneAt`
tombe sur ce jour précis (pas juste `done`,
sinon un item coché il y a un mois compterait indéfiniment comme bonus du jour). Retourne
`null` (jour exclu, pas 0%) si `dayDisabled` ou si le dénominateur est réellement nul (rien de
programmé ce jour-là) ; `computeScoreSeries` construit la série en sautant les jours `null`
plutôt que d'y placer un trou visible. Période affichée : 30 derniers jours par défaut, ou
tout l'historique (`getEarliestHistoryDateISO`, première clé de `state.history`) via le bouton
de bascule (`ui.progressRange`) ; bascule aussi possible vers une vue tableau brute
(`ui.progressShowTable`) — un bouton « Suivi » à droite de cette bascule (`ui.progressShowSuivi`,
**masqué par défaut**, demandé explicitement) affiche sous le graphe/tableau le bloc « Suivi (30
derniers jours) » (taux par tâche + série, `renderTasksStats`, déplacé depuis « Objectifs du
jour ») ; `#tasks-stats` n'existe donc dans le DOM que quand ce bloc est affiché —
`renderTasksStats()` sort sans rien faire s'il est absent et `renderProgress()` l'appelle à la fin
de chaque rendu — plutôt que le graphe SVG (`renderProgressChart`, SVG à la main —
aucune lib de graphique, cohérent avec la contrainte « aucune dépendance externe » du projet ;
ligne 2px + ligne cible pointillée à 100% + points avec `<title>` pour l'info-bulle native au
survol, couleurs sur les tokens CSS `--accent`/`--text-muted`/`--border` existants pour suivre
le thème clair/sombre automatiquement). **Piège** : comme ce score recalcule à partir de
plusieurs sources (`tasksDone`, `seriesDone`, `mealsDone`, `wishlist.items`), `renderProgress()`
doit être appelée après **chaque** action qui coche/décoche l'un de ces éléments ou qui
active/désactive une journée (actuellement câblée dans `refreshTasksAndDayModal`,
`toggleMealPlanDone`, `chooseMealPlanOption`, `setDayDisabled`, `toggleWish` et `renderAll`) —
une nouvelle action de ce type ailleurs doit y penser explicitement, rien ne le déclenche
automatiquement.

- `recommendations.{films,series,animes,livres,musiques}[]` — carte « Collection » (renommée
  depuis « Recommandations » ; l'onglet `musiques` est affiché « Vinyles », singulier « Vinyle »
  dans le sélecteur Type) : `id, titre, auteur, annee, statut, note (0-5), tags[], jaquette,
  tmdbId` (id TMDB du film/série/animé, capturé quand l'entrée vient de la recherche), `prix`
  (nombre ou `null`, **uniquement pour `musiques`/Vinyles** — champ masqué dans la modale
  d'ajout/édition (`#reco-prix-row`, `hidden`) pour tout autre type, basculé en direct via le
  listener `change` du sélecteur Type plutôt que recalculé à l'ouverture seulement, pour suivre
  un changement de type avant l'enregistrement d'une nouvelle entrée), `createdAt`. Sous l'onglet
  Vinyles, `#reco-total-price` (recalculé dans `renderRecos`, `formatPrix` — locale `fr-FR`,
  2 décimales) affiche la somme des `prix` de la liste ; vide sur les autres onglets. **Animés** (`animes`) recherche via `searchTMDBAnime` — `/search/multi` de TMDB
  (pas un endpoint dédié « anime », TMDB n'en a pas ; filtré aux `media_type` `movie`/`tv`,
  `person` exclu — un animé peut être un film ou une série, d'où le multi-recherche plutôt que
  `/search/movie` ou `/search/tv` seul), même clé TMDB que films/séries. `GENRE_LISTS.animes`
  utilise un vocabulaire propre au genre (Shonen, Seinen, Isekai, Mecha...) plutôt que de
  réutiliser la liste films/séries. `recommendations.suggestions[]` — `{id, type, titre,
  jaquette, raison}`, **générées** une par une via Groq à partir de genres cochés, pas saisies à
  la main (voir `generateSuggestionsAction` et Intégrations externes plus bas) — **accumulées**
  (une nouvelle génération ajoute en tête sans effacer les précédentes), suppression
  individuelle uniquement via `deleteSuggestion`. `type` vaut une clé plurielle (`films`/
  `series`/`animes`/`livres`/`musiques`), affichée au singulier via `RECO_TYPE_SUGG_LABEL`.

  **Vider** (`clearCurrentRecoCategory`, bouton « 🗑 Vider cette catégorie ») : ne vide que
  `state.recommendations[ui.recoTab]`, pas les autres catégories — avant, un seul bouton vidait
  Films/Séries/Livres/Vinyles d'un coup. Message dédié si la catégorie active est déjà vide
  (« La liste X est déjà vide »), et un message « Veuillez sélectionner une catégorie d'abord »
  si `ui.recoTab` est vide — branche défensive qui ne se déclenche pas aujourd'hui vu que
  l'onglet a toujours une valeur par défaut (`"films"`), gardée au cas où ce invariant change.

  **`termine`** (bool, **toutes catégories sauf `musiques`**) : case à cocher directement dans
  chaque ligne (`data-action="reco-toggle-termine"`, câblée sur le listener `change` délégué
  global comme `wish-toggle`/`rec-toggle-active` — pas de `addEventListener` local) plutôt qu'un
  champ texte libre comme `statut` ; aussi éditable depuis la modale d'ajout/édition. Libellé
  contextuel par type (`RECO_TERMINE_LABEL`/`RECO_NON_TERMINE_LABEL`, pas d'entrée `musiques` —
  « Vu » pour films/séries/animés, « Lu » pour livres). La liste reste **triée par ordre
  alphabétique du titre** (`localeCompare` fr, comme `wardrobe.articles`/`plants.items`) qu'on
  coche ou non une entrée — explicitement demandé : un item coché ne doit ni changer de position
  ni être barré visuellement, seule la case à cocher indique son état. Une case à cocher globale
  (`#reco-hide-termine-chip`, bascule `ui.recoHideTermine`, hors tabs donc son libellé/état
  `active` est mis à jour directement dans `renderRecos` plutôt que dans une fonction de rendu
  séparée) permet de n'afficher que les entrées non `termine` — c'est le seul moyen prévu pour
  « voir ce qu'il reste à faire », pas un tri automatique. Un second chip (`#reco-check-all-
  chip`, `reco-toggle-all-termine`/`toggleAllRecoTermine`, même emplacement/visibilité que le
  chip de filtre, caché sur Vinyles et quand la catégorie est vide) bascule **toute la
  catégorie active** en une fois, pas seulement les entrées actuellement visibles/filtrées
  (cohérent avec « Vider cette catégorie » qui vide aussi la catégorie entière indépendamment du
  filtre affiché) : son libellé est recalculé à chaque rendu (« Tout cocher » si au moins une
  entrée n'est pas `termine`, sinon « Tout décocher ») plutôt que mémorisé, pour rester correct
  après un ajout/suppression d'item sans action sur ce chip précis. **Vinyles exclu exprès** (demandé
  explicitement — un vinyle dans la collection est par définition déjà écouté, rien à suivre) :
  `trackTermine = ui.recoTab!=="musiques"` désactive la case à cocher, le filtre et la ligne
  correspondante de la modale (`#reco-termine-row`, même bascule dynamique au changement de Type
  que `#reco-prix-row`) pour cet onglet ; `termine` y est forcé à `true` à l'enregistrement
  (`saveRecoFromModal`), mais ça ne se voit jamais nulle part vu l'absence de style « terminé ».
  Migration : toute entrée sans `termine` en reçoit un à `false`.

  **Bug réel rencontré puis abandonné** : une première version triait les entrées `termine` en
  fin de liste. Au-delà de `VISIBLE_COUNT` (5) entrées non dépliées, cocher un item le faisait
  sortir de `visible.slice(0, VISIBLE_COUNT)` au rendu suivant — il disparaissait de l'écran,
  perçu à tort comme une suppression alors que la donnée restait intacte. Corrigé une première
  fois en forçant `ui.recoExpanded = true` après chaque changement de `termine`, puis la
  fonctionnalité de tri elle-même a été retirée sur retour direct de l'utilisateur (préférence
  pour l'ordre alphabétique fixe) — ce correctif est donc redevenu inutile et a été retiré avec
  elle. Ne pas réintroduire un tri par `termine` sans revalider ce choix.

  **Ajout manuel d'une jaquette** (si la recherche n'en trouve pas) : dans `#reco-jaquette-row`
  de la modale d'ajout/édition, un `<input type="file" id="reco-jaquette-file">` à côté du champ
  URL existant, même principe que `plants.items`/`wardrobe.articles` (`compressImageToDataURL`
  au moment d'Enregistrer, pas à la sélection du fichier) mais avec ses **propres constantes de
  compression** (`RECO_JAQUETTE_MAXW=100, RECO_JAQUETTE_QUALITY=0.6`, pas `THUMB_MAXW/QUALITY`
  200px/0.65 de la garde-robe/plantes) — cohérent avec le choix déjà documenté plus bas de
  récupérer les jaquettes en très basse résolution (TMDB w92, iTunes artworkUrl60, OpenLibrary
  -S), jamais affichées au-delà de 52px. Le fichier importé prend le pas sur le champ URL s'il
  est renseigné (`saveRecoFromModal`, devenu `async` pour ça) ; un aperçu de la jaquette actuelle
  (`existing.jaquette`, marche aussi bien pour une URL que pour un data URL déjà importé) est
  affiché en mode édition, comme pour les plantes.

  **Jaquettes retirées pour les livres** (demandé explicitement — « n'apporte pas grand-chose ») :
  `showCover = ui.recoTab!=="livres"` force l'émoji 📖 même quand `item.jaquette` existe déjà
  (donnée gardée, juste plus affichée — une recherche/pick antérieure n'est pas effacée). Le champ
  « Jaquette — URL » de la modale (`#reco-jaquette-row`) se masque pareil pour ce type. Livres
  retiré de la liste `types` dans `fetchMissingJaquettes` (aucun intérêt à aller chercher une
  pochette qui ne sera jamais montrée).

  **Export CSV** (`exportAllRecoLists`, bouton « 💾 Exporter les listes (CSV) ») : un fichier par
  catégorie non vide (`recoListToCSV`, `liste_films.csv`/`liste_series.csv`/`liste_animes.csv`/
  `liste_livres.csv`/`liste_musiques.csv` — mêmes noms que ceux déjà présents dans `listes/`, à
  la casse/pluriel près, voir plus haut), BOM UTF-8 en tête pour une ouverture correcte dans
  Excel. Colonnes = celles reconnues à l'import (`titre,auteur,annee,statut,note,tags,jaquette`)
  + `prix` (vinyles seulement) ou `termine` (tout sauf vinyles) en colonne supplémentaire,
  ignorée sans erreur si on réimporte ce fichier plus tard (seules les colonnes de
  `RECO_HEADER_ALIASES` sont reconnues) — donc un aller-retour export→import perd `prix`/
  `termine`, ce n'est pas un export de sauvegarde complet (`exportDatabase`/JSON reste la seule
  voie sans perte, voir plus haut). **Limite navigateur** : comme c'est jusqu'à 5 téléchargements
  déclenchés dans la même boucle synchrone, Chrome/Edge peuvent proposer une bannière
  « autoriser les téléchargements multiples » à partir du 2ᵉ fichier — pas quelque chose que le
  code peut contourner, l'utilisateur doit l'accepter. Un fichier ne peut pas non plus être
  écrit directement dans `listes/` (sécurité navigateur, aucune API ne permet à une page de
  choisir un dossier de destination) : il atterrit dans le dossier de téléchargement par défaut,
  à déplacer à la main — même limite que `exportDatabase`.
- `tablatures.items[]` — onglet « Tablatures » de la Collection (chansons à la guitare en texte) :
  `id, titre, artiste, accordage` (texte libre, suggestions `TAB_TUNINGS` via `<datalist>`),
  `capo` (nombre ou `null`), `contenu` (texte brut, fins de ligne normalisées en `\n`),
  `createdAt`. **Volontairement hors de `state.recommendations`** (forme différente, aucun sens
  pour jaquettes/genres/suggestions/`termine`/export CSV) : seul le bouton d'onglet est partagé.
  `renderRecos()` bascule `#reco-main` (tout le contenu reco, suggestions comprises) et
  `#tab-section`, masque « Exporter » et « Jaquettes », et sort tôt vers `renderTablatures()` ;
  les boutons communs « + Ajouter », « Importer » et « Vider cette catégorie » sont aiguillés
  dans le dispatcher selon `ui.recoTab==="tablatures"`. Import multiple de fichiers texte
  (`handleTablatureImportFiles`, `#tab-import-input`) : nom de fichier « Artiste - Titre.txt »
  → artiste/titre (`parseTablatureFilename`), sinon tout devient le titre ; doublon titre+artiste
  ignoré et compté dans le message de fin. `readTextFileSmart` relit en Windows-1252 si l'UTF-8
  donne des `�` (vieux fichiers de tabs, accents sinon illisibles). Lecture dans une modale
  large en police à chasse fixe (`.tab-pre`, `white-space:pre` + défilement horizontal par
  défaut — replier casse l'alignement des portées), taille réglable A−/A+ (`ui.tabFontSize`, non
  persisté). Bouton « ↵ Retour à la ligne » (`tab-wrap`/`toggleTablatureWrap`, mémorisé dans
  `settings.tabWrap`, **propre à l'appareil** — dans `SYNC_LOCAL_FIELDS`, enregistré via
  `saveLocalOnly()` : le téléphone peut replier sans imposer ce choix au PC) : ajoute la classe `.wrap`
  (`pre-wrap` + `overflow-wrap:anywhere`) pour lire sans défilement horizontal sur téléphone.
  **Défilement automatique** (« ▶ Défilement »/« ⏸ Pause », `tabAutoscroll`) : fait défiler la
  `.modal` elle-même (c'est elle qui a `overflow-y`, pas le `<pre>`) par `requestAnimationFrame`
  avec accumulation des fractions de pixel ; vitesse 1-10 réglable −/+ pendant la lecture,
  **retenue par chanson** dans `vitesse` (champ optionnel, défaut 3 → `TAB_SCROLL_PX_PER_SEC`,
  progression non linéaire 4→50 px/s). S'arrête seul en bas de page, ou quand la modale est
  fermée/remplacée (`modal.isConnected` vérifié à chaque image). Demande un `wakeLock` écran
  pendant le défilement (téléphone posé sur le pupitre), ignoré s'il n'est pas supporté.
  **Test** : `requestAnimationFrame` ne tourne pas dans Chrome headless `--dump-dom` (un seul
  rappel, même avec `--virtual-time-budget`) — le remplacer par `setTimeout` dans le script de
  test injecté pour vérifier la logique. Liste
  triée par titre avec recherche titre/artiste (`ui.tabSearch`, listener `input` délégué) ; 5 premières seulement puis « Voir tout (n) »/« Réduire » (`#tab-toggle`, partage
  `ui.recoExpanded` et `reco-toggle-expand` avec les autres onglets), sauf pendant une recherche,
  qui affiche tous les résultats.
- `wardrobe.articles[]` — bibliothèque d'articles individuels (photo par vêtement) : `id, nom`
  (repris du nom de fichier à l'ajout — `filenameToName()` strip juste l'extension —, éditable
  ensuite ; `articleLabel(a)` = nom, sinon repli sur sousCategorie puis type), `photoBase64,
  type` (`ARTICLE_TYPES` : chaussures, pantalon, short, teeshirt, sweat, chemise — chacun rattaché à un
  `slot` : pieds, bas, haut), `sousCategorie` (texte libre, ex. cargo/jean/hoodie), `couleur`
  (texte libre, informatif), `compatibleWith[]` (autres article ids ; maintenu symétrique par
  `toggleArticleCompat` — lier A→B ajoute toujours B→A), `createdAt`.
- `wardrobe.outfits[]` — un « ensemble » : `id, categorie` (`WARDROBE_CATEGORIES` : ete, hiver,
  printemps-automne, danse), `articleIds: {pieds, bas, haut}` (chaque clé nullable — au moins un
  article OU une photo est requis, pas les trois obligatoires), `photoBase64` (optionnel, photo
  de l'ensemble complet), `tags[]`, `addedAt`. Composé via l'éditeur (`renderOutfitEditor`) qui
  filtre les emplacements suivants aux seuls articles compatibles avec ceux déjà choisis
  (`computeSlotCandidates` — intersection des `compatibleWith` des articles déjà choisis, mais
  **chaque `compatibleWith` est d'abord réduit aux seuls ids pertinents pour le type de
  l'emplacement filtré** avant de compter comme contrainte ; un article déjà choisi qui n'a
  aucune association connue *avec ce type d'emplacement précis* est ignoré dans l'intersection
  au lieu de la faire retomber à vide. Deux bugs réels corrigés successivement ici : (1) choisir
  un seul article sans aucune association annulait tout filtrage croisé pour les autres
  emplacements ; (2) plus subtil — un article choisi qui a bien des associations connues, mais
  seulement avec un *autre* type d'emplacement (ex. une chemise associée à des pantalons mais à
  aucune chaussure), faisait quand même retomber à vide le filtrage des chaussures, puisque son
  `compatibleWith` non filtré par type ne contenait aucune chaussure. Repli sur tous les articles
  du bon type seulement si aucun article déjà choisi n'a d'association connue *pertinente pour ce
  type d'emplacement*). À l'enregistrement, chaque paire d'articles choisis
  dans l'ensemble devient automatiquement compatible (`ensureArticleCompat`, appelée pour
  toutes les paires de `articleIds` non vides) si elle ne l'était pas déjà — contrairement à
  `toggleArticleCompat` (bouton « Associer », bascule), `ensureArticleCompat` n'ajoute jamais de
  doublon et ne retire jamais une association existante. Une case « Afficher tous les articles
  (ignorer les associations existantes) » (`ui.outfitShowAllChoices`, réinitialisée à chaque
  ouverture de l'éditeur) permet de désactiver ce filtrage pour composer une combinaison inédite
  — elle sera enregistrée comme nouvelle association grâce au point précédent, donc le filtrage
  normal en tiendra compte dès la prochaine ouverture. Import initial en masse depuis le dossier
  `habits/<type>/<sous-catégorie>/*.jpg` via `habits_seed.json` (généré hors-ligne avec Pillow,
  images compressées à ~420px/qualité 55 pour rester largement sous le quota `localStorage` —
  un essai à 900px/75 produisait ~24 Mo, au-delà du quota typique de 5-10 Mo). Les photos
  ajoutées à la main (articles et photo d'ensemble) passent par `compressImageToDataURL` avec
  les mêmes contraintes de quota en tête : `WARDROBE_PHOTO_MAXW`/`WARDROBE_PHOTO_QUALITY`
  (200px/0.65 — d'abord réduits de 700px/0.72 à 500px/0.65, puis à 200px après qu'une
  bibliothèque réelle de ~100 photos à 500px, ~4,3 Mo à elle seule, continuait à saturer le
  quota une fois combinée au reste de `state`). Le message du bouton de réduction affiche aussi
  la taille totale de toute la base (`JSON.stringify(state).length`), pas seulement celle des
  photos, pour diagnostiquer ce genre de cas où la compression seule ne suffit plus face au
  volume. Bouton
  « 🗜 Réduire les photos existantes » (`shrinkAllWardrobePhotos`, dans le `card-header` statique
  de la carte Vêtements, hors du conteneur reconstruit par `renderWardrobe()` — voir la
  convention plus bas sur les boutons hors conteneur re-rendu, donc réinitialisé manuellement en
  fin de fonction) : recompresse en place (`recompressDataURL`, même logique que
  `compressImageToDataURL` mais à partir d'un data URL déjà stocké plutôt que d'un `File`, et
  renvoie aussi la largeur réelle obtenue) toutes les photos déjà enregistrées (articles +
  ensembles) à cette même taille, pour libérer de la place sans tout réimporter. Le message de
  fin résume Ko avant/après et signale explicitement, par nom, toute photo qui n'a pas pu être
  recompressée (fichier corrompu — `img.onerror`) ou qui resterait au-dessus de 500px malgré
  tout — jamais d'échec silencieux même dans cette boucle. Le bouton
  « Importer habits_seed.json » (`handleWardrobeSeedFile`) lit le fichier via un `<input
  type="file">` classique (FileReader), pas `fetch()` — ça fonctionne aussi bien en `file://`
  qu'avec un serveur local. Un premier essai en `fetch()` échouait silencieusement pour
  l'utilisateur ouvrant `organiseur.html` en double-clic (pas de serveur, donc CORS bloque le
  chargement d'un fichier local) ; ne pas revenir à `fetch()` pour ce bouton précis.
- `plants.items[]` — bibliothèque de plantes (une entrée = une plante), même principe que
  `wardrobe.articles` mais sans notion de type/slot/association : `id, nom` (repris du nom de
  fichier à l'ajout — y compris en import en masse, voir plus bas —, éditable ensuite),
  `photoBase64` (même pipeline de compression que la garde-robe — `THUMB_MAXW`/`THUMB_QUALITY`,
  constantes renommées depuis `WARDROBE_PHOTO_*` quand les plantes les ont rejointes comme
  second consommateur), `ensoleillement` (id d'une entrée de `SUN_LEVELS` : faible, faible_moyen,
  moyen, moyen_fort, fort — cinq niveaux dont deux intermédiaires), `arrosage` (id d'une entrée
  de `WATER_LEVELS` : sec_avant_arrosage, humide_periode_sechage, tres_humide_permanent — ces
  deux listes sont statiques, pas dynamiques comme `wishlist.categories`), `note` (texte libre
  optionnel, affiché dans la galerie si renseigné), `createdAt`. Galerie triée par nom
  (`renderPlants`), modale d'ajout/édition unique (`openPlantAddModal`, accepte un id existant
  comme pour les autres éditeurs de ce genre dans le fichier). Migration : les anciennes valeurs
  d'`arrosage` (tres_sec/humide/beaucoup_eau, avant l'élargissement des choix) sont remappées
  vers les nouvelles dans `migrateDB` (`tres_sec`→`sec_avant_arrosage`, `humide`→
  `humide_periode_sechage`, `beaucoup_eau`→`tres_humide_permanent`) ; `note` absent devient `""`.
  Pas de bouton « Réduire les photos existantes » dédié pour les plantes (contrairement à la
  garde-robe) — les photos sont déjà compressées à la même taille réduite dès l'ajout, donc
  moins urgent ; à ajouter si le quota redevient un problème ici aussi.

  **Import en masse** (`handlePlantBulkImportFiles`, bouton « 📁 Importer un dossier de
  photos ») : contrairement à la garde-robe (`habits_seed.json` pré-compressé hors-ligne avec
  Pillow), les plantes utilisent un `<input type="file" webkitdirectory multiple>` qui lit les
  photos brutes directement dans le navigateur et les compresse à la volée avec la même
  fonction que l'ajout manuel (`compressImageToDataURL`) — pas besoin d'étape de prétraitement
  hors-ligne séparée. Chaque fichier devient une plante avec `ensoleillement:"moyen"` et
  `arrosage:"humide_periode_sechage"` par défaut (impossible à déduire d'une photo), à corriger
  ensuite via « Modifier » sur chaque plante. Les fichiers non-image (extension autre que
  jpg/jpeg/png/webp) sont filtrés silencieusement. Le texte du bouton (`#plant-bulk-import-
  label-text`, un `<span>` séparé à l'intérieur du `<label>` plutôt que le texte du `<label>`
  lui-même) affiche une progression `(n/total)` pendant l'import — modifier le `<span>` plutôt
  que le `<label>` évite de perturber l'`<input>` imbriqué pendant l'opération.
- `documents.items[]` — carte de haut niveau `#card-documents` « Documents importants » (4ᵉ carte,
  après Gestionnaire, même mécanisme `toggle-card`) : `id, nom, type` (`DOC_TYPES` : identité, permis, carte grise, carte vitale,
  mutuelle, assurance, autre), `note`, `photos[]` (data URLs, plusieurs possibles : recto/verso),
  `createdAt`. Compression **plus large que les vignettes** (`DOC_PHOTO_MAXW=1100`,
  `DOC_PHOTO_QUALITY=0.7`) car un document doit rester lisible — attention au quota
  `localStorage`. Cliquer la vignette ouvre toutes les photos du document en plein écran
  (`data-action="doc-zoom"`, voir « Agrandir une image » dans Conventions du code) ; le bouton
  « Voir » garde la modale `openDocumentViewer` (photos + note). Non chiffré :
  ces photos sont aussi dans l'export JSON de sauvegarde.
  La carte contient deux sous-sections : « Documents administratifs » (ci-dessus, `#sub-docs-admin`)
  et « Applications téléphone et mots de passe » (ci-dessous, `#sub-docs-apps`), repliables en
  accordéon (`toggle-sub`, repliées par défaut, voir « Regroupement des encarts ») ; la barre du
  code d'ouverture (état + « 🔒 Code »/« Verrouiller ») reste toujours visible au-dessus.

  **Code d'ouverture** (`settings.docsCode = {salt, hash}` ou `null`, SHA-256 salé via
  `crypto.subtle` — jamais le code en clair) : le `case "toggle-card"` délègue cette carte à
  `toggleDocumentsCard()`, qui ouvre une modale de saisie (`openDocsUnlockModal`) au lieu de
  déplier si un code existe et que `ui.docsUnlocked` est faux. Refermer la carte (ou
  « Verrouiller ») re-verrouille et remasque les mots de passe (`ui.appRevealed` vidé). Définir/
  changer/retirer via « 🔒 Code » en tête de carte (`openDocsCodeModal`, code actuel exigé pour
  changer ou retirer, 4 caractères min). **Verrou d'interface seulement** : les données restent en
  clair dans `localStorage`/l'export JSON (et dans le DOM même carte repliée). Code oublié =
  irrécupérable hors import d'une ancienne sauvegarde (ou suppression de `settings.docsCode` à la
  main dans les outils de développement).
- `phoneApps.folders[]` — `{id, nom}`, dossiers créés/renommés par l'utilisateur (« ⚙ Dossiers »,
  `openAppFolderManagerModal`), reflet des dossiers du téléphone ; dynamiques comme
  `wishlist.categories`. Suppression refusée (message dans `#app-folder-error`) tant que le
  dossier contient des applications. `phoneApps.items[]` — `id, nom, folderId` (`null` = « Sans
  dossier »), `identifiant, motDePasse, sansMotDePasse` (case « Pas de mot de passe / identifiant », placée en
  premier dans la modale : masque `#app-creds-fields` — identifiant ET mot de passe — et vide les
  deux à l'enregistrement), `note, createdAt`. Une ✓
  verte s'affiche en face de l'appli dès qu'un identifiant, un mot de passe ou `sansMotDePasse`
  est renseigné (= application « triée », `isPhoneAppSorted`) ; une ✓ apparaît aussi devant le
  nom d'un dossier quand toutes ses applications sont triées. Rendu (`renderPhoneApps`) : un
  `<details data-folder-id>` par dossier, trié par nom ; l'état ouvert vit dans
  `ui.appOpenFolders` (listener `toggle` en capture, l'évènement ne remonte pas) pour survivre
  aux re-rendus, comme `ui.appRevealed` pour l'affichage des mots de passe (masqués par défaut,
  boutons Afficher/Copier — `navigator.clipboard` peut échouer en `file://`, d'où l'alerte de
  repli). **Mots de passe stockés en clair** dans `localStorage` et dans l'export JSON.
- `meals.list[]` — `id, nom, categorie` (`MEAL_CATEGORIES` : petit-dejeuner, dejeuner, diner,
  plat-maison, autre), `note, createdAt`.
- `mealPlanning.scheduled[]` — même forme que `tasks.scheduled` mais pour les repas :
  `regle` = `{type:"jourFixe", jours:[...]}` (avec `mealIds:[...]` — un seul id = repas fixe,
  plusieurs = choix proposés ce jour-là, résolu dans `history[date].mealsChoice[planId]` quand
  l'utilisateur en sélectionne un) ou `{type:"alternance", cycle:[mealId,...]}` (rotation
  quotidienne, comme pour les séries — toujours un seul repas résolu, jamais un choix).
  Migration : les anciennes entrées avec `mealId` singulier sont converties en `mealIds:[id]`
  au chargement (`loadDB()`).

Toutes les listes utilisent des `id` texte générés par `uid(prefix)` — pas d'auto-incrément.

## Conventions du code

- **`state`** = données persistées (voir ci-dessus). **`ui`** = état transitoire non persisté
  (onglet actif, filtres, éditeur de modale en cours, etc.) — jamais sauvegardé, réinitialisé
  au rechargement.
- **Délégation d'événements globale** : un seul listener `click` et un seul `change` sur
  `document`, qui dispatchent sur l'attribut `data-action` de l'élément (`switch` géant en bas
  de fichier). Toute nouvelle interaction doit passer par un `data-action`, pas par un
  `addEventListener` ad hoc — sauf pour les champs de formulaire à l'intérieur d'une modale,
  câblés directement après `openModal()` (ex. `#serie-nom`, `#ev-cat`) car ils doivent réagir
  immédiatement, sans dépendre du re-rendu global.
- **Modales** (`openModal`/`closeModal`) : le clic sur le fond ne ferme la modale que si le
  *mousedown et le click* ont tous les deux eu lieu directement sur le fond (`downOnBackdrop`)
  — pas seulement le click — pour éviter qu'une sélection de texte commencée dans un champ et
  relâchée en dehors ne ferme la modale par erreur.
- **Retour au bon écran après une action dans une modale imbriquée** : `ui.modalContext`
  (`"tasks"|"series"|"settings"`) mémorise quel écran a ouvert l'éditeur en cours, et
  `refreshTasksManagerUI()`/`refreshSeriesManagerUI()` renvoient vers le bon écran après
  sauvegarde (au lieu de toujours rouvrir la liste autonome). Le calendrier fait pareil avec
  `ui.dayModalDate` : après avoir enregistré/supprimé un événement ou coché une tâche depuis la
  vue détaillée d'un jour, on rouvre cette même vue plutôt que de tout fermer.
- **Validation dans les modales** : jamais d'échec silencieux. Un `return` sans retour visuel
  a été une source de bugs réels (planification qui « ne faisait rien » au clic sur
  Enregistrer) — chaque validation ratée doit écrire un message dans un `<div id="...-error">`
  dédié à la modale plutôt que simplement `return`.
- **`saveDB()`** : `localStorage.setItem` est entouré d'un `try/catch` qui affiche une alerte
  claire (`window.alert`) si le stockage est plein (`QuotaExceededError`) plutôt que de laisser
  l'exception remonter en silence. Bug réel rencontré : un ajout de photo (garde-robe) qui
  dépassait le quota faisait planter `persist()` avant `closeModal()`/`renderWardrobe()` — la
  modale restait bloquée, l'entrée ajoutée en mémoire (`state`) mais jamais écrite sur disque,
  donc perdue au rechargement, sans aucun message pour comprendre pourquoi. Les photos
  compressées via `compressImageToDataURL` (garde-robe : 700px/qualité 0.72 à l'ajout manuel,
  contre 420px/qualité 55 pour l'import `habits_seed.json` — voir plus haut) sont la source la
  plus probable de dépassement de quota si la bibliothèque grossit.
- **Boutons statiques hors conteneur re-rendu** : un bouton mutant son propre `textContent`/
  `disabled` pendant une action asynchrone (ex. « 🔄 Générer une suggestion » pendant l'appel à
  Groq) doit explicitement se réinitialiser lui-même à la fin — s'il vit
  dans le HTML statique de la carte plutôt que dans un conteneur reconstruit par un `renderX()`
  (ex. `#reco-suggestions`), aucun re-rendu ne le remettra dans son état normal. Bug réel
  rencontré : le bouton restait bloqué sur « Génération… » et désactivé après le premier clic.
- **Fonctions de coché/décoché datées** : `toggleTaskDone`, `toggleExerciseDone`,
  `toggleSerieAll`, `toggleMealPlanDone` prennent toutes un `dateISO` optionnel (défaut :
  aujourd'hui). Les cases à cocher portent un attribut `data-date` lu par le listener délégué.
  Ça permet de réutiliser exactement le même rendu (`renderTaskItem`, `renderMealPlanRow`) à la
  fois dans l'encart « Objectifs du jour » (toujours aujourd'hui) et dans la vue détaillée d'un
  jour du calendrier (date arbitraire, passée ou future) sans dupliquer la logique.
- **Barres du calendrier** (`getDayBarColors`) : une couleur par « famille » d'éléments du
  jour, dédupliquée (`Array.from(new Set(colors))`) — plusieurs tâches/activités/repas de même
  nature le même jour ne donnent qu'une seule barre, pas une par élément. Les activités sont
  colorées par `categorie` de la série (`sportCategoryColor`), pas par une couleur unique. La
  légende (`renderCalLegend`) est générée depuis `SPORT_CATEGORIES` — ajouter une catégorie là
  suffit à la faire apparaître dans la légende et sur le calendrier.
- **Encarts repliables, repliés par défaut** (demandé explicitement — lisibilité, aller
  directement à la section qui intéresse) : chaque `<section class="card">` a la classe
  `collapsed` dès le HTML statique, et son `<h2>` porte `data-action="toggle-card"
  data-card="<id de la section>"` — le clic délégué (`case "toggle-card"`) fait juste
  `classList.toggle("collapsed")` sur la section, aucun état dans `ui` nécessaire. Le contenu
  (tout ce qui suit le titre/`.card-header`) est encapsulé dans un `<div class="card-body">` ;
  `.card.collapsed .card-body{display:none;}` cache ce bloc, et `.card h2::after` affiche un
  chevron (`▾`, pivoté à l'horizontale quand replié) pour indiquer l'état. **Pourquoi le
  `data-action` est posé sur le `<h2>` et pas sur tout `.card-header`** : la délégation globale
  utilise `e.target.closest("[data-action]")`, donc un clic sur un bouton d'action du header
  (ex. « + Ajouter ») trouve ce bouton en premier (plus proche) et ne déclenche jamais le
  toggle — mettre le `data-action` sur le conteneur entier aurait quand même fonctionné pour les
  boutons (même raison), mais l'aurait aussi déclenché pour un clic n'importe où dans le header
  vide, moins précis que cibler juste le titre. **`#card-progress`** : son contenu est
  entièrement régénéré par `renderProgress()` (`innerHTML` remplacé à chaque appel, y compris
  après chaque case cochée) — mais comme seul l'`innerHTML` change et jamais la classe de la
  `<section>` elle-même, l'état `collapsed`/déplié posé par un clic utilisateur **survit** à
  chaque re-rendu sans code dédié ; `renderProgress()` doit juste reproduire le même
  `<h2 data-action="toggle-card" data-card="card-progress">` et `<div class="card-body">` à
  chaque génération pour rester cohérent avec les autres encarts.
- **Regroupement des encarts** (demandé explicitement — moins de cartes à parcourir) : les 11
  encarts d'origine sont devenus **3** cartes de haut niveau (d'abord réduits à 5 avec
  `Calendrier`/`Repas` encore séparés, puis ces deux-là à leur tour intégrés à « Objectifs et
  planning » sur une demande de suivi) :
  - `#card-daily` « Informations journalières » = jour/date toujours visibles en tête, puis trois
    `.subsection` repliables en accordéon (`toggle-sub`, repliées par défaut) : « Météo et
    horoscope » (`#sub-meteo` — lune, météo, prévisions, horoscope), « Vocabulaire »
    (`#sub-vocabulaire`, ancien titre « Mot du jour », bouton Dictionnaire en en-tête) et
    « 5 fun facts du jour » (`#sub-funfacts`).
  - `#card-objectifs` « Objectifs et planning » = trois `.subsection` repliables en accordéon,
    dans cet ordre précis : (1) « Objectifs du jour » (`#sub-objectifs`), (2) « Calendrier » +
    `<div id="card-progress">` (Progression comprise, `#sub-calendrier`), (3) « Repas »
    (`#sub-repas`) — même mécanisme `toggle-sub` que dans Gestionnaire (voir ci-dessous), repliées
    par défaut. Avant, c'étaient des blocs encadrés `.card-group` ; ce cadre a été retiré
    (demandé — inutile une fois les blocs repliables), la classe et son CSS n'existent plus. La
    première sous-section d'une carte n'a pas de filet du haut (`.card-body > .subsection:first-child`).
  - `#card-gestionnaire` « Gestionnaire » = sous-section « Liste de choses à faire » (déplacée
    depuis « Objectifs et planning » sur demande explicite, placée au-dessus de Collection) +
    sous-section « Collection » + sous-section « Plantes » + sous-section « Vêtements ».
    **Exception au « un seul niveau de pli » ci-dessous** (demandé explicitement — ne dérouler que
    la partie qui intéresse ; idem pour les trois blocs d'Objectifs et planning) : Liste de choses à faire, Collection, Plantes et Vêtements sont chacune enveloppées dans un
    `<div class="subsection collapsed" id="sub-wishlist|sub-collection|sub-plantes|sub-vetements">` (en-tête
    `.card-header` + contenu dans `<div class="sub-body">`), **repliées par défaut**. Le `<h3>`
    porte `data-action="toggle-sub" data-sub="<id>"` ; c'est un **accordéon** : déplier une
    sous-section replie ses voisines (`:scope > .subsection` du même parent). Repliée, ses boutons
    d'action d'en-tête sont aussi masqués.
    Aucun état dans `ui` (classe CSS seulement, retour à tout replié au rechargement) ; les ids
    internes n'ont pas changé, donc aucun `renderX()` touché.

  **Principe de fusion** : chaque carte fusionnée reste une **seule** `.card` repliable (même
  mécanisme `toggle-card` que les autres, un seul niveau de pli — pas de sous-accordéons
  imbriqués). Chaque ancien encart devient une sous-section à l'intérieur, avec son titre en
  `<h3 class="subheading">` au lieu du `<h2>` d'origine (le CSS `.card h2::after`/curseur du
  chevron ne cible que les `<h2>`, donc les `<h3>` de sous-section n'héritent pas du style
  cliquable — normal, elles ne sont pas repliables individuellement). Les boutons d'action qui
  vivaient dans le `.card-header` de chaque ancien encart sont conservés tels quels, regroupés
  avec leur `<h3>` dans un `.card-header` générique (la classe ne dépend pas de `<h2>` — ajout de
  la règle `.card-header h3{margin:0;}` à côté de `.card-header h2{margin:0;}` pour l'alignement
  flex). **Tous les ids de contenu internes sont restés identiques** (`#wish-list`,
  `#today-tasks-list`, `#reco-list`, `#plant-gallery`, `#wardrobe-tab-content`, etc.) — aucune
  fonction `renderX()` n'a eu besoin d'être modifiée, seule `renderProgress()` a changé sa
  propre en-tête générée (`<h3 class="subheading">Progression</h3>` + `.card-header` au lieu du
  `<h2 data-action="toggle-card">` + `.card-body` d'origine, puisque `#card-progress` n'est plus
  une `.card` de haut niveau repliable à part entière mais un simple `<div>` imbriqué dans
  `#card-objectifs`). Les ids de section retirés (`card-dashboard`, `card-wardrobe`,
  `card-plants`, `card-tasks`, `card-word`, `card-funfacts`, `card-wishlist`, `card-recos`,
  `card-calendar`, `card-meals`) n'étaient référencés nulle part ailleurs dans le JS/CSS
  (vérifié par recherche globale avant
  suppression) — sûr de les renommer sans casser autre chose.
- **Scroll horizontal sur mobile** (bug réel repéré par lecture du CSS, pas de framework
  responsive) : `.reco-tabs` (5 onglets Films/Séries/Animés/Livres/Vinyles) et `.settings-tabs`
  (4 onglets Réglages) étaient en `display:flex` **sans** `flex-wrap:wrap` — sur un écran étroit
  les boutons d'onglets (largeur intrinsèque au texte, pas de `flex-shrink` utile en dessous de
  leur contenu) débordaient, et comme rien dans la page n'a de `overflow-x:hidden` de secours
  (`body`/`html`/`#app`), ce débordement élargissait toute la page → scroll gauche-droite sur
  tout l'écran, pas juste sur ces deux rangées. Corrigé en ajoutant `flex-wrap:wrap` aux deux
  (les onglets passent sur plusieurs lignes au lieu de déborder). Vérifié sans dépendance externe
  via Chrome headless (`document.documentElement.scrollWidth - window.innerWidth <= 0`, Collection
  dépliée + Réglages ouverts) : aucun débordement constaté. **Limite de l'environnement de test** :
  `--window-size` en dessous d'environ 500px semble ignoré par ce Chrome headless (`window.
  innerWidth` reste bloqué à 500 quel que soit `--window-size=320,...`/`375,...` demandé) — testé
  à 500px de large faute de pouvoir forcer plus étroit en CLI pur (l'émulation d'appareil mobile
  précise nécessiterait le protocole DevTools/Device Metrics Override, pas juste des flags), mais
  `flex-wrap` est un mécanisme indépendant de la largeur : une fois activé, les onglets
  continuent de s'empiler sur autant de lignes que nécessaire à n'importe quelle largeur, donc la
  correction tient en dessous de 500px aussi sans qu'un test supplémentaire soit nécessaire pour
  s'en convaincre.
- **« Informations journalières » ne rétrécissait pas sur mobile, contrairement aux deux autres
  cartes fusionnées** (bug réel, signalé par l'utilisateur après le regroupement en 3 cartes) :
  cause différente du point précédent — ici pas de `flex-wrap` manquant, mais le classique piège
  CSS Grid du **min-width auto qui fait déborder la grille**. `#app` est une grille
  (`display:grid`) et chaque `.card` est un item de grille ; par défaut, un item de grille a
  `min-width:auto`, qui se résout à la largeur min-content de son contenu — et `.dash-forecast`
  (bande météo 7 jours, `display:flex;overflow-x:auto`, chaque `.forecast-day` en
  `min-width:52px`) a un min-content d'environ 412px (7×52px + les `gap`). Le `overflow-x:auto`
  posé sur `.dash-forecast` lui-même ne change **que son propre** débordement interne — il ne
  change rien au calcul de min-width automatique de l'ANCÊTRE qui est l'item de grille
  (`.card-daily`), plusieurs niveaux au-dessus (`.card` → `.card-body` → `.dash-forecast`) ; la
  spec ne met ce min-width automatique à zéro que quand `overflow` est posé sur l'item de grille
  lui-même, pas sur un descendant. Résultat : la carte entière (et donc la grille, et donc toute
  la page) refusait de rétrécir en dessous d'environ 412px, même si la bande météo est conçue
  pour défiler horizontalement toute seule. « Objectifs et planning » et « Gestionnaire »
  n'avaient par chance aucun élément interne avec un `min-width` en px aussi agressif (la grille
  du calendrier utilise `repeat(7,1fr)`, qui rétrécit proportionnellement sans ce piège), d'où
  l'écart de comportement entre les 3 cartes repéré par l'utilisateur. **Corrigé** par
  `min-width:0` sur la règle `.card` elle-même (pas sur `.dash-forecast`, qui garde son
  comportement de défilement interne inchangé) — un item de grille a le droit de rétrécir en
  dessous du min-content de son contenu dès que cette propriété est explicite, laissant
  `overflow-x:auto` de `.dash-forecast` reprendre la main pour son propre débordement. Vérifié en
  forçant `#app{max-width:320px}` via un style injecté en test (le `--window-size` de Chrome
  headless étant bloqué à ~500px minimum, voir point précédent) : plus aucun élément de
  « Informations journalières » ne dépasse son conteneur, `.dash-forecast` garde bien son scroll
  interne (`scrollWidth > clientWidth`), et les deux autres cartes fusionnées restent correctes
  aussi.
- **Rafraîchissement visuel** (demandé explicitement — « l'apparence est assez simpliste ») :
  toujours **aucune dépendance externe** (pas de web font Google Fonts/CDN, pas de librairie
  d'icônes) — tout le polish vient de CSS pur sur les tokens déjà en place. Ajouts : `--accent-
  dark` (dégradé 135° sur les boutons/chips/onglets actifs/titre), `--radius-sm` (9px, remplace
  les rayons `8px` codés en dur un peu partout pour cohérence), `--shadow-sm`/`--shadow-hover`
  (élévation à deux niveaux, en plus de `--shadow` existant). Titre de la barre du haut en texte
  dégradé (`background-clip:text` + `-webkit-text-fill-color:transparent` requis pour la
  compatibilité). Chaque `<h2>` de carte de haut niveau gagne une barre colorée via `::before`
  (safe uniquement parce que les 3 cartes fusionnées ont toutes un `<h2>` en enfant direct de
  `.card`, pas dans un `.card-header` — vérifié avant d'ajouter la règle, sinon le `margin-left:
  auto` du chevron n'aurait poussé nulle part puisque le h2 n'aurait pas été pleine largeur).
  Boutons/chips/onglets actifs/`.cal-day.today` passent au dégradé + transitions hover/active
  (translateY + ombre), au lieu d'un simple `filter:brightness`. Petites touches récurrentes :
  bordure gauche colorée sur les encarts "mis en avant" (`.dash-horoscope`, `.word-block`) et
  survol `border-color:var(--accent)` sur les lignes de liste cliquables (`.wish-item`,
  `.reco-item`, `.agenda-item`, `.list-row`, `.sugg-card`, `.outfit-card`) pour signaler
  l'interactivité sans changer leur structure. **Graphe de Progression** (`renderProgressChart`) :
  suivi la skill `dataviz` du projet (single-series → pas de légende nécessaire, le titre
  suffit) — points passés de `r=2.5` à `r=4` (le spec mark impose `>=4`, soit 8px de diamètre) et
  dotés d'un anneau `stroke:var(--card-bg)` pour rester lisibles là où ils croisent la ligne ;
  ajout d'une aire sous la courbe (`<polygon class="pc-area">` + `<linearGradient
  id="progressAreaGradient">` dans un `<defs>`, opacité ~18% → 0, teinte unique `var(--accent)`,
  jamais un dégradé multi-teintes — conforme à la règle « sequential = une seule teinte »). Pas
  de palette catégorielle introduite (une seule série), donc pas de script de validation CVD à
  lancer ici — seulement pertinent si une 2ᵉ série de couleur distincte venait s'ajouter au même
  graphe. Vérifié visuellement par captures d'écran Chrome headless (`--screenshot`, clair/sombre
  forcé via override inline des variables CSS, + une modale ouverte) plutôt que par simple lecture
  du DOM, puisqu'il s'agit d'un changement d'apparence et non de comportement.
- **Agrandir une image** (demandé explicitement — plantes, documents, vêtements, jaquettes...) :
  visionneuse plein écran `#image-viewer` (section MODALES, `openImageViewer(srcs, index,
  caption)`, état dans `ui.imageViewer`), **hors de `#modal-container`** et `z-index:80` pour
  s'ouvrir par-dessus une modale d'édition sans la fermer. Toute nouvelle image cliquable reçoit
  `class="zoomable" data-action="img-zoom"` (+ `data-caption` facultatif) ; un conteneur
  `[data-zoom-group]` (collage d'articles d'un ensemble) fait naviguer entre ses images (flèches
  ← →, Échap ou clic n'importe où pour fermer). Volontairement **pas** sur les vignettes du
  sélecteur d'articles de l'éditeur d'ensemble ni sur les résultats de recherche de la
  Collection : là, cliquer sert à choisir. Jaquettes stockées en très basse résolution →
  `hiResImageURL` demande une version plus grande au même service pour l'affichage seulement
  (TMDB `w500`, iTunes `600x600bb`, Open Library `-L`), repli sur l'URL d'origine en cas
  d'erreur ; rien n'est réenregistré. Les data URLs (photos importées) s'affichent telles
  quelles, donc à leur résolution compressée (200px pour plantes/vêtements).
- Texte UI et messages toujours en français. Pas de commentaires expliquant le *quoi* (les noms
  parlent d'eux-mêmes) — seulement le *pourquoi* quand ce n'est pas évident.

## Intégrations externes

- **Météo (Open-Meteo)** : réellement branchée, sans clé. Appelée seulement si une ville est
  configurée dans les réglages ; résultat mis en cache un jour (`settings.weatherCache`).
- **Géocodage (Open-Meteo)** : réellement branché, pour la recherche de ville dans les réglages.
- **Recherche pour les recommandations** : réellement branchée dans la modale « Nouvelle
  entrée » (`performRecoSearch`, dispatchée par type via `searchByRecoType`) — un champ
  recherche + résultats cliquables remplissent titre/auteur/année/jaquette, sur le même
  principe que la recherche de ville. **Toutes les jaquettes sont volontairement récupérées en
  très basse résolution** (demandé explicitement — juste pour reconnaître visuellement une
  entrée dans la petite vignette `.reco-cover` de 36-52px, jamais affichée plus grande ailleurs
  dans l'appli) : TMDB `w92` (le plus petit format standard, pas `w342`), Open Library suffixe
  `-S` (pas `-M`), iTunes `artworkUrl60` (repli `artworkUrl100` — ancien code faisait l'inverse,
  upscalait volontairement vers `600x600`, inutile vu la taille d'affichage réelle). **Livres** :
  Open Library (`searchOpenLibrary`, endpoint `openlibrary.org/search.json`), sans clé.
  Anciennement Google Books (`searchGoogleBooks`) — abandonné : son quota anonyme sans clé
  (`books.googleapis.com`, pas de paramètre `key=`) s'est retrouvé en HTTP 429 « Queries per day »
  de façon persistante (plusieurs jours de suite, pas juste un pic ponctuel), probablement un
  quota global partagé entre tous les appelants anonymes plutôt qu'un quota par IP — donc pas
  quelque chose qu'on peut attendre que ça se résolve tout seul. Si Open Library tombe en panne un
  jour, `res.ok` est vérifié (voir plus bas) donc ça remonte un message clair plutôt qu'un échec
  silencieux ; chercher une autre alternative sans clé plutôt que de revenir à Google Books.
  **Musique** : iTunes Search (`searchItunesMusic`), sans clé — rate-limit réel observé en testant
  (plusieurs appels rapprochés suffisent à déclencher un blocage réseau type « Failed to fetch »,
  pas une réponse HTTP propre ; se résorbe après une pause, pas un bug du code). **Cause réelle
  bien plus fréquente, diagnostiquée via l'onglet Réseau du navigateur** : iTunes Search rejette
  les requêtes avec `Origin: null` (voir section Fichier et exécution plus haut) — en `file://`,
  `searchItunesMusic` échoue silencieusement à chaque appel (remonté comme service indisponible)
  alors qu'Open-Meteo/TMDB s'en moquent. Le `fetchMissingJaquettes` qui ne trouvait aucune
  jaquette pour aucun vinyle, malgré films/séries fonctionnels dans la même session, venait de là
  — pas du rate-limit ; un serveur local (`python -m http.server`, etc.) résout le problème.
  **Films** : TMDB
  (`searchTMDBFilms`, endpoint `/search/movie`). **Séries** : TMDB aussi (`searchTMDBSeries`,
  endpoint `/search/tv`, mappe `name`/`first_air_date` au lieu de `title`/`release_date`). Les
  deux nécessitent la même clé gratuite (compte sur themoviedb.org), saisie dans Réglages →
  Général (`state.settings.tmdbApiKey`) ; sans clé, la recherche affiche un message invitant à en
  ajouter une plutôt que d'échouer silencieusement. `searchByRecoType` retourne `null` (distinct
  de `[]`) pour signaler « API non configurée » vs « aucun résultat ».

  **Récupération en masse des jaquettes manquantes** (`fetchMissingJaquettes`, bouton
  « 🖼 Récupérer les jaquettes manquantes » dans le `card-header` statique de Collection, hors
  conteneur reconstruit par `renderRecos()` — texte de progression dans un `<span>` interne
  plutôt que le `<button>` lui-même, même raison que les autres boutons hors conteneur re-rendu)
  : parcourt **films/séries/animés/vinyles** (pas livres — voir plus haut, pas seulement l'onglet
  actif) à la recherche d'entrées sans `jaquette`, et pour chacune relance une recherche
  (`searchByRecoType(type, titre + auteur)`) pour ne récupérer que la pochette du premier
  résultat — même mécanisme que la vérification des suggestions Groq, réutilisé tel quel. Le
  message de fin distingue explicitement deux cas plutôt que de tout confondre en « rien trouvé »
  (bug réel : les vinyles importés en masse ne récupéraient aucune jaquette parce qu'iTunes était
  rate-limité par des tests répétés le jour même, et le message « 0 récupérée(s) » donnait
  l'impression — à tort — qu'aucune jaquette n'existait, pas que le service était indisponible) :
  `searchByRecoType` qui renvoie `null` (service indisponible : clé manquante, hors-ligne,
  rate-limit) incrémente un compteur `unavailable` séparé de celles où une recherche a
  effectivement abouti sans résultat exploitable, et le message final les rapporte séparément.
  **Deuxième bug réel, trouvé via ce compteur `unavailable`** : sur une bibliothèque de ~30-40
  entrées sans jaquette (cas réel après l'import en masse des vinyles), la boucle enchaînait les
  appels `fetch` sans aucune pause, assez vite pour déclencher le vrai rate-limit iTunes en plein
  milieu de la boucle elle-même (pas seulement à cause de tests précédents dans la même session) —
  quasiment toutes les recherches remontaient `null` d'un coup. Corrigé par `sleep(ms)` (helper
  générique, section UTILITAIRES) et un `await sleep(350)` entre deux itérations de la boucle
  (pas avant la toute première) : assez pour rester sous le seuil de blocage d'iTunes/TMDB sans
  rendre l'opération perceptiblement plus lente pour l'utilisateur.
- **Groq** (`callGroq`, modèle `openai/gpt-oss-120b` — les modèles Llama (ex. `llama-3.3-70b-
  versatile`) sont passés Enterprise-only et ne fonctionnent plus avec une clé gratuite, vérifier
  `console.groq.com/docs/models` en cas de nouvelle panne similaire, endpoint OpenAI-compatible
  `api.groq.com/openai/v1/chat/completions`) : clé gratuite (compte sur console.groq.com),
  saisie dans Réglages → Général (`state.settings.groqApiKey`) — mutualisée entre l'horoscope
  et les suggestions de recommandations. Sans clé, les deux affichent simplement « Clé API Groq
  manquante pour cette fonctionnalité » (pas de repli sur un contenu statique).
- **Horoscope** (`renderHoroscope`/`fetchHoroscopeFromGroq`) : généré par Groq (texte libre,
  2-3 phrases, pas une vraie analyse astrale — au même titre que la plupart des APIs horoscope
  gratuites), mis en cache un jour par signe (`settings.horoscopeCache`, même principe que
  `weatherCache`) pour ne pas regénérer à chaque ouverture du tableau de bord.
- **Suggestions de recommandations** (`generateSuggestionsAction`, bouton « 🔄 Générer une
  suggestion ») : pilotées par genre plutôt que par analyse de tout l'historique noté — évite
  de renvoyer des centaines de titres (musique) à chaque génération. Des cases à cocher par
  genre (`GENRE_LISTS`, listes fixes par type films/series/livres/musiques, sélection multiple
  dans `ui.recoGenreFilter[type]`) sont proposées sous l'onglet actif ; au clic, Groq propose un
  titre pour le(s) genre(s) coché(s) (`generateSuggestionViaGroq`) en évitant les titres déjà
  dans `recommendations[type]` (envoyés à Groq comme liste à exclure — juste les titres, pas de
  métadonnées, donc coût négligeable même avec une grosse bibliothèque musique). Le titre
  proposé est ensuite vérifié via `searchByRecoType` (même recherche que l'ajout manuel) pour
  confirmer qu'il existe réellement et récupérer une vraie jaquette — sans ça Groq peut inventer
  un titre. En cas de doublon (déjà possédé) ou de titre introuvable, jusqu'à 3 tentatives avec
  la liste des titres déjà rejetés renvoyée à Groq, puis message d'échec. Chaque génération
  ajoute une suggestion en tête de `recommendations.suggestions[]` (accumulation, pas de
  remplacement en bloc).
- **Mot du jour, dictionnaire** : données locales statiques — pas d'API externe branchée.

## Tester une modification

Pas de framework de test. La méthode utilisée tout au long du projet : construire une copie
temporaire du fichier avec un `<script>` de test injecté juste avant `renderAll();`, qui
simule des clics/changements réels (`el.click()`, `dispatchEvent(new Event("change"))`) et
écrit un résumé JSON dans un `<pre id="test-output">`, puis charger cette copie avec Edge en
mode headless (`msedge.exe --headless --disable-gpu --allow-file-access-from-files --dump-dom`)
et lire ce `<pre>` dans la sortie. Toujours supprimer les fichiers de test temporaires du
dossier du projet après coup (ils ne doivent jamais rester à côté de `organiseur.html`).

Piège vécu : un re-rendu de modale via `openModal()` remplace les éléments DOM ; toute
référence gardée sur un ancien élément (ex. dans un script de test qui clique deux fois sur des
éléments capturés avant un re-rendu intermédiaire) devient obsolète. Toujours re-`querySelector`
après une action qui peut déclencher un re-rendu.

Panne vécue : `msedge.exe` s'est mis à ne plus rien produire du tout, même sur `--version` seul
(sortie vide, code de sortie 0, sur Bash et PowerShell), juste après qu'Edge se soit mis à jour
tout seul en tâche de fond (deux dossiers de version présents sous `Application/`, ex.
`154.0.4258.37` et `.48`) — une instance Edge graphique déjà lancée sur la machine (confirmé via
`Get-Process msedge` : plusieurs PID réels) absorbe la commande sans lancer de vraie session
headless, au lieu de simplement échouer. **Contournement qui fonctionne** : le navigateur réel de
l'utilisateur étant Chrome (pas Edge), utiliser `chrome.exe` (`C:\Program Files\Google\Chrome\
Application\chrome.exe`) plutôt que `msedge.exe`, **avec un `--user-data-dir` pointant vers un
dossier temporaire dédié** (`--headless --disable-gpu --no-sandbox --user-data-dir=<tmp isolé>
--dump-dom <url>`) — même si Chrome tourne déjà avec plusieurs fenêtres réelles ouvertes au
moment du test, un profil isolé évite le conflit de singleton qui bloquait Edge. Supprimer ce
dossier de profil temporaire après usage (comme les fichiers de test).

**Limite de `--dump-dom`** : il capture le DOM au moment de l'évènement `load`, sans attendre une
tâche asynchrone lancée ensuite (un `fetch()` dans un test injecté peut ne pas être résolu à
temps — le `<pre id="test-output">` apparaît vide/absent dans le dump). Pour un test qui doit
interroger une API externe (ex. vérifier si une requête réseau précise est bloquée par
l'environnement), utiliser une **XHR synchrone** (`xhr.open(method, url, false)`) dans le script
injecté plutôt que `fetch()`/`async` : ça bloque l'exécution du `<script>` (donc retarde `load`)
jusqu'à la vraie réponse, garantissant que le résultat est déjà dans le DOM au moment du dump —
utile uniquement pour ce genre de sonde de test ponctuelle, jamais dans le code de l'appli
elle-même (XHR synchrone est deprecated, `fetch`/`async` reste la norme partout ailleurs). Servir
la copie de test via un vrai serveur local (`python -m http.server <port> --bind 127.0.0.1`, pas
`file://`) pour que les requêtes réseau externes fonctionnent sans restriction CORS pendant le
test, comme en usage normal (voir plus haut) — et bien arrêter ce serveur de test après coup
(`Get-NetTCPConnection -LocalPort <port>` pour retrouver son PID si `pkill`/fermeture du terminal
ne suffit pas, un process Windows natif n'étant pas toujours visible depuis `ps` sous Git Bash).

## Rappels et check-in

Section `RAPPELS` (juste avant SYNCHRONISATION), panneau ouvert par 🔔 dans la barre du haut
(`openRemindersModal`).

- `settings.reminders = {times:["HH:MM"...], pageUrl}` (synchronisé, défauts 09:00/12:00/21:00) ;
  `settings.reminderState = {lastFired:{"HH:MM":dateISO}, snoozeUntil}` est **propre à l'appareil**
  (dans `SYNC_LOCAL_FIELDS`, enregistré via `saveLocalOnly()`) — sinon chaque rappel déclenché
  provoquerait un envoi de synchro et des conflits avec le téléphone. Une heure déjà passée au
  moment où on la crée (ou à la migration) est marquée déclenchée pour ne pas provoquer de
  rattrapage immédiat.
- Bulle `#checkin-bubble` (hors `#modal-container`, cohabite avec une modale) : tâches du jour
  restantes (mêmes que `getTodayItems`) + tâches à jour(s) fixe(s) dues d'ici dimanche. Les cases
  (`data-action="checkin-toggle"`) appellent `toggleTaskDone`/`toggleSerieAll` ; `renderTasksCard()`
  appelle `renderCheckin()`, donc la bulle suit toute validation faite ailleurs. `ui.checkinKeys`
  garde affichées (barrées) les tâches cochées pendant que la bulle est ouverte. `#checkin` dans
  l'URL ouvre la bulle au chargement (puis le hash est retiré).
- `checkReminders(now)` toutes les 30 s + au retour sur l'onglet : retard ≤ 5 min = bulle +
  notification système ; plus ancien = rattrapage (une seule bulle, sans notification, seulement
  onglet visible). Rien s'il ne reste aucune tâche. `new Notification` est en `try/catch` (Chrome
  Android refuse le constructeur hors service worker).
- Export agenda `buildRemindersICS` : un VEVENT quotidien de 5 min par heure, VTIMEZONE
  Europe/Paris, VALARM `TRIGGER:PT0M`, UID stable `organiseur-checkin-HHMM@organiseur.local`,
  `SEQUENCE` croissante, lignes repliées à 75 octets UTF-8, CRLF.

## Synchronisation entre appareils (Gist GitHub)

Section `SYNCHRONISATION (Gist GitHub)` (juste avant RENDU GLOBAL), réglage dans Réglages → Général
(`renderSettingsSyncBlock`) + pastille d'état `#sync-status` dans la barre du haut (clic = synchro
immédiate). Demandé pour partager les données entre le PC et le téléphone (page copiée en local sur
le téléphone, `localStorage` isolé par appareil).

- Config **propre à l'appareil** dans `state.settings.sync` = `{token, gistId, lastVersion, dirty,
  lastSyncAt}` (`null` = désactivée). `SYNC_LOCAL_FIELDS` (`tmdbApiKey`, `groqApiKey`, `sync`, `reminderState`, `tabWrap`) ne
  sont jamais envoyés ni écrasés par la version en ligne ; `sync` est aussi retiré de l'export JSON
  et conservé lors d'un import de sauvegarde.
- Stockage : Gist **secret** créé par l'appli (jeton GitHub classic, droit `gist` seul). L'API Gist
  ne renvoie que 1 Mo par fichier → données découpées en `organiseur.partN.json` (300 000
  caractères chacun, ~8 morceaux pour ~2,3 Mo) + `organiseur.json` = manifeste `{format, parts, ...}`.
- **Chiffrement de bout en bout** (demandé : un Gist « secret » n'est pas privé, il est lisible par
  quiconque a son lien — documents, mots de passe d'applis, photos y étaient en clair) : manifeste
  `format:3` = `{enc:"AES-GCM-256", kdf:"PBKDF2-SHA256", iter:250000, salt, iv, gzip}`, morceaux =
  base64 du chiffré. Texte JSON → gzip (`CompressionStream`, si dispo) → AES-GCM avec clé dérivée du
  mot de passe (`settings.sync.passphrase`, **local**, jamais envoyé ni exporté). Le sel est réutilisé
  tant que le mot de passe ne change pas (`syncKeyCache`, évite 250 000 itérations PBKDF2 à chaque
  envoi) ; l'IV est neuf à chaque envoi. Sans mot de passe, `runSync()` est suspendu (pastille ⚠) :
  jamais d'envoi en clair. `format:2` (ancien, clair) reste lisible pour la transition, et
  `remoteEncrypted !== true` force un réenvoi chiffré dans le même `runSync()`. Mauvais mot de passe
  = échec AES-GCM → message « mot de passe de chiffrement incorrect ». Changer le mot de passe
  (`setSyncPassphrase`) remet `remoteEncrypted=false` → réécriture avec la nouvelle clé ; l'autre
  appareil affiche alors l'erreur jusqu'à ce qu'on y saisisse le nouveau. `crypto.subtle` exige un
  contexte sécurisé (`http://localhost` ou `https`, pas une IP du réseau local). Les anciennes
  révisions en clair restent dans l'historique du Gist : pour les effacer, supprimer le Gist sur
  github.com puis réactiver la synchro (l'appli en recrée un, chiffré). Mesuré sur une vraie
  sauvegarde : 2,73 Mo en clair → 2,26 Mo chiffrés (gzip compense le base64), ~130 ms.
  Les morceaux en trop d'un envoi précédent plus gros sont ignorés. Tout passe par
  `api.github.com` (CORS `*` vérifié, fonctionne en `file://`) ; `raw_url` n'est qu'un repli.
- Détection : `saveDB()` met `dirty=true` et programme un envoi 4 s plus tard (`scheduleSyncPush`),
  sauf via `saveLocalOnly()` (métadonnées de synchro, données reçues). `runSync()` compare la
  dernière révision du Gist (`/commits?per_page=1`) à `lastVersion` : changée en ligne seulement →
  récupération ; modifiée ici seulement → envoi ; les deux → `confirm` (OK = garder l'en ligne).
  Synchro à l'ouverture, au retour sur l'onglet (`visibilitychange`), au retour du réseau ; envoi
  immédiat d'une modif en attente quand l'onglet passe en arrière-plan. `cache:"no-store"` obligatoire
  (l'API GitHub met en cache 60 s).
- Activation (`setupSync`) : cherche un Gist existant contenant `organiseur.json` (cas du 2ᵉ
  appareil) et demande s'il faut le récupérer ou l'écraser (double confirmation pour écraser) ;
  sinon crée le Gist. L'historique des révisions du Gist sert de filet de sécurité.
- Testé hors navigateur (Node, faux serveur Gist, deux « appareils ») : création, jeton invalide,
  récupération en morceaux tronqués avec `raw_url` refusé, envoi, conflit, réduction de taille.
  Chiffrement testé de même (WebCrypto de Node) : mot de passe trop court/incorrect, rien de lisible
  dans le Gist (données, clé TMDB, jeton, mot de passe), aller-retour, conflit, changement de mot de
  passe, appareil sans mot de passe suspendu, ancien Gist en clair relu puis réécrit chiffré.
