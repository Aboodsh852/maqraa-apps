import SwiftUI
import WidgetKit

/// Everything the maqraa shows outside its own window.
@main struct Outdoors: WidgetBundle {
    var body: some Widget {
        MeetWidget()
        DayWidget()
        MeetLive()
    }
}
