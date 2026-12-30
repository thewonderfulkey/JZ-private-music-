import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 助眠页（FR-SLEEP-001~008；M7-S3）。
///
/// 在发现页 NavigationStack 内推入：系统返回、底栏五格保留、歌曲迷你条由 Shell 隐藏。
/// 结构（旧版 `SleepView` 同款）：组合条 → 8 分类胶囊 → 2 列声音网格 → 页脚；顶部错误胶囊为
/// `ZStack` 顶对齐浮层；底部 `safeAreaInset` 混音条（仅已开层时）。区块间距 24 / 顶部 12（U63）。
/// 只读 `SleepModel` 快照、只发命令；文案只引 `SleepCopy` / `FailureCopy`（`notice.message` 由引擎拼好）。
@MainActor
public struct SleepScreen: View {
    @Environment(\.scenePhase) private var scenePhase
    private let model: SleepModel

    @State private var activeSheet: SleepSheet?
    @State private var showsTimerDialog = false
    @State private var showsCustomTimer = false
    @State private var showsSavePreset = false
    @State private var savePresetName = ""

    public init(model: SleepModel) {
        self.model = model
    }

    public var body: some View {
        ZStack(alignment: .top) {
            scrollContent
            noticeOverlay
            if showsCustomTimer {
                SleepCustomTimerDialog(model: model) {
                    showsCustomTimer = false
                }
            }
        }
        .navigationTitle(SleepCopy.pageTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                SleepTimerButton(model: model) {
                    showsTimerDialog = true
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                SleepLibraryMenu(model: model)
            }
        }
        .confirmationDialog(SleepCopy.timerDialogTitle, isPresented: $showsTimerDialog,
                            titleVisibility: .visible) {
            timerDialogActions
        } message: {
            Text(SleepCopy.timerMessage)
        }
        .alert(SleepCopy.savePresetTitle, isPresented: $showsSavePreset) {
            savePresetActions
        } message: {
            Text(SleepCopy.savePresetMessage)
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .volume(let sound):
                SleepVolumeSheet(model: model, sound: sound)
            case .piano:
                SleepPianoSheet(model: model)
            }
        }
        .task { await model.start() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await model.reconcile() }
        }
    }

    // MARK: - 滚动内容（根 ScrollView 挂 `screen.sleep`，先声明容器元素避免盖掉子标识）

    private var scrollContent: some View {
        ScrollView {
            // 旧版 `SleepView`：LazyVStack(spacing: 24)、顶部 12；区块顺序一致（U63）。
            VStack(alignment: .leading, spacing: Spacing.xl) {
                SleepPresetStrip(model: model) {
                    savePresetName = ""
                    showsSavePreset = true
                }
                SleepCategoryStrip(model: model)
                SleepSoundGrid(model: model,
                               onOpenVolume: { sound in
                                   activeSheet = .volume(sound)
                               },
                               onOpenPiano: {
                                   activeSheet = .piano
                               })
                footer
            }
            .padding(.top, Spacing.m)
            .padding(.bottom, Spacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .background(Palette.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if model.hasLayers {
                SleepMixBar(model: model)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen.sleep")
    }

    /// 顶部错误胶囊（旧版 `SleepView.overlay(alignment: .top)`：顶部 12、居中、常驻至点掉）。
    @ViewBuilder
    private var noticeOverlay: some View {
        if let notice = model.snapshot.notice {
            SleepNoticeRow(notice: notice) {
                Task { await model.dismissNotice() }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.top, Spacing.m)
            .transition(.opacity)
        }
    }

    private var footer: some View {
        VStack(spacing: Spacing.xs) {
            Text(SleepCopy.footerHint)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(model.footerUsage)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .monospacedDigit()
                .accessibilityIdentifier("sleep.footer.downloaded")
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Spacing.xl)
        .padding(.top, Spacing.m)
    }

    // MARK: - 定时菜单 + 自定义定时

    @ViewBuilder
    private var timerDialogActions: some View {
        ForEach(SleepPolicies.timerChoices, id: \.self) { minutes in
            Button(SleepCopy.timerMinutes(minutes)) {
                Haptics.success()
                Task { await model.setTimer(minutes: minutes) }
            }
        }
        Button(SleepCopy.timerCustom) {
            showsCustomTimer = true
        }
        if model.timerIsActive {
            Button(SleepCopy.timerClose, role: .destructive) {
                Haptics.tabChanged()
                Task { await model.setTimer(minutes: nil) }
            }
        }
        Button(SleepCopy.cancel, role: .cancel) {}
    }

    // MARK: - 保存组合弹窗（空名由引擎规则落到默认名）

    @ViewBuilder
    private var savePresetActions: some View {
        TextField(SleepCopy.savePresetPlaceholder, text: $savePresetName)
        Button(SleepCopy.cancel, role: .cancel) {}
        Button(SleepCopy.savePresetConfirm) {
            let name = savePresetName
            if model.hasLayers { Haptics.success() }
            Task { await model.savePreset(name: name) }
        }
    }
}

/// 助眠页弹层目标（音量弹层 / 钢琴弹层；单 sheet 入口避免同视图多 sheet 覆盖）。
private enum SleepSheet: Identifiable {
    case volume(SleepSound)
    case piano

    var id: String {
        switch self {
        case .volume(let sound): return "volume-\(sound.id.rawValue)"
        case .piano: return "piano"
        }
    }
}
