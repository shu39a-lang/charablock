import AVFoundation
import CoreTransferable
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct Movie: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { got in
            // 受け取ったファイルはすぐ消えるので、写しを取る
            let to = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + got.file.pathExtension)
            try FileManager.default.copyItem(at: got.file, to: to)
            return Movie(url: to)
        }
    }
}

struct CameraSheet: UIViewControllerRepresentable {
    let done: (URL?) -> Void
    final class C: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let done: (URL?) -> Void
        init(done: @escaping (URL?) -> Void) { self.done = done }
        func imagePickerController(_ p: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            done(info[.mediaURL] as? URL)
        }
        func imagePickerControllerDidCancel(_ p: UIImagePickerController) { done(nil) }
    }
    func makeCoordinator() -> C { C(done: done) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.mediaTypes = [UTType.movie.identifier]
        p.cameraCaptureMode = .video
        p.videoQuality = .typeHigh
        p.videoMaximumDuration = 60
        if UIImagePickerController.isCameraDeviceAvailable(.front) { p.cameraDevice = .front }
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ p: UIImagePickerController, context: Context) {}
}

/// ビデオの画面の出し入れ。リストの各行ではなく、ページ全体に1回だけ付ける
@MainActor
final class ClipsModel: ObservableObject {
    @Published var picked: PhotosPickerItem?
    @Published var camera = false
    @Published var busy = false
    @Published var problem: String?
    @Published var denied = false
    @Published var show: Message?

    static var hasCamera: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-fakecam") { return true }
        #endif
        return UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    /// 許可を確かめ、音をとれる状態にしてからカメラを出す
    func openCamera() async {
        problem = nil
        denied = false
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-fakecam") { camera = true; return }
        #endif
        guard await AVCaptureDevice.requestAccess(for: .video), await AVCaptureDevice.requestAccess(for: .audio) else {
            denied = true
            return
        }
        Speaker.record()
        camera = true
    }
}

/// ビデオをとる・選ぶ・消す
struct ClipsEditor: View {
    @Binding var clips: [String]
    let text: String
    @ObservedObject var model: ClipsModel
    @EnvironmentObject var store: Store

    var body: some View {
        Section {
            ForEach(Array(clips.enumerated()), id: \.element) { i, c in
                HStack {
                    Button { model.show = Message(text: text, clip: c) } label: { Label("ビデオ\(i + 1)を見る", systemImage: "play.circle.fill") }
                    Spacer()
                    Button(role: .destructive) { clips.removeAll { $0 == c }; store.drop([c]) } label: { Text("消す") }
                        .accessibilityLabel("ビデオ\(i + 1)を消す")
                }
                .buttonStyle(.borderless)
            }
            if clips.isEmpty { Button { model.show = Message(text: text) } label: { Label("今の声(機械の声)を聞く", systemImage: "speaker.wave.2.fill") } }
            if ClipsModel.hasCamera {
                Button { Task { await model.openCamera() } } label: { Label("ビデオをとる", systemImage: "video.fill") }
            }
            PhotosPicker(selection: $model.picked, matching: .videos, preferredItemEncoding: .current) { Label("写真アプリから選ぶ", systemImage: "photo.on.rectangle") }
            if model.busy { HStack { ProgressView(); Text("ビデオを入れています") } }
            if let p = model.problem { Text(p).foregroundColor(.red) }
            if model.denied {
                Text("カメラかマイクが許可されていません。下のボタンから、両方をオンにしてください。").foregroundColor(.red)
                Button("iPhoneの設定を開く") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
            }
        } header: { Text("家族のビデオ") } footer: {
            Text("最初に「これはビデオだよ」と言ってから話すと、親御さんがとまどいにくくなります。2本以上入れると、日替わりで流れます。1本60秒までとれます。")
        }
    }
}

struct ClipsHost: ViewModifier {
    @Binding var clips: [String]
    @ObservedObject var model: ClipsModel
    @EnvironmentObject var store: Store

    func body(content: Content) -> some View {
        content
            .onChange(of: model.picked) { p in
                guard let p else { return }
                model.picked = nil
                model.busy = true
                model.problem = nil
                Task {
                    do {
                        if let m = try await p.loadTransferable(type: Movie.self) { add(m.url) } else { model.problem = "このビデオは読み込めませんでした。" }
                    } catch { model.problem = "ビデオを読み込めませんでした。もう一度お試しください。" }
                    model.busy = false
                }
            }
            .fullScreenCover(isPresented: $model.camera) { camera.ignoresSafeArea() }
            .background(Color.clear.fullScreenCover(isPresented: Binding(get: { model.show != nil }, set: { if !$0 { model.show = nil } })) {
                if let m = model.show { PlayView(message: m) { model.show = nil }.environmentObject(store).foregroundColor(.ink) }
            })
    }

    @ViewBuilder private var camera: some View {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-fakecam") {
            Button("とり終わった") { shot(ProcessInfo.processInfo.arguments.last.map { URL(fileURLWithPath: $0) }) }
        } else { CameraSheet(done: shot) }
        #else
        CameraSheet(done: shot)
        #endif
    }
    private func shot(_ u: URL?) {
        if let u { add(u) }
        model.camera = false
        Speaker.open()
    }
    private func add(_ u: URL) {
        do { clips.append(try store.keep(u)) } catch { model.problem = "ビデオを残せませんでした。iPhoneの空き容量を確かめてください。" }
    }
}
