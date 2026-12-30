import Foundation
import JZCore

/// M4A：原子树里替换 `moov/udta/meta/ilst`，音频体（mdat payload）逐字节保留；
/// moov 在 mdat 之前时按 moov 尺寸差整体修正 stco/co64。
enum MP4TagContainer {
    private struct Layout {
        var top: [MP4Atom]
        var moov: MP4Atom
        var mdat: MP4Atom
    }

    private struct MetaInfo {
        var fullAtom: Bool
        var children: [MP4Atom]
    }

    private enum IlstLookup {
        case absent
        case found(MP4Atom)
        case broken
    }

    static func audioBodyRange(_ data: Data) -> Range<Int>? {
        guard let top = MP4Atoms.parse(data, from: 0, to: data.count),
              let mdat = top.first(where: { $0.isType("mdat") }),
              mdat.payloadStart <= mdat.end else { return nil }
        return mdat.payloadStart..<mdat.end
    }

    static func read(_ data: Data) -> TagFileFields {
        guard let layout = layout(data),
              let moovChildren = MP4Atoms.parse(data, from: layout.moov.payloadStart,
                                                to: layout.moov.end) else {
            return TagFileFields(unreadable: true)
        }
        var fields = TagFileFields()
        fields.duration = MP4TagCodec.duration(data, moovChildren: moovChildren)
        switch findIlst(data: data, moovChildren: moovChildren) {
        case .absent:
            break
        case .broken:
            return TagFileFields(unreadable: true)
        case .found(let ilst):
            guard let items = MP4Atoms.parse(data, from: ilst.payloadStart,
                                             to: ilst.end) else {
                return TagFileFields(unreadable: true)
            }
            fields.title = itemText(items, data: data, key: MP4TagCodec.titleKey)
            fields.artist = itemText(items, data: data, key: MP4TagCodec.artistKey)
            fields.album = itemText(items, data: data, key: MP4TagCodec.albumKey)
            fields.lyrics = itemText(items, data: data, key: MP4TagCodec.lyricsKey)
            if let genre = itemText(items, data: data, key: MP4TagCodec.genreKey) {
                fields.genre = genre
            } else if let item = items.first(where: { $0.isType("gnre") }) {
                fields.genre = MP4TagCodec.itemGenreCode(data, item: item)
            }
            if let day = itemText(items, data: data, key: MP4TagCodec.yearKey) {
                fields.year = GenreVocabulary.year(in: day)
            }
            if let item = items.first(where: { $0.isType(MP4TagCodec.coverKey) }) {
                fields.cover = MP4TagCodec.itemCover(data, item: item)
            }
        }
        return fields
    }

    static func rewrite(_ data: Data, fields: TagFieldSet) -> TagContainerEditOutcome {
        guard fields.hasWritableTags else { return .rewritten(data) }
        guard let layout = layout(data),
              let moovChildren = MP4Atoms.parse(data, from: layout.moov.payloadStart,
                                                to: layout.moov.end) else {
            return .failed("MP4 atom 结构损坏")
        }
        if layout.top.contains(where: { $0.isType("moof") })
            || moovChildren.contains(where: { $0.isType("mvex") }) {
            return .failed("分片 MP4（moof）不支持原地写")
        }
        guard let probe = rebuildMoov(data: data, children: moovChildren,
                                      fields: fields, shift: 0) else {
            return .failed("MP4 moov 重建失败")
        }
        let oldMoovLength = layout.moov.end - layout.moov.start
        let shift = layout.moov.end <= layout.mdat.payloadStart
            ? probe.count - oldMoovLength : 0
        let newMoov: Data
        if shift == 0 {
            newMoov = probe
        } else {
            guard let shifted = rebuildMoov(data: data, children: moovChildren,
                                            fields: fields, shift: shift),
                  shifted.count == probe.count else {
                return .failed("MP4 chunk offset 溢出（stco 32 位边界）")
            }
            newMoov = shifted
        }
        guard let head = TagBytes.slice(data, 0..<layout.moov.start),
              let tail = TagBytes.slice(data, layout.moov.end..<data.count) else {
            return .failed("MP4 文件拼接失败")
        }
        var output = head
        output.append(newMoov)
        output.append(tail)
        return .rewritten(output)
    }

    // MARK: - 定位

    private static func layout(_ data: Data) -> Layout? {
        guard let top = MP4Atoms.parse(data, from: 0, to: data.count) else { return nil }
        let moovs = top.filter { $0.isType("moov") }
        guard moovs.count == 1, let moov = moovs.first,
              let mdat = top.first(where: { $0.isType("mdat") }) else { return nil }
        return Layout(top: top, moov: moov, mdat: mdat)
    }

