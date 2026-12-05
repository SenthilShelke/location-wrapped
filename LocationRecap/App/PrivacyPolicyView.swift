import SwiftUI

struct PrivacyPolicyDocument: Decodable {
    struct Section: Decodable { let heading: String; let body: String }
    struct Reference: Decodable { let title: String; let url: String }
    let title: String
    let appName: String
    let updated: String
    let contactEmail: String?
    let sections: [Section]
    let links: [Reference]
    static func load() -> Self? {
        guard let url = Bundle.main.url(forResource: "PrivacyPolicy", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }
}
struct PrivacyPolicyView: View {
    @Environment(\.colorScheme) private var colorScheme
    private let policy = PrivacyPolicyDocument.load()
    var body: some View {
        ScrollView {
            if let policy {
                VStack(alignment: .leading, spacing: 24) {
                    Text("Updated \(policy.updated)").font(.subheadline).foregroundStyle(.secondary)
                    ForEach(policy.sections, id: \.heading) { section in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(section.heading).font(.headline)
                            Text(section.body).font(.body).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if let email = policy.contactEmail, let url = URL(string: "mailto:\(email)") {
                        Link(email, destination: url).frame(minHeight: 44)
                    }
                    ForEach(policy.links, id: \.url) { reference in
                        if let url = URL(string: reference.url) {
                            Link(reference.title, destination: url).frame(minHeight: 44)
                        }
                    }
                }.frame(maxWidth: 680, alignment: .leading).frame(maxWidth: .infinity).padding()
            } else {
                ContentUnavailableView("Privacy policy unavailable", systemImage: "doc.text",
                    description: Text("Reinstall the current beta or contact the developer using TestFlight feedback."))
            }
        }.navigationTitle("Privacy policy").navigationBarTitleDisplayMode(.inline)
            .tint(colorScheme == .dark ? .teal : Color(red: 0, green: 0.4, blue: 0.38))
    }
}
