# Salangane

Des écrans SwiftUI écrits une fois : le vrai SwiftUI sur toutes les plateformes d'Apple (iPhone, iPad, Mac, Apple TV, Apple Watch, Vision Pro), un remplaçant en Swift sur Android, dessiné par Kotlin. `README.md` dit la structure, ce qui est couvert et ce qui manque : le tenir à jour dans le même travail.

## Commandes

```bash
xcodebuild -project Exemple/Exemple.xcodeproj -scheme Exemple -destination 'generic/platform=iOS Simulator' build
# les autres : -scheme Exemple avec 'generic/platform=macOS', 'tvOS Simulator' ou 'visionOS Simulator', et -scheme ExempleMontre avec 'watchOS Simulator'.
# Si Xcode ne propose pas la destination (simulateur absent) : -target Exemple -sdk appletvsimulator, xrsimulator, macosx, ou -target ExempleMontre -sdk watchsimulator
cd Exemple && swift package --disable-sandbox deploy-android    # compile tout, installe et ouvre ; --build-only pour compiler seulement
```

`Exemple/local.properties` dit où sont les outils Swift (`outils.swift`). Demander avant de télécharger un outil ou une bibliothèque. Il n'y a pas encore de tests : tout changement s'essaie des deux côtés, à l'écran.

## Règles

