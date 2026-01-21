// MainMessageView.swift
// ChatApp

import SwiftUI
import FirebaseAuth
import Combine
internal import FirebaseFirestoreInternal
import SDWebImageSwiftUI
import Firebase
import FirebaseFirestore

struct RecentMessage : Codable, Identifiable {
    @DocumentID var id: String?
    let text, email: String
    let fromId, toId, profileImageUrl: String
    let timestamp: Timestamp
}

class MainMessageViewModel: ObservableObject {
    @Published var errorMsg = ""
    @Published var chatUser: ChatUser?
    @Published var recentMessages = [RecentMessage]()
    @Published var isUserLoggedOut: Bool = false
    
    init() {
        DispatchQueue.main.async {
            self.isUserLoggedOut = FirebaseManager.shared.auth.currentUser?.uid == nil
        }
        fetchCurrentUser()
        fetchRecentMessages()
    }
    
    private func fetchRecentMessages() {
        guard let uid = FirebaseManager.shared.auth.currentUser?.uid else { return }
        
        FirebaseManager.shared.firestore.collection("recent_messages")
            .document(uid)
            .collection("messages")
            .order(by: "timestamp")
            .addSnapshotListener { querySnapshot, error in
                if let error = error {
                    self.errorMsg = "Failed to listen for recent messages: \(error.localizedDescription)"
                    print("Failed to listen for recent messages: \(error.localizedDescription)")
                    return
                }
                
                querySnapshot?.documentChanges.forEach { change in
                    let docId = change.document.documentID
                    
                    if let index = self.recentMessages.firstIndex(where: { rm in
                        return rm.id == docId
                    }) {
                        self.recentMessages.remove(at: index)
                    }
                    
                    if let rm = try? change.document.data(as: RecentMessage.self) {
                        self.recentMessages.insert(rm, at: 0)
                    }
                }
            }
    }
    
    func fetchCurrentUser() {
        guard let uid = FirebaseManager.shared.auth.currentUser?.uid else {
            self.errorMsg = "Could not find firebase uid"
            return
        }
        
        FirebaseManager.shared.firestore.collection("users").document(uid).getDocument { snapshot, error in
            if let error = error {
                print("Error getting document: \(error)")
                return
            }
            
            guard let data = snapshot?.data() else { return }
            self.chatUser = .init(data: data)
        }
    }
    
    func handleSignOut() {
        isUserLoggedOut.toggle()
        try? FirebaseManager.shared.auth.signOut()
    }
}

struct MainMessageView: View {
    @State var shouldShowLogOutOption = false
    @State var shouldNavigateToChat: Bool = false
    @State var chatUser: ChatUser?
    @State var shouldShowNewMessageScreen: Bool = false
    
    @ObservedObject private var vm = MainMessageViewModel()
    
    var body: some View {
        NavigationStack {
            VStack {
                // custom navbar
                customNavBar
                msgView
            }
            .overlay(alignment: .bottom, content: {
                newMsgButton
            })
            .toolbar(.hidden)
            .navigationDestination(isPresented: $shouldNavigateToChat) {
                ChatLogView(chatUser: self.chatUser)
            }
        }
    }
    
    private var customNavBar: some View {
        HStack(spacing: 16) {
            if let urlString = vm.chatUser?.profileImgUrl, let url = URL(string: urlString), !urlString.isEmpty {
                WebImage(url: url)
                    .resizable()
                    .indicator(.activity)
                    .scaledToFill()
                    .frame(width: 50, height: 50)
                    .clipShape(Circle())
                    .shadow(radius: 5)
            } else {
                Image(systemName: "person.fill")
                    .font(.system(size: 34, weight: .heavy))
                    .clipShape(Circle())
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text("\(vm.chatUser?.email.replacingOccurrences(of: "@gmail.com", with: "", options: .regularExpression) ?? "user")")
                    .font(.system(size: 24, weight: .bold))
                
                HStack {
                    Circle()
                        .foregroundStyle(.green)
                        .frame(width: 14, height: 14)
                    Text("online")
                        .font(.system(size: 12))
                        .foregroundStyle(Color(.lightGray))
                }
            }
            
            Spacer()
            
            Button {
                shouldShowLogOutOption.toggle()
            } label: {
                Image(systemName: "gear")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Color(.label))
            }
        }
        .padding()
        .confirmationDialog("Settings", isPresented: $shouldShowLogOutOption, titleVisibility: .visible) {
            Button("Log Out", role: .destructive) {
                vm.handleSignOut()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("What do you want to do?")
        }
        .fullScreenCover(isPresented: $vm.isUserLoggedOut, onDismiss: nil) {
            LoginView(didCompleteLoginProcess: {
                self.vm.isUserLoggedOut = false
                self.vm.fetchCurrentUser()
            })
        }
    }
    
