import SwiftUI
import UIKit

extension View {
    /// Scrolls this screen's scroll view to the very top each time `trigger`
    /// changes, the way tapping the status bar does: large titles and search
    /// bars come back into view, which SwiftUI's own scrolling doesn't do.
    func scrollsToTop(on trigger: Int) -> some View {
        background(ScrollToTopTrigger(trigger: trigger).frame(width: 0, height: 0))
    }
}

private struct ScrollToTopTrigger: UIViewRepresentable {
    let trigger: Int

    func makeCoordinator() -> Coordinator { Coordinator(last: trigger) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        guard context.coordinator.last != trigger else { return }
        context.coordinator.last = trigger
        guard let scrollView = Self.nearestScrollView(to: view) else { return }
        // Already at the top, with the title and search bar showing: nothing to do.
        guard scrollView.contentOffset.y > -scrollView.adjustedContentInset.top + 0.5 else { return }
        let animated = !UIAccessibility.isReduceMotionEnabled
        // A collapsed large title only makes room for itself once the content is
        // pulled past the top. So go past it, then settle wherever the
        // top is once the title has opened out.
        let pastTop = CGPoint(x: -scrollView.adjustedContentInset.left, y: -scrollView.adjustedContentInset.top - 120)
        scrollView.setContentOffset(pastTop, animated: animated)
        DispatchQueue.main.asyncAfter(deadline: .now() + (animated ? 0.35 : 0)) {
            let top = CGPoint(x: -scrollView.adjustedContentInset.left, y: -scrollView.adjustedContentInset.top)
            scrollView.setContentOffset(top, animated: animated)
        }
    }

    /// The vertical scroll view this marker sits beside: the closest one found
    /// searching outwards from it, ignoring sideways strips such as filter chips.
    static func nearestScrollView(to view: UIView) -> UIScrollView? {
        var ancestor = view.superview
        while let current = ancestor {
            var queue = [current]
            while !queue.isEmpty {
                let next = queue.removeFirst()
                if let scrollView = next as? UIScrollView, scrollView.alwaysBounceHorizontal == false,
                   scrollView.contentSize.height >= scrollView.contentSize.width || scrollView is UICollectionView {
                    return scrollView
                }
                queue.append(contentsOf: next.subviews)
            }
            ancestor = current.superview
        }
        return nil
    }

    final class Coordinator {
        var last: Int
        init(last: Int) { self.last = last }
    }
}
