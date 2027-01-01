import AIAgentCore
import NotefoldCore
import SecurityKit
import SwiftUI

// MARK: - AI Study Agent Drawer + AI Consent Sheet (§4.5 / §6.1–§6.5)

public struct AIStudyAgentDrawerView: View {
    @Bindable var state: NotefoldAppState
    @State private var promptText = ""

    public init(state: NotefoldAppState) {
        self.state = state
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "sparkles").foregroundStyle(NFColorToken.accentVioletText)
                VStack(alignment: .leading, spacing: 1) {
                    Text("AI Study Agent")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(NFColorToken.textPrimary)
                    Text("Scope: \(state.aiScopeMode) • p. \(state.activePageIndex + 1)")
                        .font(.system(size: 11))
                        .foregroundStyle(NFColorToken.textSecondary)
                }
                Spacer()
                Button { state.isAIDrawerOpen = false } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(NFColorToken.textSecondary)
                }
            }

            // Provider Switcher + mandatory store=false & cost disclosure
            HStack(spacing: 6) {
                ForEach([LLMProviderKind.onDevice, .gemini, .claude], id: \.self) { prov in
                    let active = state.selectedProvider == prov
                    Button(prov.rawValue) {
                        state.selectedProvider = prov
                        if prov.isCloudHosted && !state.cloudAIEnabled {
                            state.showAIConsentSheet = true
                        }
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(active ? .white : NFColorToken.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(active ? NFColorToken.brandRoyalAzureFill : NFColorToken.surfaceCanvas, in: Capsule())
                }
            }

            HStack {
                Text(state.selectedProvider == .gemini ? "store=false enforced" : state.selectedProvider.classificationLabel)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(NFColorToken.statusSuccess)
                Spacer()
                Text(String(format: "$%.4f / $%.2f", state.estimatedMonthlySpendUSD, state.monthlySpendCapUSD))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(NFColorToken.textSecondary)
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if !state.aiMasterEnabled {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("AI is currently OFF.")
                                .font(.system(size: 13, weight: .bold))
                            Text("Enable On-Device or consented Cloud AI in Settings to ask grounded questions. Locked Vault notes are always excluded.")
                                .font(.system(size: 12))
                                .foregroundStyle(NFColorToken.textSecondary)
                            Button("Review AI Privacy & Enable") {
                                state.showAIConsentSheet = true
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(NFColorToken.brandRoyalAzureFill, in: Capsule())
                        }
                        .padding(12)
                        .background(NFColorToken.calloutSurface, in: RoundedRectangle(cornerRadius: NFRadius.thumb))
                    }

                    ForEach(Array(state.aiMessages.enumerated()), id: \.element.id) { idx, msg in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(msg.text)
                                .font(.system(size: 13))
                                .foregroundStyle(msg.isUser ? .white : NFColorToken.textPrimary)

                            if msg.hasMathVerify {
                                Label("Math derivation — please verify", systemImage: "checkmark.circle")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(NFColorToken.statusWarning)
                            }

                            if !msg.citations.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach(msg.citations) { cit in
                                            CitationChipView(citation: cit) {
                                                state.openDocument(cit.documentID, pageIndex: max(0, cit.pageNumber - 1))
                                            }
                                        }
                                    }
                                }
                            }

                            if !msg.isUser {
                                HStack(spacing: 12) {
                                    Button { state.aiMessages[idx].rating = 1 } label: {
                                        Image(systemName: msg.rating == 1 ? "hand.thumbsup.fill" : "hand.thumbsup")
                                    }
                                    Button { state.aiMessages[idx].rating = -1 } label: {
                                        Image(systemName: msg.rating == -1 ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                                    }
                                    Button {
                                        state.aiMessages[idx].reportedBadCitation = true
                                        state.showToast("Bad citation report queued (no note text attached).")
                                    } label: {
                                        Label(msg.reportedBadCitation ? "Reported" : "Flag citation", systemImage: "flag")
                                            .font(.system(size: 10))
                                    }
                                }
                                .font(.system(size: 11))
                                .foregroundStyle(NFColorToken.textSecondary)
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: msg.isUser ? .trailing : .leading)
                        .background(msg.isUser ? NFColorToken.brandRoyalAzureFill : NFColorToken.calloutSurface, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }

            HStack(spacing: 6) {
                Button("Summarize Page") { state.sendAIQuery("Summarize this page") }
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(NFColorToken.surfaceCanvas, in: Capsule())
                Button("Quick Quiz") { state.sendAIQuery("Generate quiz questions") }
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(NFColorToken.surfaceCanvas, in: Capsule())
            }

            HStack(spacing: 8) {
                TextField("Ask about this page...", text: $promptText)
                    .font(.system(size: 13))
                Button {
                    state.sendAIQuery(promptText)
                    promptText = ""
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(NFColorToken.brandRoyalAzure)
                }
                .accessibilityLabel("Send prompt")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(NFColorToken.surfaceElevated, in: Capsule())
            .nfInteractiveFieldBorder(cornerRadius: 20)
        }
        .padding(14)
        .frame(width: 320)
        .background(.regularMaterial)
        .overlay(alignment: .leading) { Rectangle().fill(NFColorToken.borderSubtle).frame(width: 0.5) }
    }
}

