import SwiftUI
import PhotosUI
import UIKit

struct EditProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var session = AppSession.shared
    @StateObject private var profile = AppProfile.shared

    @State private var nickname = ""
    @State private var pickedImage: UIImage?
    @State private var showPhotoPicker = false
    @State private var saving = false
    @State private var errorMessage = ""
    @State private var saved = false
    @State private var didFill = false

    var body: some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    avatarPreview
                    VStack(alignment: .leading, spacing: 4) {
                        Button {
                            showPhotoPicker = true
                        } label: {
                            Label("更换头像", systemImage: "photo")
                        }
                        .buttonStyle(.bordered)
                        Text("头像会同步到网站")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                TextField("昵称", text: $nickname)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                HStack {
                    Text("邮箱")
                    Spacer()
                    Text(session.email)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            } header: {
                Text("个人资料")
            } footer: {
                Text("邮箱是登录账号，暂不支持在这里修改。")
            }

            if !errorMessage.isEmpty {
                Section {
                    Text(errorMessage)
                        .foregroundColor(.red)
                }
            }

            Section {
                Button {
                    save()
                } label: {
                    HStack {
                        Spacer()
                        if saving {
                            ProgressView()
                        } else {
                            Text("保存")
                                .fontWeight(.semibold)
                        }
                        Spacer()
                    }
                }
                .disabled(saving || nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .navigationTitle("修改资料")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPhotoPicker) {
            PhotoPicker { image in
                showPhotoPicker = false
                if let image = image {
                    pickedImage = image
                    errorMessage = ""
                }
            }
        }
        .onAppear {
            profile.load()
            fillFromProfileIfNeeded()
        }
        .onChange(of: profile.loaded) { _ in
            fillFromProfileIfNeeded()
        }
        .alert("已保存", isPresented: $saved) {
            Button("好") { dismiss() }
        }
    }

    @ViewBuilder private var avatarPreview: some View {
        if let image = pickedImage {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 68, height: 68)
                .clipShape(Circle())
        } else if let url = profile.avatarURL {
            AsyncImage(url: url) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                avatarFallback
            }
            .frame(width: 68, height: 68)
            .clipShape(Circle())
        } else {
            avatarFallback
        }
    }

    private var avatarFallback: some View {
        Text(String((nickname.isEmpty ? "我" : String(nickname.prefix(1))).uppercased()))
            .font(.title.weight(.semibold))
            .foregroundColor(.accentColor)
            .frame(width: 68, height: 68)
            .background(Color.accentColor.opacity(0.15))
            .clipShape(Circle())
    }

    private func fillFromProfileIfNeeded() {
        guard !didFill, profile.loaded else { return }
        nickname = profile.nickname.isEmpty ? String(session.email.split(separator: "@").first ?? "") : profile.nickname
        didFill = true
    }

    private func save() {
        let nick = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nick.isEmpty else {
            errorMessage = "昵称不能为空"
            return
        }
        guard session.signedIn, !session.userId.isEmpty, !session.accessToken.isEmpty else {
            errorMessage = "登录状态已失效，回首页刷新一下再试"
            return
        }
        saving = true
        errorMessage = ""
        if let image = pickedImage {
            uploadAvatar(image) { result in
                switch result {
                case .success(let url):
                    self.finishSave(nickname: nick, avatarURL: url)
                case .failure(let error):
                    DispatchQueue.main.async {
                        self.saving = false
                        self.errorMessage = "头像上传失败：\(error.localizedDescription)"
                    }
                }
            }
        } else {
            finishSave(nickname: nick, avatarURL: profile.avatarURL)
        }
    }

    private func uploadAvatar(_ image: UIImage, completion: @escaping (Result<URL, Error>) -> Void) {
        guard let data = image.jpegData(compressionQuality: 0.85) else {
            completion(.failure(NSError(domain: "clwnb666", code: 1, userInfo: [NSLocalizedDescriptionKey: "图片处理失败"])))
            return
        }
        let path = "avatars/\(session.userId)/\(Int(Date().timeIntervalSince1970 * 1000)).jpg"
        var request = SupabaseConfig.request(
            "/storage/v1/object/site-assets/\(path)",
            token: session.accessToken,
            method: "POST",
            body: data,
            contentType: "image/jpeg"
        )
        request.setValue("true", forHTTPHeaderField: "x-upsert")
        URLSession.shared.dataTask(with: request) { _, response, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                completion(.failure(NSError(domain: "clwnb666", code: 2, userInfo: [NSLocalizedDescriptionKey: "服务器返回上传失败"])))
                return
            }
            guard let url = URL(string: "\(SupabaseConfig.url)/storage/v1/object/public/site-assets/\(path)") else {
                completion(.failure(NSError(domain: "clwnb666", code: 3, userInfo: [NSLocalizedDescriptionKey: "头像地址无效"])))
                return
            }
            completion(.success(url))
        }.resume()
    }

    private func finishSave(nickname: String, avatarURL: URL?) {
        var body: [String: Any] = [
            "id": session.userId,
            "nickname": nickname,
            "updated_at": ISO8601DateFormatter().string(from: Date())
        ]
        body["avatar_url"] = avatarURL?.absoluteString ?? NSNull()
        guard let data = try? JSONSerialization.data(withJSONObject: body) else {
            DispatchQueue.main.async {
                self.saving = false
                self.errorMessage = "保存失败，请重试"
            }
            return
        }
        let request = SupabaseConfig.request(
            "/rest/v1/profiles?on_conflict=id",
            token: session.accessToken,
            method: "POST",
            body: data,
            contentType: "application/json",
            prefer: "resolution=merge-duplicates,return=minimal"
        )
        URLSession.shared.dataTask(with: request) { _, response, error in
            DispatchQueue.main.async {
                self.saving = false
                if let error = error {
                    self.errorMessage = "保存失败：\(error.localizedDescription)"
                    return
                }
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    self.errorMessage = "保存失败，请稍后再试"
                    return
                }
                self.profile.apply(nickname: nickname, avatarURL: avatarURL)
                self.saved = true
            }
        }.resume()
    }
}

struct PhotoPicker: UIViewControllerRepresentable {
    var onPicked: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPicked: onPicked)
    }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let onPicked: (UIImage?) -> Void

        init(onPicked: @escaping (UIImage?) -> Void) {
            self.onPicked = onPicked
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard let provider = results.first?.itemProvider, provider.canLoadObject(ofClass: UIImage.self) else {
                onPicked(nil)
                return
            }
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                DispatchQueue.main.async {
                    self.onPicked(object as? UIImage)
                }
            }
        }
    }
}
