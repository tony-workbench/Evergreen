import SwiftUI

/// Onboarding: the tour, the four permissions on one page, "How you train"
/// (five skippable questions that become the person's rules), what Evergreen
/// noticed (worked out on the phone, the pay-off for the permissions), then
/// "Connect your AI" (which can be put off), and straight into Today, where
/// the first week is being planned.
struct OnboardingView: View {
    enum Step: Int { case tour, permissions, howYouTrain, noticed, connect }

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    /// Reduce Motion, or a UI test's `-reduceMotion` (Design/Motion.swift).
    private var reduceMotion: Bool { Motion.reduced(systemReduceMotion) }
    @State private var step: Step
    /// How long one step takes to slide in.
    private static let stepSeconds = 0.25

    /// `step`: where it was left when the app was closed halfway.
    init(step: Step = .tour) { _step = State(initialValue: step) }

    var body: some View {
        VStack(spacing: 0) {
            if step != .tour { SetupProgress(step: step.rawValue, of: steps) }
            switch step {
            case .tour:
                TourView(onDone: { step = .permissions })
            case .permissions:
                PermissionsView(onContinue: { step = .howYouTrain })
                    .transition(.move(edge: .trailing))
            case .howYouTrain:
                HowYouTrainView(onContinue: { step = .noticed })
                    .transition(.move(edge: .trailing))
            case .noticed:
                NoticedView(onContinue: { if model.aiConnected { model.completeOnboarding() } else { step = .connect } })
                    .transition(.move(edge: .trailing))
            case .connect:
                ConnectAIView(onDone: model.completeOnboarding)
                    .transition(.move(edge: .trailing))
            }
        }
        .onChange(of: step) { model.onboardingStep = step.rawValue }
        .animation(reduceMotion ? nil : .easeInOut(duration: Self.stepSeconds), value: step)
        .background(Theme.surface)
    }

    /// The setup pages after the tour. With a key already on the phone there is none to connect.
    private var steps: Int { model.aiConnected && step != .connect ? Step.noticed.rawValue : Step.connect.rawValue }
}