    private static func metaInfo(_ data: Data, meta: MP4Atom) -> MetaInfo? {
        guard let first = TagBytes.u32BE(data, at: meta.payloadStart) else { return nil }
        let fullAtom = first == 0
        let start = fullAtom ? meta.payloadStart + 4 : meta.payloadStart
        guard let children = MP4Atoms.parse(data, from: start, to: meta.end) else {
            return nil
        }
        return MetaInfo(fullAtom: fullAtom, children: children)
    }

    private static func findIlst(data: Data, moovChildren: [MP4Atom]) -> IlstLookup {
        guard let udta = MP4Atoms.find(moovChildren, "udta") else { return .absent }
        guard let udtaChildren = MP4Atoms.parse(data, from: udta.payloadStart,
                                                to: udta.end) else { return .broken }
        guard let meta = MP4Atoms.find(udtaChildren, "meta") else { return .absent }
        guard let info = metaInfo(data, meta: meta) else { return .broken }
        guard let ilst = MP4Atoms.find(info.children, "ilst") else { return .absent }
        return .found(ilst)
    }

    private static func itemText(_ items: [MP4Atom], data: Data, key: [UInt8]) -> String? {
        guard let item = items.first(where: { $0.isType(key) }) else { return nil }
        return MP4TagCodec.itemText(data, item: item)
    }

    // MARK: - 重建

    private static func rebuildMoov(data: Data, children: [MP4Atom],
                                    fields: TagFieldSet, shift: Int) -> Data? {
        var outputChildren: [Data] = []
        var sawUdta = false
        for child in children {
            if child.isType("udta"), !sawUdta {
                guard let rebuilt = rebuildUdta(data: data, atom: child, fields: fields) else {
                    return nil
                }
                outputChildren.append(rebuilt)
                sawUdta = true
            } else if child.isType("trak") {
                guard let rebuilt = rebuildTrak(data: data, atom: child, shift: shift) else {
                    return nil
                }
                outputChildren.append(rebuilt)
            } else {
                guard let raw = MP4Atoms.raw(data, child) else { return nil }
                outputChildren.append(raw)
            }
        }
        if !sawUdta {
            guard let created = rebuildUdta(data: data, atom: nil, fields: fields) else {
                return nil
            }
            outputChildren.append(created)
        }
        return MP4Atoms.container(type: "moov", children: outputChildren)
    }

    private static func rebuildUdta(data: Data, atom: MP4Atom?,
                                    fields: TagFieldSet) -> Data? {
        var outputChildren: [Data] = []
        var existingMeta: MP4Atom?
        if let atom {
            guard let children = MP4Atoms.parse(data, from: atom.payloadStart,
                                                to: atom.end) else { return nil }
            for child in children {
                if child.isType("meta"), existingMeta == nil {
                    existingMeta = child
                    continue
                }
                guard let raw = MP4Atoms.raw(data, child) else { return nil }
                outputChildren.append(raw)
            }
        }
        guard let meta = rebuildMeta(data: data, atom: existingMeta, fields: fields) else {
            return nil
        }
        outputChildren.append(meta)
        return MP4Atoms.container(type: "udta", children: outputChildren)
    }

    private static func rebuildMeta(data: Data, atom: MP4Atom?,
                                    fields: TagFieldSet) -> Data? {
        var fullAtom = true
        var children: [MP4Atom] = []
        if let atom {
            guard let info = metaInfo(data, meta: atom) else { return nil }
            fullAtom = info.fullAtom
            children = info.children
        }
        var outputChildren: [Data] = []
        var existingIlst: MP4Atom?
        var hasHandler = false
        for child in children {
            if child.isType("ilst") {
                if existingIlst == nil { existingIlst = child }
                continue
            }
            if child.isType("hdlr") { hasHandler = true }
            guard let raw = MP4Atoms.raw(data, child) else { return nil }
            outputChildren.append(raw)
        }
        if !hasHandler {
            guard let handler = MP4TagCodec.handlerAtom() else { return nil }
            outputChildren.insert(handler, at: 0)
        }
        guard let ilst = rebuildIlst(data: data, existing: existingIlst, fields: fields) else {
            return nil
        }
        outputChildren.append(ilst)
        var payload = Data()
        if fullAtom { payload.append(contentsOf: [0x00, 0x00, 0x00, 0x00]) }
        for child in outputChildren { payload.append(child) }
        return MP4Atoms.atom(type: "meta", payload: payload)
    }

