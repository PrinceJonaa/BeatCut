// CutReviewView.swift
// ARTCUT — UI Layer

import SwiftUI

// MARK: - SuggestedCut Model

/// Represents an AI-suggested cut point with a confidence score.
struct SuggestedCut: Identifiable {
    let id: String
    var timestamp: TimeInterval
    var score: Double // 0.0 - 1.0
    var reason: CutReason
    var status: CutStatus

    /// Nudge offset in seconds (positive = later, negative = earlier).
    var nudgeOffset: TimeInterval = 0

    /// Effective timestamp after nudge.
    var effectiveTimestamp: TimeInterval {
        timestamp + nudgeOffset
    }

    var formattedTimestamp: String {
        let minutes = Int(effectiveTimestamp) / 60
        let seconds = Int(effectiveTimestamp) % 60
        let millis = Int((effectiveTimestamp.truncatingRemainder(dividingBy: 1)) * 100)
        return String(format: "%d:%02d.%02d", minutes, seconds, millis)
    }

    var scorePercentage: String {
        "\(Int(score * 100))%"
    }

    enum CutReason: String, CaseIterable {
        case downbeat = "Downbeat"
        case motionPeak = "Motion Peak"
        case sectionChange = "Section Change"
        case energyDrop = "Energy Drop"
        case userDefined = "User Defined"

        var icon: String {
            switch self {
            case .downbeat: return "metronome.fill"
            case .motionPeak: return "figure.walk.motion"
            case .sectionChange: return "rectangle.split.3x1.fill"
            case .energyDrop: return "waveform.path.ecg"
            case .userDefined: return "hand.tap.fill"
            }
        }
    }

    enum CutStatus: String {
        case pending = "Pending"
        case accepted = "Accepted"
        case rejected = "Rejected"
    }
}

// MARK: - ReviewMode

enum ReviewMode: String, CaseIterable {
    case simple = "Simple"
    case deep = "Deep"
}

// MARK: - CutReviewViewModel

@MainActor
final class CutReviewViewModel: ObservableObject {
    @Published var cuts: [SuggestedCut]
    @Published var reviewMode: ReviewMode = .simple
    @Published var navigateToTimeline = false

    /// Number of accepted cuts.
    var acceptedCount: Int {
        cuts.filter { $0.status == .accepted }.count
    }

    /// Number of rejected cuts.
    var rejectedCount: Int {
        cuts.filter { $0.status == .rejected }.count
    }

    /// Number of pending cuts.
    var pendingCount: Int {
        cuts.filter { $0.status == .pending }.count
    }

    /// Whether all cuts have been reviewed.
    var allReviewed: Bool {
        pendingCount == 0
    }

    init(cuts: [SuggestedCut] = Self.sampleCuts()) {
        self.cuts = cuts
    }

    /// Accepts a specific cut.
    func accept(id: String) {
        guard let index = cuts.firstIndex(where: { $0.id == id }) else { return }
        cuts[index].status = .accepted
    }

    /// Rejects a specific cut.
    func reject(id: String) {
        guard let index = cuts.firstIndex(where: { $0.id == id }) else { return }
        cuts[index].status = .rejected
    }

    /// Nudges a cut by the given offset.
    func nudge(id: String, offset: TimeInterval) {
        guard let index = cuts.firstIndex(where: { $0.id == id }) else { return }
        cuts[index].nudgeOffset = offset
    }

    /// Approves all pending cuts at once.
    func approveAll() {
        for i in cuts.indices {
            if cuts[i].status == .pending {
                cuts[i].status = .accepted
            }
        }
    }

    /// Resets all cuts to pending.
    func resetAll() {
        for i in cuts.indices {
            cuts[i].status = .pending
            cuts[i].nudgeOffset = 0
        }
    }

    /// Creates sample cut data for preview/testing.
    static func sampleCuts() -> [SuggestedCut] {
        let reasons = SuggestedCut.CutReason.allCases
        return (0..<8).map { i in
            SuggestedCut(
                id: "cut-\(i)",
                timestamp: TimeInterval(i) * 3.5 + Double.random(in: 0...1),
                score: Double.random(in: 0.4...1.0),
                reason: reasons[i % reasons.count],
                status: .pending
            )
        }.sorted { $0.score > $1.score }
    }
}

// MARK: - CutReviewView

/// Review and adjust AI-suggested cuts.
/// Dual-mode: Simple (one-tap approve) and Deep (full timeline control).
struct CutReviewView: View {
    @StateObject private var viewModel = CutReviewViewModel()

