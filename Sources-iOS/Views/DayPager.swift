import LeikdagurCore
import SwiftUI

/// ‹ relative-day › day stepper for the fixtures screen. The center names the day
/// and, when off-today, doubles as a "jump to today" button; chevrons grey out at
/// the ±7 bounds.
struct DayPager: View {
    @Environment(FixturesViewModel.self) private var model

    var body: some View {
        HStack(spacing: 16) {
            Button { Task { await model.step(-1) } } label: {
                Image(systemName: "chevron.left").font(.body.weight(.semibold))
            }
            .disabled(!model.canStepBackward)

            Spacer()

            Button { Task { await model.goToToday() } } label: {
                VStack(spacing: 1) {
                    Text(DisplayFormat.relativeDay(model.selectedDate, timezone: model.timezone))
                        .font(.headline)
                    Text(DisplayFormat.mediumDay(model.selectedDate, timezone: model.timezone))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(model.isShowingToday ? AnyShapeStyle(.primary) : AnyShapeStyle(.tint))
            .disabled(model.isShowingToday)

            Spacer()

            Button { Task { await model.step(1) } } label: {
                Image(systemName: "chevron.right").font(.body.weight(.semibold))
            }
            .disabled(!model.canStepForward)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
    }
}
