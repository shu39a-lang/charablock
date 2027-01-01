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
    let photo: Bool
    let done: (URL?, UIImage?) -> Void
    final class C: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let done: (URL?, UIImage?) -> Void
        init(done: @escaping (URL?, UIImage?) -> Void) { self.done = done }
        func imagePickerController(_ p: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            done(info[.mediaURL] as? URL, info[.originalImage] as? UIImage)
        }
        func imagePickerControllerDidCancel(_ p: UIImagePickerController) { done(nil, nil) }
    }
    func makeCoordinator() -> C { C(done: done) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.mediaTypes = [(photo ? UTType.image : UTType.movie).identifier]
        p.cameraCaptureMode = photo ? .photo : .video
        if !photo {
            p.videoQuality = .typeHigh
            p.videoMaximumDuration = 60
        }
        if UIImagePickerController.isCameraDeviceAvailable(.front) { p.cameraDevice = .front }
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ p: UIImagePickerController, context: Context) {}
}

/// ビデオ・写真の画面の出し入れ。リストの各行ではなく、ページ全体に1回だけ付ける
@MainActor
final class ClipsModel: ObservableObject {
    @Published var video: PhotosPickerItem?
    @Published var photo: PhotosPickerItem?
    @Published var camera = false
    @Published var busy = false
    @Published var problem: String?
    @Published var denied = false
    @Published var show: Message?
    private(set) var takePhoto = false

    static var fake: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-fakecam")
        #else
        return false
        #endif
    }
    static var hasCamera: Bool { fake || UIImagePickerController.isSourceTypeAvailable(.camera) }

    /// 許可を確かめ、音をとれる状態にしてからカメラを出す
    func openCamera(photo: Bool) async {
        problem = nil
        denied = false
        takePhoto = photo
        if !Self.fake {
            var ok = await AVCaptureDevice.requestAccess(for: .video)
            if ok, !photo { ok = await AVCaptureDevice.requestAccess(for: .audio) }
            guard ok else { denied = true; return }
            if !photo { Speaker.record() }
        }
        camera = true
    }
}

/// 小さい見本の絵
struct Thumb: View {
    let clip: String?
    var side: CGFloat = 64
    @State private var image: UIImage?
    var body: some View {
        Color.clear.frame(width: side, height: side)
            .overlay { if let image { Image(uiImage: image).resizable().scaledToFill() } else { Image("FaceA").resizable().scaledToFill() } }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(alignment: .bottomTrailing) {
                if let clip, !Store.isPhoto(clip) { Image(systemName: "play.circle.fill").font(.title3).foregroundStyle(.white, Color.phone).padding(3) }
            }
            .accessibilityHidden(true)
            .task(id: clip) { if let clip { image = await Store.picture(clip, 300) } else { image = nil } }
    }
}

/// 見てすぐ分かる、文字の入ったボタン
struct Act: View {
    let title: String
    let icon: String
    var fill = Color.phone
    var ink = Color.white
    var tall: CGFloat = 48
    var body: some View {
        HStack(spacing: 7) { Image(systemName: icon).accessibilityHidden(true); Text(title).lineLimit(1).minimumScaleFactor(0.6) }
            .font(.headline).foregroundColor(ink).padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: tall)
            .background(RoundedRectangle(cornerRadius: 12).fill(fill))
            .contentShape(Rectangle())
    }
}
extension Color { static let erase = Color(red: 0.75, green: 0.13, blue: 0.11) }

/// ビデオ・写真をとる・選ぶ・見る・消す
struct ClipsEditor: View {
    @Binding var clips: [String]
    let text: String
    @ObservedObject var model: ClipsModel
    var limit = 99
    /// ビデオだけ・写真だけにするとき
    var only: SendKind?
    @EnvironmentObject var store: Store

