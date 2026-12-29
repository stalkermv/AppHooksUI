/// Resolves application modules in deterministic topological order.
///
/// Each resolve snapshots keys and dependencies once. Initially ready modules
/// enter a FIFO queue in input order; newly ready modules append in edge order.
public struct ApplicationModuleResolver {
    private let modules: [ApplicationModule]

    public init(modules: [ApplicationModule]) {
        self.modules = modules
    }

    /// Resolves modules or throws a typed graph validation error.
    public func resolve() throws -> [ApplicationModule] {
        let graph = try DependencyGraph(modules.map(Registration.init))
        return try graph.resolvedModules()
    }
}

private struct Registration {
    let module: any ApplicationModule
    let key: ApplicationModuleKey
    let dependencies: [ApplicationModuleKey]

    init(_ module: any ApplicationModule) {
        self.module = module
        key = module.key
        dependencies = module.dependencies
    }
}

private struct DependencyGraph {
    private let registrations: [Registration]
    private var dependents: [ApplicationModuleKey: [Registration]] = [:]

    init(_ registrations: [Registration]) throws {
        self.registrations = registrations
        for module in registrations {
            guard dependents[module.key] == nil else {
                throw ApplicationModuleResolutionError.duplicateModule(module.key)
            }
            dependents[module.key] = []
        }

        for module in registrations {
            var seen = Set<ApplicationModuleKey>()
            for dependency in module.dependencies {
                guard dependents[dependency] != nil else {
                    throw ApplicationModuleResolutionError.missingDependency(
                        dependent: module.key,
                        missing: dependency
                    )
                }
                guard seen.insert(dependency).inserted else {
                    throw ApplicationModuleResolutionError.duplicateDependency(
                        dependent: module.key,
                        dependency: dependency
                    )
                }
                dependents[dependency, default: []].append(module)
            }
        }
    }

    func resolvedModules() throws -> [ApplicationModule] {
        var remainingDependencyCount = Dictionary(
            uniqueKeysWithValues: registrations.map { ($0.key, $0.dependencies.count) }
        )
        // The FIFO queue doubles as the result in configuration order.
        var readyModules = registrations.filter { $0.dependencies.isEmpty }
        var index = 0
        while index < readyModules.count {
            let moduleKey = readyModules[index].key
            index += 1
            for dependent in dependents[moduleKey, default: []] {
                remainingDependencyCount[dependent.key, default: 0] -= 1
                if remainingDependencyCount[dependent.key] == 0 {
                    readyModules.append(dependent)
                }
            }
        }

        guard readyModules.count == registrations.count else {
            let unresolvedKeys = registrations.map(\.key).filter { remainingDependencyCount[$0] != 0 }
            throw ApplicationModuleResolutionError.cyclicDependency(unresolvedKeys)
        }
        return readyModules.map(\.module)
    }
}

/// Errors reported while validating an application-module graph.
public enum ApplicationModuleResolutionError: Error, Equatable, Sendable, CustomStringConvertible {
    case duplicateModule(ApplicationModuleKey)
    case missingDependency(dependent: ApplicationModuleKey, missing: ApplicationModuleKey)
    case duplicateDependency(dependent: ApplicationModuleKey, dependency: ApplicationModuleKey)
    /// All unresolved keys in registration order, including modules blocked by a cycle.
    case cyclicDependency([ApplicationModuleKey])

    public var description: String {
        switch self {
        case let .duplicateModule(key):
            return "Module key '\(key.value)' is registered more than once."
        case let .missingDependency(dependent, missing):
            return "Dependency '\(missing.value)' required by '\(dependent.value)' is not registered."
        case let .duplicateDependency(dependent, dependency):
            return "Module '\(dependent.value)' declares dependency '\(dependency.value)' more than once."
        case let .cyclicDependency(keys):
            let keyList = keys.map(\.value).joined(separator: ", ")
            return "Dependency cycle detected. Unresolved modules: [\(keyList)]."
        }
    }
}
