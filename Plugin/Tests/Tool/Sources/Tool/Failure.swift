/// The same as the one of `DeployAndroid.swift`, which only builds as a plugin.
struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}
