import Foundation

struct ChatUser: Identifiable {
    let id: String
    let uid: String
    let email: String
    let profileImgUrl: String

    init(data: [String: Any]) {
        self.uid = data["uid"] as? String ?? ""
        self.email = data["email"] as? String ?? ""
        self.profileImgUrl = data["profileImageUrl"] as? String ?? ""
        self.id = uid
    }
}
