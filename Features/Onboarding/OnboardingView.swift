import NotefoldCore
import SwiftUI

// MARK: - Screen 09: First-Run Onboarding (Calm, No Account Required, AI Off by Default)

public struct OnboardingView: View {
    @Bindable var state: NotefoldAppState
    @State private var step: Int = 0

    public init(state: NotefoldAppState) {
        self.state = state
    }

    public var body: some View {
        ZStack {
            NFColorToken.surfaceCanvas.ignoresSafeArea()

            VStack(spacing: 28) {
                HStack {
                    HStack(spacing: 10) {
                        Image(systemName: "applepencil.and.scribble")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(NFColorToken.brandIndigo, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        Text("Notefold")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(NFColorToken.brandIndigo)
                    }
                    Spacer()
                    Label("No account required", systemImage: "checkmark.shield")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(NFColorToken.statusSuccess)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(NFColorToken.statusSuccess.opacity(0.12), in: Capsule())
                }
                .padding(.horizontal, 36)
                .padding(.top, 28)

                Spacer()

                Group {
                    switch step {
                    case 0:
                        introCard
                    case 1:
                        setupCard
                    default:
                        aiConsentIntroCard
                    }
                }
                .frame(maxWidth: 680)
                .padding(32)
                .background(NFColorToken.surfaceElevated, in: RoundedRectangle(cornerRadius: NFRadius.modal, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: NFRadius.modal, style: .continuous)
                        .strokeBorder(NFColorToken.borderSubtle, lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.08), radius: 24, x: 0, y: 12)

                // Progress dots
                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { idx in
                        Capsule()
                            .fill(idx == step ? NFColorToken.brandRoyalAzure : NFColorToken.borderInteractive.opacity(0.4))
                            .frame(width: idx == step ? 28 : 8, height: 8)
                    }
                }

                HStack(spacing: 16) {
                    if step > 0 {
                        Button("Back") {
                            step -= 1
                        }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(NFColorToken.textPrimary)
                        .padding(.horizontal, 24)
                        .frame(minHeight: 48)
                        .background(NFColorToken.surfaceElevated, in: Capsule())
                        .overlay(Capsule().strokeBorder(NFColorToken.borderInteractive, lineWidth: 1))
                    }

                    Button {
                        if step < 2 {
                            step += 1
                        } else {
                            state.hasCompletedOnboarding = true
                        }
                    } label: {
                        Text(step == 2 ? "Start Writing" : "Continue")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .fixedSize()
                            .animation(nil, value: step)
                            .padding(.horizontal, 32)
                            .frame(minHeight: 48)
                            .background(NFColorToken.brandRoyalAzureFill, in: Capsule())
                    }
                }

                Button("Skip to QuickNote") {
                    state.hasCompletedOnboarding = true
                    state.createInstantQuickNote()
                }
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(NFColorToken.textSecondary)
                .padding(.bottom, 24)

                Spacer()
            }
            .padding()
        }
    }

    private var introCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Write at 120Hz. Own every note.")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(NFColorToken.textPrimary)
            Text("A calm, local-first iPadOS workspace built for Apple Pencil notebooks, non-destructive PDF markup, infinite whiteboards, typed STEM docs, and active recall.")
                .font(.system(size: 15))
                .foregroundStyle(NFColorToken.textSecondary)
            HStack(spacing: 16) {
                pillarBox(icon: "pencil.tip.crop.circle", title: "Low-Latency Ink", desc: "PencilKit baseline + Metal 3 shaders.")
                pillarBox(icon: "doc.richtext", title: "Non-Destructive PDFs", desc: "Original bytes stay untouched.")
                pillarBox(icon: "externaldrive.badge.checkmark", title: "Local-First Storage", desc: "Export .notepkg, PDF, or Markdown anytime.")
            }
        }
    }

    private func pillarBox(icon: String, title: String, desc: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 22))
                .foregroundStyle(NFColorToken.brandRoyalAzure)
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(NFColorToken.textPrimary)
            Text(desc)
                .font(.system(size: 12))
                .foregroundStyle(NFColorToken.textSecondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NFColorToken.calloutSurface, in: RoundedRectangle(cornerRadius: NFRadius.card, style: .continuous))
    }

    private var setupCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Tailor your writing setup")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(NFColorToken.textPrimary)

            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Handedness / Toolbar Dock")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(NFColorToken.textPrimary)
                    Text("Choose where floating ink controls sit by default.")
                        .font(.system(size: 13))
                        .foregroundStyle(NFColorToken.textSecondary)
                }
                Spacer()
                Picker("Dock", selection: $state.dockPosition) {
                    ForEach(DockPosition.allCases) { pos in
                        Text(pos.rawValue).tag(pos)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 280)
            }

            Toggle(isOn: $state.leftHandedMirror) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Left-Handed Ergonomic Mirror")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Mirrors zoom carriage & side tool placement.")
                        .font(.system(size: 13))
                        .foregroundStyle(NFColorToken.textSecondary)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Default Paper Template")
                    .font(.system(size: 15, weight: .semibold))
                HStack(spacing: 12) {
                    ForEach([PaperTemplate.dotted, .ruled, .grid, .cornell, .labNote]) { tpl in
                        Button {
                            state.defaultPaperTemplate = tpl
                        } label: {
                            VStack(spacing: 6) {
                                PaperTemplateCanvas(template: tpl, isDarkInverted: state.smartPaperInversionDefault, showLabels: false)
                                    .frame(height: 68)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .strokeBorder(state.defaultPaperTemplate == tpl ? NFColorToken.brandRoyalAzure : NFColorToken.borderInteractive.opacity(0.5), lineWidth: state.defaultPaperTemplate == tpl ? 2 : 1)
                                    )
                                Text(tpl.rawValue)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(NFColorToken.textPrimary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Toggle(isOn: $state.smartPaperInversionDefault) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Smart Paper Inversion in Dark Mode")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Renders dark slate paper & crisp off-white ink at render time only — PDFs still export true black on white.")
                        .font(.system(size: 12))
                        .foregroundStyle(NFColorToken.textSecondary)
                }
            }
        }
    }

    private var aiConsentIntroCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.system(size: 24))
                    .foregroundStyle(NFColorToken.accentVioletText)
                Text("AI is OFF by default")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(NFColorToken.textPrimary)
            }
            Text("Notefold works 100% offline with AI disabled forever. Permissions for Microphone, Camera, and Photos are requested only when you tap those features.")
                .font(.system(size: 14))
                .foregroundStyle(NFColorToken.textSecondary)

            Toggle(isOn: $state.aiMasterEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Enable On-Device Study Assistant")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Processes locally only. Cloud providers remain OFF unless you explicitly opt in.")
                        .font(.system(size: 12))
                        .foregroundStyle(NFColorToken.textSecondary)
                }
            }
            .padding(14)
            .background(NFColorToken.calloutSurface, in: RoundedRectangle(cornerRadius: NFRadius.card))

            Label("Locked Vault documents are ALWAYS excluded from Search, Spotlight, Widgets, and AI.", systemImage: "lock.shield.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(NFColorToken.statusSuccess)
        }
    }
}
