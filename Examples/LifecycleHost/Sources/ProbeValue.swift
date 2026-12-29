import SwiftUI

struct ProbeValue: View {
    let value: String
    let identifier: String

    init(_ value: String, id: String) {
        self.value = value
        identifier = id
    }

    var body: some View {
        Text(value)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(value)
            .accessibilityIdentifier(identifier)
    }
}
