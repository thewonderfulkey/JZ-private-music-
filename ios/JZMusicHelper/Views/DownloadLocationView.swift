import SwiftUI















struct DownloadLocationView: View {

    @Environment(SettingsStore.self) private var settings


    @State private var selection: String?
    @State private var errorMessage: String?
    @State private var savedHint: String?
    @State private var showNewFolder = false
    @State private var newFolderName = ""
    @State private var folders: [String] = []

    var body: some View {
        Form {
            Section("当前保存位置") {
                Text(DownloadLocation.currentPathText)
                Text(DownloadLocation.currentAbsolutePathText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                Text("歌曲 → \(DownloadPathRules.musicSubfolder)　歌词 → \(DownloadPathRules.lyricsSubfolder)　封面 → \(DownloadPathRules.coverSubfolder)")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                if let savedHint {
                    Text(savedHint)
                        .font(.caption)
                        .foregroundStyle(Tokens.Palette.vermilion)
                }
                if settings.downloadFolderBookmark != nil,
                   DownloadLocation.savedCustomDirectory() == nil {
                    Text("之前用系统选择器选的文件夹现在打不开了（可能被移动或删除），下载暂时回到默认位置；重新选一个就好。")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Section {
                ForEach(folders, id: \.self) { name in
                    Button {
                        selection = name
                    } label: {
                        HStack(spacing: Tokens.Spacing.xs) {
                            Image(systemName: "folder")
                                .foregroundStyle(.secondary)
                            Text(name)
                                .foregroundStyle(.primary)
                            if name == DownloadLocation.defaultFolderName {
                                Text("默认")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            Spacer(minLength: Tokens.Spacing.xs)
                            if isSelected(name) {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Tokens.Palette.vermilion)
                            }
                        }
                    }
                }
                Button {
                    newFolderName = ""
                    showNewFolder = true
                } label: {
                    Label("新建文件夹…", systemImage: "folder.badge.plus")
                }
            } header: {
                Text("选一个文件夹")
            } footer: {
                Text("选完点下面的「保存」立刻生效。根目录下会自动分成三个子文件夹：歌曲 `Music`、歌词 `Lyrics`、封面 `Cover`（即 \(DownloadPathRules.foldersSummary)），已下好的不动。")
            }

            Section {
                Button {
                    saveSelection()
                } label: {
                    Text("保存")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(selection == nil || isSelected(selection ?? ""))
                if DownloadLocation.isCustomFolder {
                    Button(role: .destructive) {
                        restoreDefault()
                    } label: {
                        Text("恢复默认（\(DownloadLocation.defaultPathText)）")
                    }
                }
            }
        }
        .navigationTitle("保存位置")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { reloadFolders() }
        .alert("新建文件夹", isPresented: $showNewFolder) {
            TextField("文件夹名，例如 车载音乐", text: $newFolderName)
            Button("创建并保存") { createAndSave() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("会建在「文件 › JZ 音乐」下面，建完立刻生效。")
        }
        .alert("没保存成", isPresented: Binding(get: { errorMessage != nil },
                                              set: { if !$0 { errorMessage = nil } })) {
            Button("好") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }



    private func reloadFolders() {
        let docs = DownloadLocation.documentsDirectory()
        var names: [String] = []
        if let items = try? FileManager.default.contentsOfDirectory(
            at: docs, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
            for url in items {
                let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
                if isDir { names.append(url.lastPathComponent) }
            }
        }



        let others = names
            .filter { $0 != DownloadLocation.defaultFolderName && $0 != "Music" }
            .sorted()
        folders = [DownloadLocation.defaultFolderName] + others
        selection = nil
    }

    private func effectiveName() -> String {

        if DownloadLocation.savedCustomDirectory() != nil { return "" }
        return DownloadLocation.subfolderName() ?? DownloadLocation.defaultFolderName
    }

    private func isSelected(_ name: String) -> Bool {
        let current = effectiveName()
        if selection == nil { return name == current }
        return name == selection
    }



    private func saveSelection() {
        guard let name = selection else { return }
        if name == DownloadLocation.defaultFolderName {
            restoreDefault()
            return
        }
        guard let dir = DownloadLocation.ensuredSubfolder(name),
              DownloadLocation.isWritable(dir) else {
            errorMessage = "这个文件夹现在写不进去，换一个试试。"
            return
        }
        settings.downloadFolderBookmark = nil
        settings.downloadFolderName = name
        selection = nil
        savedHint = "已保存：之后的下载会存到这里"
        reloadFolders()
    }

    private func createAndSave() {
        guard let dir = DownloadLocation.createSubfolder(newFolderName) else {
            errorMessage = "这个文件夹名不能用（不能为空，也不能带 /）。换一个名字试试。"
            return
        }
        guard DownloadLocation.isWritable(dir) else {
            errorMessage = "文件夹建好了，但写不进去。换一个名字试试。"
            return
        }
        settings.downloadFolderBookmark = nil
        settings.downloadFolderName = dir.lastPathComponent
        selection = nil
        savedHint = "已保存：之后的下载会存到这里"
        reloadFolders()
    }

    private func restoreDefault() {
        settings.downloadFolderBookmark = nil
        settings.downloadFolderName = nil
        selection = nil
        savedHint = "已恢复默认位置"
        reloadFolders()
    }
}
