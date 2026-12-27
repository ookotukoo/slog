import SwiftUI

struct ProfileEditView: View {
    @Bindable var vm: ProfileVM
    @FocusState private var focusedField: ProfileForm.Field?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                AuthField(title: "Имя", error: vm.error(for: .name)) {
                    TextField("Имя", text: $vm.form.name)
                        .textContentType(.givenName)
                        .focused($focusedField, equals: .name)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .lastName }
                }

                AuthField(title: "Фамилия (необязательно)", error: vm.error(for: .lastName)) {
                    TextField("Фамилия", text: $vm.form.lastName)
                        .textContentType(.familyName)
                        .focused($focusedField, equals: .lastName)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .weight }
                }

                HStack(alignment: .top, spacing: Theme.Spacing.s) {
                    AuthField(title: "Вес", error: vm.error(for: .weight)) {
                        // В контракте вес профиля — целое число кг, поэтому .numberPad, а не .decimalPad.
                        numberInput(text: $vm.form.weight, unit: "кг", field: .weight)
                    }
                    AuthField(title: "Рост", error: vm.error(for: .height)) {
                        numberInput(text: $vm.form.height, unit: "см", field: .height)
                    }
                }

                AuthField(title: "Дата рождения", error: vm.error(for: .birthDate)) {
                    DatePicker("Дата рождения", selection: $vm.form.birthDate, in: ...Date.now, displayedComponents: .date)
                        .labelsHidden()
                        .environment(\.locale, AppLocale.current)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Пол")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Picker("Пол", selection: $vm.form.gender) {
                        Text("Мужской").tag(Gender.male)
                        Text("Женский").tag(Gender.female)
                    }
                    .pickerStyle(.segmented)
                    .frame(minHeight: Theme.Size.minTapTarget)
                    if let error = vm.error(for: .gender) {
                        InlineFieldError(message: error)
                    }
                }

                if let error = vm.saveError {
                    InlineFieldError(message: error.message)
                }

                AuthPrimaryButton(title: "Сохранить", isLoading: vm.isSaving, action: save)
                    .disabled(!vm.canSave)
            }
            .padding(.horizontal, Theme.Spacing.l - Theme.Spacing.xxs)
            .padding(.vertical, Theme.Spacing.l)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Редактирование")
        // Несохранённый черновик не должен теряться свайпом назад — выход только через «Отмена».
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Отмена") {
                    focusedField = nil
                    vm.cancelEditing()
                }
                .disabled(vm.isSaving)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Сохранить", action: save)
                    .disabled(!vm.canSave)
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Готово") { focusedField = nil }
            }
        }
    }

    private func numberInput(text: Binding<String>, unit: String, field: ProfileForm.Field) -> some View {
        HStack(spacing: 6) {
            TextField("0", text: text)
                .keyboardType(.numberPad)
                .font(.title2.monospacedDigit())
                .focused($focusedField, equals: field)
            Text(unit)
                .foregroundStyle(.secondary)
        }
    }

    private func save() {
        focusedField = nil
        Task {
            if await vm.save() {
                HapticEngine.success()
            } else if vm.saveError != nil {
                HapticEngine.error()
            }
        }
    }
}
