import Foundation
@_exported import SwiftJava

// Les rappels de Kotlin vers Swift, et les fonctions `suspend`. Les mêmes noms sont dans `Rappel.kt`.

/// Transporte un objet importé d'une tâche à l'autre : Swift ne sait pas de lui-même que c'est permis.
public struct Colis<Objet: AnyJavaObject>: @unchecked Sendable {
    public let valeur: Objet
    public init(_ valeur: Objet) { self.valeur = valeur }
}

/// Une interface Kotlin ou Java remplie par une fonction Swift : un écouteur, une lambda…
///
/// `action` reçoit le nom de la fonction appelée et ses valeurs, sur le fil choisi par Kotlin, et rend la réponse attendue.
/// Elle est gardée tant que Kotlin garde l'objet.
public func rappel<Interface: AnyJavaObject>(_ action: @escaping @Sendable (_ fonction: String, _ valeurs: [JavaObject?]) -> JavaObject?) -> Interface {
    let objet = try! JavaClass<Rappel>().pour(Interface.fullJavaClassName, Actions.ajouter(action))!
    return Interface(javaHolder: objet.javaHolder)
}
/// Pour une interface d'une seule fonction, qui ne demande pas de réponse.
public func rappel<Interface: AnyJavaObject>(_ action: @escaping @Sendable (_ valeurs: [JavaObject?]) -> Void) -> Interface {
    rappel { _, valeurs in action(valeurs); return nil }
}

/// Une erreur venue d'une fonction `suspend`.
public struct ErreurKotlin: Error, CustomStringConvertible {
    public let description: String
    public init(description: String) { self.description = description }
}

/// Attend une fonction `suspend` : `try await attendre { appareil.lire("nom", $0) }`. Le `$0` est la `Continuation` que Kotlin ajoute à la fin.
///
/// Annuler la tâche Swift n'arrête pas la fonction Kotlin.
public func attendre<Continuation: AnyJavaObject>(isolation: isolated (any Actor)? = #isolation, _ appel: (Continuation) throws -> JavaObject?) async throws -> JavaObject? {
    let colis: Colis<JavaObject>? = try await withCheckedThrowingContinuation { suite in
        let classe = try! JavaClass<Rappel>()
        let numero = Actions.ajouter { fin, valeurs in
            if fin == "erreur" { suite.resume(throwing: ErreurKotlin(description: valeurs.first??.toString() ?? "")) } else { suite.resume(returning: valeurs.first?.map(Colis.init)) }
            return nil
        }
        do {
            let reponse = try appel(Continuation(javaHolder: classe.suite(numero)!.javaHolder))
            if classe.estSuspendue(reponse) { return }
            // Elle avait déjà la réponse : Kotlin la rend tout de suite, et n'appellera pas la suite.
            Actions.oublier(numero)
            suite.resume(returning: reponse.map(Colis.init))
        } catch {
            Actions.oublier(numero)
            suite.resume(throwing: error)
        }
    }
    return colis?.valeur
}

@JavaClass("io.github.frankois944.salangane.Rappel")
open class Rappel: JavaObject {}
extension JavaClass<Rappel> {
    @JavaStaticMethod public func pour(_ type: String, _ numero: Int64) -> JavaObject!
    @JavaStaticMethod public func suite(_ numero: Int64) -> JavaObject!
    @JavaStaticMethod public func estSuspendue(_ reponse: JavaObject?) -> Bool
}

/// Les fonctions Swift que Kotlin peut rappeler. Il n'en connaît que le numéro.
private enum Actions {
    typealias Action = @Sendable (String, [JavaObject?]) -> JavaObject?
    private static let verrou = NSLock()
    nonisolated(unsafe) private static var actions: [Int64: Action] = [:]
    nonisolated(unsafe) private static var dernier: Int64 = 0

    static func ajouter(_ action: @escaping Action) -> Int64 { verrou.withLock { dernier += 1; actions[dernier] = action; return dernier } }
    static func oublier(_ numero: Int64) { _ = verrou.withLock { actions.removeValue(forKey: numero) } }
    static func action(_ numero: Int64) -> Action? { verrou.withLock { actions[numero] } }
}

@_cdecl("Java_io_github_frankois944_salangane_Rappel_appeler")
public func appeler(_ env: JNIEnvironment, _: jclass, _ numero: jlong, _ fonction: jstring, _ valeurs: jobjectArray?) -> jobject? {
    guard let action = Actions.action(numero) else { return nil }
    let recues = valeurs.map { tableau in
        (0..<env.interface.GetArrayLength(env, tableau)).map { rang in env.interface.GetObjectArrayElement(env, tableau, rang).map { JavaObject(javaThis: $0, environment: env) } }
    } ?? []
    let reponse = action(String(fromJNI: fonction, in: env), recues)
    // Swift lâche la réponse en sortant d'ici : Kotlin doit la tenir avant.
    return reponse.flatMap { env.interface.NewLocalRef(env, $0.javaThis) }
}
@_cdecl("Java_io_github_frankois944_salangane_Rappel_oublier")
public func oublier(_: JNIEnvironment, _: jclass, _ numero: jlong) { Actions.oublier(numero) }
