import SwiftUI

struct GearMenu: View {
    @ObservedObject var session: Session
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            group("数据")
            row("arrow.down.to.line", "备份密码库…") { session.backup() }
            row("arrow.counterclockwise.circle", "备份管理与恢复…") { session.editor = .backups }
            divider
            group("安全")
            row("gearshape", "安全设置…", session.lockMinutes > 0 ? "\(session.lockMinutes) 分钟自动锁定" : "手动锁定") { session.editor = .security }
            row("info.circle", "关于密匣") {
                NSApp.orderFrontStandardAboutPanel(nil)
            }
            divider
            group("外观")
            row("paintpalette", "外观 · 皮肤…", session.skin.title) { session.editor = .skins }
        }.padding(8).frame(width: 252)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            .background(Color.pane.opacity(0.92), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.rim.opacity(0.9)).allowsHitTesting(false))
            .shadow(color: .black.opacity(0.17), radius: 24, y: 13)
            .onExitCommand { session.menuOpen = false }
    }

    private var divider: some View { Divider().padding(.horizontal, 7).padding(.vertical, 6) }
    private func group(_ name: String) -> some View {
        Text(name).font(.system(size: 11, weight: .semibold)).tracking(1)
            .foregroundStyle(Color.muted).padding(.leading, 10).frame(height: 22)
    }
    private func row(_ icon: String, _ name: String, _ detail: String = "", _ action: @escaping () -> Void) -> some View {
        Button {
            session.menuOpen = false
            action()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).frame(width: 17)
                Text(name).fontWeight(.medium)
                Spacer(minLength: 1)
                Text(detail).font(.system(size: 11)).foregroundStyle(Color.muted)
            }.font(.system(size: 13.5)).padding(.horizontal, 10).frame(height: 38).contentShape(Rectangle())
        }.buttonStyle(MenuRowStyle())
    }
}

private struct MenuRowStyle: ButtonStyle {
    @Environment(\.glassSkin) private var skin
    @State private var hovered = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(hovered ? skin.deep : .ink)
            .background(skin.start.opacity(configuration.isPressed ? 0.26 : hovered ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 10))
            .onHover { hovered = $0 }
    }
}

struct SettingsHeader: View {
    let title: String
    var hint = ""
    let close: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            Text(title).font(.system(size: 18, weight: .bold)).foregroundStyle(Color.ink)
            if !hint.isEmpty { Text(hint).font(.system(size: 12)).foregroundStyle(Color.muted) }
            Spacer()
            Button(action: close) {
                Image(systemName:"xmark").font(.system(size:13,weight:.medium)).foregroundStyle(Color.secondaryInk)
                    .frame(width:30,height:30).background(Color.muted.opacity(0.10),in:Circle())
            }.buttonStyle(.plain).keyboardShortcut(.cancelAction).accessibilityLabel("关闭").help("关闭")
        }
    }
}

