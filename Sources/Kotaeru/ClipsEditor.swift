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

/// ビデオをとる・選ぶ・消す
struct ClipsEditor: View {
    @Binding var clips: [String]
    let text: String
    @EnvironmentObject var store: Store
    @State private var picked: PhotosPickerItem?
    @State private var camera = false
    @State private var busy = false
    @State private var failed = false
    @State private var show: Message?

    var body: some View {
        Section {
            ForEach(Array(clips.enumerated()), id: \.element) { i, c in
                HStack {
                    Button { show = Message(text: text, clip: c) } label: { Label("ビデオ\(i + 1)を見る", systemImage: "play.circle.fill") }
                    Spacer()
                    Button(role: .destructive) { clips.removeAll { $0 == c }; store.drop([c]) } label: { Text("消す") }
                }
                .buttonStyle(.borderless)
            }
            if clips.isEmpty { Button { show = Message(text: text) } label: { Label("今の声(機械の声)を聞く", systemImage: "speaker.wave.2.fill") } }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { camera = true } label: { Label("ビデオをとる", systemImage: "video.fill") }
            }
            PhotosPicker(selection: $picked, matching: .videos) { Label("写真アプリから選ぶ", systemImage: "photo.on.rectangle") }
            if busy { HStack { ProgressView(); Text("ビデオを入れています") } }
            if failed { Text("ビデオを入れられませんでした。もう一度お試しください。").foregroundColor(.red) }
        } header: { Text("家族のビデオ") } footer: {
            Text("最初に「これはビデオだよ」と言ってから話すと、親御さんがとまどいにくくなります。2本以上入れると、日替わりで流れます。1本60秒までとれます。")
        }
        .onChange(of: picked) { p in
            guard let p else { return }
            picked = nil; busy = true; failed = false
            Task {
                if let m = try? await p.loadTransferable(type: Movie.self) { add(m.url) } else { failed = true }
                busy = false
            }
        }
        .fullScreenCover(isPresented: $camera) { CameraSheet { u in camera = false; if let u { add(u) } }.ignoresSafeArea() }
        .fullScreenCover(isPresented: Binding(get: { show != nil }, set: { if !$0 { show = nil } })) {
            if let m = show { PlayView(message: m) { show = nil }.environmentObject(store).foregroundColor(.ink) }
        }
    }
    private func add(_ u: URL) {
        do { clips.append(try store.keep(u)); try? FileManager.default.removeItem(at: u) } catch { failed = true }
    }
}
