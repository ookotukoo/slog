import Foundation

nonisolated protocol ProfileService: Sendable {
    /// `GET /user/` (контракт п. 3.2, 4).
    func fetchProfile() async throws -> UserProfile
    /// `PUT /user/` — полная замена профиля (контракт п. 3.2, 4a).
    func updateProfile(_ profile: UserProfileInput) async throws -> UserProfile
}

nonisolated struct LiveProfileService: ProfileService {
    private let client: APIClient

    init(client: APIClient) {
        self.client = client
    }

    func fetchProfile() async throws -> UserProfile {
        try await client.send(Self.fetchRequest)
    }

    func updateProfile(_ profile: UserProfileInput) async throws -> UserProfile {
        try await client.send(Self.updateRequest(profile))
    }

    static let fetchRequest = Request<UserProfile>(.get, "/user/")

    static func updateRequest(_ profile: UserProfileInput) -> Request<UserProfile> {
        Request(.put, "/user/", body: .json(profile))
    }
}
