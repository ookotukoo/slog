import SwiftUI

struct LoginView: View {
    @State private var vm: LoginVM
    @State private var isRegisterPresented = false
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case login, password
    }

    init(session: AuthSession) {
        _vm = State(initialValue: LoginVM(session: session))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Slog")
                        .font(.largeTitle.bold())
                    Text("Дневник тренировок")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 8)

                    AuthField(title: "Логин", error: nil) {
                        TextField("email@example.com", text: $vm.login)
                            .textContentType(.username)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focusedField, equals: .login)
                            .submitLabel(.next)
                            .onSubmit { focusedField = .password }
                    }

                    AuthField(title: "Пароль", error: vm.errorMessage) {
                        PasswordField(
                            placeholder: "Пароль",
                            text: $vm.password,
                            isVisible: $vm.isPasswordVisible,
                            contentType: .password
                        )
                        .focused($focusedField, equals: .password)
                        .submitLabel(.go)
                        .onSubmit(submit)
                    }

                    Button(action: submit) {
                        ZStack {
                            Text("Войти").opacity(vm.isLoading ? 0 : 1)
                            if vm.isLoading {
                                ProgressView()
                            }
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!vm.canSubmit)

                    Button("Зарегистрироваться") { isRegisterPresented = true }
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 32)
            }
            .scrollDismissesKeyboard(.interactively)
            // Прерванная регистрация открывает онбординг сама, без тапа.
            .fullScreenCover(isPresented: Binding(
                get: { isRegisterPresented || vm.session.needsProfileSetup },
                set: { isRegisterPresented = $0 }
            )) {
                RegisterFlow(session: vm.session)
            }
            .onChange(of: vm.login) { vm.clearError() }
            .onChange(of: vm.password) { vm.clearError() }
            .sensoryFeedback(.error, trigger: vm.failureCount)
        }
    }

    private func submit() {
        guard vm.canSubmit else { return }
        focusedField = nil
        Task { await vm.submit() }
    }
}

#Preview {
    LoginView(session: .live())
}
