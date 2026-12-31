import SwiftUI

/// A window's page at its natural height, or scrolling where the screen is lower than that.
public struct FittedPage<Page: View>: View {
    let maxHeight: CGFloat
    let page: Page

    public init(maxHeight: CGFloat, page: Page) {
        self.maxHeight = maxHeight
        self.page = page
    }

    public var body: some View {
        ViewThatFits(in: .vertical) {
            page
            ScrollView { page }
        }
        .frame(maxHeight: maxHeight)
    }
}
