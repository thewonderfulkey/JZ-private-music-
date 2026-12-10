import Foundation
import Observation






@MainActor
@Observable
final class SleepPresetStore {

    static let shared = SleepPresetStore()

    private(set) var custom: [SleepPreset] = []

    private let key = "sleep.customPresets.v1"

    private init() { load() }


    @discardableResult
    func save(name: String, mix: [SleepMixItem]) -> SleepPreset? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !mix.isEmpty else { return nil }
        let finalName = trimmed.isEmpty ? "我的组合" : trimmed

        if let idx = custom.firstIndex(where: { $0.name == finalName }) {
            custom.remove(at: idx)
        }
        let preset = SleepPreset.make(id: UUID().uuidString, name: finalName, mix: mix)
        custom.insert(preset, at: 0)
        persist()
        return preset
    }

    func delete(_ id: String) {
        custom.removeAll { $0.id == id }
        persist()
    }



    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key) else { return }
        custom = (try? JSONDecoder().decode([SleepPreset].self, from: data)) ?? []
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(custom) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
