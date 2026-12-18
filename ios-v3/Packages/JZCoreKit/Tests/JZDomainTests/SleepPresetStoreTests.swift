import XCTest
import JZCore
@testable import JZDomain

/// 自定义组合存储（S3-4 / FR-SLEEP-003）：往返/重载/只存自定义/.bak 恢复/坏文件空+诊断/写失败 throws/同名覆盖。
final class SleepPresetStoreTests: XCTestCase {
    private let path = SleepPolicies.presetsPath
    private let backupPath = SleepPolicies.presetsPath + JSONFileStore.backupSuffix

    private func makeStore(_ files: any FileStore, diagnostics: FakeSleepDiagnostics)
        -> SleepPresetStore {
        SleepPresetStore(files: files, diagnostics: diagnostics)
    }

    private func encodePayload(_ presets: [SleepPreset], schema: Int = 1) throws -> Data {
        try JSONEncoder().encode(Envelope(payload: presets, schema: schema))
    }

    // MARK: 空 / 往返 / 重载

    func testLoadReturnsEmptyWhenFileMissing() async {
        let files = SleepMemoryFiles()
        let diagnostics = FakeSleepDiagnostics()
        let store = makeStore(files, diagnostics: diagnostics)
        let loaded = await store.load()
        XCTAssertTrue(loaded.isEmpty)
        XCTAssertTrue(diagnostics.events.isEmpty, "空文件不应记诊断")
    }

    func testSaveLoadRoundTripKeepsFieldsAndOrder() async throws {
        let files = SleepMemoryFiles()
        let diagnostics = FakeSleepDiagnostics()
        let store = makeStore(files, diagnostics: diagnostics)
        let a = SleepFixtures.customPreset("p-a", name: "雨夜加长",
                                           mix: SleepFixtures.mix([("heavy-rain", 0.5), ("thunder", 0.25)]))
        let b = SleepFixtures.customPreset("p-b", name: "海风",
                                           mix: SleepFixtures.mix([("waves", 0.8), ("seagulls", 0.12)]))
        try await store.save([a, b])
        let fileExists = await files.has(path)
        XCTAssertTrue(fileExists, "应写到 SleepPolicies.presetsPath")
        let loaded = await store.load()
        XCTAssertEqual(loaded, [a, b])
        XCTAssertTrue(loaded.allSatisfy(\.isCustom))
        XCTAssertEqual(loaded[0].caption, "大雨 + 雷声")
        XCTAssertEqual(loaded[1].caption, "海浪 + 海鸥")
    }

    func testReloadFromNewStoreInstanceRestoresCustom() async throws {
        let files = SleepMemoryFiles()
        let diagnostics = FakeSleepDiagnostics()
        let preset = SleepFixtures.customPreset("p-1", name: "我的雨",
                                                mix: SleepFixtures.mix([("heavy-rain", 0.7)]))
        try await makeStore(files, diagnostics: diagnostics).save([preset])

        // 新实例读同一份文件（模拟杀进程重开）。
        let reloaded = await makeStore(files, diagnostics: FakeSleepDiagnostics()).load()
        XCTAssertEqual(reloaded.map(\.id), ["p-1"])
        XCTAssertEqual(reloaded.first?.name, "我的雨")
        XCTAssertEqual(reloaded.first?.mix, preset.mix)
        XCTAssertEqual(reloaded.first?.isCustom, true)
    }

    func testSaveEmptyListWritesEmptyPayloadAndLoadsEmpty() async throws {
        let files = SleepMemoryFiles()
        let diagnostics = FakeSleepDiagnostics()
        let store = makeStore(files, diagnostics: diagnostics)
        try await store.save([])
        let fileExists = await files.has(path)
        XCTAssertTrue(fileExists)
        let loaded = await store.load()
        XCTAssertTrue(loaded.isEmpty)
    }

