import SwiftUI

struct TrialReviewView: View {
    @ObservedObject var session: Session
    let review: TrialReview
    @State private var selected: Set<UUID>
    @State private var error: String?

    init(session: Session, review: TrialReview) {
        self.session = session
        self.review = review
        self._selected = State(initialValue: review.missing)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 12) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 21, weight: .medium)).foregroundStyle(session.skin.deep)
                    .frame(width: 42, height: 42).background(session.skin.start.opacity(0.15), in: RoundedRectangle(cornerRadius: 11))
                VStack(alignment: .leading, spacing: 5) {
                    Text("核对试用库记录").font(.system(size: 20, weight: .bold))
                    Text("正式库 \(review.existing) 条，试用库 \(review.sourceCount) 条。相同记录已跳过。")
                        .font(.system(size: 13)).foregroundStyle(Color.muted)
                }
            }
            HStack {
                Text("待核对 \(review.rows.count) 条").fontWeight(.medium)
                Spacer()
                Button("只选缺少的记录") { selected = review.missing }
                    .buttonStyle(.plain).foregroundStyle(session.skin.deep)
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(review.rows) { row in
                        HStack(spacing: 12) {
                            Toggle(isOn: Binding(get: { selected.contains(row.id) }, set: { value in
                                if value { selected.insert(row.id) } else { selected.remove(row.id) }
                            })) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(verbatim: row.name).font(.system(size: 14, weight: .medium))
                                    if !row.identifier.isEmpty {
                                        Text(verbatim: row.identifier).font(.system(size: 12)).foregroundStyle(Color.muted)
                                    }
                                }
                                .lineLimit(1).truncationMode(.middle).padding(.leading, 4)
                            }.toggleStyle(.checkbox)
                            Spacer()
                            Text(row.conflict ? "有差异 · 另存副本" : "正式库缺少")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(row.conflict ? Color.muted : session.skin.deep)
                        }
                        .padding(.horizontal, 13).frame(height: 53)
                        .overlay(alignment: .bottom) { Rectangle().fill(Color.hairline).frame(height: 1) }
                    }
                }
            }
            .frame(height: min(265, CGFloat(review.rows.count) * 53))
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 9))
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.hairline))
            Text("补回前会自动备份正式库。只添加勾选的记录，不覆盖已有账号或密钥。")
                .font(.system(size: 13)).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
            InlineError(value: error)
            HStack(spacing: 10) {
                Spacer()
                Button("稍后处理") { session.editor = nil }
                    .buttonStyle(ActionStyle(quiet: true)).keyboardShortcut(.cancelAction)
                Button("补回 \(selected.count) 条") {
                    do { try session.recoverTrial(review, selected: selected) }
                    catch { self.error = Session.describe(error) }
                }.buttonStyle(ActionStyle()).disabled(selected.isEmpty)
            }
        }
        .padding(26).frame(width: 530)
        .foregroundStyle(Color.ink).background(Color.panel)
    }
}
