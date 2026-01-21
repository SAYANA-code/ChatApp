import SwiftUI
import FirebaseCore
import Combine
import FirebaseAuth
import Firebase
import FirebaseFirestore
import FirebaseStorage

// MARK: - Firebase Constants
struct FirebaseConstants {
    static let fromId = "fromId"
    static let toId = "toId"
    static let text = "text"
    static let timestamp = "timestamp"
    static let profileImageUrl = "profileImageUrl"
    static let email = "email"
    static let imageUrl = "imageUrl"
}

// MARK: - Chat Message Model
struct ChatMessage: Identifiable {
    var id: String { documentId }

    let documentId: String
    let fromId: String
    let toId: String
    let text: String?
    let imageUrl: String?

    init(documentId: String, data: [String: Any]) {
        self.documentId = documentId
        self.fromId = data[FirebaseConstants.fromId] as? String ?? ""
        self.toId = data[FirebaseConstants.toId] as? String ?? ""
        self.text = data[FirebaseConstants.text] as? String
        self.imageUrl = data[FirebaseConstants.imageUrl] as? String
    }
}

// MARK: - ViewModel
class ChatLogViewModel: ObservableObject {

    let chatUser: ChatUser?

    @Published var chatText: String = ""
    @Published var errorMessage: String = ""
    @Published var chatMessages: [ChatMessage] = []
    @Published var count = 0
    @Published var isUploadingImage = false

    init(chatUser: ChatUser?) {
        self.chatUser = chatUser
        fetchMessages()
    }

    private func fetchMessages() {
        guard let fromId = FirebaseManager.shared.auth.currentUser?.uid else { return }
        guard let toId = chatUser?.uid else { return }

        FirebaseManager.shared.firestore
            .collection("messages")
            .document(fromId)
            .collection(toId)
            .order(by: FirebaseConstants.timestamp)
            .addSnapshotListener { snapshot, error in
                if let error = error {
                    self.errorMessage = error.localizedDescription
                    return
                }

                snapshot?.documentChanges.forEach { change in
                    if change.type == .added {
                        let data = change.document.data()
                        let docId = change.document.documentID
                        self.chatMessages.append(
                            ChatMessage(documentId: docId, data: data)
                        )
                    }
                }
                DispatchQueue.main.async {
                    self.count += 1
                }
            }
    }

    func handleSend() {
        guard let fromId = FirebaseManager.shared.auth.currentUser?.uid else { return }
        guard let toId = chatUser?.uid else { return }
        if chatText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }

        let messageData: [String: Any] = [
            FirebaseConstants.fromId: fromId,
            FirebaseConstants.toId: toId,
            FirebaseConstants.text: chatText,
            FirebaseConstants.timestamp: Timestamp()
        ]

        // Sender
        FirebaseManager.shared.firestore
            .collection("messages")
            .document(fromId)
            .collection(toId)
            .addDocument(data: messageData)

        // Receiver
        FirebaseManager.shared.firestore
            .collection("messages")
            .document(toId)
            .collection(fromId)
            .addDocument(data: messageData)
        
        persistRecentMessage(text: chatText)

