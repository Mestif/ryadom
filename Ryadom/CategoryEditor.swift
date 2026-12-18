import SwiftUI

/// Creates a category, or renames an existing one and changes its icon.
struct CategoryEditor: View {
    @Environment(\.appPalette) private var palette
    @Environment(FamilyStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool
    /// The colour swatches grow with the text, up to half as large again.
    @ScaledMetric(relativeTo: .body) private var swatchSize: CGFloat = 38
    @State private var name: String
    @State private var icon: String
    @State private var style: Category?
    @State private var confirmingDelete = false
    private let editing: ExpenseCategory?
    /// A new category goes to the expense or the income form; an edited one stays where it is.
    private let income: Bool
    let onSave: (String) -> Void
    /// Called with the id once the family's own category is gone; its operations are in «Другое» by then.
    let onDelete: (String) -> Void

    init(editing category: ExpenseCategory? = nil, kind: EntryKind = .expense, onSave: @escaping (String) -> Void = { _ in },
         onDelete: @escaping (String) -> Void = { _ in }) {
        editing = category
        income = category?.isIncome ?? (kind == .income)
        self.onSave = onSave
        self.onDelete = onDelete
        _name = State(initialValue: category?.title ?? "")
        _icon = State(initialValue: category?.displayIcon ?? "tag")
        _style = State(initialValue: category?.style)
    }

    /// A new category starts with the next tone in turn until the family picks one.
    private var chosenStyle: Category { style ?? store.nextCategoryStyle }

    private var duplicateName: Bool {
        !name.cleaned.isEmpty && store.categoryNameExists(name, excluding: editing?.id, income: income)
    }

    private var unchanged: Bool {
        guard let editing else { return false }
        return name.cleaned == editing.title && icon == editing.displayIcon && chosenStyle == editing.style
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    nameField
                    colorPicker
                    IconPicker(selection: $icon, identifierPrefix: "category") { nameFocused = false }
                    deleteButton
                }
                .padding(18)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(palette.paper.ignoresSafeArea())
            .foregroundStyle(palette.ink)
            .navigationTitle(editing == nil ? "Новая категория" : "Изменить категорию")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(editing == nil ? "Создать" : "Сохранить", action: save)
                        .disabled(name.cleaned.isEmpty || duplicateName || unchanged)
                        .accessibilityIdentifier("save-category")
                }
            }
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                SymbolTile(symbol: icon, color: chosenStyle.tint(in: palette), size: 44)
                TextField("Название категории", text: $name)
                    .focused($nameFocused)
                    .submitLabel(.done)
                    .onSubmit { nameFocused = false }
                    .accessibilityIdentifier("category-name")
            }
            .padding(10)
            .modifier(Card())
            if duplicateName {
                Text("Категория с таким названием уже есть.")
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
            }
        }
    }

    private var colorPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Цвет")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            let swatch = min(swatchSize, 57)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: swatch + 8), spacing: 8)], spacing: 8) {
                ForEach(Category.allCases) { tone in
                    let selected = chosenStyle == tone
                    Button {
                        style = tone
                        nameFocused = false
                    } label: {
                        Circle()
                            .fill(tone.tint(in: palette))
                            .overlay { Circle().strokeBorder(tone.chartColor(in: palette), lineWidth: 2) }
                            .overlay {
                                if selected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: swatch * 0.4, weight: .bold))
                                        .foregroundStyle(palette.ink)
                                }
                            }
                            .frame(width: swatch, height: swatch)
                            .padding(3)
                            .overlay {
                                if selected { Circle().strokeBorder(palette.action, lineWidth: 2) }
                            }
                            .frame(maxWidth: .infinity, minHeight: swatch + 8)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tone.colorName)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("category-color-\(tone.rawValue)")
                }
            }
        }
    }

    /// «Удалить категорию» under the form, for every category but «Другое» and one already hidden.
    @ViewBuilder private var deleteButton: some View {
        if let editing, store.canDeleteCategory(editing.id), !store.isExpenseCategoryHidden(editing.id) {
            let count = store.operationCount(inCategory: editing.id)
            Button(role: .destructive) {
                nameFocused = false
                // The family's own category with nothing in it simply goes.
                if !editing.isBuiltIn && count == 0 { delete(editing) } else { confirmingDelete = true }
            } label: {
                Label("Удалить категорию", systemImage: "trash")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.red)
            .padding(.top, 6)
            .accessibilityIdentifier("delete-category")
            .confirmationDialog(Text("Удалить категорию «\(editing.title)»?"), isPresented: $confirmingDelete,
                                titleVisibility: .visible) {
                Button("Удалить категорию", role: .destructive) { delete(editing) }
                    .accessibilityIdentifier("confirm-delete-category")
                Button("Отмена", role: .cancel) {}
            } message: {
                if editing.isBuiltIn {
                    Text(income ? "Категория скроется из формы дохода, доходы останутся в ней. Вернуть её можно в «Категориях»."
                                : "Категория скроется из форм, операции останутся в ней. Вернуть её можно в «Категориях расходов».")
                } else if income {
                    Text("У категории \(count) операций. Они перейдут в «Прочие доходы».")
                } else {
                    Text("У категории \(count) операций. Они перейдут в «Другое».")
                }
            }
        }
    }

    private func delete(_ category: ExpenseCategory) {
        store.deleteCategory(category.id)
        if !category.isBuiltIn { onDelete(category.id) }
        dismiss()
    }

    private func save() {
        if let editing {
            guard store.updateCategory(editing.id, name: name, icon: icon, style: chosenStyle) else { return }
            onSave(editing.id)
        } else {
            guard let id = store.addCategory(name: name, icon: icon, style: chosenStyle, kind: income ? .income : .expense) else { return }
            onSave(id)
        }
        dismiss()
    }
}

