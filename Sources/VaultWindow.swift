import SwiftUI

struct VaultWindow: View {
    @ObservedObject var session: Session

    var body: some View {
        let modal = session.editor != nil
        AccountList(session: session)
            .disabled(modal).accessibilityHidden(modal)
            .compositingGroup()
            .blur(radius: modal ? 7 : 0, opaque: true)
            .overlay {
                if let editor = session.editor {
                    Color(rgb:0x083430).opacity(0.22).contentShape(Rectangle())
                    sheet(editor)
                        .id(editor.id)
                        .background(Color.panel.opacity(0.95))
                        .clipShape(RoundedRectangle(cornerRadius:24, style:.continuous))
                        .overlay(RoundedRectangle(cornerRadius:24).strokeBorder(Color.rim.opacity(0.93),lineWidth:1.4).allowsHitTesting(false))
                        .shadow(color:Color.black.opacity(0.24),radius:31,y:18)
                        .accessibilityAddTraits(.isModal)
                }
            }
            .tint(session.skin.deep)
            .environment(\.glassSkin, session.skin)
    }

    @ViewBuilder private func sheet(_ editor: Editor) -> some View {
        switch editor {
        case .account(let item,let new):
            AccountEditor(session:session,item:item,new:new)
        case .master: MasterEditor(session:session)
        case .recovery(let review): TrialReviewView(session:session,review:review)
        case .security: SecuritySettings(session:session)
        case .skins: SkinPicker(session:session)
        case .backups: BackupActions(session:session)
        case .history: BackupHistory(session:session)
        }
    }
}
