import SwiftUI
import WidgetKit

@main
struct StadiumsWidgets: WidgetBundle {
    var body: some Widget {
        ProgressWidget()
        #if os(iOS)
        OnThisDayWidget()
        #endif
    }
}