    private var msgView: some View {
        ScrollView {
            ForEach(vm.recentMessages) { recentMessage in
                VStack {
                    Button {
                        // Find the ChatUser from the recentMessage
                        let chatUserData: [String: Any] = [
                            "uid": recentMessage.fromId == FirebaseManager.shared.auth.currentUser?.uid ? recentMessage.toId : recentMessage.fromId,
                            "email": recentMessage.email,
                            "profileImageUrl": recentMessage.profileImageUrl
                        ]
                        self.chatUser = ChatUser(data: chatUserData)
                        self.shouldNavigateToChat = true
                    } label: {
                        HStack(spacing: 16) {
                            WebImage(url: URL(string: recentMessage.profileImageUrl))
                                .resizable()
                                .indicator(.activity)
                                .scaledToFill()
                                .frame(width: 64, height: 64)
                                .clipped()
                                .cornerRadius(64)
                                .overlay(RoundedRectangle(cornerRadius: 64)
                                    .stroke(Color.black, lineWidth: 1))
                                .shadow(radius: 5)
                            
                            VStack(alignment: .leading, spacing: 8) {
                                Text(recentMessage.email)
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(Color(.label))
                                    .multilineTextAlignment(.leading)
                                
                                Text(recentMessage.text)
                                    .font(.system(size: 14))
                                    .foregroundStyle(Color(.darkGray))
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(1)
                            }
                            
                            Spacer()
                            
                            Text(formatTimestamp(recentMessage.timestamp))
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Color(.gray))
                        }
                    }
                    
                    Divider()
                        .padding(.vertical, 8)
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 50)
        }
    }
    
    private var newMsgButton: some View {
        Button {
            shouldShowNewMessageScreen.toggle()
        } label: {
            HStack {
                Spacer()
                Text("+ New Message")
                    .font(.system(size: 16, weight: .bold))
                Spacer()
            }
            .foregroundStyle(.white)
            .padding(.vertical)
            .background(Color.blue)
            .clipShape(RoundedRectangle(cornerRadius: 32))
            .padding(.horizontal)
            .shadow(radius: 15)
        }
        .fullScreenCover(isPresented: $shouldShowNewMessageScreen) {
            NewMessageView(didSelectUser: { user in
                print(user.email)
                self.chatUser = user
                self.shouldNavigateToChat = true
            })
        }
    }
    
    // MARK: - Helper Functions
    private func formatTimestamp(_ timestamp: Timestamp) -> String {
        let date = timestamp.dateValue()
        let calendar = Calendar.current
        let now = Date()
        
        // Check if it's today
        if calendar.isDateInToday(date) {
            let formatter = DateFormatter()
            formatter.timeStyle = .short
            return formatter.string(from: date)
        }
        
        // Check if it's yesterday
        if calendar.isDateInYesterday(date) {
            return "Yesterday"
        }
        
        // Check if it's within the last week
        if let daysAgo = calendar.dateComponents([.day], from: date, to: now).day, daysAgo < 7 {
            let formatter = DateFormatter()
            formatter.dateFormat = "EEEE" // Day name (e.g., "Monday")
            return formatter.string(from: date)
        }
        
        // Otherwise show the date
        let formatter = DateFormatter()
        formatter.dateFormat = "dd/MM/yy"
        return formatter.string(from: date)
    }
}

#Preview {
    MainMessageView()
}
