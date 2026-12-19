import SwiftUI

/// Danh sách các từ đã lưu; chạm vào một từ để mở lại câu trả lời đã tra.
struct DictionaryView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var dictionary: DictionaryStore

    @State private var query = ""
    @State private var expandedID: DictionaryEntry.ID?

    /// Từ được mở sẵn khi vào màn hình (chọn từ danh sách rút gọn ở màn hình chính).
    init(focusedEntryID: DictionaryEntry.ID? = nil) {
        _expandedID = State(initialValue: focusedEntryID)
    }

    private var visibleEntries: [DictionaryEntry] {
        dictionary.entries(matching: query)
    }

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView {
                VStack(spacing: 14) {
                    titleBar

                    if let errorMessage = dictionary.errorMessage {
                        Text(errorMessage)
                            .font(.system(.footnote, design: .rounded, weight: .medium))
                            .foregroundStyle(Palette.danger)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(Palette.coral.opacity(0.7))
                            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                    }

                    if dictionary.entries.isEmpty {
                        emptyState(
                            icon: "book.closed.fill",
                            message: "Chưa có từ nào. Tra một từ rồi bấm “Thêm vào từ điển”."
                        )
                    } else {
                        searchField

                        if visibleEntries.isEmpty {
                            emptyState(icon: "magnifyingglass", message: "Không tìm thấy từ phù hợp.")
                        }

                        ForEach(visibleEntries) { entry in
                            entryRow(entry)
                                .id(entry.id)
                        }
                    }
                }
                .padding(24)
            }
            .onAppear {
                if let expandedID {
                    scroller.scrollTo(expandedID, anchor: .top)
                }
            }
        }
        .background(Palette.background.ignoresSafeArea())
    }

    private var titleBar: some View {
        HStack(spacing: 10) {
            Text("Từ điển")
                .font(.system(.title2, design: .rounded, weight: .bold))
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)

            if !dictionary.entries.isEmpty {
                Text("\(dictionary.entries.count)")
                    .font(.system(.footnote, design: .rounded, weight: .bold))
                    .foregroundStyle(Palette.mintStrong)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 26)
                    .background(Palette.mint)
                    .clipShape(Capsule())
                    .accessibilityLabel("\(dictionary.entries.count) từ đã lưu")
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 44, height: 44)
                    .background(Palette.surface)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Đóng từ điển")
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Palette.secondaryInk)

            TextField("Tìm từ hoặc nghĩa", text: $query)
                .plainTextInput()
                .font(.system(.body, design: .rounded, weight: .medium))
                .foregroundStyle(Palette.ink)

            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Palette.secondaryInk)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Xóa chuỗi tìm")
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(Palette.line, lineWidth: 1)
        }
    }

    private func entryRow(_ entry: DictionaryEntry) -> some View {
        let isExpanded = expandedID == entry.id

        return VStack(alignment: .leading, spacing: 12) {
            Button {
                expandedID = isExpanded ? nil : entry.id
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.word)
                            .font(.system(.title3, design: .rounded, weight: .bold))
                            .foregroundStyle(Palette.ink)

                        if !isExpanded {
                            Text(entry.summary)
                                .font(.system(.subheadline, design: .rounded))
                                .foregroundStyle(Palette.secondaryInk)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 8)

                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Palette.secondaryInk)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(isExpanded ? "Thu gọn" : "Xem lại câu trả lời")

            if isExpanded {
                Text(entry.answer)
                    .font(.system(.body, design: .rounded))
                    .foregroundStyle(Palette.ink)
                    .lineSpacing(6)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Palette.background)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                HStack(spacing: 10) {
                    Text(entry.savedAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.system(.caption, design: .rounded, weight: .medium))
                        .foregroundStyle(Palette.secondaryInk)

                    Spacer()

                    rowAction(icon: "doc.on.doc", label: "Sao chép", tint: Palette.ink) {
                        Platform.copyToPasteboard(entry.answer)
                    }

                    rowAction(icon: "trash", label: "Xóa", tint: Palette.danger) {
                        expandedID = nil
                        dictionary.remove(id: entry.id)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .softCard(cornerRadius: 20)
    }

    private func rowAction(
        icon: String,
        label: String,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(label, systemImage: icon)
                .font(.system(.footnote, design: .rounded, weight: .semibold))
                .foregroundStyle(tint)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(Palette.background)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func emptyState(icon: String, message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 32, weight: .medium))
                .foregroundStyle(Palette.lavenderStrong)
            Text(message)
                .font(.system(.body, design: .rounded, weight: .semibold))
                .foregroundStyle(Palette.secondaryInk)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }
}

#Preview {
    DictionaryView()
        .environmentObject(DictionaryStore())
}
