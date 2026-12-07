// r379 迷你自测（2026-12-07 v2.4.189）：把下载页的反馈方式做成全局
//   目标（老板）：手指落下不亮 → 上下滑动不误闪；点成功那一下才回放亮带。
//   做法：所有列表行 `.buttonStyle(.plain)` + 行动作里 `RowTapFlash.shared.flash(id)` + `.tapFlashRow(id)`。
//   不许再出现 `.buttonStyle(.rowPress*)`（那套是"一按下就亮"，滑动会闪、还弄死左滑）。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

let views = "ios/JZMusicHelper/Views/"
let files = ["ArtistDetailView.swift", "ChartSongsView.swift", "LibraryView.swift",
             "MyPlaylistViews.swift", "NeteaseChartSongsView.swift", "NeteasePlaylistView.swift",
             "NewSongsView.swift", "NowPlayingView.swift", "PlaylistDetailView.swift",
             "RecognizeView.swift", "SearchTabView.swift", "DownloadsTabView.swift",
             "SleepView.swift"]

var rowStyleLeft: [String] = []
var flashFiles: [String] = []
var bandFiles: [String] = []
for f in files {
    let s = try String(contentsOfFile: views + f, encoding: .utf8)
    // 注意：CRLF 在 Swift 里是**一个** Character，`split(separator: "\n")` 拆不开，
    // 必须用 `isNewline`（这几个文件是 CRLF）。
    var flashCount = 0
    var bandCount = 0
    for line in s.split(whereSeparator: { $0.isNewline })
    where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
        if line.contains(".buttonStyle(.rowPress") {
            rowStyleLeft.append("\(f): \(line.trimmingCharacters(in: .whitespaces))")
        }
        if line.contains("RowTapFlash.shared.flash(") { flashCount += 1 }
        if line.contains(".tapFlashRow(") { bandCount += 1 }
    }
    if flashCount > 0 { flashFiles.append("\(f)=\(flashCount)") }
    if bandCount > 0 { bandFiles.append("\(f)=\(bandCount)") }
}

print("— 全局：行不再靠 isPressed 亮")
print("  · flash: \(flashFiles.joined(separator: ", "))")
print("  · band : \(bandFiles.joined(separator: ", "))")
check("没有任何 .buttonStyle(.rowPress*)", rowStyleLeft.isEmpty,
      rowStyleLeft.joined(separator: " | "))
check("每个用回放的行都有 flash 调用", flashFiles.count == 11, "\(flashFiles.count) 个文件")
check("每个用回放的行都挂 .tapFlashRow", bandFiles.count == 11, "\(bandFiles.count) 个文件")

print("— 回放参数和下载页同一套")
let comp = try String(contentsOfFile: views + "Components.swift", encoding: .utf8)
check("Components 里有 RowTapFlash 单例", comp.contains("final class RowTapFlash"))
check("有 tapFlashRow 修饰符", comp.contains("func tapFlashRow("))
check("回放用的是同一组 PressTiming 参数",
      comp.contains("PressTiming.washStartWidth")
        && comp.contains("PressTiming.washExpand")
        && comp.contains("PressTiming.washAlphaIn")
        && comp.contains("PressTiming.tapFade"))

print("— 下载页保持原样（不许动）")
let dl = try String(contentsOfFile: views + "DownloadsTabView.swift", encoding: .utf8)
check("下载行仍是 .plain", dl.contains(".buttonStyle(.plain)"))
check("下载行仍用自己的回放", dl.contains("TapFlashBand().id(tapToken)"))
check("下载行调用 showTapFlash", dl.contains("showTapFlash(item.id)"))
check("左滑按钮仍 .automatic", dl.contains(".buttonStyle(.automatic)"))

print("— 长按仍为下线状态")
var leftovers: [String] = []
for f in files {
    let s = try String(contentsOfFile: views + f, encoding: .utf8)
    for line in s.split(whereSeparator: { $0.isNewline })
    where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
        if line.contains(".contextMenu") || line.contains("onLongPressGesture") {
            leftovers.append(f)
        }
    }
}
check("没有长按功能残留", leftovers.isEmpty, leftovers.joined(separator: ","))

print("\n结果：通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    for f in fail { print("  FAIL: \(f)") }
    exit(1)
}
exit(0)
