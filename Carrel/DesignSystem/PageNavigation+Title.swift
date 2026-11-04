import NotebookDomain
import SwiftUI

extension PageNavigation {
    var title: LocalizedStringKey {
        switch self {
        case .pageTurning: "Page Turning"
        case .verticalScroll: "Vertical Scroll"
        }
    }

    var systemImage: String {
        switch self {
        case .pageTurning: "book.pages"
        case .verticalScroll: "arrow.up.and.down.text.horizontal"
        }
    }
}
