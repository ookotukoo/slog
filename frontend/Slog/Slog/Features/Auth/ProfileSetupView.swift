import SwiftUI

struct ProfileSetupView: View {
    @State private var vm: ProfileSetupVM
    @State private var isCancelConfirmationPresented = false
    @FocusState private var focusedField: ProfileSetupVM.Field?

    init(session: AuthSession) {
        _vm = State(initialValue: ProfileSetupVM(session: session))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Шаг 2 из 2")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                AuthField(title: "Имя", error: vm.error(for: .name)) {
                    TextField("Имя", text: $vm.name)
                        .textContentType(.givenName)
                        .focused($focusedField, equals: .name)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .lastName }
                }

                AuthField(title: "Фамилия (необязательно)", error: vm.error(for: .lastName)) {
                    TextField("Фамилия", text: $vm.lastName)
                        .textContentType(.familyName)
                        .focused($focusedField, equals: .lastName)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .weight }
                }

                HStack(alignment: .top, spacing: 12) {
                    AuthField(title: "Вес", error: vm.error(for: .weight)) {
                        numberInput(text: $vm.weight, unit: "кг", field: .weight)
                    }
                    AuthField(title: "Рост", error: vm.error(for: .height)) {
                        numberInput(text: $vm.height, unit: "см", field: .height)
                    }
                }

                AuthField(title: "Дата рождения", error: vm.error(for: .birthDate)) {
                    DatePicker("Дата рождения", selection: $vm.birthDate, in: ...Date.now, displayedComponents: .date)
                        .labelsHidden()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Пол")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Picker("Пол", selection: $vm.gender) {
                        Text("Мужской").tag(Gender.male)
                        Text("Женский").tag(Gender.female)
                    }
                    .pickerStyle(.segmented)
                    .frame(minHeight: 44)
                    if let error = vm.error(for: .gender) {
                        InlineErrorText(message: error)
                    }
                }

                if let message = vm.serverErrorMessage {
                    InlineErrorText(message: message)
                }

                AuthPrimaryButton(title: "Готово", isLoading: vm.isLoading, action: submit)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Профиль")
        .navigationBarTitleDisplayMode(.inline)
        // Учётка уже создана — назад к шагу 1 идти незачем, выход только через «Выйти».
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Выйти") { isCancelConfirmationPresented = true }
                    .disabled(vm.isLoading)
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Готово") { focusedField = nil }
            }
        }
        .confirmationDialog(
            "Выйти без заполнения профиля?",
            isPresented: $isCancelConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("Выйти", role: .destructive) {
                Task { await vm.cancel() }
            }
        } message: {
            Text("Учётная запись сохранится. Войдите с тем же логином и паролем, чтобы заполнить профиль.")
        }
        .onAppear { vm.clearServerError() }
        .sensoryFeedback(.error, trigger: vm.failureCount)
    }

    private func numberInput(text: Binding<String>, unit: String, field: ProfileSetupVM.Field) -> some View {
        HStack(spacing: 6) {
            TextField("0", text: text)
                .keyboardType(.numberPad)
                .font(.title2.monospacedDigit())
                .focused($focusedField, equals: field)
            Text(unit)
                .foregroundStyle(.secondary)
        }
    }

    private func submit() {
        focusedField = nil
        Task { await vm.submit() }
    }
}
