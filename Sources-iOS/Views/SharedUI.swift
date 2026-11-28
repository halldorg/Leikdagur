import LeikdagurCore
import SwiftUI

/// A team/league crest loaded from a remote PNG, with a neutral placeholder.
/// Renders nothing unless the user has opted in (Settings › Show team crests):
/// crests come from the provider's CDN and club artwork is trademarked, so the
/// default experience stays crest-free.
struct CrestImage: View {
    @Environment(PreferencesStore.self) private var preferences
    let url: URL?
    var size: CGFloat = 24

    var body: some View {
        if preferences.showCrests { crest }
    }

    private var crest: some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFit()
            case .failure:
                placeholder
            case .empty:
                placeholder.redacted(reason: .placeholder)
            @unknown default:
                placeholder
            }
        }
        .frame(width: size, height: size)
    }

    private var placeholder: some View {
        Image(systemName: "shield")
            .resizable()
            .scaledToFit()
            .foregroundStyle(.tertiary)
            .padding(2)
    }
}

/// A small filled dot coloured by the current request-budget band.
struct BudgetDot: View {
    let band: BudgetBand
    var size: CGFloat = 8

    var body: some View {
        Circle()
            .fill(band.color)
            .frame(width: size, height: size)
    }
}

extension BudgetBand {
    var color: Color {
        switch self {
        case .green: return .green
        case .amber: return .orange
        case .red: return .red
        }
    }

    var label: String {
        switch self {
        case .green: return "Plenty of requests left today"
        case .amber: return "Running low on today's requests"
        case .red: return "Almost out of today's requests"
        }
    }
}