public struct AIConsentSheetView: View {
    @Bindable var state: NotefoldAppState

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "hand.raised.shield.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(NFColorToken.brandRoyalAzure)
                Text("AI Data Scope & Consent")
                    .font(.system(size: 22, weight: .bold))
            }
            Text("Notefold never sends note content to cloud APIs silently. Review exactly what leaves your iPad before enabling AI.")
                .font(.system(size: 13))
                .foregroundStyle(NFColorToken.textSecondary)

            VStack(alignment: .leading, spacing: 10) {
                Label("Provider: \(state.selectedProvider.rawValue) (\(state.selectedProvider.defaultModelID))", systemImage: "server.rack")
                Label(state.selectedProvider.classificationLabel, systemImage: "info.circle")
                Label("Locked Vault documents: HARD-EXCLUDED (100%)", systemImage: "lock.shield.fill")
                    .foregroundStyle(NFColorToken.statusSuccess)
                Label("PII Scrubber: Emails, phones, IDs & API keys stripped before cloud sends", systemImage: "eyeglasses")
                if state.activeDocument?.isShared == true {
                    Label("Shared document scope: only your currently selected page unless you change scope.", systemImage: "person.2.badge.key")
                        .foregroundStyle(NFColorToken.statusWarning)
                }
            }
            .font(.system(size: 13, weight: .medium))
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(NFColorToken.calloutSurface, in: RoundedRectangle(cornerRadius: NFRadius.card))

            HStack {
                Button("Keep AI Off") {
                    state.aiMasterEnabled = false
                    state.cloudAIEnabled = false
                    state.showAIConsentSheet = false
                }
                .buttonStyle(.bordered)
                Spacer()
                Button("Enable On-Device Only") {
                    state.aiMasterEnabled = true
                    state.cloudAIEnabled = false
                    state.selectedProvider = .onDevice
                    state.showAIConsentSheet = false
                }
                .buttonStyle(.bordered)
                Button("Consent & Enable Cloud") {
                    state.aiMasterEnabled = true
                    state.cloudAIEnabled = true
                    state.showAIConsentSheet = false
                }
                .buttonStyle(.borderedProminent)
                .tint(NFColorToken.brandRoyalAzureFill)
            }
        }
        .padding(24)
        .frame(minWidth: 520)
    }
}

// MARK: - Screen 12: E2EE Vault Lock, 24-Word Recovery Key & Sync Conflict Diff Viewer

public struct VaultLockedGateView: View {
    @Bindable var state: NotefoldAppState
    @State private var passphrase = ""
    @State private var confirmPass = ""

    public init(state: NotefoldAppState) {
        self.state = state
    }

    public var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 48))
                .foregroundStyle(NFColorToken.brandIndigo)
            Text(state.isVaultConfigured ? "Locked E2EE Vault" : "Set Up Encrypted Vault")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(NFColorToken.textPrimary)
            Text("Protected with AES-256-GCM DEK/KEK + Argon2id KDF + .biometryCurrentSet. Vault contents are hard-excluded from Search, Spotlight, Widgets, Clipboard & AI RAG.")
                .font(.system(size: 13))
                .foregroundStyle(NFColorToken.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)

            SecureField("Vault passphrase", text: $passphrase)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 340)

            if !state.isVaultConfigured {
                SecureField("Confirm passphrase", text: $confirmPass)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 340)
            }

            if state.isDerivingVaultKey {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Deriving encryption key (Argon2id)…")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(NFColorToken.textSecondary)
                }
            }

            if let err = state.vaultLockError {
                Text(err).font(.system(size: 12, weight: .semibold)).foregroundStyle(NFColorToken.statusDanger)
            }

            HStack(spacing: 12) {
                if state.isVaultConfigured {
                    Button {
                        Task { await state.unlockVaultWithBiometrics() }
                    } label: {
                        Label("Unlock with \(BiometricAuthService.biometryLabel)", systemImage: "faceid")
                            .padding(.horizontal, 18)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .disabled(state.isDerivingVaultKey)
                }

                Button(state.isVaultConfigured ? "Unlock Vault" : "Create Vault & Recovery Key") {
                    Task {
                        if state.isVaultConfigured {
                            _ = await state.unlockVault(passphrase: passphrase)
                        } else if !passphrase.isEmpty && passphrase == confirmPass {
                            if await state.setupVault(passphrase: passphrase) {
                                state.showVaultSetupSheet = true
                            }
                        } else {
                            state.vaultLockError = "Passphrases must match and not be empty."
                        }
                        passphrase = ""; confirmPass = ""
                    }
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 22)
                .frame(minHeight: 44)
                .background(NFColorToken.brandRoyalAzureFill, in: Capsule())
                .disabled(state.isDerivingVaultKey)
            }
        }
        .padding(32)
        .frame(maxWidth: 620)
        .background(NFColorToken.surfaceElevated, in: RoundedRectangle(cornerRadius: NFRadius.modal))
        .overlay(RoundedRectangle(cornerRadius: NFRadius.modal).strokeBorder(NFColorToken.borderSubtle, lineWidth: 1))
        .frame(maxWidth: .infinity)
    }
}

