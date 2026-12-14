import PhotosUI
import SwiftUI

struct ProofView: View {
    let entry: SyncEntry
    let onCompleted: () -> Void

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var selectedImages: [UIImage] = []
    @State private var showCamera = false
    @State private var isJudging = false
    @State private var statusText: String = "拍照或从相册选 1~5 张作业完成照片，本地离线 Vision OCR 秒识"
    @State private var passedOCR = false
    @State private var verdictText: String = ""
    @State private var verdictIsPositive = true
    @State private var finalDone = false
    @State private var hapticCount = 0

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackdropView()

                ScrollView {
                    VStack(spacing: 16) {
                        headerCard
                        photoStripCard
                        if !statusText.isEmpty { statusCard }
                        if passedOCR && !finalDone { honestyCard }
                        if !verdictText.isEmpty { verdictCard }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("提交作业完成证明")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(finalDone ? "完成" : "关闭") {
                        dismiss()
                    }
                }
            }
            .sensoryFeedback(.success, trigger: hapticCount)
            .sheet(isPresented: $showCamera) {
                CameraPicker { img in
                    if selectedImages.count < 5 {
                        selectedImages.append(img)
                        resetJudgment()
                    }
                }
                .ignoresSafeArea()
            }
            .onChange(of: pickerItems) { _, newItems in
                Task {
                    for item in newItems {
                        if selectedImages.count >= 5 { break }
                        if let data = try? await item.loadTransferable(type: Data.self),
                           let uiImg = UIImage(data: data) {
                            selectedImages.append(uiImg)
                        }
                    }
                    pickerItems = []
                    resetJudgment()
                }
            }
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(entry.course.isEmpty ? "学习通作业" : entry.course)
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.primaryPurple)
            Text(entry.effectiveDisplayName)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.ink)
            if entry.deadlineMs > 0 {
                Text("截止：\(Parse.fmtDateTime(entry.deadlineMs)) · \(Parse.countdown(entry.deadlineMs))")
                    .font(.caption)
                    .foregroundStyle(Theme.inkSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }

    private var photoStripCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("已选 \(selectedImages.count)/5 张照片")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.ink)
                Spacer()
                if !selectedImages.isEmpty && !finalDone {
                    Button("清空") {
                        selectedImages.removeAll()
                        resetJudgment()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.urgentRed)
                }
            }

            if !selectedImages.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(selectedImages.indices, id: \.self) { idx in
                            ZStack(alignment: .topTrailing) {
                                Image(uiImage: selectedImages[idx])
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 108, height: 136)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                if !finalDone {
                                    Button {
                                        selectedImages.remove(at: idx)
                                        resetJudgment()
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.title3)
                                            .foregroundStyle(.white, .black.opacity(0.6))
                                    }
                                    .padding(4)
                                }
                            }
                        }
                    }
                }
            }

            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            showCamera = true
                        } else {
                            statusText = "当前设备无法打开相机，请点右侧「从相册选」"
                        }
                    } label: {
                        Label("拍照", systemImage: "camera.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                    .disabled(selectedImages.count >= 5 || finalDone)

                    PhotosPicker(
                        selection: $pickerItems,
                        maxSelectionCount: max(1, 5 - selectedImages.count),
                        matching: .images
                    ) {
                        Label("从相册选", systemImage: "photo.on.rectangle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                    .disabled(selectedImages.count >= 5 || finalDone)
                }
            }

            if !finalDone {
                Button {
                    Task { await verifyPhotos() }
                } label: {
                    HStack(spacing: 8) {
                        if isJudging { ProgressView().tint(.white) }
                        Text(isJudging ? "正在本地识别与核验…" : "🔍 识别并判断")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.primaryPurple)
                .disabled(selectedImages.isEmpty || isJudging)
            }
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private var statusCard: some View {
        Text(statusText)
            .font(.system(size: 14, design: .rounded))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .glassEffect(.regular, in: .rect(cornerRadius: 18))
    }

    private var honestyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("✓ 每张照片看起来都像是这份作业。\n最后诚实确认一下：")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.successGreen)

            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        Task { await finalizeHonesty(honest: true) }
                    } label: {
                        Text("🙋 是我自己独立写的")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.successGreen)

                    Button {
                        Task { await finalizeHonesty(honest: false) }
                    } label: {
                        Text("🙈 不是我自己写的")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.glass)
                    .tint(Theme.urgentRed)
                }
            }
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private var verdictCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verdictIsPositive ? "✨ AI 搭子锐评" : "💣 AI 导师锐评")
                .font(.caption.weight(.bold))
                .foregroundStyle(verdictIsPositive ? Theme.successGreen : Theme.urgentRed)

            Text(verdictText)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.ink)
                .lineSpacing(4)

            if finalDone {
                Button {
                    dismiss()
                    onCompleted()
                } label: {
                    Text("返回主页并更新评分")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.primaryPurple)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private func resetJudgment() {
        passedOCR = false
        verdictText = ""
        if !selectedImages.isEmpty {
            statusText = "已选 \(selectedImages.count) 张照片，点「识别并判断」开始核验。"
        }
    }

    private func verifyPhotos() async {
        guard !selectedImages.isEmpty else { return }
        isJudging = true
        passedOCR = false
        verdictText = ""

        var recognizedTexts: [String] = []
        for idx in selectedImages.indices {
            statusText = "正在用本机 Vision OCR 识别第 \(idx + 1)/\(selectedImages.count) 张…"
            do {
                let text = try await VisionOCR.recognizeText(from: selectedImages[idx])
                recognizedTexts.append(text)
            } catch {
                isJudging = false
                statusText = "第 \(idx + 1) 张文字识别失败：\(error.localizedDescription)"
                return
            }
        }

        statusText = "正在核对这 \(recognizedTexts.count) 张是不是这份作业…"
        var failReason: String?
        for (idx, txt) in recognizedTexts.enumerated() {
            if txt.trimmingCharacters(in: .whitespacesAndNewlines).count < 6 {
                failReason = "第 \(idx + 1) 张几乎认不出文字（太糊或空白）"
                break
            }
            let ok = await Summarizer.proofRelated(
                store.prefs,
                course: entry.course,
                name: entry.effectiveDisplayName,
                detail: entry.detail,
                ocr: txt
            )
            if !ok {
                failReason = "第 \(idx + 1) 张与「\(entry.effectiveDisplayName)」内容不相关"
                break
            }
        }

        isJudging = false
        if let reason = failReason {
            verdictIsPositive = false
            verdictText = await Summarizer.proofScoldFake(store.prefs, name: entry.effectiveDisplayName)
            statusText = "未通过：\(reason)"
        } else {
            passedOCR = true
            statusText = "全部通过本地 OCR 与相关性核验，确认下方问题即可记完成。"
            hapticCount += 1
        }
    }

    private func finalizeHonesty(honest: Bool) async {
        isJudging = true
        let msg = await store.completeWithProof(entry: entry, honest: honest, image: selectedImages.first)
        isJudging = false
        verdictIsPositive = honest
        verdictText = msg
        finalDone = true
        passedOCR = false
        statusText = honest ? "已记为完成，日历与待办已自动划掉！" : "已记下，重做一遍再回来吧。"
        hapticCount += 1
    }
}

private struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(parent: CameraPicker) { self.parent = parent }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let img = info[.originalImage] as? UIImage {
                parent.onImage(img)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