    var body: some View {
        Section {
            ForEach(Array(clips.enumerated()), id: \.element) { i, c in
                let name = (Store.isPhoto(c) ? "写真" : "ビデオ") + "\(i + 1)"
                HStack(spacing: 10) {
                    Thumb(clip: c)
                    Button { model.show = Message(text: text, clip: c) } label: { Act(title: "見る", icon: "play.fill") }.accessibilityLabel(name + "を見る")
                    Button { clips.removeAll { $0 == c }; store.drop([c]) } label: { Act(title: "消す", icon: "trash.fill", fill: .erase) }.accessibilityLabel(name + "を消す")
                }
            }
            if clips.count < limit {
            LazyVGrid(columns: [GridItem(spacing: 10), GridItem()], spacing: 10) {
                if ClipsModel.hasCamera {
                    if only != .photo { Button { Task { await model.openCamera(photo: false) } } label: { Act(title: "ビデオをとる", icon: "video.fill", tall: 60) } }
                    if only != .video { Button { Task { await model.openCamera(photo: true) } } label: { Act(title: "写真をとる", icon: "camera.fill", tall: 60) } }
                }
                if only != .photo { PhotosPicker(selection: $model.video, matching: .videos, preferredItemEncoding: .current) { Act(title: "ビデオを選ぶ", icon: "film", fill: .cream, ink: .ink, tall: 60) } }
                if only != .video { PhotosPicker(selection: $model.photo, matching: .images) { Act(title: "写真を選ぶ", icon: "photo", fill: .cream, ink: .ink, tall: 60) } }
            }
            }
            if model.busy { HStack { ProgressView(); Text("入れています。少しお待ちください") } }
            if let p = model.problem { Text(p).foregroundColor(.red) }
            if model.denied {
                Text("カメラかマイクが許可されていません。下のボタンから、両方をオンにしてください。").foregroundColor(.red)
                Button("iPhoneの設定を開く") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
            }
        } header: { Text(only?.rawValue ?? "ビデオ・写真") } footer: {
            Text(clips.count > 1 ? "2つ以上入っているので、日替わりで1つずつ流れます。" : only == .video ? "最初に「これはビデオだよ」と言ってから話すと、親御さんがとまどいにくくなります。" : only == .photo ? "下に言葉を入れると、機械の声で読みます。" : "ビデオは、最初に「これはビデオだよ」と言ってから話すと、親御さんがとまどいにくくなります。写真のときは、下の言葉を機械の声で読みます。")
        }
        .buttonStyle(Press())
    }
}

struct ClipsHost: ViewModifier {
    @Binding var clips: [String]
    @ObservedObject var model: ClipsModel
    @EnvironmentObject var store: Store

    func body(content: Content) -> some View {
        content
            .onChange(of: model.video) { p in
                guard let p else { return }
                model.video = nil
                load { if let m = try await p.loadTransferable(type: Movie.self) { clips.append(try store.keep(m.url)) } else { throw CocoaError(.fileReadUnknown) } }
            }
            .onChange(of: model.photo) { p in
                guard let p else { return }
                model.photo = nil
                load { if let d = try await p.loadTransferable(type: Data.self), let i = UIImage(data: d) { clips.append(try store.keepPhoto(i)) } else { throw CocoaError(.fileReadUnknown) } }
            }
            .fullScreenCover(isPresented: $model.camera) { camera.ignoresSafeArea() }
            .background(Color.clear.fullScreenCover(isPresented: Binding(get: { model.show != nil }, set: { if !$0 { model.show = nil } })) {
                if let m = model.show { PlayView(message: m) { model.show = nil }.environmentObject(store).foregroundColor(.ink) }
            })
    }

    private func load(_ work: @escaping @MainActor () async throws -> Void) {
        model.busy = true
        model.problem = nil
        Task { @MainActor in
            do { try await work() } catch { model.problem = "読み込めませんでした。もう一度お試しください。" }
            model.busy = false
        }
    }

    @ViewBuilder private var camera: some View {
        #if DEBUG
        if ClipsModel.fake {
            Button("とり終わった") {
                if model.takePhoto { shot(nil, UIImage(named: "FaceB")) } else { shot(ProcessInfo.processInfo.arguments.last.map { URL(fileURLWithPath: $0) }, nil) }
            }
        } else { CameraSheet(photo: model.takePhoto, done: shot) }
        #else
        CameraSheet(photo: model.takePhoto, done: shot)
        #endif
    }
    private func shot(_ u: URL?, _ i: UIImage?) {
        do {
            if let u { clips.append(try store.keep(u)) } else if let i { clips.append(try store.keepPhoto(i)) }
        } catch { model.problem = "残せませんでした。iPhoneの空き容量を確かめてください。" }
        model.camera = false
        Speaker.open()
    }
}
