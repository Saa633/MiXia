import SwiftUI
import UniformTypeIdentifiers

struct WelcomeArt: View {
    @Environment(\.glassSkin) private var skin
    var body: some View {
        ZStack {
            LockPanel(skin: skin)
            VStack(alignment: .leading) {
                HStack(spacing: 11) {
                    Mark(size: 36).shadow(color: .black.opacity(0.14), radius: 7, y: 5)
                    Text("密匣").font(.system(size: 20, weight: .bold)).tracking(1.5)
                }
                Spacer()
                Label("仅保存在这台 Mac", systemImage: "laptopcomputer")
                    .font(.system(size: 13, weight: .medium)).opacity(0.8)
            }
            .foregroundStyle(skin == .mist ? Color(rgb: 0x10241f) : Color.white)
            .padding(.horizontal, 30).padding(.top, 58).padding(.bottom, 26)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

struct Welcome: View {
    @ObservedObject var session: Session
    @State private var master = ""
    @State private var optIn = false
    @State private var confirmation = ""
    @FocusState private var focus: Int?
    @State private var restoreFile: URL?
    init(session: Session) {
        self.session = session
        let trial = Trial(folder: session.file.deletingLastPathComponent()).backup
        if session.needsSetup && FileManager.default.fileExists(atPath: trial.path) {
            _restoreFile = State(initialValue: trial)
        }
    }
    var setup: Bool { session.needsSetup && restoreFile == nil }
    var restoring: Bool { session.needsSetup && restoreFile != nil }
    var trial: Bool { restoring && restoreFile?.lastPathComponent == "试用密码库.mixia" }

    var heading: String {
        if trial { return "导入试用密码库" }
        if restoring { return "恢复密码库" }
        return setup ? "创建本地密码库" : "解锁密码库"
    }

    var hint: String {
        if trial { return "请先保存并退出试用版，再输入刚才设置的主密码。" }
        if restoring { return "请使用创建备份时的主密码。" }
        if !setup && session.trial.needsReview { return "发现试用库备份。解锁后可核对并补回缺少的记录。" }
        if !setup && session.touchIDConfigured { return "使用 Touch ID 或主密码，查看本机的账号和 API 密钥。" }
        return setup ? "设置一个主密码，用它解锁账号和 API 密钥。" : "输入主密码，查看本机的账号和 API 密钥。"
    }

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                WelcomeArt().frame(width: floor(geo.size.width * 0.397))
                VStack(alignment: .leading, spacing: 0) {
                    Text(heading)
                        .font(.system(size: 30, weight: .bold)).foregroundStyle(Color.ink)
                    Text(hint)
                        .font(.system(size: 14)).foregroundStyle(Color.muted).padding(.top, 10)
                    if restoring, let restoreFile {
                        Text(verbatim: restoreFile.lastPathComponent).lineLimit(1).truncationMode(.middle)
                            .foregroundStyle(session.skin.deep).padding(.top, 10)
                    }
                    FieldBox(label: "主密码", active: focus == 1, error: session.loginError != nil, height: 50) {
                        Image(systemName: "lock").foregroundStyle(Color.muted).padding(.trailing, 5)
                        SecureField(setup ? "至少 12 个字符" : "输入主密码", text: $master)
                            .accessibilityLabel("主密码").focused($focus, equals: 1)
                            .onSubmit { if setup { focus = 2 } else { submit() } }
                    }.padding(.top, setup ? 24 : 38)
                    if setup {
                        FieldBox(label: "确认主密码", active: focus == 2, height: 50) {
                            Image(systemName: "lock").foregroundStyle(Color.muted).padding(.trailing, 5)
                            SecureField("再次输入主密码", text: $confirmation)
                                .accessibilityLabel("确认主密码").focused($focus, equals: 2).onSubmit(submit)
                        }.padding(.top, 18)
                    }
                    if !session.needsSetup && !session.touchIDConfigured && session.touchIDAvailability == nil {
                        Toggle(isOn: $optIn) {
                            Label("解锁后启用 Touch ID", systemImage: "touchid")
                                .font(.system(size: 13, weight: .medium)).foregroundStyle(session.skin.deep)
                        }.toggleStyle(.checkbox).padding(.top, 15)
                            .help("用原主密码解锁并按系统提示验证指纹。之后仍可使用主密码。")
                    }
                    if let error = session.loginError { InlineError(value: error).padding(.top, 12) }
                    Button(action: submit) {
                        HStack(spacing: 7) {
                            if session.unlocking { ProgressView().controlSize(.small).colorScheme(.dark) }
                            Text(session.waitSeconds > 0 ? "\(session.waitSeconds) 秒后可重试" : setup ? "创建密码库" : restoring ? "导入并解锁" : session.touchIDConfigured ? "用主密码解锁" : "解锁")
                            Image(systemName: "arrow.right")
                        }.frame(maxWidth: .infinity)
                    }.buttonStyle(ActionStyle(height: 50)).disabled(session.waitSeconds > 0).padding(.top, 20)
                    if !session.needsSetup && session.touchIDConfigured {
                        Button {
                            master = ""
                            Task {
                                await session.unlockWithTouchID()
                                if session.vault == nil { focus = 1 }
                            }
                        } label: {
                            HStack(spacing: 9) {
                                if session.touchIDBusy { ProgressView().controlSize(.small) }
                                else { Image(systemName: "touchid").font(.system(size: 19, weight: .medium)) }
                                Text(session.touchIDBusy ? "正在验证指纹…" : "使用 Touch ID 解锁")
                            }.foregroundStyle(session.skin.deep).frame(maxWidth: .infinity)
                        }.buttonStyle(ActionStyle(height: 46, quiet: true)).padding(.top, 12)
                            .keyboardShortcut("t", modifiers: .command)
                            .help("使用 Touch ID 解锁（⌘T）")
                    }
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: setup ? "info.circle" : "clock")
                        Text(setup ? "忘记主密码将无法恢复数据，请妥善保管。" : (session.lockMinutes == 0 ? "已关闭闲置自动锁定，请及时手动锁定。" : "连续 \(session.lockMinutes) 分钟未操作，密码库会自动锁定。"))
                            .fixedSize(horizontal: false, vertical: true)
                    }.font(.system(size: 13)).foregroundStyle(Color.muted).padding(.top, 17)
                    if session.needsSetup {
                        Button(restoring ? "新建空密码库" : "从加密备份恢复…", action: chooseBackup)
                            .buttonStyle(.plain).foregroundStyle(session.skin.deep)
                            .padding(.top, 18)
                    }
                }.frame(maxWidth: 430).padding(.horizontal, 38)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(LinearGradient(colors: [Color.canvas.opacity(0.66),Color.canvas.opacity(0.4)], startPoint: .top, endPoint: .bottom))
                    .disabled(session.unlocking || session.touchIDBusy)
            }
        }
        .background { Aurora() }
        .environment(\.glassSkin, session.skin)
        .onAppear { focus = 1 }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            if session.loginError != nil || session.lockOnSwitch { master = ""; confirmation = "" }
        }
    }

    func chooseBackup() {
        master = ""
        confirmation = ""
        session.loginError = nil
        if restoring { restoreFile = nil; focus = 1; return }
        let picker = NSOpenPanel()
        picker.allowedContentTypes = [UTType(filenameExtension: "mixia") ?? .data]
        picker.prompt = "选择备份"
        guard let window = NSApp.mainWindow else { return }
        picker.beginSheetModal(for: window) { result in
            if result == .OK { restoreFile = picker.url }
            focus = 1
        }
    }

    func submit() {
        guard !session.unlocking && !session.touchIDBusy && session.waitSeconds == 0 else { return }
        let enable = optIn && !session.needsSetup && !session.touchIDConfigured
        Task {
            await session.unlock(master: master, confirm: confirmation, restoring: restoreFile)
            if session.vault != nil {
                master = ""
                confirmation = ""
                focus = 1
                if enable && session.editor == nil {
                    session.editor = .security
                    await session.enableTouchID()
                } else if enable {
                    session.notify("核对完成后可在安全设置中开启 Touch ID")
                }
            }
        }
    }
}
