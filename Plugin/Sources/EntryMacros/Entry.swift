import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxMacros

/// `@Entry var isTight = false`: the value is stored in the environment, under a key written here.
public struct EntryMacro: AccessorMacro, PeerMacro {
    private static func parts(_ declaration: some DeclSyntaxProtocol) -> (name: String, type: String, value: ExprSyntax)? {
        guard let binding = declaration.as(VariableDeclSyntax.self)?.bindings.first, let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text, let value = binding.initializer?.value else { return nil }
        return (name, binding.typeAnnotation?.trimmedDescription ?? "", value)
    }
    public static func expansion(of node: AttributeSyntax, providingAccessorsOf declaration: some DeclSyntaxProtocol, in context: some MacroExpansionContext) throws -> [AccessorDeclSyntax] {
        guard let (name, _, _) = parts(declaration) else { return [] }
        return ["get { self[__Key_\(raw: name).self] }", "set { self[__Key_\(raw: name).self] = newValue }"]
    }
    public static func expansion(of node: AttributeSyntax, providingPeersOf declaration: some DeclSyntaxProtocol, in context: some MacroExpansionContext) throws -> [DeclSyntax] {
        guard let (name, type, value) = parts(declaration) else { return [] }
        return ["fileprivate enum __Key_\(raw: name): SwiftUI.EnvironmentKey { nonisolated(unsafe) static let defaultValue\(raw: type) = \(value) }"]
    }
}

/// A preview is only useful to Xcode.
public struct PreviewMacro: DeclarationMacro {
    public static func expansion(of node: some FreestandingMacroExpansionSyntax, in context: some MacroExpansionContext) throws -> [DeclSyntax] { [] }
}

@main struct EntryMacros: CompilerPlugin { let providingMacros: [any Macro.Type] = [EntryMacro.self, PreviewMacro.self] }
