import AppHooksModules

struct BootstrapFailure: Error {}

@MainActor
final class ModuleConfigurationRecorder {
    var events: [String] = []
}

struct RecordedModule: ApplicationModule {
    let key: ApplicationModuleKey
    let recorder: ModuleConfigurationRecorder
    let dependencies: [ApplicationModuleKey]
    let fails: Bool

    init(
        _ key: String,
        recorder: ModuleConfigurationRecorder,
        dependencies: [ApplicationModuleKey] = [],
        fails: Bool = false
    ) {
        self.dependencies = dependencies
        self.key = ApplicationModuleKey(value: key)
        self.recorder = recorder
        self.fails = fails
    }

    @MainActor
    func configure(application: PlatformApplication) throws {
        recorder.events.append(key.value)
        if fails { throw BootstrapFailure() }
    }
}

final class ChangingMetadataModule: ApplicationModule {
    var keyReads = 0
    var dependencyReads = 0
    var requiresMissingModule = false

    var key: ApplicationModuleKey {
        keyReads += 1
        return ApplicationModuleKey(value: "changing")
    }

    var dependencies: [ApplicationModuleKey] {
        dependencyReads += 1
        return requiresMissingModule ? [ApplicationModuleKey(value: "missing")] : []
    }

    func configure(application: PlatformApplication) throws {}
}
