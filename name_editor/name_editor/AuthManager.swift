import Foundation
import Observation
import AuthenticationServices

enum AuthState {
    case signedIn(userID: String, name: String?)
    case guest
}

@Observable
class AuthManager {
    var authState: AuthState = .guest

    private let userIDKey = "appleUserID"
    private let userNameKey = "appleUserName"

    init() {
        restore()
    }

    private func restore() {
        guard let userID = UserDefaults.standard.string(forKey: userIDKey) else {
            authState = .guest
            return
        }
        let provider = ASAuthorizationAppleIDProvider()
        provider.getCredentialState(forUserID: userID) { [weak self] state, _ in
            DispatchQueue.main.async {
                switch state {
                case .authorized:
                    let name = UserDefaults.standard.string(forKey: self?.userNameKey ?? "")
                    self?.authState = .signedIn(userID: userID, name: name)
                default:
                    self?.authState = .guest
                }
            }
        }
    }

    func handleSignIn(result: Result<ASAuthorization, Error>) {
        switch result {
        case .success(let auth):
            guard let credential = auth.credential as? ASAuthorizationAppleIDCredential else { return }
            let userID = credential.user
            let nameParts = [credential.fullName?.givenName, credential.fullName?.familyName]
                .compactMap { $0 }
                .joined(separator: " ")
            let name = nameParts.isEmpty ? nil : nameParts

            UserDefaults.standard.set(userID, forKey: userIDKey)
            if let name { UserDefaults.standard.set(name, forKey: userNameKey) }
            authState = .signedIn(userID: userID, name: name)

        case .failure:
            break
        }
    }

    func signOut() {
        UserDefaults.standard.removeObject(forKey: userIDKey)
        UserDefaults.standard.removeObject(forKey: userNameKey)
        authState = .guest
    }

    func deleteAccount(clearing store: CategoryStore) {
        UserDefaults.standard.removeObject(forKey: userIDKey)
        UserDefaults.standard.removeObject(forKey: userNameKey)
        store.resetAll()
        authState = .guest
    }
}
