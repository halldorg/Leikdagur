import LeikdagurCore
import SwiftUI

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
