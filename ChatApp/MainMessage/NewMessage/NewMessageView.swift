//
//  NewMessageView.swift
//  ChatApp
//
//  Created by Sayana on 15/01/26.
//

import SwiftUI
import Combine
internal import FirebaseFirestoreInternal
import SDWebImageSwiftUI
import FirebaseAuth

class NewMessageViewViewModel : ObservableObject {
    
    @Published var users: [ChatUser] = []
    @Published var errorMsg = ""
    
    init() {
        fetchAllUser();
    }
    
    private func fetchAllUser() {
        FirebaseManager.shared.firestore.collection("users").getDocuments { documentSnapshot, error in
            if let error = error {
                self.errorMsg = "Failed to fetch users: \(error)"
                print("Failed to fetch users: \(error)")
                return
            }
            
            documentSnapshot?.documents.forEach { snapshot in
                let data = snapshot.data()
                let user = ChatUser(data: data)
                if user.uid != FirebaseManager.shared.auth.currentUser?.uid {
                    self.users.append(.init(data: data))
                }
            }
           // self.errorMsg = "Fetched Users successfully"
        }
    }
}

struct NewMessageView: View {
    
    let didSelectUser: (ChatUser) -> ()
    
    @Environment(\.dismiss) var dismiss
    @ObservedObject var vm = NewMessageViewViewModel()
    
    var body: some View {
        NavigationView {
            ScrollView {
                ForEach(vm.users) { user in
                    Button {
                        dismiss()
                        didSelectUser(user)
                    } label: {
                        HStack(spacing: 16) {
                            WebImage(url: URL(string: user.profileImgUrl))
                                .resizable()
                                .scaledToFill()
                                .frame(width: 50, height: 50)
                                .clipped()
                                .cornerRadius(50)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 50)
                                        .stroke(Color(.label), lineWidth: 2)
                                }
                            Text(user.email)
                                .foregroundStyle(Color(.label))
                            Spacer()
                        }
                        .padding(.horizontal)
                        Divider()
                            .padding(.vertical, 8)
                    }
                }
            }
            .navigationTitle("New Message")
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
        }
    }
}

#Preview {
    //NewMessageView()
}
