import SwiftUI
import UIKit

class CustomTextField: UITextField {
    var onToggleRecording: (() -> Void)?
    var onTextChange: ((String) -> Void)?
    private var recordButton: UIBarButtonItem?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupAccessoryView()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupAccessoryView()
    }

    private func setupAccessoryView() {
        let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: UIScreen.main.bounds.width, height: 44))
        toolbar.isUserInteractionEnabled = true
        
        let recBtn = UIBarButtonItem(
            title: "🎙️ 録音",
            style: .plain,
            target: self,
            action: #selector(handleRecordTap)
        )
        self.recordButton = recBtn
        
        let flexSpace = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
        let doneButton = UIBarButtonItem(
            title: "完了",
            style: .done,
            target: self,
            action: #selector(handleDoneTap)
        )

        toolbar.setItems([recBtn, flexSpace, doneButton], animated: false)
        self.inputAccessoryView = toolbar
    }

    func updateRecordingState(isRecording: Bool) {
        let title = isRecording ? "🛑 停止" : "🎙️ 録音"
        // UIBarButtonItemのタイトル変更は再作成してセットし直すのが確実
        let newBtn = UIBarButtonItem(
            title: title,
            style: .plain,
            target: self,
            action: #selector(handleRecordTap)
        )
        self.recordButton = newBtn
        
        if let toolbar = self.inputAccessoryView as? UIToolbar {
            var items = toolbar.items ?? []
            if !items.isEmpty {
                items[0] = newBtn
                toolbar.items = items // 正しいプロパティ更新方法に変更
            }
        }
    }

    @objc private func handleRecordTap() {
        onToggleRecording?()
    }

    @objc private func handleDoneTap() {
        self.resignFirstResponder()
    }
}

struct VoiceInputTextField: UIViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var isRecording: Bool // 録音状態を同期させるためのプロパティを追加
    var onToggleRecording: (() -> Void)?
    var onSubmit: (() -> Void)?

    func makeUIView(context: Context) -> CustomTextField {
        let textField = CustomTextField()
        textField.placeholder = placeholder
        textField.borderStyle = .none
        textField.font = UIFont.preferredFont(forTextStyle: .body)
        textField.textAlignment = .left // テキストを左揃えに固定し、上部に配置されるようにする
        textField.delegate = context.coordinator
        context.coordinator.onSubmit = onSubmit
        
        textField.onToggleRecording = onToggleRecording
        textField.updateRecordingState(isRecording: isRecording) // 初期状態を反映
        
        return textField
    }

    func updateUIView(_ uiView: CustomTextField, context: Context) {
        uiView.text = text
        uiView.onToggleRecording = onToggleRecording
        // 頻繁な更新によるクラッシュを避けるため、一旦この呼び出しを削除して動作確認します
        uiView.onTextChange = { newText in
            DispatchQueue.main.async {
                self.text = newText
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, UITextFieldDelegate {
        var parent: VoiceInputTextField
        var onSubmit: (() -> Void)?

        init(_ parent: VoiceInputTextField) {
            self.parent = parent
        }

        func textField(_ textField: UITextField, shouldChangeTextIn range: NSRange, replacementString string: String) -> Bool {
            if let text = textField.text, let stringRange = Range(range, in: text) {
                let updatedText = text.replacingCharacters(in: stringRange, with: string)
                parent.text = updatedText
            }
            return true
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            onSubmit?()
            textField.resignFirstResponder()
            return true
        }
    }
}