    private static func rebuildIlst(data: Data, existing: MP4Atom?,
                                    fields: TagFieldSet) -> Data? {
        var outputChildren: [Data] = []
        if let existing {
            guard let items = MP4Atoms.parse(data, from: existing.payloadStart,
                                             to: existing.end) else { return nil }
            for item in items where !MP4TagCodec.replaces(item, fields: fields) {
                guard let raw = MP4Atoms.raw(data, item) else { return nil }
                outputChildren.append(raw)
            }
        }
        if let title = TagBytes.nullFree(fields.title) {
            guard let item = MP4TagCodec.textItem(key: MP4TagCodec.titleKey, text: title) else {
                return nil
            }
            outputChildren.append(item)
        }
        if let artist = TagBytes.nullFree(fields.artist) {
            guard let item = MP4TagCodec.textItem(key: MP4TagCodec.artistKey, text: artist) else {
                return nil
            }
            outputChildren.append(item)
        }
        if let album = TagBytes.nullFree(fields.album) {
            guard let item = MP4TagCodec.textItem(key: MP4TagCodec.albumKey, text: album) else {
                return nil
            }
            outputChildren.append(item)
        }
        if let lyrics = TagBytes.nullFree(fields.lyrics) {
            guard let item = MP4TagCodec.textItem(key: MP4TagCodec.lyricsKey, text: lyrics) else {
                return nil
            }
            outputChildren.append(item)
        }
        if let cover = fields.coverData, !cover.isEmpty {
            guard let item = MP4TagCodec.coverItem(cover) else { return nil }
            outputChildren.append(item)
        }
        return MP4Atoms.container(type: "ilst", children: outputChildren)
    }

    // MARK: - 采样表移位

    private static func rebuildTrak(data: Data, atom: MP4Atom, shift: Int) -> Data? {
        guard shift != 0 else { return MP4Atoms.raw(data, atom) }
        guard let children = MP4Atoms.parse(data, from: atom.payloadStart, to: atom.end) else {
            return nil
        }
        var outputChildren: [Data] = []
        for child in children {
            if child.isType("mdia") {
                guard let rebuilt = rebuildMdia(data: data, atom: child, shift: shift) else {
                    return nil
                }
                outputChildren.append(rebuilt)
            } else {
                guard let raw = MP4Atoms.raw(data, child) else { return nil }
                outputChildren.append(raw)
            }
        }
        return MP4Atoms.container(type: "trak", children: outputChildren)
    }

    private static func rebuildMdia(data: Data, atom: MP4Atom, shift: Int) -> Data? {
        guard let children = MP4Atoms.parse(data, from: atom.payloadStart, to: atom.end) else {
            return nil
        }
        var outputChildren: [Data] = []
        for child in children {
            if child.isType("minf") {
                guard let rebuilt = rebuildMinf(data: data, atom: child, shift: shift) else {
                    return nil
                }
                outputChildren.append(rebuilt)
            } else {
                guard let raw = MP4Atoms.raw(data, child) else { return nil }
                outputChildren.append(raw)
            }
        }
        return MP4Atoms.container(type: "mdia", children: outputChildren)
    }

    private static func rebuildMinf(data: Data, atom: MP4Atom, shift: Int) -> Data? {
        guard let children = MP4Atoms.parse(data, from: atom.payloadStart, to: atom.end) else {
            return nil
        }
        var outputChildren: [Data] = []
        for child in children {
            if child.isType("stbl") {
                guard let rebuilt = rebuildStbl(data: data, atom: child, shift: shift) else {
                    return nil
                }
                outputChildren.append(rebuilt)
            } else {
                guard let raw = MP4Atoms.raw(data, child) else { return nil }
                outputChildren.append(raw)
            }
        }
        return MP4Atoms.container(type: "minf", children: outputChildren)
    }

    private static func rebuildStbl(data: Data, atom: MP4Atom, shift: Int) -> Data? {
        guard let children = MP4Atoms.parse(data, from: atom.payloadStart, to: atom.end) else {
            return nil
        }
        var outputChildren: [Data] = []
        for child in children {
            if child.isType("stco") || child.isType("co64") {
                guard let rebuilt = MP4TagCodec.shiftedChunkOffsetAtom(data, atom: child,
                                                                      shift: shift) else {
                    return nil
                }
                outputChildren.append(rebuilt)
            } else {
                guard let raw = MP4Atoms.raw(data, child) else { return nil }
                outputChildren.append(raw)
            }
        }
        return MP4Atoms.container(type: "stbl", children: outputChildren)
    }
}
