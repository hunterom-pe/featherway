import SwiftUI

enum BirdGuideSeason: CaseIterable, Identifiable {
    case winter
    case springAndSummer

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .winter: "Winter"
        case .springAndSummer: "Spring & summer"
        }
    }

    static var current: Self {
        switch Calendar.current.component(.month, from: .now) {
        case 3...8: .springAndSummer
        default: .winter
        }
    }
}

enum BirdGuideRegion: String, CaseIterable, Identifiable {
    case centralArizona
    case northernArizona
    case prescottArea
    case southernArizona
    case pugetSound
    case centralFlorida

    var id: String { rawValue }

    var title: String {
        switch self {
        case .centralArizona: "Central Arizona"
        case .northernArizona: "Northern Arizona (Flagstaff)"
        case .prescottArea: "Prescott Area"
        case .southernArizona: "Southern Arizona (Tucson)"
        case .pugetSound: "Puget Sound"
        case .centralFlorida: "Central Florida"
        }
    }

    var habitat: String {
        switch self {
        case .centralArizona: "Phoenix-area desert edges, trees, and ponds."
        case .northernArizona: "Flagstaff-area pine forests, meadows, and high-country lakes."
        case .prescottArea: "Prescott-area oak and pine woods, creeks, and lakes."
        case .southernArizona: "Tucson-area desert washes, saguaros, and wetlands."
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
                ("Audubon · American Wigeon", URL(string: "https://www.audubon.org/field-guide/bird/american-wigeon")!),
                ("Arizona Game & Fish · Robbins Butte", URL(string: "https://www.azgfd.com/location/robbins-butte-wildlife-area/")!),
                ("Audubon · Ash-throated Flycatcher", URL(string: "https://www.audubon.org/field-guide/bird/ash-throated-flycatcher")!)
            ]
        case .northernArizona:
            [
                ("Northern Arizona Audubon · Flagstaff Arboretum bird checklist", URL(string: "https://thearb.org/wp-content/uploads/2024/03/Arboretum-bird-list.pdf")!),
                ("Audubon · Birding in Arizona", URL(string: "https://www.audubon.org/magazine/birding-arizona")!)
            ]
        case .prescottArea:
            [
                ("City of Prescott · Birdwatching", URL(string: "https://prescott-az.gov/rec-services/recreation-areas-prescott/lakes/birdwatching/")!),
                ("Audubon · Birding in Arizona", URL(string: "https://www.audubon.org/magazine/birding-arizona")!)
            ]
        case .southernArizona:
            [
                ("Tucson Bird Alliance · Sweetwater Wetlands", URL(string: "https://tucsonbirds.org/sweetwater-wetlands/")!),
                ("Tucson Bird Alliance · Birds of Southeast Arizona", URL(string: "https://tucsonbirds.org/meet-your-birds/")!)
            ]
        case .pugetSound:
            [
                ("Audubon · Birds of Seward Park", URL(string: "https://www.audubon.org/seward-park/explore/birds")!),
                ("Audubon · Seward Park seasonal checklist", URL(string: "https://media.audubon.org/2025-12/birds_of_seward_park.pdf")!)
            ]
        case .centralFlorida:
            [
                ("Florida FWC · Upper St. Johns River Marsh", URL(string: "https://myfwc.com/recreation/cooperative/upper-st-johns-river-marsh/")!),
                ("Florida FWC · Seasonal wildlife viewing", URL(string: "https://myfwc.com/viewing/how/before-you-go/")!),
                ("Florida FWC · Goodwin waterfowl", URL(string: "https://myfwc.com/recreation/lead/tm-goodwin/wildlife/")!),
                ("Florida FWC · Chinsegut nesting birds", URL(string: "https://myfwc.com/recreation/lead/chinsegut/wildlife/")!)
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
        case .northernArizona:
            [
                GuideBird("Common Raven", "Watch for a large black bird with a heavy bill and a wedge-shaped tail in flight."),
                GuideBird("Mountain Chickadee", "Check pine branches for a small bird with a black cap and a white eyebrow."),
                GuideBird("Northern Flicker", "Look for a spotted woodpecker feeding on the ground. Western birds flash orange-red under the wings."),
                GuideBird("Pygmy Nuthatch", "Watch pine trunks and branches for a tiny bird with a brown-gray cap and a short tail."),
                GuideBird("Steller’s Jay", "Look near conifers for a deep-blue jay with a dark, upright crest.")
            ]
        case .prescottArea:
            [
                GuideBird("Acorn Woodpecker", "Check oak and pine trunks for a red crown, a pale face, and branches peppered with stored acorns."),
                GuideBird("Bridled Titmouse", "Look in oak foliage for a small gray bird with a crest and a bold black-and-white face."),
                GuideBird("Great Blue Heron", "Scan lake edges for a tall gray-blue bird with a long neck and dagger-shaped bill."),
                GuideBird("Pygmy Nuthatch", "Watch for small, active groups moving along pine limbs and trunks."),
                GuideBird("Spotted Towhee", "Watch under brush for rusty sides, white spots on dark wings, and a red eye on adults.")
            ]
        case .southernArizona:
            [
                GuideBird("Abert’s Towhee", "Check the ground below dense shrubs for a plain brown bird with a dark patch at the base of its bill."),
                GuideBird("Cactus Wren", "Look for a bold white eyebrow and a spotted breast on a wren perched above cactus or thorny shrubs."),
                GuideBird("Gambel’s Quail", "Watch desert edges for groups running between shrubs. Both sexes have a curved head plume."),
                GuideBird("Gila Woodpecker", "Scan saguaros for a tan-headed woodpecker with black-and-white bars across its back."),
                GuideBird("Vermilion Flycatcher", "Watch exposed perches near open ground and water. Males have a bright red crown and underside.")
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

    func seasonalBirds(_ season: BirdGuideSeason) -> [GuideBird] {
        switch (self, season) {
        case (.centralArizona, .winter):
            [
                GuideBird("American Wigeon", "Scan ponds for dabbling ducks. Males often show a pale crown and a green patch behind the eye."),
                GuideBird("Yellow-rumped Warbler", "Check trees along ponds. Look for a yellow patch just above the tail, especially as the bird flies away.")
            ]
        case (.centralArizona, .springAndSummer):
            [
                GuideBird("Ash-throated Flycatcher", "Watch open perches on desert trees. Look for a pale gray throat, a faint yellow belly, and rusty edging on the wings."),
                GuideBird("White-winged Dove", "Check trees and open ground. In flight, broad white stripes stand out against the darker outer wings.")
            ]
        case (.northernArizona, .winter):
            [
                GuideBird("Dark-eyed Junco", "Look for small flocks feeding on the ground. White outer tail feathers flash when they take flight."),
                GuideBird("Bald Eagle", "Scan open water and nearby tall trees. Adults have a white head and tail.")
            ]
        case (.northernArizona, .springAndSummer):
            [
                GuideBird("Broad-tailed Hummingbird", "Check flowering meadows and woodland edges. Males can make a sharp metallic trill in flight."),
                GuideBird("Violet-green Swallow", "Scan above open ground and water for swallows with white cheeks and white patches at the sides of the rump.")
            ]
        case (.prescottArea, .winter):
            [
                GuideBird("Northern Pintail", "Scan lake shallows for slender ducks. Males show a long pointed tail and white running up the side of the neck."),
                GuideBird("Northern Shoveler", "Look for a large, spatula-shaped bill on ducks sweeping the water surface.")
            ]
        case (.prescottArea, .springAndSummer):
            [
                GuideBird("Bullock’s Oriole", "Scan cottonwood crowns. Adult males have an orange face, a black line through the eye, and a white wing patch."),
                GuideBird("Yellow Warbler", "Watch willows and cottonwoods near water for a small yellow bird. Males often show fine rusty streaks on the breast.")
            ]
        case (.southernArizona, .winter):
            [
                GuideBird("American Wigeon", "Scan open ponds for dabbling ducks. Males often show a pale crown and a green patch behind the eye."),
                GuideBird("Northern Shoveler", "Look for a broad, flat bill as these ducks feed near the surface of ponds.")
            ]
        case (.southernArizona, .springAndSummer):
            [
                GuideBird("Black-chinned Hummingbird", "Watch flowering shrubs and exposed perches. In good light, males show a narrow purple band below a dark throat."),
                GuideBird("Lucy’s Warbler", "Check mesquite and streamside trees for a small gray warbler. A quick view of the rusty rump can help identify it.")
            ]
        case (.pugetSound, .winter):
            [
                GuideBird("Bufflehead", "Scan open water for this little diving duck. Males have a large white patch at the back of the head."),
                GuideBird("Golden-crowned Sparrow", "Look low along brushy edges for a large sparrow with a small yellow patch on the crown.")
            ]
        case (.pugetSound, .springAndSummer):
            [
                GuideBird("Rufous Hummingbird", "Watch flowering shrubs. Adult males show rusty orange on the back and flanks."),
                GuideBird("Violet-green Swallow", "Scan over ponds for quick flights. Look for a white belly and bright white patches at the sides of the rump.")
            ]
        case (.centralFlorida, .winter):
            [
                GuideBird("American Robin", "Check lawns and fruiting trees for flocks. Look for an orange breast and a gray-brown back."),
                GuideBird("Ring-necked Duck", "Look for diving ducks on ponds. A peaked head and a white band near the bill tip are easier to see than the neck ring.")
            ]
        case (.centralFlorida, .springAndSummer):
            [
                GuideBird("Summer Tanager", "Scan the leafy canopy. Males are red with a pale bill, while females are yellowish."),
                GuideBird("White-eyed Vireo", "Check dense shrubs for a small bird with pale eyes in adults, yellow around the eyes, and two white wing bars.")
            ]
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

struct StarterBird: Identifiable {
    let photo: HomePhoto
    let habitat: LocalizedStringKey
    let fieldMark: String

    var id: String { photo.id }

    static let catalog = [
        StarterBird(
            photo: HomePhoto(id: "GuideGreatBlueHeron", title: "Great Blue Heron", credit: "Jeff Kubina",
                             sourceFile: "Great_Blue_Heron.jpg", licenseName: "CC BY-SA 2.0",
                             licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/2.0/")!),
            habitat: "Pond edges",
            fieldMark: "Scan shallow water for a tall gray-blue bird standing still, with a long neck and pointed bill."
        ),
        StarterBird(
            photo: HomePhoto(id: "GuideGambelsQuail", title: "Gambel’s Quail", credit: "Kevin Bondelli",
                             sourceFile: "Male_Gambel's_Quail_in_Mesa,_Arizona.jpg", licenseName: "CC BY-SA 3.0",
                             licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/3.0/")!),
            habitat: "Desert shrubs",
            fieldMark: "Watch the edges of desert landscaping for groups with curled head plumes. Males have a black face edged in white."
        ),
        StarterBird(
            photo: HomePhoto(id: "GuideRedTailedHawk", title: "Red-tailed Hawk", credit: "Mike Budd / U.S. Fish and Wildlife Service",
                             sourceFile: "Red-tailed_hawk_perched_in_a_tree_(51157722583).jpg", licenseName: "Public domain (U.S.)",
                             licenseURL: URL(string: "https://creativecommons.org/publicdomain/mark/1.0/")!),
            habitat: "Tall perches",
            fieldMark: "Scan trees and poles near open ground. Adults often have a rusty tail, while young birds can have a banded brown tail."
        )
    ]
}

struct BirdDiscoveryView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("birdGuideRegion") private var region = BirdGuideRegion.centralArizona
    @State private var season = BirdGuideSeason.current

    let groups: [BirdGroup]
    var featuredBird: StarterBird? = nil
    let openGallery: (String) -> Void

    var body: some View {
        NavigationStack {
            List {
                if let featuredBird {
                    Section {
                        Image(featuredBird.photo.id)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 240)
                            .accessibilityLabel(featuredBird.photo.title)
                        Text(verbatim: featuredBird.fieldMark)
                            .font(.subheadline)
                    } header: {
                        Text(verbatim: featuredBird.photo.title)
                    }
                }
                Section {
                    Picker("Region", selection: $region) {
                        ForEach(BirdGuideRegion.allCases) { region in
                            Text(region.title).tag(region)
                        }
                    }
                } footer: {
                    Text(region.habitat)
                }
                Section("Seasonal birds") {
                    Picker("Season", selection: $season) {
                        ForEach(BirdGuideSeason.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    ForEach(region.seasonalBirds(season), content: birdRow)
                }
                Section("Birds to look for") {
                    ForEach(region.birds, content: birdRow)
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
