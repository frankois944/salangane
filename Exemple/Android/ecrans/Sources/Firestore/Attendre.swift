import SalanganeKotlin

// Le reste du module est fabriqué par `importKotlin`. Ici, seulement de quoi l'appeler comme du Swift.

/// `Task` en Java : ce nom est déjà pris en Swift.
extension JavaTask {
    /// Attend la réponse de Firebase : `try await document.get().attendre()`.
    public func attendre(isolation: isolated (any Actor)? = #isolation) async throws -> JavaObject? {
        let colis: Colis<JavaObject>? = try await withCheckedThrowingContinuation { suite in
            _ = addOnCompleteListener(rappel { valeurs in
                guard let tache = valeurs.first??.as(JavaTask<JavaObject>.self) else { return suite.resume(returning: nil) }
                if let erreur = tache.getException() { suite.resume(throwing: ErreurKotlin(description: erreur.toString())) } else { suite.resume(returning: tache.getResult().map(Colis.init)) }
            })
        }
        return colis?.valeur
    }
}
