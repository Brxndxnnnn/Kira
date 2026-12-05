import SwiftUI
import UIKit
import UserNotifications
import UserNotificationsUI

/// Draws Kira's own card when a "payment logged" notification is expanded
/// (long-pressed or pulled down). The banner itself is always drawn by iOS.
final class NotificationViewController: UIViewController, UNNotificationContentExtension {
    private var host: UIHostingController<NotificationCard>?

    func didReceive(_ notification: UNNotification) {
        let content = notification.request.content
        let payment = PaymentSummary(userInfo: content.userInfo)
        let card = NotificationCard(payment: payment, fallbackTitle: content.title, fallbackBody: content.body)

        if let host {
            host.rootView = card
        } else {
            let host = UIHostingController(rootView: card)
            host.view.backgroundColor = .clear
            host.view.translatesAutoresizingMaskIntoConstraints = false
            addChild(host)
            view.addSubview(host.view)
            NSLayoutConstraint.activate([
                host.view.topAnchor.constraint(equalTo: view.topAnchor),
                host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            ])
            host.didMove(toParent: self)
            self.host = host
        }
        // Size the notification to the card.
        let width = view.bounds.width > 0 ? view.bounds.width : UIScreen.main.bounds.width
        let fitted = host?.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)) ?? .zero
        preferredContentSize = CGSize(width: width, height: fitted.height)
    }
}

struct NotificationCard: View {
    let payment: PaymentSummary?
    let fallbackTitle: String
    let fallbackBody: String

    var body: some View {
        Group {
            if let payment {
                PaymentCardView(payment: payment)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text(fallbackTitle).font(.headline)
                    Text(fallbackBody).font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
    }
}
