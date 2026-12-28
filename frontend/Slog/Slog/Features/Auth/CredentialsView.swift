import SwiftUI

struct CredentialsView: View {
    @State private var vm: CredentialsVM
    @FocusState private var focusedField: CredentialsVM.Field?
    @Environment(\.dismiss) private var dismiss

    init(session: AuthSession) {
        _vm = State(initialValue: CredentialsVM(session: session))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("auth.register.credentials.step")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                AuthField(title: String(localized: "auth.field.login"), error: vm.error(for: .login)) {
                    TextField("email@example.com", text: $vm.login)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focusedField, equals: .login)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .password }
                }

                AuthField(title: String(localized: "auth.field.password"), error: vm.error(for: .password)) {
                    PasswordField(
                        placeholder: String(localized: "auth.field.password"),
                        text: $vm.password,
                        isVisible: $vm.isPasswordVisible,
                        contentType: .newPassword
                    )
                    .focused($focusedField, equals: .password)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .confirmation }
                }

                AuthField(title: String(localized: "auth.field.confirmation"), error: vm.error(for: .confirmation)) {
                    PasswordField(
                        placeholder: String(localized: "auth.field.confirmation.placeholder"),
                        text: $vm.confirmation,
                        isVisible: $vm.isPasswordVisible,
                        contentType: .newPassword
                    )
                    .focused($focusedField, equals: .confirmation)
                    .submitLabel(.continue)
                    .onSubmit(submit)
                }

                if let message = vm.serverErrorMessage {
                    InlineErrorText(message: message)
                }

                AuthPrimaryButton(title: String(localized: "auth.register.credentials.continue"), isLoading: vm.isLoading, action: submit)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("auth.register.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("common.action.cancel") { dismiss() }
                    .disabled(vm.isLoading)
            }
        }
        // Ошибка живёт в общей AuthSession — иначе после «Отмена» она всплывёт на экране входа.
        .onAppear { vm.clearServerError() }
        .onDisappear { vm.clearServerError() }
        .sensoryFeedback(.error, trigger: vm.failureCount)
    }

    private func submit() {
        focusedField = nil
        Task { await vm.submit() }
    }
}
