import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

struct SteamLoginView: View {
    @Bindable var session: AppSession
    @State private var accountName = ""
    @State private var password = ""
    @State private var guardCode = ""
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Steam")
                .font(.system(.title, design: .serif).bold())
                .foregroundStyle(ForgeTheme.cream)
            Text("Sign in with the account that owns the games. Refresh tokens stay in the Keychain. Credentials are never logged.")
                .foregroundStyle(ForgeTheme.muted)

            switch session.auth.phase {
            case .signedOut, .failed, .signingIn:
                credentialsForm
            case .awaitingGuard(let kind):
                guardForm(kind: kind)
            case .awaitingQR(let url):
                qrForm(url: url)
            case .signedIn(let name):
                signedIn(name: name)
            }
        }
        .disabled(busy)
    }

    private var credentialsForm: some View {
        VStack(alignment: .leading, spacing: 14) {
            if case .failed(let message) = session.auth.phase {
                Text(message).foregroundStyle(ForgeTheme.danger)
            }
            TextField("Account name (not email)", text: $accountName)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.username)
                .keyboardType(.asciiCapable)
                .padding()
                .background(ForgeTheme.elevated, in: RoundedRectangle(cornerRadius: 12))
            SecureField("Password", text: $password)
                .textContentType(.password)
                .padding()
                .background(ForgeTheme.elevated, in: RoundedRectangle(cornerRadius: 12))
            Button {
                Task { await signIn() }
            } label: {
                Label("Sign in", systemImage: "person.crop.circle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(ForgePrimaryButtonStyle())
            Button {
                Task { await startQR() }
            } label: {
                Label("Sign in with QR code", systemImage: "qrcode")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(ForgeSecondaryButtonStyle())
        }
    }

    private func guardForm(kind: SteamGuardKind) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(kind == .email
                 ? "Enter the Steam Guard code sent to the account's email."
                 : "Enter the code from the Steam mobile authenticator.")
                .foregroundStyle(ForgeTheme.muted)
            TextField("Code", text: $guardCode)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.numberPad)
                .padding()
                .background(ForgeTheme.elevated, in: RoundedRectangle(cornerRadius: 12))
            Button {
                Task { await submitGuard(kind: kind) }
            } label: {
                Label("Submit code", systemImage: "checkmark.shield")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(ForgePrimaryButtonStyle())
            Button("Cancel") {
                session.auth.cancel()
                guardCode = ""
            }
        }
    }

    private func qrForm(url: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Scan this challenge with the Steam app on another device.")
                .foregroundStyle(ForgeTheme.muted)
            QRCodeView(text: url)
                .frame(width: 220, height: 220)
            Text(url)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(ForgeTheme.muted)
                .textSelection(.enabled)
            Button("Cancel") {
                session.auth.cancel()
            }
        }
    }

    private func signedIn(name: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Signed in as \(name)", systemImage: "checkmark.circle.fill")
                .foregroundStyle(ForgeTheme.ok)
            Text("The refresh token is in the Keychain (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`). It is never written to Documents.")
                .foregroundStyle(ForgeTheme.muted)
            Button("Sign out") {
                session.auth.signOut()
                session.syncTokens()
                session.games = []
                password = ""
                guardCode = ""
            }
            .buttonStyle(ForgeSecondaryButtonStyle())
        }
    }

    private func signIn() async {
        busy = true
        defer { busy = false }
        do {
            try await session.auth.signIn(accountName: accountName, password: password)
            session.syncTokens()
            await session.refreshLibrary()
        } catch {
            // Phase already updated. Password cleared below.
        }
        password = ""
    }

    private func submitGuard(kind: SteamGuardKind) async {
        busy = true
        defer { busy = false }
        do {
            try await session.auth.submitGuardCode(guardCode, kind: kind)
            guardCode = ""
            session.syncTokens()
            await session.refreshLibrary()
        } catch {
            // Phase already updated.
        }
    }

    private func startQR() async {
        busy = true
        defer { busy = false }
        _ = try? await session.auth.startQRLogin()
        Task {
            while true {
                if case .signedIn = session.auth.phase {
                    session.syncTokens()
                    await session.refreshLibrary()
                    return
                }
                if case .signedOut = session.auth.phase { return }
                if case .failed = session.auth.phase { return }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }
}

struct QRCodeView: View {
    var text: String

    var body: some View {
        Group {
            if let image = QRCodeView.image(from: text) {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .padding(12)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
            } else {
                Image(systemName: "qrcode")
                    .font(.system(size: 96))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .accessibilityLabel("Steam QR challenge")
    }

    static func image(from text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else {
            return nil
        }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        let context = CIContext()
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else {
            return nil
        }
        return UIImage(cgImage: cg)
    }
}
