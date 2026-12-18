import SwiftUI

struct ShoppingItemDetails: View {
    let item: ShoppingItem
    let author: String?
    let checkedBy: String?
    let palette: Palette

    var body: some View {
        let added = attribution(author, at: item.createdAt)
        let checked = attribution(checkedBy, at: item.checkedAt)
        VStack(alignment: .leading, spacing: 16) {
            Text(verbatim: item.name)
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            if let quantity = item.quantity, !quantity.cleaned.isEmpty {
                detail("Количество", value: quantity.cleaned)
            }
            if let added {
                detail("Добавлено", value: added)
            }
            if item.isChecked {
                if let checked {
                    detail("Отмечено", value: checked)
                } else {
                    Text("Отмечено").font(.subheadline).foregroundStyle(palette.muted)
                }
            } else if added == nil && (item.quantity ?? "").cleaned.isEmpty {
                Text("Нет сведений о пункте").font(.subheadline).foregroundStyle(palette.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .foregroundStyle(palette.ink)
    }

    private func detail(_ title: LocalizedStringKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(palette.muted)
            Text(verbatim: value).font(.body)
        }
        .accessibilityElement(children: .combine)
    }

    private func attribution(_ name: String?, at date: Date?) -> String? {
        let time = date.map { $0.formatted(.dateTime.day().month(.abbreviated).year().hour().minute().locale(appLocale)) }
        let parts = [name, time].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