public struct RecoveryKey24SheetView: View {
    @Bindable var state: NotefoldAppState
    @State private var confirmIndices = RecoveryKey24.pickConfirmationIndices(count: 3)
    @State private var inputs: [Int: String] = [:]
    @State private var errorMsg: String? = nil

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Save Your 24-Word Recovery Key")
                .font(.system(size: 22, weight: .bold))
            Text("Losing BOTH your device and this recovery key means permanent, unrecoverable loss of encrypted vault notes.")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(NFColorToken.statusDanger)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(Array(state.pendingRecoveryWords.enumerated()), id: \.offset) { idx, word in
                    HStack(spacing: 4) {
                        Text("\(idx + 1).").font(.system(size: 10)).foregroundStyle(NFColorToken.textSecondary)
                        Text(word).font(.system(size: 12, weight: .semibold, design: .monospaced))
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(NFColorToken.surfaceCanvas, in: RoundedRectangle(cornerRadius: 8))
                }
            }

            Text("Confirm 3 words to verify:")
                .font(.system(size: 13, weight: .bold))
            HStack(spacing: 10) {
                ForEach(confirmIndices, id: \.self) { idx in
                    TextField("Word #\(idx)", text: Binding(
                        get: { inputs[idx] ?? "" },
                        set: { inputs[idx] = $0 }
                    ))
                    .textFieldStyle(.roundedBorder)
                }
            }
            if let err = errorMsg {
                Text(err).font(.system(size: 12)).foregroundStyle(NFColorToken.statusDanger)
            }
            HStack {
                Spacer()
                Button("Verify & Finish") {
                    let ok = confirmIndices.allSatisfy { idx in
                        guard idx - 1 < state.pendingRecoveryWords.count else { return false }
                        return (inputs[idx] ?? "").trimmingCharacters(in: .whitespaces).lowercased() == state.pendingRecoveryWords[idx - 1]
                    }
                    if ok {
                        state.pendingRecoveryWords = []
                        state.showVaultSetupSheet = false
                        state.showToast("E2EE Vault active & recovery key verified.")
                    } else {
                        errorMsg = "One or more confirmation words did not match."
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(NFColorToken.brandRoyalAzureFill)
            }
        }
        .padding(24)
        .frame(minWidth: 560)
    }
}

public struct ConflictDiffSheetView: View {
    @Bindable var state: NotefoldAppState

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Sync Conflict Diff Resolver")
                .font(.system(size: 22, weight: .bold))
            Text("Notefold never silently overwrites offline edits. Compare both preserved versions and choose how to resolve.")
                .font(.system(size: 13))
                .foregroundStyle(NFColorToken.textSecondary)

            ForEach(state.conflicts.filter { !$0.resolved }) { conflict in
                VStack(alignment: .leading, spacing: 12) {
                    Text("\(conflict.documentTitle) • Page \(conflict.pageIndex + 1)")
                        .font(.system(size: 15, weight: .bold))
                    Text(conflict.reason).font(.system(size: 12)).foregroundStyle(NFColorToken.statusWarning)
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Label(conflict.localDeviceName, systemImage: "ipad").font(.system(size: 12, weight: .bold)).foregroundStyle(NFColorToken.statusSuccess)
                            Text(conflict.localPreview).font(.system(size: 12))
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(NFColorToken.statusSuccess.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))

                        VStack(alignment: .leading, spacing: 6) {
                            Label(conflict.remoteDeviceName, systemImage: "laptopcomputer").font(.system(size: 12, weight: .bold)).foregroundStyle(NFColorToken.statusWarning)
                            Text(conflict.remotePreview).font(.system(size: 12))
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(NFColorToken.statusWarning.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                    }
                    HStack(spacing: 10) {
                        Button("Keep This (iPad)") { state.resolveConflict(conflict.id, keepLocal: true, keepBoth: false) }
                            .buttonStyle(.borderedProminent).tint(NFColorToken.brandRoyalAzureFill)
                        Button("Keep Remote") { state.resolveConflict(conflict.id, keepLocal: false, keepBoth: false) }
                            .buttonStyle(.bordered)
                        Button("Keep Both as Copy") { state.resolveConflict(conflict.id, keepLocal: true, keepBoth: true) }
                            .buttonStyle(.bordered)
                    }
                }
                .padding(14)
                .background(NFColorToken.surfaceCanvas, in: RoundedRectangle(cornerRadius: NFRadius.card))
            }
            HStack {
                Spacer()
                Button("Close") { state.showConflictSheet = false }
            }
        }
        .padding(24)
        .frame(minWidth: 600)
    }
}
