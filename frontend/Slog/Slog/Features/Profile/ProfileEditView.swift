import SwiftUI

struct ProfileEditView: View {
    @Bindable var vm: ProfileVM
    @FocusState private var focusedField: ProfileForm.Field?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                AuthField(title: String(localized: "profile.field.name"), error: vm.error(for: .name)) {
                    TextField("profile.field.name", text: $vm.form.name)
                        .textContentType(.givenName)
                        .focused($focusedField, equals: .name)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .lastName }
                }

                AuthField(title: String(localized: "profile.field.last_name.optional"), error: vm.error(for: .lastName)) {
                    TextField("profile.field.last_name", text: $vm.form.lastName)
                        .textContentType(.familyName)
                        .focused($focusedField, equals: .lastName)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .weight }
                }

                HStack(alignment: .top, spacing: Theme.Spacing.s) {
                    AuthField(title: String(localized: "profile.field.weight"), error: vm.error(for: .weight)) {
                        // В контракте вес профиля — целое число кг, поэтому .numberPad, а не .decimalPad.
                        numberInput(text: $vm.form.weight, unit: String(localized: "profile.unit.kg"), field: .weight)
                    }
                    AuthField(title: String(localized: "profile.field.height"), error: vm.error(for: .height)) {
                        numberInput(text: $vm.form.height, unit: String(localized: "profile.unit.cm"), field: .height)
                    }
                }

                AuthField(title: String(localized: "profile.field.birth_date"), error: vm.error(for: .birthDate)) {
                    DatePicker("profile.field.birth_date", selection: $vm.form.birthDate, in: ...Date.now, displayedComponents: .date)
                        .labelsHidden()
                        .environment(\.locale, AppLocale.current)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("profile.field.gender")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Picker("profile.field.gender", selection: $vm.form.gender) {
                        Text("profile.gender.male").tag(Gender.male)
                        Text("profile.gender.female").tag(Gender.female)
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

                AuthPrimaryButton(title: String(localized: "common.action.save"), isLoading: vm.isSaving, action: save)
                    .disabled(!vm.canSave)
            }
            .padding(.horizontal, Theme.Spacing.l - Theme.Spacing.xxs)
            .padding(.vertical, Theme.Spacing.l)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("profile.edit.title")
        // Несохранённый черновик не должен теряться свайпом назад — выход только через «Отмена».
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("common.action.cancel") {
                    focusedField = nil
                    vm.cancelEditing()
                }
                .disabled(vm.isSaving)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("common.action.save", action: save)
                    .disabled(!vm.canSave)
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("common.keyboard.done") { focusedField = nil }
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