- Un fichier de `Exemple/Sources/Common` ne change jamais pour arranger Android. S'il ne compile pas, ou s'affiche autrement, c'est dans `Plugin/Sources/` que ça se corrige. C'est toute la promesse du projet.
- Le code commun compile sur toutes les plateformes d'Apple et sur Android : après l'avoir changé, les compiler toutes.
- Les écrans n'ont pas de `#if` : ce que SwiftUI n'a pas partout chez Apple va dans `Common/Adaptations.swift`. Une taille fixe doit tenir sur une montre.
- Ce qui est propre à une plateforme va dans son dossier de `Exemple/Sources` (`Android`, avec le Kotlin dans `Android/Kotlin` ; `Apple` pour toutes celles d'Apple, et dedans `iOS`, `macOS`… ; dans `iOS`, `iOSDevice` et `iOSSimulator` si besoin), derrière le protocole `Plateforme` : l'équivalent de expect/actual.
- Importer du Kotlin et du Java dans Swift est au cœur du projet, comme `cinterop` en KMP. Il passe par `swift-java` (tâche `importKotlin`), et non par du JNI écrit à la main, réservé au moteur. Le Kotlin de l'app arrive dans le module `KotlinImporter`, une bibliothèque Android dans le sien (`Firestore`).
- Pas de script à lancer à la main : tout part de `swift package`, et ce qui se compile est dans les tâches Gradle.
- `Plugin/` ne connaît aucune app : ni nom, ni langue, ni taille, ni police. Ce qui dépend de l'app se règle (`PageSwiftUI`).
- À la racine, seulement `Package.swift`, `Exemple/`, `Plugin/` et les fichiers habituels d'un dépôt. Tout le code de l'outil va dans `Plugin/`.
- Le développeur d'une app n'écrit que `Package.swift`, son Swift et son Kotlin. Rien de Gradle dans une app : la logique va dans `Plugin/Android/Gradle/`, le projet est écrit par `AndroidProject.swift`.
- Tout ce qui est fabriqué reste dans `.build` : `.build/gradle` pour le projet, `.build/Generated` pour le Swift importé. Jamais dans les sources.
- Minimums : iOS 16 et ses équivalents (dans le projet Xcode), Android 7. Celui d'Android est écrit à trois endroits, à changer ensemble : `SalanganeApp.kt`, `Plugin/Android/Kotlin/build.gradle.kts` (`minSdk`) et `SwiftTask.kt` (`android24`).
- N'écrire dans `README.md` que ce qui a été essayé, et dire où.
- L'émulateur « Tablette DoReMi » et le simulateur « iPad Tests DoReMi » servent aussi à une autre app : ne pas les arrêter, et vérifier que l'exemple est devant avant d'envoyer un geste.

## Comment ça marche sur Android

- Swift calcule tout : l'arbre des vues (`Node`), leur place (`Box`), puis une liste de nombres (`Renderer`, dans `Hote.swift`). `Dessins.kt` la rejoue. Les ordres sont les mêmes des deux côtés : les changer ensemble.
- `Pont.swift` et `Pont.kt` se tiennent par leurs noms, paquet Java compris (`io_github_frankois944_salangane`). Renommer le projet demande de changer les deux.
- Le `@main` de l'app fabrique une fonction `main`, que `Pont.swift` appelle au lancement : elle range l'app dans `Launch.root`.
- Swift n'appelle Kotlin (`Systeme.kt`) que depuis le fil de l'écran.
- L'app Swift vit aussi longtemps que le processus. Android peut refaire la page (langue, mémoire) : la nouvelle retrouve le même `Host`, et les numéros des textes (`Textes`) doivent rester valables.

## Pièges déjà rencontrés

- Un contenu que SwiftUI appelle en différé (`ForEach`, `GeometryReader`, une feuille) se lit dans `node.tracking`, sinon l'écran ne se refait pas quand une valeur change.
- L'eventfd de la file principale de Dispatch se vide à chaque réveil (`CJNI.c`), sinon le processeur tourne à vide.
- `UserDefaults` plante sur Android en écrivant certaines listes : `SavedDefaults` le remplace.
- Un nom déclaré dans le module de l'app passe avant celui de Foundation ; dans un autre module, il serait ambigu. C'est pourquoi `Plugin/Android/Overrides` se compile dans l'app, copié par le plugin de compilation `Plugin/AddOverrides` (produit `SalanganeOverrides`), que `androidSettings` demande : l'app n'a rien à déclarer. Un essai rapide trompe : sur Mac, ou avec un membre que seul notre type possède, l'ambiguïté ne se voit pas.
- Une page fermée ne doit plus demander d'image : elle avalerait le premier dessin de la suivante, qui resterait vide (`Ecran.onDetachedFromWindow`).
- Un module qui porte le nom d'un module d'Apple trompe `canImport` dans toutes les bibliothèques compilées avec : `os` faisait échouer `swift-java`. D'où son produit à part, `SalanganeOS`. `UIKit`, `SwiftUI` et `CoreGraphics` peuvent faire de même avec d'autres.
- `swift-java` 0.7.0 : un `--cp` par chemin, sinon il plante ; il lui faut toutes les bibliothèques, même indirectes. Sa version n'est écrite que dans le `Package.swift` de la racine.
- Gradle compile le Swift dans `~/Library/Caches/Salangane`, commun à toutes les apps, et non dans `.build` : `swift package deploy-android` tient déjà `.build`, et un second SwiftPM y attendrait sans fin.
- Les réglages `ANDROID_…` et `KOTLIN_IMPORT` passent par un réglage du C, réservé à OpenBSD pour que le compilateur ne les lise pas : une apostrophe dans le nom le gênait.
- Les extensions au bas du `Package.swift` d'une app viennent de `Plugin/DeployAndroid/Template/Extensions.swift` : c'est lui qu'on change, `deploy-android` recopie. Ajouter plutôt que renommer, sinon les apps existantes doivent corriger leur manifeste : `KotlinImporter` y est écrit en dur.
- Déplacer un dossier attendu dans une app se dit : `AndroidProject.swift` s'arrête si le Kotlin est encore dans `Sources/Kotlin`, sinon il serait oublié sans un mot.
- SwiftPM refuse un module sans dossier et se plaint d'un dossier vide : `.kotlin(…)` y pose `Attente.swift`, qu'`importKotlin` efface.
- `importKotlin` garde l'outil swift-java dans `~/Library/Caches/Salangane`. Le dossier porte sa version et celle de Swift : changer l'une ou l'autre le recompile.
- Le `Package.swift` de la racine dit une version de macOS, pour les macros seulement : sans elle, leur édition des liens échoue.
- Le projet Xcode est au format JSON (`Exemple.xcodeproj/project.xcproj`), sans XcodeGen : il se change dans Xcode ou à la main, et demande Xcode 27 ou plus récent. `Sources` y est un dossier synchronisé, sans groupe ni référence : un fichier ajouté est pris tout seul.
- Un nouveau dossier de plateforme demande un réglage `DOSSIER_…` dans ce projet, ajouté à `EXCLUDED_SOURCE_FILE_NAMES` de chaque SDK qui n'en veut pas, sinon il le compile. Pas de `INCLUDED_SOURCE_FILE_NAMES` : il passe avant les exclusions, et reprendrait `iOSDevice` sur le simulateur. Une étoile ne traverse pas les sous-dossiers : il y en a une série par niveau, jusqu'à quatre.
- Dans Xcode, un plugin de paquet lancé par le menu reste dans le bac à sable, où Gradle ne marche pas : d'où la cible `Android` du projet Xcode, qui appelle `swift package`. Elle ne reçoit pas les réglages d'Apple (`pass-build-settings-in-environment`), qui tromperaient la compilation.
- `.kotlin(…)` de `Package.swift` : les plugins SwiftPM ne voient pas ce réglage, seul `swift package dump-package` le rend. Gradle le relit à chaque compilation.
- Un nouveau contournement s'ajoute au tableau « Workarounds » de `README.md`, avec ce que le développeur en voit.
- Les rappels passent par un `Proxy` Java (`Rappel.kt`) qui renvoie tout à une fonction Swift, connue par son numéro (`Rappels.swift`). Kotlin l'oublie dans `finalize`, sans quoi elle resterait en mémoire.
- Une fonction Kotlin appelée par Swift et qui peut échouer porte `@Throws`, sinon l'erreur ferme l'app.
- Les symboles d'Apple n'ont pas le droit de sortir de ses appareils : un nouveau se redessine dans `Symboles.swift`.
- Hors ligne, les versions des bibliothèques Android sont fixées dans `Plugin/Android/Kotlin/build.gradle.kts`, en `api`.

## Style

- `README.md` est en anglais.
- Commentaires en français, simples, qui disent pourquoi et non quoi. Pas de jargon inutile.
- Aucun jeton, clé ni chemin personnel dans le dépôt.
