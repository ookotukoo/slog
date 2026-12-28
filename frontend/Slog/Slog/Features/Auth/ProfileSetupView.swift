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
                Text("auth.register.profile.step")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                AuthField(title: String(localized: "profile.field.name"), error: vm.error(for: .name)) {
                    TextField("profile.field.name", text: $vm.name)
                        .textContentType(.givenName)
                        .focused($focusedField, equals: .name)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .lastName }
                }

                AuthField(title: String(localized: "profile.field.last_name.optional"), error: vm.error(for: .lastName)) {
                    TextField("profile.field.last_name", text: $vm.lastName)
                        .textContentType(.familyName)
                        .focused($focusedField, equals: .lastName)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .weight }
                }

                HStack(alignment: .top, spacing: 12) {
                    AuthField(title: String(localized: "profile.field.weight"), error: vm.error(for: .weight)) {
                        numberInput(text: $vm.weight, unit: String(localized: "profile.unit.kg"), field: .weight)
                    }
                    AuthField(title: String(localized: "profile.field.height"), error: vm.error(for: .height)) {
                        numberInput(text: $vm.height, unit: String(localized: "profile.unit.cm"), field: .height)
                    }
                }

                AuthField(title: String(localized: "profile.field.birth_date"), error: vm.error(for: .birthDate)) {
                    DatePicker("profile.field.birth_date", selection: $vm.birthDate, in: ...Date.now, displayedComponents: .date)
                        .labelsHidden()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("profile.field.gender")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Picker("profile.field.gender", selection: $vm.gender) {
                        Text("profile.gender.male").tag(Gender.male)
                        Text("profile.gender.female").tag(Gender.female)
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

                AuthPrimaryButton(title: String(localized: "auth.register.profile.submit"), isLoading: vm.isLoading, action: submit)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("auth.register.profile.title")
        .navigationBarTitleDisplayMode(.inline)
        // Учётка уже создана — назад к шагу 1 идти незачем, выход только через «Выйти».
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("auth.register.profile.sign_out") { isCancelConfirmationPresented = true }
                    .disabled(vm.isLoading)
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("common.keyboard.done") { focusedField = nil }
            }
        }
        .confirmationDialog(
            "auth.register.profile.sign_out.confirm.title",
            isPresented: $isCancelConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("auth.register.profile.sign_out", role: .destructive) {
                Task { await vm.cancel() }
            }
        } message: {
            Text("auth.register.profile.sign_out.confirm.message")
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