    var body: some View {
        VStack(spacing: 0) {
            // Mode toggle
            modePicker

            // Summary bar
            summaryBar

            Divider()

            // Cut list
            cutList

            Divider()

            // Bottom action bar
            actionBar
        }
        .navigationTitle("Review Cuts")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $viewModel.navigateToTimeline) {
            TimelineView()
        }
    }

    // MARK: - Subviews

    /// Simple/Deep mode picker.
    private var modePicker: some View {
        Picker("Review Mode", selection: $viewModel.reviewMode) {
            ForEach(ReviewMode.allCases, id: \.self) { mode in
                Text(mode.rawValue).tag(mode)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    /// Status summary bar.
    private var summaryBar: some View {
        HStack(spacing: 16) {
            StatusPill(label: "Pending", count: viewModel.pendingCount, color: .orange)
            StatusPill(label: "Accepted", count: viewModel.acceptedCount, color: .green)
            StatusPill(label: "Rejected", count: viewModel.rejectedCount, color: .red)
            Spacer()
            Text("\(viewModel.cuts.count) cuts")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color(uiColor: .secondarySystemBackground))
    }

    /// Scrollable list of cuts.
    private var cutList: some View {
        List {
            ForEach(viewModel.cuts) { cut in
                Group {
                    switch viewModel.reviewMode {
                    case .simple:
                        SimpleCutRow(cut: cut) { action in
                            handleCutAction(cut: cut, action: action)
                        }
                    case .deep:
                        DeepCutRow(cut: cut) { action in
                            handleCutAction(cut: cut, action: action)
                        } onNudge: { offset in
                            viewModel.nudge(id: cut.id, offset: offset)
                        }
                    }
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
            }
        }
        .listStyle(.plain)
    }

    /// Bottom action bar with approve-all and continue.
    private var actionBar: some View {
        HStack(spacing: 12) {
            if viewModel.reviewMode == .simple && viewModel.pendingCount > 0 {
                Button {
                    withAnimation { viewModel.approveAll() }
                } label: {
                    Label("Approve All", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.green)
                .controlSize(.large)
            }

            Button {
                viewModel.navigateToTimeline = true
            } label: {
                Label("Continue", systemImage: "arrow.right.circle.fill")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(viewModel.pendingCount > 0 && viewModel.acceptedCount == 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Actions

    private func handleCutAction(cut: SuggestedCut, action: CutAction) {
        withAnimation(.easeInOut(duration: 0.2)) {
            switch action {
            case .accept:
                viewModel.accept(id: cut.id)
            case .reject:
                viewModel.reject(id: cut.id)
            case .reset:
                viewModel.cuts[viewModel.cuts.firstIndex(where: { $0.id == cut.id })!].status = .pending
            }
        }
    }
}

// MARK: - CutAction

enum CutAction {
    case accept, reject, reset
}

// MARK: - SimpleCutRow

/// Compact cut row for Simple mode.
private struct SimpleCutRow: View {
    let cut: SuggestedCut
    let onAction: (CutAction) -> Void

    var body: some View {
        HStack(spacing: 12) {
            // Reason icon
            Image(systemName: cut.reason.icon)
                .font(.title3)
                .foregroundStyle(statusColor)
                .frame(width: 32)

            // Cut info
            VStack(alignment: .leading, spacing: 2) {
                Text(cut.formattedTimestamp)
                    .font(.subheadline.monospacedDigit().bold())
                HStack(spacing: 4) {
                    Text(cut.reason.rawValue)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            // Score badge
            ScoreBadge(score: cut.score)

            // Accept/Reject buttons
            if cut.status == .pending {
                HStack(spacing: 8) {
                    Button { onAction(.reject) } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)

                    Button { onAction(.accept) } label: {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.green)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                statusBadge
            }
        }
        .padding(.vertical, 4)
        .opacity(cut.status == .rejected ? 0.5 : 1.0)
    }

    private var statusColor: Color {
        switch cut.status {
        case .pending: return .orange
        case .accepted: return .green
        case .rejected: return .red
        }
    }

    private var statusBadge: some View {
        Text(cut.status.rawValue)
            .font(.caption2.bold())
            .foregroundStyle(statusColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(statusColor.opacity(0.15), in: Capsule())
            .onTapGesture { onAction(.reset) }
    }
}

// MARK: - DeepCutRow

/// Detailed cut row for Deep mode with nudge slider.
private struct DeepCutRow: View {
    let cut: SuggestedCut
    let onAction: (CutAction) -> Void
    let onNudge: (TimeInterval) -> Void

    @State private var localNudge: Double = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Top row: info + controls
            HStack(spacing: 12) {
                Image(systemName: cut.reason.icon)
                    .font(.title3)
                    .foregroundStyle(.accent)
                    .frame(width: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text(cut.formattedTimestamp)
                        .font(.subheadline.monospacedDigit().bold())
                    Text(cut.reason.rawValue)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                ScoreBadge(score: cut.score)

                // Controls
                HStack(spacing: 8) {
                    Button { onAction(.reject) } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(cut.status == .rejected ? .red : .gray)
                    }
                    .buttonStyle(.plain)

                    Button { onAction(.accept) } label: {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(cut.status == .accepted ? .green : .gray)
                    }
                    .buttonStyle(.plain)
                }
            }

            // Nudge slider
            if cut.status != .rejected {
                VStack(spacing: 4) {
                    HStack {
                        Text("Nudge")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(String(format: "%+.2fs", localNudge))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }

                    Slider(value: $localNudge, in: -1.0...1.0, step: 0.05)
                        .tint(.accent)
                        .onChange(of: localNudge) { _, newValue in
                            onNudge(newValue)
                        }
                }
                .padding(.leading, 44)
            }
        }
        .padding(.vertical, 4)
        .opacity(cut.status == .rejected ? 0.5 : 1.0)
        .onAppear {
            localNudge = cut.nudgeOffset
        }
    }
}

// MARK: - ScoreBadge

/// Displays a confidence score as a colored badge.
private struct ScoreBadge: View {
    let score: Double

    private var color: Color {
        if score >= 0.8 { return .green }
        if score >= 0.6 { return .orange }
        return .red
    }

    var body: some View {
        Text("\(Int(score * 100))%")
            .font(.caption.bold().monospacedDigit())
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.15), in: Capsule())
    }
}

// MARK: - StatusPill

/// Small status pill for the summary bar.
private struct StatusPill: View {
    let label: String
    let count: Int
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text("\(count)")
                .font(.caption.bold().monospacedDigit())
        }
    }
}
