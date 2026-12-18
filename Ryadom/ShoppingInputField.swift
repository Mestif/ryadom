import SwiftUI
import UIKit

struct ShoppingInputField: UIViewRepresentable {
    @Binding var text: String
    @Binding var focused: Bool
    let placeholder: String
    let palette: Palette
    let submit: () -> Void

    func makeUIView(context: Context) -> Field {
        let field = Field()
        field.returnKeyType = .done
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.accessibilityIdentifier = "shopping-input"
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.editingChanged), for: .editingChanged)
        return field
    }

    func updateUIView(_ field: Field, context: Context) {
        let coordinator = context.coordinator
        coordinator.input = self
        if field.text != text { field.text = text }
        field.textColor = UIColor(palette.ink)
        field.tintColor = UIColor(palette.action)
        field.accessibilityLabel = placeholder
        field.attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [.foregroundColor: UIColor(palette.action)])
        if focused != field.isFirstResponder {
            // Responder changes call the delegate, which updates the binding.
            DispatchQueue.main.async { [weak field, weak coordinator] in
                guard let field, let coordinator, field.window != nil else { return }
                if coordinator.input.focused {
                    if !field.isFirstResponder { field.becomeFirstResponder() }
                } else if field.isFirstResponder {
                    field.resignFirstResponder()
                }
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(input: self) }

    final class Field: UITextField {
        override func paste(_ sender: Any?) {
            guard let text = UIPasteboard.general.string else {
                super.paste(sender)
                return
            }
            // Represent pasted line breaks as separators before the single-line field can discard them.
            insertText(text.components(separatedBy: .newlines).joined(separator: ", "))
            sendActions(for: .editingChanged)
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var input: ShoppingInputField

        init(input: ShoppingInputField) { self.input = input }

        @objc func editingChanged(_ field: UITextField) {
            let text = field.text ?? ""
            if input.text != text { input.text = text }
        }

        func textFieldDidBeginEditing(_ textField: UITextField) { input.focused = true }
        func textFieldDidEndEditing(_ textField: UITextField) { input.focused = false }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            input.submit()
            return false
        }
    }
}