struct SkinPicker: View {
    @ObservedObject var session: Session
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            SettingsHeader(title:"外观", hint:"皮肤只换色彩与左侧面板质感，不改布局与操作") { session.editor = nil }
            HStack(spacing: 10) {
                ForEach(Skin.allCases, id:\.self) { choice in
                    Button { session.skin = choice } label: {
                        tile(choice)
                    }.buttonStyle(.plain).accessibilityLabel(choice.title)
                        .accessibilityAddTraits(choice == session.skin ? .isSelected : [])
                }
            }
            Text(session.skin.title + " · " + session.skin.detail)
                .foregroundStyle(Color.secondaryInk).font(.system(size: 12.5,weight:.medium))
                .frame(maxWidth: .infinity,alignment:.leading).padding(13)
                .background(Color.muted.opacity(0.08),in:RoundedRectangle(cornerRadius:12))
            HStack {
                Label("皮肤只保存在本机，切换时不会更改密码库", systemImage:"info.circle")
                    .font(.system(size:12)).foregroundStyle(Color.secondaryInk)
                Spacer()
                Button("完成") { session.editor = nil }.buttonStyle(ActionStyle()).keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width:596)
    }

    private func tile(_ choice: Skin) -> some View {
        let selected = choice == session.skin
        return VStack(alignment:.leading,spacing:8) {
            LockPanel(skin:choice, mini:true).frame(height:96).clipShape(RoundedRectangle(cornerRadius:11))
                .overlay(alignment:.topLeading) {
                    if selected {
                        Image(systemName:"checkmark").font(.system(size:10,weight:.bold)).foregroundStyle(choice.foreground)
                            .frame(width:20,height:20).background(choice.gradient,in:Circle())
                            .overlay(Circle().stroke(.white,lineWidth:1.5)).offset(x:-2,y:-3)
                    }
                }
            VStack(alignment:.leading,spacing:3) {
                Text(choice.title).font(.system(size:13,weight:.bold)).foregroundStyle(Color.ink)
                Text(choice.rawValue.uppercased()).tracking(0.6).font(.system(size:10,weight:.semibold)).foregroundStyle(Color.muted)
            }.padding(.leading,3)
        }.padding(9).padding(.bottom,3)
            .background(Color.pane.opacity(selected ? 0.88 : 0.53),in: RoundedRectangle(cornerRadius:16))
            .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(selected ? choice.start : Color.rim.opacity(0.8),lineWidth:1.5))
            .background(RoundedRectangle(cornerRadius:16).stroke(choice.start.opacity(selected ? 0.15 : 0),lineWidth:6))
            .contentShape(Rectangle())
    }
}

struct SecuritySettings: View {
    @ObservedObject var session: Session
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SettingsHeader(title:"安全设置", hint:"启动时始终锁定") { session.editor = nil }
            Divider()
            segments("闲置自动锁定", "锁屏和睡眠时始终锁定", [1,5,15,0], "分钟", $session.lockMinutes)
            segments("明文显示时长", "到时自动隐藏密码和密钥", [5,15,30], "秒", $session.revealSeconds)
            segments("清除剪贴板", "仅清除密匣上次复制的内容", [5,10,30], "秒", $session.clipboardSeconds)
            Divider()
            HStack(spacing: 12) {
                policyLabel("lock.shield", "切换应用时锁定", session.lockOnSwitch
                    ? "切出后立即锁定，仍可在复制后的 \(session.clipboardSeconds) 秒内粘贴。"
                    : "切出时隐藏明文，密码库保持解锁直至自动或手动锁定。")
                Toggle("切换应用时锁定", isOn: $session.lockOnSwitch)
                    .toggleStyle(.switch).labelsHidden().tint(session.skin.start)
            }
            Divider()
            HStack(spacing: 12) {
                policyLabel("touchid", "使用 Touch ID 解锁", touchHint)
                if session.touchIDBusy {
                    ProgressView().controlSize(.small).accessibilityLabel("正在验证指纹")
                } else {
                    Toggle("使用 Touch ID 解锁", isOn: Binding(get: { session.touchIDConfigured }, set: { on in
                        if on { Task { await session.enableTouchID() } }
                        else { session.disableTouchID() }
                    })).toggleStyle(.switch).labelsHidden().tint(session.skin.start)
                        .disabled(!session.touchIDConfigured && session.touchIDAvailability != nil)
                        .accessibilityLabel("使用 Touch ID 解锁")
                }
            }
            if let notice = session.touchIDNotice {
                InlineError(value: notice)
            }
            HStack(spacing: 17) {
                Button { session.editor = .backups } label: { Label("备份与恢复…",systemImage:"arrow.down.to.line") }
                Button("修改主密码…") { session.editor = .master }
                Spacer()
                Button("完成") { session.editor = nil }.buttonStyle(ActionStyle()).keyboardShortcut(.defaultAction)
            }.buttonStyle(.plain).foregroundStyle(session.skin.deep).font(.system(size:12.5,weight:.semibold)).padding(.top,7)
        }.padding(24).frame(width:556).foregroundStyle(Color.ink)
            .disabled(session.touchIDBusy)
            .onAppear { session.refreshTouchID() }
    }

    private func segments(_ title:String, _ hint:String, _ options:[Int], _ unit:String, _ selection:Binding<Int>) -> some View {
        HStack(spacing:14) {
            VStack(alignment:.leading,spacing:4) {
                Text(title).font(.system(size:13.5,weight:.semibold))
                Text(hint).foregroundStyle(Color.secondaryInk).font(.system(size:12))
            }.frame(width:177,alignment:.leading)
            HStack(spacing:0) {
                ForEach(options, id:\.self) { value in
                    let selected = value == selection.wrappedValue
                    let caption: String = value == 0 ? "从不" : String(value) + " " + unit
                    Button { selection.wrappedValue = value } label: {
                        Text(verbatim: caption)
                            .font(.system(size:12.5,weight:selected ? .semibold : .medium))
                            .foregroundStyle(selected ? Color.ink : .secondaryInk)
                            .frame(maxWidth:.infinity,minHeight:29)
                            .background(RoundedRectangle(cornerRadius:10).fill(Color.pane.opacity(selected ? 0.96 : 0))
                                .shadow(color:.black.opacity(selected ? 0.08 : 0),radius:3,y:1))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(title + "，" + caption).accessibilityAddTraits(selected ? .isSelected : [])
                }
            }.padding(3).background(Color.muted.opacity(0.12),in:RoundedRectangle(cornerRadius:12)).padding(.top,5)
        }
    }

    private var touchHint: String {
        if session.touchIDBusy { return "请在系统提示中确认指纹。" }
        if let error = session.touchIDAvailability { return error.localizedDescription }
        if session.touchIDConfigured { return "已启用。更改主密码或增删指纹后需要重新设置。" }
        return "仅限此 Mac。启用时需要验证指纹，主密码仍可用。"
    }

    private func policyLabel(_ icon: String, _ title: String, _ hint: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(session.skin.deep).frame(width: 34,height: 34)
                .background(session.skin.start.opacity(0.13), in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13.5, weight: .semibold))
                Text(hint).font(.system(size: 12)).foregroundStyle(Color.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }.padding(.vertical, 3)
    }
}

