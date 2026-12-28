import SwiftUI

/// Точка входа из настроек: достаёт общий `APIClient` из окружения и создаёт VM.
struct ProfileView: View {
    let session: AuthSession

    @Environment(\.apiClient) private var apiClient
    @State private var vm: ProfileVM?

    var body: some View {
        Group {
            if let vm {
                ProfileContentView(vm: vm, login: session.login)
            } else if apiClient == nil {
                EmptyStateView(
                    systemImage: "exclamationmark.triangle",
                    title: String(localized: "common.error.load_failed"),
                    subtitle: String(localized: "common.error.network_init_failed")
                )
            } else {
                LoadingView()
            }
        }
        .navigationTitle("profile.title")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard vm == nil, let apiClient else { return }
            let model = ProfileVM(
                service: LiveProfileService(client: apiClient),
                onProfileUpdated: { [weak session] user in session?.replaceCurrentUser(user) }
            )
            vm = model
            await model.load()
        }
    }
}

private struct ProfileContentView: View {
    @Bindable var vm: ProfileVM
    let login: String

    var body: some View {
        switch vm.state {
        case .idle, .loading:
            LoadingView()
        case .error(let error):
            ErrorView(error: error) { Task { await vm.retry() } }
        case .empty:
            // GET /user/ не бывает пустым: профиль либо есть, либо 404 (→ .error).
            ErrorView(error: .notFound("")) { Task { await vm.retry() } }
        case .loaded(let profile):
            if vm.isEditing {
                ProfileEditView(vm: vm)
            } else {
                ProfileDetails(vm: vm, profile: profile, login: login)
            }
        }
    }
}

private struct ProfileDetails: View {
    let vm: ProfileVM
    let profile: UserProfile
    let login: String

    var body: some View {
        List {
            Section {
                ProfileHeaderView(user: profile, login: login)
            }
            Section {
                LabeledContent(
                    "profile.field.weight",
                    value: String(localized: "profile.value.weight", defaultValue: "\(profile.weight)")
                )
                LabeledContent(
                    "profile.field.height",
                    value: String(localized: "profile.value.height", defaultValue: "\(profile.height)")
                )
                LabeledContent("profile.field.birth_date", value: vm.birthDateText(for: profile))
                LabeledContent("profile.field.gender", value: ProfileFormat.gender(profile.gender))
            }
            .frame(minHeight: Theme.Size.minTapTarget)
        }
        .listStyle(.insetGrouped)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("profile.action.edit") { vm.startEditing() }
            }
        }
    }
}

enum ProfileFormat {
    static func gender(_ gender: Gender) -> String {
        switch gender {
        case .male: String(localized: "profile.gender.male")
        case .female: String(localized: "profile.gender.female")
        case .unknown: String(localized: "profile.gender.unknown")
        }
    }
}
