import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: AppSettings

    @State private var apiKeyDraft = ""
    @State private var modelDraft = ""
    @State private var autoSubmitDraft = true
    @State private var isShowingAPIKey = false
    @State private var errorMessage: String?

    private let modelColumns = [
        GridItem(.adaptive(minimum: 145), spacing: 10)
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                HStack {
                    Text("Cài đặt")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)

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
                    .accessibilityLabel("Đóng cài đặt")
                }

                settingSection(title: "OpenAI API key") {
                    HStack(spacing: 10) {
                        Group {
                            if isShowingAPIKey {
                                TextField("Nhập API key", text: $apiKeyDraft)
                            } else {
                                SecureField("Nhập API key", text: $apiKeyDraft)
                            }
                        }
                        .plainTextInput()
                        .font(.system(.body, design: .monospaced, weight: .medium))

                        Button {
                            isShowingAPIKey.toggle()
                        } label: {
                            Image(systemName: isShowingAPIKey ? "eye.slash.fill" : "eye.fill")
                                .foregroundStyle(Palette.secondaryInk)
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isShowingAPIKey ? "Ẩn API key" : "Hiện API key")
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 52)
                    .background(Palette.background)
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))

                    Text("Khóa nhập tại đây được lưu trong Keychain của \(Platform.deviceName).")
                        .font(.system(.footnote, design: .rounded, weight: .medium))
                        .foregroundStyle(Palette.secondaryInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                settingSection(title: "Model") {
                    TextField("Tên model", text: $modelDraft)
                        .plainTextInput()
                        .font(.system(.body, design: .monospaced, weight: .medium))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 52)
                        .background(Palette.background)
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))

                    LazyVGrid(columns: modelColumns, alignment: .leading, spacing: 10) {
                        ForEach(AppSettings.modelPresets, id: \.self) { model in
                            let isSelected = modelDraft == model
                            Button {
                                modelDraft = model
                            } label: {
                                HStack(spacing: 6) {
                                    Text(model)
                                    if isSelected {
                                        Image(systemName: "checkmark")
                                            .font(.caption.bold())
                                    }
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .font(.system(.caption, design: .monospaced, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                            .padding(.horizontal, 12)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(isSelected ? Palette.lavender : Palette.background)
                            .clipShape(Capsule())
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }
                }

                HStack {
                    Label("Tự động hỏi sau khi nhận dạng", systemImage: "bolt.fill")
                        .font(.system(.body, design: .rounded, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                    Spacer(minLength: 12)
                    // macOS không tự giãn Toggle theo chiều ngang, nên nhãn được tách riêng.
                    Toggle("Tự động hỏi sau khi nhận dạng", isOn: $autoSubmitDraft)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .tint(Palette.mintStrong)
                }
                .padding(16)
                .background(Palette.mint.opacity(0.65))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                if let errorMessage {
                    Text(errorMessage)
                        .font(.system(.footnote, design: .rounded, weight: .medium))
                        .foregroundStyle(Palette.danger)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(Palette.coral.opacity(0.7))
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                }

                Button {
                    save()
                } label: {
                    Text("Lưu cài đặt")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Palette.lavenderStrong)
                        .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                }
                .buttonStyle(.plain)

                Text("App cá nhân có thể dùng khóa riêng. Khi phát hành cho nhiều người, hãy chuyển lệnh gọi OpenAI sang backend để không đưa khóa bí mật vào ứng dụng.")
                    .font(.system(.footnote, design: .rounded, weight: .medium))
                    .foregroundStyle(Palette.secondaryInk)
                    .lineSpacing(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(24)
        }
        .background(Palette.background.ignoresSafeArea())
        .onAppear {
            apiKeyDraft = settings.apiKey
            modelDraft = settings.model
            autoSubmitDraft = settings.autoSubmit
        }
    }

    private func settingSection<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(18)
        .softCard()
    }

    private func save() {
        do {
            try settings.save(
                apiKey: apiKeyDraft,
                model: modelDraft,
                autoSubmit: autoSubmitDraft
            )
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    SettingsView()
        .environmentObject(AppSettings())
}