/// All expense categories with their icons, opened from Settings to tidy them up; with «Учитывать доходы» also the
/// income categories, behind «Расходы / Доходы».
struct CategoriesPage: View {
    @Environment(\.appPalette) private var palette
    @Environment(FamilyStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage(EntryCategoryOrder.preferenceKey) private var sortsCategoriesByFrequency = true
    @State private var editing: ExpenseCategory?
    @State private var creating = false
    @State private var kind: EntryKind = .expense

    private var showsIncome: Bool { store.includesIncome && kind == .income }

    var body: some View {
        let counts = store.entryCountsByCategory
        List {
            Section {
                if store.includesIncome {
                    let picker = Picker("Категории", selection: $kind) {
                        Text("Расходы").tag(EntryKind.expense)
                        Text("Доходы").tag(EntryKind.income)
                    }
                    .accessibilityIdentifier("categories-kind")
                    .listRowBackground(palette.card)
                    if dynamicTypeSize.isAccessibilitySize { picker.pickerStyle(.menu) } else { picker.pickerStyle(.segmented) }
                }
                Toggle("Сортировать по частоте", isOn: $sortsCategoriesByFrequency)
                    .accessibilityIdentifier("sort-entry-categories-by-frequency")
                    .listRowBackground(palette.card)
            }
            Section {
                ForEach(showsIncome ? store.incomeCategories : store.categories) { category in
                    categoryRow(category, count: counts[category.id] ?? 0)
                        .listRowBackground(palette.card)
                }
            } footer: {
                Text("Название, цвет и иконка меняются у всех операций этой категории и у всей семьи.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(palette.paper.ignoresSafeArea())
        .foregroundStyle(palette.ink)
        .navigationTitle(showsIncome ? "Категории доходов" : "Категории расходов")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { creating = true } label: { Label("Новая категория", systemImage: "plus") }
                    .accessibilityIdentifier("categories-new")
            }
        }
        .sheet(item: $editing) { CategoryEditor(editing: $0) }
        .sheet(isPresented: $creating) { CategoryEditor(kind: showsIncome ? .income : .expense) }
    }

    private func categoryRow(_ category: ExpenseCategory, count: Int) -> some View {
        let hidden = store.isExpenseCategoryHidden(category.id)
        return HStack(spacing: 4) {
            Button { editing = category } label: {
                HStack(spacing: 12) {
                    SymbolTile(symbol: category.displayIcon, color: category.style.tint(in: palette))
                        .hiddenAtAccessibilitySizes()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(category.title).font(.body.weight(.medium))
                        Text("Операций · \(count)").font(.caption).foregroundStyle(palette.muted)
                        if hidden { Text("Скрыта в формах").font(.caption).foregroundStyle(palette.muted) }
                    }
                    Spacer(minLength: 4)
                    // The whole row opens the editor; at accessibility sizes the pencil gives its width to the name.
                    Image(systemName: "pencil").foregroundStyle(palette.muted).accessibilityHidden(true)
                        .hiddenAtAccessibilitySizes()
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Изменить название, цвет и иконку")
            .accessibilityIdentifier("edit-category-\(category.id)")
            if category.isBuiltIn, category.id != IncomeCategory.other.rawValue {
                Button {
                    store.setExpenseCategoryVisibility([category.id: hidden])
                } label: {
                    Image(systemName: hidden ? "eye.slash" : "eye")
                        // Stops growing with the text so «Здоровье» is not broken in two at AX5.
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(hidden ? "Показать категорию" : "Скрыть категорию")
                .accessibilityIdentifier("visibility-category-\(category.id)")
            }
        }
    }
}