struct BackupActions: View {
    @ObservedObject var session: Session
    var body: some View {
        VStack(alignment:.leading,spacing:15) {
            SettingsHeader(title:"备份与恢复") { session.editor = nil }
            Button { session.editor = .history } label: {
                Label("管理本机备份与重复项", systemImage:"externaldrive.badge.checkmark")
            }.buttonStyle(ActionStyle())
            Divider()
            Text("加密备份包含所有已保存的记录。恢复时需要备份当时使用的主密码。")
                .font(.system(size:13)).foregroundStyle(Color.secondaryInk).fixedSize(horizontal:false,vertical:true)
            Button {
                session.editor = nil
                session.backup()
            } label: { Label("保存加密备份…",systemImage:"arrow.down.to.line") }.buttonStyle(ActionStyle(quiet:true))
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([session.file])
            } label: { Label("在访达中显示加密文件",systemImage:"folder") }.buttonStyle(.plain)
            if session.trial.hasBackup {
                Divider()
                Text("核对试用库与当前密码库，可选择补回缺少的记录。原有账号和密钥不会被覆盖。")
                    .foregroundStyle(Color.secondaryInk).font(.system(size:13)).fixedSize(horizontal:false,vertical:true)
                Button {
                    session.editor = nil
                    session.reviewTrial()
                } label: { Label("核对试用库记录…",systemImage:"arrow.counterclockwise.circle") }.buttonStyle(ActionStyle(quiet:true))
            }
            Divider()
            Text("从加密备份完整恢复的入口位于新建密码库界面，只能用于没有正式库的设备。")
                .font(.system(size:12)).foregroundStyle(Color.muted).fixedSize(horizontal:false,vertical:true)
        }.padding(24).frame(width:435).foregroundStyle(Color.ink)
    }
}