        chatText = ""
        count += 1
    }
    
    // MARK: - Send Image
    func handleSendImage(_ image: UIImage) {
        guard let fromId = FirebaseManager.shared.auth.currentUser?.uid else { return }
        guard let toId = chatUser?.uid else { return }
        
        isUploadingImage = true
        
        // Compress and convert image to data
        guard let imageData = image.jpegData(compressionQuality: 0.5) else {
            self.errorMessage = "Failed to compress image"
            isUploadingImage = false
            return
        }
        
        // Create unique filename
        let filename = UUID().uuidString
        let storageRef = Storage.storage().reference()
        let imageRef = storageRef.child("chat_images/\(filename).jpg")
        
        // Upload image
        imageRef.putData(imageData, metadata: nil) { metadata, error in
            if let error = error {
                self.errorMessage = "Failed to upload image: \(error.localizedDescription)"
                self.isUploadingImage = false
                return
            }
            
            // Get download URL
            imageRef.downloadURL { url, error in
                if let error = error {
                    self.errorMessage = "Failed to get download URL: \(error.localizedDescription)"
                    self.isUploadingImage = false
                    return
                }
                
                guard let downloadURL = url?.absoluteString else {
                    self.isUploadingImage = false
                    return
                }
                
                // Send message with image URL
                self.sendImageMessage(imageUrl: downloadURL, fromId: fromId, toId: toId)
            }
        }
    }
    
    private func sendImageMessage(imageUrl: String, fromId: String, toId: String) {
        let messageData: [String: Any] = [
            FirebaseConstants.fromId: fromId,
            FirebaseConstants.toId: toId,
            FirebaseConstants.imageUrl: imageUrl,
            FirebaseConstants.timestamp: Timestamp()
        ]

        // Sender
        FirebaseManager.shared.firestore
            .collection("messages")
            .document(fromId)
            .collection(toId)
            .addDocument(data: messageData)

        // Receiver
        FirebaseManager.shared.firestore
            .collection("messages")
            .document(toId)
            .collection(fromId)
            .addDocument(data: messageData)
        
        persistRecentMessage(text: "📷 Photo")
        
        isUploadingImage = false
        count += 1
    }
    
    private func persistRecentMessage(text: String) {
        guard let chatUser = chatUser else { return }
        guard let fromId = FirebaseManager.shared.auth.currentUser?.uid else { return }
        let toId = chatUser.uid

        let timestamp = Timestamp()

        // MARK: - Sender recent message
        let senderDocument = FirebaseManager.shared.firestore
            .collection("recent_messages")
            .document(fromId)
            .collection("messages")
            .document(toId)

        let senderData: [String: Any] = [
            FirebaseConstants.timestamp: timestamp,
            FirebaseConstants.text: text,
            FirebaseConstants.fromId: fromId,
            FirebaseConstants.toId: toId,
            FirebaseConstants.profileImageUrl: chatUser.profileImgUrl,
            FirebaseConstants.email: chatUser.email
        ]

        senderDocument.setData(senderData) { error in
            if let error = error {
                self.errorMessage = "Failed to save sender recent message: \(error.localizedDescription)"
                return
            }
        }

        // MARK: - Receiver recent message
        let receiverDocument = FirebaseManager.shared.firestore
            .collection("recent_messages")
            .document(toId)
            .collection("messages")
            .document(fromId)

        guard let currentUser = FirebaseManager.shared.auth.currentUser else { return }

        let receiverData: [String: Any] = [
            FirebaseConstants.timestamp: timestamp,
            FirebaseConstants.text: text,
            FirebaseConstants.fromId: fromId,
            FirebaseConstants.toId: toId,
            FirebaseConstants.profileImageUrl: currentUser.photoURL?.absoluteString ?? "",
            FirebaseConstants.email: currentUser.email ?? ""
        ]

        receiverDocument.setData(receiverData) { error in
            if let error = error {
                self.errorMessage = "Failed to save receiver recent message: \(error.localizedDescription)"
                return
            }
        }
    }
}

// MARK: - Message Bubble with Image Support
struct ChatMessageBubble: View {
    let message: ChatMessage
    let isFromCurrentUser: Bool
    @State private var showFullScreenImage = false

    var body: some View {
        HStack {
            if isFromCurrentUser {
                Spacer()
                messageContent
            } else {
                messageContent
                Spacer()
            }
        }
        .fullScreenCover(isPresented: $showFullScreenImage) {
            if let imageUrl = message.imageUrl {
                FullScreenImageView(imageUrl: imageUrl, isPresented: $showFullScreenImage)
            }
        }
    }
    
    @ViewBuilder
    private var messageContent: some View {
        if let imageUrl = message.imageUrl {
            // Image message
            AsyncImage(url: URL(string: imageUrl)) { phase in
                switch phase {
                case .empty:
                    ProgressView()
                        .frame(width: 200, height: 200)
                        .background(Color.gray.opacity(0.2))
                        .cornerRadius(16)
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                        .frame(width: 200, height: 200)
                        .clipped()
                        .cornerRadius(16)
                        .onTapGesture {
                            showFullScreenImage = true
                        }
                case .failure:
                    Image(systemName: "photo.fill")
                        .frame(width: 200, height: 200)
                        .background(Color.gray.opacity(0.2))
                        .cornerRadius(16)
                @unknown default:
                    EmptyView()
                }
            }
        } else if let text = message.text, !text.isEmpty {
            // Text message
            Text(text)
                .padding(12)
                .background(isFromCurrentUser ? Color.blue : Color.white)
                .foregroundColor(isFromCurrentUser ? .white : .black)
                .cornerRadius(16)
        }
    }
}

// MARK: - Full Screen Image View
struct FullScreenImageView: View {
    let imageUrl: String
    @Binding var isPresented: Bool
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            VStack {
                HStack {
                    Spacer()
                    Button {
                        isPresented = false
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(.white)
                            .padding()
                            .background(Color.black.opacity(0.5))
                            .clipShape(Circle())
                    }
                    .padding()
                }
                
                Spacer()
                
                AsyncImage(url: URL(string: imageUrl)) { phase in
                    switch phase {
                    case .empty:
                        ProgressView()
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFit()
                    case .failure:
                        Image(systemName: "photo.fill")
                            .font(.system(size: 60))
                            .foregroundColor(.white)
                    @unknown default:
                        EmptyView()
                    }
                }
                
                Spacer()
            }
        }
    }
}

// MARK: - Chat Log View
struct ChatLogView: View {
    let chatUser: ChatUser?
    @ObservedObject var vm: ChatLogViewModel
    @FocusState private var isFocused: Bool
    @State private var selectedImage: UIImage? = nil
    @State private var showPicker: Bool = false
    
