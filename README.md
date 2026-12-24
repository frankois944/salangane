# Salangane

La salangane est un petit oiseau, cousin du martinet (« swift » en anglais).

Écrire des écrans SwiftUI une seule fois, et les faire tourner :

- sur iPhone, iPad, Mac, Apple TV, Apple Watch et Vision Pro, avec le vrai SwiftUI d'Apple ;
- sur Android, avec un remplaçant de SwiftUI écrit en Swift, dont les dessins sont rejoués par Kotlin sur le `Canvas` d'Android.

C'est l'idée de Compose Multiplatform, mais en Swift. Le code Android vient du portage de l'app Do Ré Mi Piano ; ce projet n'en dépend pas.

![L'exemple sur iPad, à gauche, et sur Android, à droite](captures/ipad-et-android.png)

## Où en est-on

C'est une ébauche qui marche, pas un produit. Ce qui a été essayé, et rien d'autre :

- **iPad** : dans le simulateur (iOS 27.3), au toucher.
- **Mac** : une vraie app Mac, sans Catalyst, ouverte sous macOS 27.3 ; la liste et le dessin y marchent.
- **iPhone** : compilé avec l'iPad, jamais ouvert.
- **Apple TV, Apple Watch, Vision Pro** : compilés pour leurs simulateurs, jamais ouverts.
- **Android** : dans deux émulateurs sous Android 17, une tablette et un téléphone. Jamais sur un vrai appareil, ni sur une version plus ancienne (le minimum déclaré est Android 9).

## Structure

```
Package.swift     le paquet à ajouter à une app : la commande, le remplaçant de SwiftUI et l'import de Kotlin
Swift/            son code, pour Android seulement
  Sources/SwiftUI       le remplaçant de SwiftUI
  Sources/…             CoreGraphics, Charts, UIKit, os : juste ce qu'il faut autour (`os` se demande à part : produit `SalanganeOS`)
  Sources/PontAndroid   le passage entre Swift et Kotlin
  Sources/SalanganeKotlin   les rappels de Kotlin vers Swift, et `suspend`
  Sources/EntryMacros   @Entry et #Preview
  Plugins               la commande `swift package deploy-android`
  Remplacements         ce qui remplace un nom de Foundation, compilé dans l'app
Kotlin/           la bibliothèque Android (module Gradle) : dessins, textes, clavier, page
Gradle/           le plugin Gradle : compile le Swift, importe le Kotlin. L'app n'a rien à y écrire
Exemple/
  Commun/               les écrans, les mêmes fichiers des deux côtés
  Apple/                le projet Xcode, et `Propre/`, ce qui n'existe que chez Apple
  Android/              un paquet Swift, et rien d'autre : `Package.swift` décrit toute l'app
```

`Commun/` joue le rôle de `commonMain` dans Kotlin Multiplatform.

### L'équivalent de expect/actual

Swift n'a pas ces mots-clés, mais un protocole donne le même résultat. `Commun/Plateforme.swift` dit ce que les écrans attendent, et chaque plateforme a son `PlateformeActuelle` :

| Kotlin | ici |
|---|---|
| `expect` | `protocol Plateforme`, dans `Commun/` |
| `actual` pour iOS | `Apple/Propre/PlateformeActuelle.swift` |
| `actual` pour Android | `Android/Sources/Exemple/Propre/PlateformeActuelle.swift` |

S'il en manque un, l'app de ce côté ne compile pas. La différence avec Kotlin : on ne le voit qu'en compilant ce côté-là. Pour un petit écart, `#if os(Android)` suffit.

Les plateformes d'Apple n'ont pas toutes le même SwiftUI : l'Apple TV n'a pas de curseur, le Mac n'a qu'une sorte de titre. Ces écarts-là sont réunis dans `Commun/Adaptations.swift`, pour que les écrans n'aient aucun `#if`.

## Importer du Kotlin ou du Java dans Swift

L'équivalent de `cinterop` pour l'Objective-C en Kotlin Multiplatform. L'outil est [swift-java](https://github.com/swiftlang/swift-java), de l'équipe de Swift : il lit des classes compilées, Kotlin ou Java, et fabrique les classes Swift qui les appellent.

1. Écrire le Kotlin dans `Exemple/Android/Sources/Exemple/Kotlin`, à côté du Swift. Toutes ses classes publiques entrent dans le module `KotlinImporte`, sans liste à tenir.

2. S'en servir dans le Swift propre à Android :

```swift
import KotlinImporte
import SalanganeKotlin

let appareil = Appareil(try! JavaClass<Salangane>().getContexte())
appareil.getModele()
```

Ce Swift-là va dans `Propre/`, l'équivalent d'`androidMain`. Les écrans communs n'en voient que le protocole `Plateforme` : un `import KotlinImporte` dans `Commun/` ne compilerait pas chez Apple.

La commande `deploy-android` fait le reste. Le Swift fabriqué reste caché dans `.build/Generated/<Module>`, avec un `journal.txt` qui dit ce qui n'a pas pu entrer.

### Une bibliothèque Android, en une ligne

Dans le `Package.swift` de l'app :

```swift
.kotlin("Firestore", "com.google.firebase:firebase-firestore:27.3.0"),
```

puis `"Firestore"` dans les dépendances de la cible, et `import Firestore` dans `Propre/`. Les réponses de Google (`Task`) s'attendent avec `try await ….attendre()`. La compilation relit cette ligne, ajoute la bibliothèque à l'app et fabrique le module. Aucune classe à lister : entrent les classes publiques du paquet principal, puis les types que leurs fonctions demandent aux autres bibliothèques, à deux pas au plus.

| Bibliothèque | Résultat |
|---|---|
| Firestore 27.3.0 | 111 classes ; écrire, relire et suivre un document, essayé dans l'émulateur, réseau de Firestore coupé (`Propre/EssaiFirestore.swift`, un écran que l'exemple n'ouvre pas) |
| Gson 2.14.0 | 25 classes, compilé seulement |
| kotlinx-datetime 0.8.0 (`kotlinx-datetime-jvm`) | 85 classes, compilé seulement |
| OkHttp 5.1.0 | **ne compile pas**, même après avoir retiré 31 fonctions |

Un nom déjà pris par Swift reçoit `Java` devant : `Task` devient `JavaTask`. Jamais essayé avec un vrai projet Firebase.

### Les contournements

Tout ce qui n'est pas la façon normale de faire, et ce que le développeur en voit :

| Contournement | Pourquoi | Ce que le développeur voit |
|---|---|---|
| `--disable-sandbox` | Gradle écrit hors du paquet | une option à taper, ou le schéma Xcode |
| Bibliothèques écrites dans un réglage du C (`KOTLIN_IMPORT`) | SwiftPM n'a pas de champ libre | rien, `.kotlin(…)` le cache |
| L'identifiant, le nom et la version de l'app voyagent de même (`ANDROID_…`) | SwiftPM n'a pas de champ pour eux | rien, `androidSettings` le cache |
| Projet Gradle écrit dans `.build/gradle` à chaque fois | le développeur n'a pas à connaître Gradle | rien ; une retouche faite là est perdue |
| `.kotlin(…)` et `androidSettings` recopiées au bas de `Package.swift` | un manifeste ne peut pas importer de code | un bloc entre deux repères, que `deploy-android` tient à jour ; à copier une fois dans une nouvelle app |
| `Package.swift` crée le dossier du module | SwiftPM refuse un module sans dossier | deux avertissements à la première compilation |
| `Remplacements` et `Commun` par des liens | un nom doit être déclaré dans l'app pour passer avant celui de Foundation | deux liens à créer |
| Tout le Swift d'Android se compile dans `~/Library/Caches/Salangane`, commun à toutes les apps | verrou de SwiftPM, et swift-java n'est pas publié compilé | environ 1 Go sur le disque. Doit éviter la longue attente à chaque nouvelle app : **pas encore vérifié** |
| Paquet principal deviné d'après le nom | rien ne dit quelles classes sont l'API | une classe d'un autre paquet manque, sans réglage pour l'ajouter |
| Classes qui font planter swift-java cherchées et retirées | défaut de swift-java 0.7.0 | elles manquent ; `journal.txt` les nomme |
| Swift fabriqué retouché, puis compilé pour retirer ce qui est refusé | défauts de swift-java 0.7.0 | des fonctions manquent ; `journal.txt` les nomme |
| `attendre()` ajouté au Swift fabriqué | swift-java ne connaît pas `Task` | rien |
| Versions de Swift, du NDK et de swift-java écrites en dur | l'ensemble doit s'accorder | trois outils à installer à la main |

**Ce qu'il faut savoir** (swift-java 0.7.0, tout a été constaté ici) :

| En Kotlin | En Swift |
|---|---|
| fonction, constructeur, `@JvmStatic`, classe générique | marche |
| propriété `modele` | fonction `getModele()` |
| `String?` qui vaut `null` | un texte vide : la différence se perd |
| erreur annoncée par `@Throws` | `throws` |
| erreur non annoncée | l'app se ferme, comme en Kotlin Multiplatform |
| lambda, écouteur, interface | une fonction Swift, avec `rappel` |
| fonction `suspend` | `try await`, avec `attendre` |
| `Flow` | les deux ensemble (voir plus bas) |
| `enum` | n'entre pas |
| fonction statique générique, comme `Tasks.await` | mal fabriquée, ne compile pas |
| `java.util.Comparator` | fait planter l'outil |
| noms des paramètres | perdus |

### Les rappels de Kotlin vers Swift

Le module `SalanganeKotlin` les ajoute à swift-java. L'interface, elle aussi, doit être dans la liste des classes.

```swift
// Un écouteur, ou une lambda Kotlin
document.addSnapshotListener(rappel { valeurs in … })

// Une fonction suspend : `$0` est la suite que Kotlin ajoute à la fin
let texte = try await attendre { appareil.lire("nom", $0) }

// Un Flow
_ = try await attendre { flux.collect(rappel { valeurs in … }, $0) }
```

- Les valeurs arrivent en `JavaObject` : `valeurs.first??.as(JavaInteger.self)`.
- Le rappel arrive sur le fil choisi par Kotlin. Pour toucher à l'écran : `Task { @MainActor in … }`.
- Kotlin garde la fonction Swift tant qu'il garde l'écouteur, puis elle est oubliée.
- Annuler une tâche Swift n'arrête pas la fonction `suspend`.

Essayé dans l'émulateur : une lambda appelée depuis un autre fil, 20 000 rappels à la suite (250 ms), 3 000 fonctions toutes oubliées ensuite, `suspend` avec et sans attente, `suspend` qui échoue, `Flow`, écouteur Firestore. Seule la batterie est restée dans l'exemple. Pas essayé : une interface de plusieurs fonctions, et rendre une valeur à Kotlin.

Quand une fonction ne passe pas, une petite classe Kotlin entre les deux suffit. Pour attendre une réponse de Firebase :

```kotlin
object Attente {
    @JvmStatic @Throws(Exception::class) fun attendre(tache: Task<*>): Any? = Tasks.await(tache)
}
```

La première compilation télécharge et construit swift-java : une dizaine de minutes. L'outil est ensuite gardé dans `~/Library/Caches/Salangane`, un dossier par version, et sert à toutes les apps du Mac. La bibliothèque swift-java et les macros, elles, se compilent une fois par app. Les compilations suivantes sont rapides : une dizaine de secondes ici, quand rien n'a changé, installation comprise.

## Construire l'exemple

**Apple** : ouvrir `Exemple/Apple/Exemple.xcodeproj`. La cible `Exemple` sert à tout, sauf à la montre, qui a la sienne (`ExempleMontre`). Il est généré par [XcodeGen](https://github.com/yonaskolb/XcodeGen) : après avoir ajouté un fichier, lancer `xcodegen generate` dans `Exemple/Apple`.

**Android** : il faut, dans un même dossier, le Swift 6.4.4 de swift.org (`swift-6.4.4-RELEASE`), son SDK pour Android (`sdk`) et le NDK r30 (`android-ndk-r30`). Essayé avec Java 17 et 21. Dire où sont ces outils dans `Exemple/Android/local.properties`, qui reste hors du dépôt :

```
sdk.dir=/chemin/vers/Android/sdk
outils.swift=/chemin/vers/ces/trois/outils
```

Puis, dans `Exemple/Android`, une seule commande compile tout, installe l'app et l'ouvre :

```bash
swift package --disable-sandbox deploy-android
```

**Depuis Xcode** : dans `Exemple/Apple/Exemple.xcodeproj`, choisir le schéma `Android` et lancer (⌘R). C'est une cible de type « External Build System », qui appelle cette même commande ; il n'y a pas de script. Les erreurs Swift y arrivent avec leur fichier et leur ligne. Essayé avec `xcodebuild`, pas encore dans la fenêtre de Xcode.

| Option | Effet |
|---|---|
| `--build-only` | compile sans installer |
| `--device <nom>` | choisit l'appareil, s'il y en a plusieurs |
| `-- <options>` | le reste va à Gradle, par exemple `-- --info` |

`--disable-sandbox` est obligatoire : Gradle écrit hors du paquet, ce que SwiftPM interdit à ses plugins. Sans lui, la commande s'arrête et le rappelle.

La commande relit `Package.swift`, écrit le projet Gradle dans `.build/gradle`, puis lance Gradle, qui lance lui-même SwiftPM et swift-java. Première compilation : 4 minutes sur un Mac où swift-java était déjà en cache, téléchargements compris.

Seuls les Mac peuvent compiler pour l'instant, et seulement pour les processeurs ARM 64 bits.

## S'en servir dans une autre app

Un paquet Swift suffit, sans fichier Gradle ni manifeste. Copier ce dépôt sur le Mac, puis partir de `Exemple/Android/Package.swift`. Salangane est la seule dépendance à déclarer ; `swift-java` et la commande `deploy-android` viennent avec :

```swift
.package(name: "Salangane", path: "../salangane"),
```

L'ajouter par son adresse git (`url:`) ne marche pas : ce dépôt a des empreintes SHA-256, que SwiftPM (Swift 6.4) refuse avec « expected an object hash ».

Il faut ensuite :

1. Une bibliothèque de type `.dynamic`, dont la cible dépend de `Salangane` et contient les écrans, un `@main struct … : App`, et un lien vers `Swift/Remplacements`.
2. L'app elle-même, dans cette cible :

```swift
androidSettings: .init(id: "com.exemple.app", name: "Mon app", version: "1.0", build: 1, permissions: ["INTERNET"])
```

3. À la toute fin du fichier, les extensions qui apportent `.kotlin(…)` et `androidSettings`, entre `// salangane:début` et `// salangane:fin`. Les copier de l'exemple ; ensuite, `deploy-android` les met à jour quand Salangane change. Le premier repère porte un checksum : un bloc retouché à la main est effacé et remplacé. Si elles ne vont plus avec le reste du fichier, il n'y touche pas et dit quoi corriger.
4. `local.properties` à côté de `Package.swift`, avec les outils de cette machine.

Dans `Sources/<App>/Kotlin`, tout est facultatif : du Kotlin, un dossier `res`, un `AndroidManifest.xml` qui s'ajoute à celui qui est fabriqué, et un `MainActivity.kt` pour régler la page. Tout cela a été essayé dans l'émulateur, avec de petits fichiers.

Ce qui se règle :

| Réglage | Où |
|---|---|
| Taille minimale, en dessous de laquelle tout rapetisse | `PageSwiftUI.tailleMinimale` |
| Couleur de l'heure et de la batterie | `PageSwiftUI.barres` |
| Langues | celles des catalogues `.xcstrings` de `Commun/` ; la première que parle l'appareil, sinon `sourceLanguage` |
| Polices | un fichier `assets/polices/<nom>.ttf`, puis `.custom("<nom>", size: …)` |
| Internet | `permissions: ["INTERNET"]`, dans `androidSettings` |

## Ce qui est couvert

**Essayé sur Android avec ce projet** : `App`, `WindowGroup`, `@State`, `@Binding`, `@Environment(\.dismiss)`, `@AppStorage` (un choix gardé après fermeture), `Text`, `Button` (`bordered`, `borderedProminent`, `plain`), `TextField`, `Image(systemName:)`, `HStack`, `VStack`, `ZStack`, `LazyVStack`, `ForEach`, `List`, `Section`, `ScrollView`, `NavigationStack`, `NavigationLink(value:)`, `sheet`, `Canvas`, `Slider`, `withAnimation`, `task`, `URLSession.data(from:)`, un catalogue de textes en deux langues, le mode sombre, la taille du texte du système, le bouton « retour », et le changement de langue sans perdre l'état.

**Écrit pour Do Ré Mi Piano, compilé ici mais pas réessayé** : `Toggle`, `Picker`, `Stepper`, `Menu`, `popover`, `alert`, `fullScreenCover`, `Grid`, `LazyVGrid`, `GeometryReader`, `ViewThatFits`, `Layout`, `TimelineView`, `toolbar`, les gestes, les transitions, `Charts`, un petit morceau d'UIKit, le partage de fichiers.

## Ce qui manque

- **TalkBack** : rien n'est lu à voix haute. C'est le manque le plus important avant de publier une app.
- **Symboles** : ceux d'Apple n'ont pas le droit de sortir de ses appareils. Une centaine sont redessinés dans `Symboles.swift` ; un autre s'affiche comme un rond en pointillé.
- **Listes** : une seule allure (`insetGrouped`), sans sélection, ni glissement d'une ligne, ni déplacement.
- **Longues listes** : `LazyVStack` et `List` préparent toutes les lignes d'avance. Trop lent pour des milliers.
- **Images** : seulement les symboles ; ni photo, ni catalogue d'images.
- **Champ de texte** : une seule ligne, et l'écran ne remonte pas si le clavier cache le champ.
- **Navigation** : `NavigationLink` vers une valeur seulement ; pas de `TabView`, de `NavigationSplitView`, ni de grand titre. Les pages changent sans animation.
- **Allure** : celle d'iOS partout, sans l'effet « verre », sans rebond au bout d'un défilement.
- **Pluriels** : deux formes (une chose, plusieurs). Le russe ou l'arabe en ont davantage.
- **Une seule page Android** à la fois, et pas de SwiftUI dans une app Android déjà existante.
- **Taille** : l'exemple pèse 76 Mo en version de développement, dont 58 pour l'app Swift, avec Swift et Foundation dedans (22 une fois compressés). Rien n'a été fait pour l'alléger.
- **Vitesse** : jamais mesurée dans ce projet.

Un écran qui se sert d'autre chose ne compile pas pour Android : on le voit tout de suite.

## Licence

MIT, voir [LICENSE](LICENSE). Certains symboles viennent des Material Icons de Google, sous licence Apache 2.0.
