import SwiftUI

enum BirdGuideRegion: String, CaseIterable, Identifiable {
    case centralArizona
    case pugetSound
    case centralFlorida

    var id: String { rawValue }

    var title: String {
        switch self {
        case .centralArizona: "Central Arizona"
        case .pugetSound: "Puget Sound"
        case .centralFlorida: "Central Florida"
        }
    }

    var habitat: String {
        switch self {
        case .centralArizona: "Phoenix-area desert edges, trees, and ponds."
        case .pugetSound: "Seattle-area wooded edges, lawns, and shorelines."
        case .centralFlorida: "Inland Florida ponds, marshes, and lawns."
        }
    }

    var sources: [(name: String, url: URL)] {
        switch self {
        case .centralArizona:
            [
                ("Audubon · Central Arizona birds", URL(string: "https://www.audubon.org/rio-salado/explore/native-plants")!),
                ("Arizona Game & Fish · Powers Butte", URL(string: "https://www.azgfd.com/location/powers-butte-wildlife-area/")!),
                ("Audubon · American Wigeon", URL(string: "https://www.audubon.org/field-guide/bird/american-wigeon")!)
            ]
        case .pugetSound:
            [
                ("Audubon · Birds of Seward Park", URL(string: "https://www.audubon.org/seward-park/explore/birds")!),
                ("Audubon · Seward Park seasonal checklist", URL(string: "https://media.audubon.org/2025-12/birds_of_seward_park.pdf")!)
            ]
        case .centralFlorida:
            [
                ("Florida FWC · Upper St. Johns River Marsh", URL(string: "https://myfwc.com/recreation/cooperative/upper-st-johns-river-marsh/")!),
                ("Florida FWC · Seasonal wildlife viewing", URL(string: "https://myfwc.com/viewing/how/before-you-go/")!)
            ]
        }
    }

    var birds: [GuideBird] {
        switch self {
        case .centralArizona:
            [
                GuideBird("Anna’s Hummingbird", "Watch flowering shrubs. Males can flash a pink-red head and throat."),
                GuideBird("Cactus Wren", "Look for the bold white eyebrow and spotted chest around cactus and thorny shrubs."),
                GuideBird("Curve-billed Thrasher", "Check open ground near shrubs for a long, downcurved bill and orange eye."),
                GuideBird("Gambel’s Quail", "Watch the edges of desert landscaping for a group of birds with curled head plumes."),
                GuideBird("Great Blue Heron", "Scan pond edges for a tall gray-blue bird with a long neck and a pointed bill."),
                GuideBird("Greater Roadrunner", "Look for a long tail and a raised crest as it runs across open ground.")
            ]
        case .pugetSound:
            [
                GuideBird("Great Blue Heron", "Check shallow water for a tall gray-blue bird standing still with its neck folded."),
                GuideBird("Pied-billed Grebe", "Look for a small brown bird that dives and slips under the surface of ponds."),
                GuideBird("Song Sparrow", "Check low shrubs and damp edges for a streaked bird with a dark central chest spot."),
                GuideBird("Spotted Towhee", "Look under brush for rusty sides, white wing spots, and a red eye on adults."),
                GuideBird("Steller’s Jay", "Look near conifers for a blue bird with a dark head and an upright crest.")
            ]
        case .centralFlorida:
            [
                GuideBird("Great Egret", "Scan pond edges for a tall white bird with a yellow bill and black legs."),
                GuideBird("Limpkin", "Check marshy edges for a brown bird with white streaks, often searching for snails."),
                GuideBird("Osprey", "Look above water for a pale underside, crooked wings, and a dark stripe through the eye."),
                GuideBird("Snowy Egret", "Watch for a small white egret with a dark bill and bright yellow feet."),
                GuideBird("White Ibis", "Look on lawns and shallow banks for adults with white plumage and a long, curved reddish bill.")
            ]
        }
    }

    var winterBird: GuideBird {
        switch self {
        case .centralArizona:
            GuideBird("American Wigeon", "Scan ponds for dabbling ducks. Males often show a pale crown and a green patch behind the eye.")
        case .pugetSound:
            GuideBird("Bufflehead", "Scan open water for this little diving duck. Males have a large white patch at the back of the head.")
        case .centralFlorida:
            GuideBird("American Robin", "Check lawns and fruiting trees for flocks. Look for an orange breast and a gray-brown back.")
        }
    }
}

struct GuideBird: Identifiable {
    let name: String
    let fieldMark: String

    var id: String { Self.collectionKey(name) }

    init(_ name: String, _ fieldMark: String) {
        self.name = name
        self.fieldMark = fieldMark
    }

    static func collectionKey(_ name: String) -> String {
        name.replacingOccurrences(of: "’", with: "'")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .lowercased()
    }
}

struct BirdDiscoveryView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("birdGuideRegion") private var region = BirdGuideRegion.centralArizona

    let groups: [BirdGroup]
    let openGallery: (String) -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Region", selection: $region) {
                        ForEach(BirdGuideRegion.allCases) { region in
                            Text(region.title).tag(region)
                        }
                    }
                } footer: {
                    Text(region.habitat)
                }
                Section("Birds to look for") {
                    ForEach(region.birds, content: birdRow)
                }
                Section("Winter visitor") {
                    birdRow(region.winterBird)
                }
                Section("Field references") {
                    ForEach(region.sources, id: \.url) { source in
                        Link(source.name, destination: source.url)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(HomeView.Palette.ivory)
            .navigationTitle("Discover Birds")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(HomeView.Palette.forest)
    }

    private func birdRow(_ bird: GuideBird) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: bird.name)
                .font(.system(.headline, design: .serif))
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: bird.fieldMark)
                .font(.subheadline)
                .foregroundStyle(HomeView.Palette.sage)
            if let group = groups.first(where: { GuideBird.collectionKey($0.name) == bird.id }) {
                Button {
                    openGallery(group.id)
                    dismiss()
                } label: {
                    Label("View in My Birds", systemImage: "checkmark.circle")
                        .font(.subheadline)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("View \(bird.name) in My Birds")
            }
        }
        .padding(.vertical, 4)
    }
}