    static let emptyScrollToString = "Empty"

    init(chatUser: ChatUser?) {
        self.chatUser = chatUser
        self.vm = ChatLogViewModel(chatUser: chatUser)
    }

    var body: some View {
        VStack(spacing: 0) {
            // MARK: Messages
            ScrollView {
                ScrollViewReader { scrollViewProxy in
                    VStack(spacing: 12) {
                        if vm.chatMessages.isEmpty {
                            emptyStateView
                        } else {
                            VStack {
                                ForEach(vm.chatMessages) { message in
                                    ChatMessageBubble(
                                        message: message,
                                        isFromCurrentUser:
                                            message.fromId ==
                                            FirebaseManager.shared.auth.currentUser?.uid
                                    )
                                }
                                HStack { Spacer() }
                                    .id(Self.emptyScrollToString)
                            }
                            .onReceive(vm.$count) { _ in
                                withAnimation(.easeOut(duration: 0.5)) {
                                    scrollViewProxy.scrollTo(Self.emptyScrollToString, anchor: .bottom)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal)
                    .padding(.top, 8)
                }
            }
            .scrollIndicators(.hidden)
            .background(Color(.systemGroupedBackground))

            // MARK: Input Bar
            inputSection
        }
        .navigationTitle(
            chatUser?.email
                .replacingOccurrences(of: "@gmail.com", with: "") ?? "Chat"
        )
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if vm.isUploadingImage {
                ZStack {
                    Color.black.opacity(0.3)
                        .ignoresSafeArea()
                    
                    VStack(spacing: 16) {
                        ProgressView()
                            .scaleEffect(1.5)
                        Text("Uploading image...")
                            .foregroundColor(.white)
                            .font(.headline)
                    }
                    .padding(30)
                    .background(Color(.systemBackground))
                    .cornerRadius(16)
                }
            }
        }
    }

    // MARK: - Input Section
    private var inputSection: some View {
        VStack(spacing: 0) {
            // Selected Image Preview
            if let selectedImage = selectedImage {
                HStack(spacing: 10) {
                    Image(uiImage: selectedImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 80, height: 80)
                        .cornerRadius(8)
                    
                    Spacer()
                    
                    Button {
                        vm.handleSendImage(selectedImage)
                        self.selectedImage = nil
                    } label: {
                        Image(systemName: "paperplane.fill")
                            .foregroundColor(.white)
                            .rotationEffect(.degrees(45))
                            .padding(10)
                            .background(Color.green)
                            .clipShape(Circle())
                    }
                    
                    Button {
                        self.selectedImage = nil
                    } label: {
                        Image(systemName: "xmark")
                            .foregroundColor(.white)
                            .padding(10)
                            .background(Color.red)
                            .clipShape(Circle())
                    }
                }
                .padding()
                .background(Color(.secondarySystemBackground))
            }
            
            HStack(spacing: 10) {
                Button {
                    showPicker.toggle()
                } label: {
                    Image(systemName: "photo.on.rectangle")
                        .font(.system(size: 22))
                        .foregroundColor(.gray)
                }
                .sheet(isPresented: $showPicker) {
                    ImagePicker(image: $selectedImage)
                }

                ZStack(alignment: .leading) {
                    if vm.chatText.isEmpty {
                        Text("Message...")
                            .foregroundColor(.gray)
                            .padding(.leading, 10)
                    }

                    TextEditor(text: $vm.chatText)
                        .frame(height: 36)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 8)
                        .background(Color.clear)
                        .scrollContentBackground(.hidden)
                        .focused($isFocused)
                }
                .background(Color(.secondarySystemBackground))
                .cornerRadius(18)

                Button {
                    vm.handleSend()
                    isFocused = false
                } label: {
                    Image(systemName: "paperplane.fill")
                        .foregroundColor(.white)
                        .rotationEffect(.degrees(45))
                        .padding(10)
                        .background(Color.blue)
                        .clipShape(Circle())
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial)
            .shadow(color: .black.opacity(0.05), radius: 5, y: -2)
        }
    }

    // MARK: - Empty State
    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Image(systemName: "message")
                .font(.system(size: 40))
                .foregroundColor(.gray)

            Text("No messages yet")
                .font(.headline)
                .foregroundColor(.gray)

            Text("Start the conversation 👋")
                .font(.subheadline)
                .foregroundColor(.gray.opacity(0.8))
        }
        .padding(.top, 120)
    }
}

// MARK: - Preview
#Preview {
    NavigationStack {
        ChatLogView(
            chatUser: .init(
                data: [
                    "uid": "xT6HhF1vYgW4qE4HaqnRFQsO1wj1",
                    "email": "abc3@gmail.com"
                ]
            )
        )
    }
}