    func testSavedEnvelopeShapeAndPayloadIsArrayOfPresets() async throws {
        let files = SleepMemoryFiles()
        let diagnostics = FakeSleepDiagnostics()
        let store = makeStore(files, diagnostics: diagnostics)
        let preset = SleepFixtures.customPreset("p-shape", name: "形状",
                                                mix: SleepFixtures.mix([("heavy-rain", 0.7)]))
        try await store.save([preset])
        let raw = await files.raw(path)
        let data = try XCTUnwrap(raw)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["schema"] as? Int, 1, "JSONFileStore 信封 schema=1")
        XCTAssertNotNil(object["savedAt"], "信封含 savedAt")
        let payload = try XCTUnwrap(object["payload"] as? [[String: Any]])
        XCTAssertEqual(payload.count, 1)
        XCTAssertEqual(payload[0]["name"] as? String, "形状")
        XCTAssertEqual(payload[0]["caption"] as? String, "大雨")
        XCTAssertEqual(payload[0]["isCustom"] as? Bool, true)
        // 强类型标识按单值字符串编码（与旧版 JSON 形态一致、可读）：id/soundID 都是字符串。
        XCTAssertEqual(payload[0]["id"] as? String, "p-shape")
        let mix = try XCTUnwrap(payload[0]["mix"] as? [[String: Any]])
        XCTAssertEqual(mix[0]["soundID"] as? String, "heavy-rain")
        let volume = try XCTUnwrap(mix[0]["volume"] as? Double)
        XCTAssertEqual(volume, 0.7, accuracy: 0.0001)
        XCTAssertEqual(try JSONDecoder().decode(Envelope<[SleepPreset]>.self, from: data).payload,
                       [preset])
    }

    // MARK: 只存自定义 / 内置不落盘 / 不信 isCustom

    func testBuiltInPresetsAreNeverPersisted() async throws {
        let files = SleepMemoryFiles()
        let diagnostics = FakeSleepDiagnostics()
        let store = makeStore(files, diagnostics: diagnostics)
        let builtIn = try XCTUnwrap(SleepCatalog.builtInPresets.first)
        let custom = SleepFixtures.customPreset("p-custom", name: "自定义",
                                                mix: SleepFixtures.mix([("river", 0.4)]))
        try await store.save([builtIn, custom])
        let rawOptional = await files.raw(path)
        let raw = try XCTUnwrap(rawOptional)
        let text = String(decoding: raw, as: UTF8.self)
        XCTAssertFalse(text.contains("rainy-night"), "内置组合不得落盘")
        XCTAssertFalse(text.contains("雨夜"), "内置组合名字不得落盘")
        let loaded = await store.load()
        XCTAssertEqual(loaded.map(\.id), ["p-custom"])
    }

    func testLoadDropsBuiltInIDsAndForcesCustomFlag() async throws {
        let files = SleepMemoryFiles()
        let diagnostics = FakeSleepDiagnostics()
        // 手改/旧文件：内置项（isCustom 被改成 true）+ 自定义项（isCustom 被改成 false）。
        let disguisedBuiltIn = SleepPreset(id: "rainy-night", name: "伪内置", caption: "x",
                                           mix: SleepFixtures.mix([("heavy-rain", 0.7)]), isCustom: true)
        let handEditedCustom = SleepPreset(id: "p-hand", name: "手改", caption: "手改副行",
                                           mix: SleepFixtures.mix([("waves", 0.8)]), isCustom: false)
        let empty = SleepPreset(id: "p-empty", name: "空", caption: "", mix: [], isCustom: true)
        await files.put(path, try encodePayload([disguisedBuiltIn, handEditedCustom, empty]))

        let loaded = await makeStore(files, diagnostics: diagnostics).load()
        XCTAssertEqual(loaded.map(\.id), ["p-hand"], "内置 id 与空 mix 应被丢弃")
        XCTAssertEqual(loaded.first?.isCustom, true, "isCustom 由 store 置 true，不信文件")
        XCTAssertEqual(loaded.first?.name, "手改")
        XCTAssertEqual(loaded.first?.caption, "手改副行")
    }

    func testSaveDropsBuiltInsAndEmptyMix() async throws {
        let files = SleepMemoryFiles()
        let diagnostics = FakeSleepDiagnostics()
        let store = makeStore(files, diagnostics: diagnostics)
        let builtIn = SleepCatalog.builtInPresets[1] // seaside
        let empty = SleepPreset(id: "p-empty", name: "空", caption: "", mix: [], isCustom: true)
        let custom = SleepFixtures.customPreset("p-ok", name: "有效",
                                                mix: SleepFixtures.mix([("wind", 0.3)]))
        try await store.save([builtIn, empty, custom])
        let loaded = await store.load()
        XCTAssertEqual(loaded.map(\.id), ["p-ok"])
        let rawOptional = await files.raw(path)
        let raw = try XCTUnwrap(rawOptional)
        let text = String(decoding: raw, as: UTF8.self)
        XCTAssertFalse(text.contains("seaside"))
        XCTAssertFalse(text.contains("p-empty"))
    }

    // MARK: 坏文件 / .bak 恢复 / 诊断

    func testCorruptMainWithoutBackupReturnsEmptyAndDiagnoses() async throws {
        let files = SleepMemoryFiles()
        let diagnostics = FakeSleepDiagnostics()
        await files.put(path, Data("{ not json".utf8))
        let loaded = await makeStore(files, diagnostics: diagnostics).load()
        XCTAssertTrue(loaded.isEmpty, "坏文件不得崩、不得冒充成功")
        XCTAssertTrue(diagnostics.contains("sleep.preset:load:failed:"), "应记加载失败诊断: \(diagnostics.messages)")
        XCTAssertTrue(diagnostics.containsExact("sleep.preset:load:failed:decode"))
        XCTAssertEqual(diagnostics.events.first?.level, .error)
    }

    func testCorruptMainAndBackupReturnsEmptyAndDiagnoses() async throws {
        let files = SleepMemoryFiles()
        let diagnostics = FakeSleepDiagnostics()
        await files.put(path, Data("garbage-main".utf8))
        await files.put(backupPath, Data("garbage-bak".utf8))
        let loaded = await makeStore(files, diagnostics: diagnostics).load()
        XCTAssertTrue(loaded.isEmpty)
        XCTAssertTrue(diagnostics.contains("sleep.preset:load:failed:"), "应记加载失败诊断: \(diagnostics.messages)")
    }

    func testRecoversFromBackupWhenMainCorrupt() async throws {
        let files = SleepMemoryFiles()
        let diagnostics = FakeSleepDiagnostics()
        let store = makeStore(files, diagnostics: diagnostics)
        let first = SleepFixtures.customPreset("p-first", name: "第一版",
                                               mix: SleepFixtures.mix([("river", 0.5)]))
        let second = SleepFixtures.customPreset("p-second", name: "第二版",
                                                mix: SleepFixtures.mix([("waves", 0.6)]))
        try await store.save([first])       // 主文件 = first
        try await store.save([first, second]) // .bak = first；主文件 = first, second
        let backupRawOptional = await files.raw(backupPath)
        let backupRaw = try XCTUnwrap(backupRawOptional)
        XCTAssertNotNil(String(data: backupRaw, encoding: .utf8))

        // 破坏主文件，仅留 .bak。
        await files.put(path, Data("corrupted".utf8))
        let reloadedDiagnostics = FakeSleepDiagnostics()
        let loaded = await makeStore(files, diagnostics: reloadedDiagnostics).load()
        XCTAssertEqual(loaded.map(\.id), ["p-first"], "应从 .bak 恢复上一版")
        XCTAssertTrue(reloadedDiagnostics.containsExact("sleep.preset:recovered:backup"))
        XCTAssertEqual(reloadedDiagnostics.events.first?.level, .warning)
        // 恢复后主文件被修好：再读一次不再需要备份。
        let mainRawOptional = await files.raw(path)
        let mainRaw = try XCTUnwrap(mainRawOptional)
        let decoded = try JSONDecoder().decode(Envelope<[SleepPreset]>.self, from: mainRaw)
        XCTAssertEqual(decoded.payload.map(\.id), ["p-first"])
        let againDiagnostics = FakeSleepDiagnostics()
        let again = await makeStore(files, diagnostics: againDiagnostics).load()
        XCTAssertEqual(again.map(\.id), ["p-first"])
        XCTAssertFalse(againDiagnostics.contains("sleep.preset:recovered:backup"))
    }

    func testNewerSchemaIsUnrecoverableButEmptyAndDiagnosed() async throws {
        let files = SleepMemoryFiles()
        let diagnostics = FakeSleepDiagnostics()
        let preset = SleepFixtures.customPreset("p-1", name: "未来", mix: SleepFixtures.mix([("river", 0.5)]))
        await files.put(path, try encodePayload([preset], schema: 2))
        let loaded = await makeStore(files, diagnostics: diagnostics).load()
        XCTAssertTrue(loaded.isEmpty)
        XCTAssertTrue(diagnostics.containsExact("sleep.preset:load:failed:unknown:schema-newer"),
                      "应记 schema 过新诊断: \(diagnostics.messages)")
    }

    // MARK: 写盘失败（throws，不吞）

    func testSaveThrowsWhenWriteFails() async {
        let failing = SleepWriteFailingFiles()
        let diagnostics = FakeSleepDiagnostics()
        let store = makeStore(failing, diagnostics: diagnostics)
        let preset = SleepFixtures.customPreset("p-1", name: "写不进",
                                                mix: SleepFixtures.mix([("river", 0.5)]))
        do {
            try await store.save([preset])
            XCTFail("写盘失败应向上 throw")
        } catch let failure {
            XCTAssertEqual(failure, .diskFull)
        }
        // store 不吞错、不冒充成功：没有已保存列表可读。
        let loaded = await store.load()
        XCTAssertTrue(loaded.isEmpty)
    }

    // MARK: 顺序 / 同名覆盖落盘（规则由 SleepPresetRulesTests 覆盖，这里验持久化顺序）

    func testSavePreservesFrontOrderForOverwrittenPreset() async throws {
        let files = SleepMemoryFiles()
        let diagnostics = FakeSleepDiagnostics()
        let store = makeStore(files, diagnostics: diagnostics)
        let oldA = SleepFixtures.customPreset("old-a", name: "A", mix: SleepFixtures.mix([("river", 0.5)]))
        let oldNight = SleepFixtures.customPreset("old-night", name: "雨夜", mix: SleepFixtures.mix([("river", 0.2)]))
        let oldB = SleepFixtures.customPreset("old-b", name: "B", mix: SleepFixtures.mix([("waves", 0.6)]))
        try await store.save([oldA, oldNight, oldB])

        let newNight = SleepFixtures.customPreset("new-night", name: "雨夜",
                                                  mix: SleepFixtures.mix([("heavy-rain", 0.7), ("thunder", 0.25)]))
        let updated = try XCTUnwrap(SleepPresetRules.upsert(name: " 雨夜 ", mix: newNight.mix,
                                                            id: "new-night", existing: [oldA, oldNight, oldB],
                                                            soundNames: SleepFixtures.soundNames))
        try await store.save(updated)
        let loaded = await makeStore(files, diagnostics: FakeSleepDiagnostics()).load()
        XCTAssertEqual(loaded.map(\.id), ["new-night", "old-a", "old-b"])
        XCTAssertEqual(loaded.first?.caption, "大雨 + 雷声")
    }
}
