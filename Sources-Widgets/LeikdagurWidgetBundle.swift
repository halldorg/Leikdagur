import SwiftUI
import WidgetKit

@main
struct LeikdagurWidgetBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        LockScreenWidget()
    }
}
