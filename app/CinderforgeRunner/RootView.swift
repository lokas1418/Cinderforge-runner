import SwiftUI

/// Compatibility wrapper. The launcher chrome lives in `RootSplitView`.
struct RootView: View {
    @Bindable var session: AppSession

    var body: some View {
        RootSplitView(session: session)
    }
}
