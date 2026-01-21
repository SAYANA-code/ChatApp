//
//  ContentView.swift
//  ChatApp
//
//  Created by Sayana on 08/01/26.
//

import SwiftUI
import Firebase
import FirebaseAuth
import FirebaseStorage

struct LoginView: View {
    
    let didCompleteLoginProcess : () -> ()
    @Environment(\.dismiss) var dismiss
    
    @State private var isLoginMode: Bool = false
    @State private var email: String = ""
    @State private var password: String = ""
    @State private var selectedImage: UIImage? = nil
    @State private var showPicker = false
    @State private var loginStatusMsg = ""
    
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker(selection: $isLoginMode) {
                        Text("Login")
                            .tag(true)
                        Text("Create Account")
                            .tag(false)
                    } label: {
                        Text("Picker is here")
                    }
                    .pickerStyle(.segmented)
                    .padding()
                    
                    if !isLoginMode {
                        Button {
                            showPicker.toggle()
                        } label: {
                            if let img = selectedImage {
                                Image(uiImage: img)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 150, height: 150)
                                                .clipShape(Circle())
                                                .background{
                                                    Circle()
                                                        .frame(width: 160, height: 160)
                                                        .foregroundStyle(Color(.black))
                                                        .clipShape(Circle().stroke(style: .init(lineWidth: 10)))
                                                }
                                        }
                            else {
                                Image(systemName: "person.fill")
                                    .font(.system(size: 100))
                                    .foregroundStyle(Color(.black))
                                    .background{
                                        Circle()
                                            .frame(width: 150, height: 150)
                                            .foregroundStyle(Color(.black))
                                            .clipShape(Circle().stroke(style: .init(lineWidth: 5)))
                                    }
                            }
                        }
                        .sheet(isPresented: $showPicker) {
                                        ImagePicker(image: $selectedImage)
                                    }
                        .padding(.vertical, 30)
                    }

                    TextField("Email", text: $email)
                        .keyboardType(.emailAddress)
                        .autocapitalization(.none)
                        .padding(12)
                        .background(Color(.white))
                        .cornerRadius(8)
                        .padding(.horizontal)
                    SecureField("Password", text: $password)
                        .padding(12)
                        .background(Color(.white))
                        .cornerRadius(8)
                        .padding(.horizontal)
                    .padding(EdgeInsets(top: 0, leading: 0, bottom: 40, trailing: 0))
                    
                    //Spacer()
                    
                    Button {
                        handleAction()
                    } label: {
                        Text(isLoginMode ? "Log In" : "Create account")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .padding()
                            .frame(maxWidth: .infinity)
                            .background(Color.blue)
                            .cornerRadius(10)
                            .padding(.horizontal)

                    }
                    Text(self.loginStatusMsg)
                        .foregroundStyle(Color.red)
                }

            }
            .navigationTitle(isLoginMode ? "Log In" : "Create Account")
            .background(Color.secondary.opacity(0.1))
        }
    }
    
    private func handleAction() {
        if isLoginMode {
            loginUser()
        } else {
            createNewAccount()
        }
    }
    
    private func loginUser() {
        FirebaseManager.shared.auth.signIn(withEmail: email, password: password) { authResult, error in
            if let error = error {
                print("Error signing in: \(error.localizedDescription)")
                self.loginStatusMsg = "Error signing in: \(error.localizedDescription)"
                return
            } else {
                print("Successfully logged in")
                self.loginStatusMsg = "Successfully logged in"
                
                self.didCompleteLoginProcess()
                dismiss()
            }
        }
    }
    
    private func createNewAccount() {
        if self.selectedImage == nil {
            self.loginStatusMsg = "You must select an avatar image"
            return
        }
        FirebaseManager.shared.auth.createUser(withEmail: email, password: password) { authResult, error in
            if let error = error {
                print("Error creating user: \(error.localizedDescription)")
                self.loginStatusMsg = "Error creating user: \(error.localizedDescription)"
                return
            } else {
                print("Successfully created user")
                self.loginStatusMsg = "Successfully created user \(authResult?.user.uid ?? "")"
                
                self.persistImageToStorage()
            }
        }
    }
    
    private func persistImageToStorage() {
        Task {
            guard let uid = FirebaseManager.shared.auth.currentUser?.uid else { return }
            let ref = FirebaseManager.shared.storage.reference(withPath: uid)
            guard let imageData = self.selectedImage?.jpegData(compressionQuality: 0.5) else { return }
            do {
                // Upload data
                _ = try await ref.putDataAsync(imageData, metadata: nil)
                // Fetch download URL
                let url = try await ref.downloadURL()
                let urlString = url.absoluteString
                print("Image uploaded to: \(urlString)")
                await MainActor.run {
                    self.loginStatusMsg = "Image uploaded to: \(urlString)"
                }
                guard let url = url as URL? else { return }
                self.storeUserInformation(imageDataURL: url)
            } catch {
                await MainActor.run {
                    self.loginStatusMsg = "Error uploading image: \(error.localizedDescription)"
                }
            }
        }
    }
    
    private func storeUserInformation(imageDataURL: URL) {
        guard let uid = FirebaseManager.shared.auth.currentUser?.uid else { return }
        let userData = ["email":self.email, "uid":uid, "profileImageUrl": imageDataURL.absoluteString]
        FirebaseManager.shared.firestore.collection("users")
            .document(uid).setData(userData) { err in
                if let err = err {
                    print("Error adding document: \(err)")
                    self.loginStatusMsg = "Error adding document: \(err)"
                } else {
                    print("Document added with ID: \(uid)")
                    self.didCompleteLoginProcess()
                    dismiss()
                    return
                }
            }
    }
}

#Preview {
    LoginView(didCompleteLoginProcess: {
        
    })
}
