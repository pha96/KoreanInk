import SwiftUI
import PencilKit

struct WorkspaceView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var dictionary: DictionaryStore
    @StateObject private var viewModel = WorkspaceViewModel()
    @StateObject private var canvasController = PencilCanvasController()
    @State private var activeSheet: ActiveSheet?

    private enum ActiveSheet: Identifiable {
        case settings
        case dictionary(focus: DictionaryEntry.ID?)

        var id: String {
            switch self {
            case .settings: return "settings"
            case .dictionary: return "dictionary"
            }
        }
    }

    private var queryConfiguration: QueryConfiguration {
        QueryConfiguration(
            apiKey: settings.apiKey,
            model: settings.model,
            safetyIdentifier: settings.safetyIdentifier,
            autoSubmit: settings.autoSubmit
        )
    }

    var body: some View {
        GeometryReader { proxy in
            let isWide = proxy.size.width >= 900 && proxy.size.width / max(proxy.size.height, 1) > 1.15
            // Cửa sổ hẹp: thu lề và khoảng cách để dành chỗ cho ô viết.
            let isTight = proxy.size.width < 620
            let gap: CGFloat = isTight ? 14 : 20
            let topPadding: CGFloat = isTight ? 10 : 16
            let bottomPadding = max(gap, proxy.safeAreaInsets.bottom + 12)
            let headerHeight: CGFloat = 48

            ScrollView {
                VStack(spacing: gap) {
                    header
                        .frame(height: headerHeight)

                    if isWide {
                        // Cột trái quyết định chiều cao; thẻ trả lời và từ điển lấp phần còn lại
                        // của cửa sổ và tự cuộn bên trong, nên cả trang không phải cuộn.
                        HStack(alignment: .top, spacing: gap) {
                            VStack(spacing: gap) {
                                // Giữ thẻ viết ở chiều cao tự nhiên, nếu không lưới ô vuông bị bóp nhỏ.
                                handwritingCard(isTight: false)
                                    .fixedSize(horizontal: false, vertical: true)
                                Color.clear
                                    .frame(minHeight: 150)
                                    .overlay { dictionaryPanel }
                            }
                            .frame(maxWidth: .infinity)

                            Color.clear
                                .overlay { answerCard(scrollsInternally: true, isTight: false) }
                        }
                        .frame(minHeight: max(420, proxy.size.height - topPadding - bottomPadding - headerHeight - gap))
                    } else {
                        handwritingCard(isTight: isTight)
                        answerCard(scrollsInternally: false, isTight: isTight)
                    }
                }
                .padding(.horizontal, max(gap, proxy.safeAreaInsets.leading + gap))
                .padding(.top, topPadding)
                .padding(.bottom, bottomPadding)
                .frame(minWidth: proxy.size.width, minHeight: proxy.size.height, alignment: .top)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Palette.background.ignoresSafeArea())
        }
        .sheet(item: $activeSheet) { sheet in
            Group {
                switch sheet {
                case .settings:
                    SettingsView()
                        .environmentObject(settings)
                case .dictionary(let focus):
                    DictionaryView(focusedEntryID: focus)
                        .environmentObject(dictionary)
                }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            #if os(macOS)
            .frame(width: 540, height: 640)
            #endif
        }
        .onChange(of: queryConfiguration) { _, _ in
            viewModel.configurationChanged()
        }
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                brandIcon(size: 48)

                Text("한글 잉크")
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .fixedSize()

                Spacer(minLength: 12)

                Label(settings.autoSubmit ? "Tự động" : "Thủ công", systemImage: settings.autoSubmit ? "bolt.fill" : "hand.tap.fill")
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(Palette.mintStrong)
                    .padding(.horizontal, 13)
                    .frame(minHeight: 44)
                    .background(Palette.mint)
                    .clipShape(Capsule())

                dictionaryButton(labeled: true)
                settingsButton
            }

            HStack(spacing: 8) {
                brandIcon(size: 44)

                Text("한글 잉크")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Spacer(minLength: 6)

                Image(systemName: settings.autoSubmit ? "bolt.fill" : "hand.tap.fill")
                    .foregroundStyle(Palette.mintStrong)
                    .frame(width: 44, height: 44)
                    .background(Palette.mint)
                    .clipShape(Circle())
                    .accessibilityLabel(settings.autoSubmit ? "Chế độ tự động" : "Chế độ thủ công")

                dictionaryButton(labeled: false)
                settingsButton
            }
        }
    }

    private func brandIcon(size: CGFloat) -> some View {
        Image(systemName: "pencil.and.outline")
            .font(.system(size: 21, weight: .bold))
            .foregroundStyle(Palette.ink)
            .frame(width: size, height: size)
            .background(Palette.mint)
            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            .accessibilityHidden(true)
    }

    private func dictionaryButton(labeled: Bool) -> some View {
        Button {
            activeSheet = .dictionary(focus: nil)
        } label: {
            Group {
                if labeled {
                    HStack(spacing: 7) {
                        Label("Từ điển", systemImage: "book.closed.fill")
                        if !dictionary.entries.isEmpty {
                            Text("\(dictionary.entries.count)")
                                .font(.system(.footnote, design: .rounded, weight: .bold))
                                .monospacedDigit()
                        }
                    }
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(Palette.lavender)
                    .clipShape(Capsule())
                } else {
                    Image(systemName: "book.closed.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .background(Palette.lavender)
                        .clipShape(Circle())
                }
            }
            .foregroundStyle(Palette.ink)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Mở từ điển, \(dictionary.entries.count) từ đã lưu")
    }

    private var settingsButton: some View {
        Button {
            activeSheet = .settings
        } label: {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .frame(width: 44, height: 44)
                .background(Palette.surface)
                .clipShape(Circle())
                .overlay {
                    Circle().stroke(Palette.line, lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Mở cài đặt")
    }

    private func handwritingCard(isTight: Bool) -> some View {
        VStack(spacing: isTight ? 12 : 16) {
            HStack {
                Label("Viết chữ Hàn", systemImage: "pencil.tip.crop.circle")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)

                Spacer()

                if viewModel.isRecognizing {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                            Text("Đang nhận dạng")
                        }
                        .font(.system(.caption, design: .rounded, weight: .semibold))
                        .foregroundStyle(Palette.secondaryInk)

                        ProgressView()
                            .controlSize(.small)
                            .accessibilityLabel("Đang nhận dạng")
                    }
                }
            }

            cellGrid
                .frame(maxWidth: .infinity)

            // Đủ chỗ thì hiện nhãn chữ; hẹp hơn thì chỉ còn biểu tượng, không phải cuộn ngang.
            ViewThatFits(in: .horizontal) {
                toolbar(labeled: true)
                toolbar(labeled: false)
            }

            HStack(spacing: 12) {
                TextField(
                    "Kết quả nhận dạng",
                    text: Binding(
                        get: { viewModel.recognizedText },
                        set: { newValue in
                            // A vertical TextField inserts a newline on Return instead of
                            // calling onSubmit, so treat a typed newline as "send".
                            if newValue.contains(where: \.isNewline) {
                                let singleLine = newValue
                                    .split(whereSeparator: \.isNewline)
                                    .joined(separator: " ")
                                viewModel.userEditedRecognizedText(singleLine)
                                viewModel.submitCurrentText(configuration: queryConfiguration)
                            } else {
                                viewModel.userEditedRecognizedText(newValue)
                            }
                        }
                    ),
                    axis: .vertical
                )
                    .font(.system(.title3, design: .rounded, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1 ... 3)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 52)
                    .background(Palette.background)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .plainTextInput()
                    .submitLabel(.send)
                    .onSubmit {
                        viewModel.submitCurrentText(configuration: queryConfiguration)
                    }

                Button {
                    viewModel.submitCurrentText(configuration: queryConfiguration)
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 52, height: 52)
                        .background(Palette.lavenderStrong)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(PromptBuilder.lookupPrompt(for: viewModel.recognizedText) == nil)
                .opacity(PromptBuilder.lookupPrompt(for: viewModel.recognizedText) == nil ? 0.45 : 1)
                .accessibilityLabel("Hỏi GPT")
            }
        }
        .padding(isTight ? 14 : 20)
        .softCard()
        .frame(maxWidth: .infinity)
    }

    private func toolbar(labeled: Bool) -> some View {
        let size: CGFloat = labeled ? 44 : 40

        return HStack(spacing: labeled ? 10 : 6) {
            canvasToolButton(.pen, icon: "pencil.tip", label: "Bút", labeled: labeled, size: size)
            canvasToolButton(.eraser, icon: "eraser.fill", label: "Tẩy", labeled: labeled, size: size)

            Divider()
                .frame(height: 24)

            compactButton(icon: "arrow.uturn.backward", label: "Hoàn tác", size: size) {
                if canvasController.undo() {
                    cellsChanged()
                }
            }

            compactButton(icon: "trash", label: "Xóa", size: size) {
                canvasController.clear()
                viewModel.clear()
            }

            Divider()
                .frame(height: 24)

            compactButton(icon: "plus", label: "Thêm ô", size: size) {
                canvasController.addCell()
            }

            compactButton(icon: "minus", label: "Bớt ô cuối", size: size) {
                if canvasController.removeLastCell() {
                    cellsChanged()
                }
            }
            .disabled(!canvasController.canRemoveCell)
            .opacity(canvasController.canRemoveCell ? 1 : 0.45)

            Spacer(minLength: 0)

            Button {
                viewModel.recognizeNow(
                    canvasController.cellDrawings,
                    configuration: queryConfiguration
                )
            } label: {
                Group {
                    if labeled {
                        Label("Nhận dạng", systemImage: "viewfinder")
                            .padding(.horizontal, 15)
                    } else {
                        Image(systemName: "viewfinder")
                            .frame(width: size + 8)
                    }
                }
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(Palette.ink)
                .frame(height: size)
                .background(Palette.butter)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Nhận dạng")
        }
    }

    /// Lưới ô vuông, bốn ô mỗi hàng, mỗi ô viết một âm tiết.
    private var cellGrid: some View {
        let columns = 4
        let cellIDs = canvasController.cellIDs
        let rows = stride(from: 0, to: cellIDs.count, by: columns).map { start in
            Array(cellIDs[start ..< min(start + columns, cellIDs.count)])
        }

        return Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            ForEach(Array(rows.enumerated()), id: \.element.first) { rowIndex, row in
                GridRow {
                    ForEach(Array(row.enumerated()), id: \.element) { columnIndex, cellID in
                        writingCell(cellID, number: rowIndex * columns + columnIndex + 1)
                    }
                    ForEach(0 ..< columns - row.count, id: \.self) { _ in
                        Color.clear
                            .aspectRatio(1, contentMode: .fit)
                    }
                }
            }
        }
        .frame(maxWidth: 760)
    }

    private func writingCell(_ cellID: UUID, number: Int) -> some View {
        PencilCanvasView(controller: canvasController, cellID: cellID) {
            cellsChanged()
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            // Đường gióng giữa ô như giấy tập viết; chỉ để nhìn, không nằm trong ảnh nhận dạng.
            GeometryReader { proxy in
                Path { path in
                    path.move(to: CGPoint(x: proxy.size.width / 2, y: 0))
                    path.addLine(to: CGPoint(x: proxy.size.width / 2, y: proxy.size.height))
                    path.move(to: CGPoint(x: 0, y: proxy.size.height / 2))
                    path.addLine(to: CGPoint(x: proxy.size.width, y: proxy.size.height / 2))
                }
                .stroke(Palette.line, style: StrokeStyle(lineWidth: 1, dash: [5, 6]))
            }
            .allowsHitTesting(false)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Palette.line, lineWidth: 1.5)
                .allowsHitTesting(false)
        }
        .accessibilityLabel("Ô viết âm tiết thứ \(number)")
        .accessibilityHint("Viết một âm tiết bằng Apple Pencil. Ô để trống sẽ được bỏ qua.")
        .accessibilityAddTraits(.allowsDirectInteraction)
    }

    private func cellsChanged() {
        viewModel.drawingChanged(canvasController.cellDrawings, configuration: queryConfiguration)
    }

    /// `scrollsInternally`: ở bố cục hai cột thẻ cao bằng cửa sổ và câu trả lời cuộn bên trong;
    /// ở bố cục một cột thẻ dài theo câu trả lời và cả trang cuộn.
    private func answerCard(scrollsInternally: Bool, isTight: Bool) -> some View {
        VStack(spacing: isTight ? 12 : 16) {
            HStack {
                Label("GPT", systemImage: "sparkles")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)

                Spacer()

                Text(settings.model)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .padding(.horizontal, 11)
                    .frame(height: 32)
                    .background(Palette.lavender.opacity(0.55))
                    .clipShape(Capsule())
            }

            if !viewModel.submittedPrompt.isEmpty {
                Text(viewModel.submittedPrompt)
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Palette.lavender.opacity(0.5))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }

            if let errorMessage = viewModel.errorMessage {
                errorCallout(errorMessage, offersSettings: settings.apiKey.isEmpty) {
                    viewModel.dismissError()
                }
            }

            if let errorMessage = dictionary.errorMessage {
                errorCallout(errorMessage, offersSettings: false) {
                    dictionary.dismissError()
                }
            }

            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Palette.background)

                if viewModel.isQuerying {
                    VStack(spacing: 14) {
                        ProgressView()
                            .controlSize(.large)
                            .tint(Palette.lavenderStrong)
                        Text("Đang hỏi GPT")
                            .font(.system(.subheadline, design: .rounded, weight: .semibold))
                            .foregroundStyle(Palette.secondaryInk)
                    }
                    .padding(24)
                } else if viewModel.answer.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "character.bubble.fill")
                            .font(.system(size: 36, weight: .medium))
                            .foregroundStyle(Palette.lavenderStrong)
                        Text(Platform.startHint)
                            .font(.system(.body, design: .rounded, weight: .semibold))
                            .foregroundStyle(Palette.secondaryInk)
                            .multilineTextAlignment(.center)
                    }
                    .padding(24)
                } else if scrollsInternally {
                    ScrollView {
                        answerText
                    }
                } else {
                    answerText
                        .frame(maxHeight: .infinity, alignment: .top)
                }
            }
            .frame(minHeight: 140, maxHeight: .infinity)
            .overlay(alignment: .topTrailing) {
                if !viewModel.answer.isEmpty && !viewModel.isQuerying {
                    HStack(spacing: 8) {
                        dictionaryToggle

                        Button {
                            Platform.copyToPasteboard(viewModel.answer)
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Palette.ink)
                                .frame(width: 44, height: 44)
                                .background(Palette.surface)
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Sao chép câu trả lời")
                    }
                    .padding(12)
                }
            }
        }
        .padding(isTight ? 14 : 20)
        .softCard()
        .frame(maxWidth: .infinity)
    }

    private var answerText: some View {
        Text(viewModel.answer)
            .font(.system(.body, design: .rounded))
            .foregroundStyle(Palette.ink)
            .lineSpacing(6)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            // Chừa chỗ cho hàng nút "Thêm vào từ điển" và sao chép nổi phía trên.
            .padding(.top, 48)
    }

    /// Lưu câu trả lời đang hiển thị vào từ điển; bấm lần nữa để bỏ lưu.
    private var dictionaryToggle: some View {
        let word = viewModel.submittedText
        let isSaved = dictionary.contains(word)

        return Button {
            if isSaved {
                dictionary.remove(word: word)
            } else {
                dictionary.save(word: word, answer: viewModel.answer)
            }
        } label: {
            Label(isSaved ? "Đã lưu" : "Thêm vào từ điển", systemImage: isSaved ? "bookmark.fill" : "bookmark")
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .foregroundStyle(isSaved ? Palette.mintStrong : Palette.ink)
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(isSaved ? Palette.mint : Palette.surface)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isSaved ? "Đã lưu vào từ điển" : "Thêm vào từ điển")
        .accessibilityHint(isSaved ? "Bấm để bỏ khỏi từ điển" : "")
    }

    /// Danh sách rút gọn các từ đã lưu ở bố cục hai cột; chạm vào một từ để xem lại.
    private var dictionaryPanel: some View {
        VStack(spacing: 12) {
            HStack {
                Label("Từ điển", systemImage: "book.closed.fill")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)

                Spacer()

                if !dictionary.entries.isEmpty {
                    Button("Xem tất cả") {
                        activeSheet = .dictionary(focus: nil)
                    }
                    .font(.system(.footnote, design: .rounded, weight: .bold))
                    .foregroundStyle(Palette.lavenderStrong)
                    .buttonStyle(.plain)
                }
            }

            if dictionary.entries.isEmpty {
                Text("Từ bạn thêm vào từ điển sẽ hiện ở đây")
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(Palette.secondaryInk)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(dictionary.entries) { entry in
                            Button {
                                activeSheet = .dictionary(focus: entry.id)
                            } label: {
                                HStack(spacing: 10) {
                                    Text(entry.word)
                                        .font(.system(.body, design: .rounded, weight: .bold))
                                        .foregroundStyle(Palette.ink)
                                        .lineLimit(1)
                                        .layoutPriority(1)

                                    Text(entry.summary)
                                        .font(.system(.subheadline, design: .rounded))
                                        .foregroundStyle(Palette.secondaryInk)
                                        .lineLimit(1)

                                    Spacer(minLength: 4)

                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(Palette.secondaryInk)
                                }
                                .padding(.horizontal, 14)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .background(Palette.background)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Xem lại câu trả lời đã lưu")
                        }
                    }
                }
            }
        }
        .padding(20)
        .softCard()
    }

    private func canvasToolButton(
        _ tool: CanvasTool,
        icon: String,
        label: String,
        labeled: Bool,
        size: CGFloat
    ) -> some View {
        let isSelected = canvasController.selectedTool == tool
        return Button {
            canvasController.select(tool)
        } label: {
            Group {
                if labeled {
                    HStack(spacing: 6) {
                        Label(label, systemImage: icon)
                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.caption.bold())
                        }
                    }
                    .padding(.horizontal, 13)
                    .frame(minHeight: size)
                } else {
                    Image(systemName: icon)
                        .frame(width: size, height: size)
                }
            }
            .font(.system(.subheadline, design: .rounded, weight: .semibold))
            .foregroundStyle(Palette.ink)
            .background(isSelected ? Palette.mint : Palette.background)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func compactButton(
        icon: String,
        label: String,
        size: CGFloat,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .frame(width: size, height: size)
                .background(Palette.background)
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func errorCallout(
        _ message: String,
        offersSettings: Bool,
        onDismiss: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(Palette.danger)

            Text(message)
                .font(.system(.footnote, design: .rounded, weight: .medium))
                .foregroundStyle(Palette.ink)
                .frame(maxWidth: .infinity, alignment: .leading)

            if offersSettings {
                Button("Cài đặt") {
                    activeSheet = .settings
                }
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.danger)
                .buttonStyle(.plain)
            } else {
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .foregroundStyle(Palette.secondaryInk)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Đóng thông báo lỗi")
            }
        }
        .padding(14)
        .background(Palette.coral.opacity(0.7))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

#Preview {
    WorkspaceView()
        .environmentObject(AppSettings())
        .environmentObject(DictionaryStore())
}
