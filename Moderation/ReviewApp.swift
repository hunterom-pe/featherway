import SwiftUI

private let forest = Color(red: 0.09, green: 0.22, blue: 0.16)
private let ivory = Color(red: 0.976, green: 0.966, blue: 0.935)
private let copper = Color(red: 0.63, green: 0.29, blue: 0.12)
private let muted = Color(red: 0.32, green: 0.40, blue: 0.35)
private let console = URL(string: "https://icloud.developer.apple.com/")!

@main struct ReviewApp: App {
    private let catalog = Bundle.main.resourceURL.flatMap { try? Catalog(directory: $0) }
    var body: some Scene {
        Window("Featherway Review", id: "review") {
            if let catalog {
                Board(catalog: catalog).preferredColorScheme(.light)
            } else {
                Text("Missing Featherway catalogs. Rebuild the review app.")
            }
        }
        .defaultSize(width: 1020, height: 685)
        .windowResizability(.contentMinSize)
    }
}

private enum Page: String, CaseIterable {
    case pending = "Submissions", reports = "Reports", published = "Published", restrictions = "Restrictions"
    var symbol: String {
        switch self {
        case .pending: "tray"
        case .reports: "flag"
        case .published: "checkmark.seal"
        case .restrictions: "hand.raised"
        }
    }
    var caption: String {
        switch self {
        case .pending: "Check the species, course and month. Decline sensitive locations."
        case .reports: "Review sensitive locations first. Respond to concerns within 24 hours."
        case .published: "Remove a public sighting here when a contributor requests it."
        case .restrictions: "Restricted contributors can submit, but you can’t publish their entries on this Mac."
        }
    }
}

private struct Board: View {
    @StateObject var desk: Desk
    @State private var page = Page.pending
    @State private var setup = false
    @State private var search = ""
    init(catalog: Catalog) { _desk = StateObject(wrappedValue: Desk(catalog: catalog)) }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            VStack(alignment: .leading, spacing: 18) {
                header
                if let message = desk.notice {
                    Label(message, systemImage: "checkmark.circle.fill").foregroundStyle(forest)
                }
                if let error = desk.error {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                }
                if desk.updated != nil { contents }
                else {
                    Spacer()
                    Text(desk.busy ? "Checking CloudKit…" : "Queue unavailable. Refresh or check the connection.")
                        .foregroundStyle(muted).frame(maxWidth: .infinity)
                    Spacer()
                }
            }
            .padding(28).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(ivory).foregroundStyle(forest).tint(forest)
        .frame(minWidth: 900, minHeight: 610)
        .disabled(desk.busy)
        .sheet(isPresented: $setup) { Connection(desk: desk) }
        .onChange(of: desk.space) { _, _ in search = ""; page = .pending }
        .alert(item: $desk.pending) { request in
            let practice = desk.space == .practice
            let name = request.action.rawValue
            let text = Text(name)
            let perform = { Task { await desk.act(request) }; return () }
            let destructive = [.remove, .restrictAuthor].contains(request.action)
            return Alert(title: Text("\(desk.space.title) · \(name)?"),
                         message: Text(explanation(request) + (practice ? "\n\nPractice only. No data will be sent." : "")),
                         primaryButton: destructive ? .destructive(text, action: perform) : .default(text, action: perform),
                         secondaryButton: .cancel())
        }
    }

    private func explanation(_ request: Request) -> String {
        let item = request.record
        let label = summary(item)
        switch request.action {
        case .publish: return "\(label)\n\nPublish this sighting with a random contributor ID. Confirm the observation is plausible and safe to share."
        case .decline: return "\(label)\n\nClose this submission on this Mac without publishing it. The source stays in CloudKit for duplicate prevention."
        case .resolve: return "Close this report on this Mac. The public guide won’t change."
        case .remove, .restrictAuthor:
            return "\(label)\n\nDelete this public post and close its reports. This can’t be undone. The personal journal stays intact." +
                (request.action == .restrictAuthor ? " Restrict future approvals on this Mac even if removal fails. Other posts stay up." : "")
        case .allow: return "Allow future approvals for this contributor. Removed posts will stay removed."
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 9) {
                if let mark = Bundle.main.url(forResource: "mark", withExtension: "png"),
                   let image = NSImage(contentsOf: mark) {
                    Image(nsImage: image).renderingMode(.template).resizable().scaledToFit()
                        .foregroundStyle(ivory).frame(width: 30, height: 44)
                }
                Text("Featherway").font(.system(size: 24, weight: .medium, design: .serif))
            }.padding(.bottom, 27).padding(.leading, 8)
            Text("COMMUNITY").tracking(1.6).font(.caption.bold()).opacity(0.7).padding(9)
            ForEach(Page.allCases, id: \.self) { tab in
                Button {
                    page = tab
                    search = ""
                    desk.notice = nil
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: tab.symbol).frame(width: 19)
                        Text(tab.rawValue).fontWeight(.medium)
                        Spacer()
                        if desk.updated != nil {
                            Text(String(rows(tab).count)).monospacedDigit().font(.caption.bold())
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(.white.opacity(0.14), in: Capsule())
                        }
                    }.padding(11).background(.white.opacity(tab == page ? 0.15 : 0), in: RoundedRectangle(cornerRadius: 9))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Spacer()
            if desk.space == .practice {
                Text("Practice mode").font(.headline)
                Text("Sample records only. No changes reach CloudKit.").opacity(0.8).fixedSize(horizontal: false, vertical: true)
                Button("Reset samples", systemImage: "arrow.counterclockwise") {
                    search = ""; desk.practice()
                }.buttonStyle(.plain).padding(.vertical, 8)
            } else {
                Link("CloudKit Console", destination: console).tint(ivory)
                Text("History on this Mac only").opacity(0.8)
            }
            Divider().overlay(.white.opacity(0.22)).padding(.vertical, 9)
            Button("Connection settings", systemImage: "gearshape") { setup = true }.buttonStyle(.plain)
        }.foregroundStyle(ivory).padding(.horizontal, 17).padding(.vertical, 30)
            .frame(width: 225).background(forest)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(desk.space.title, systemImage: desk.space == .practice ? "leaf" : "icloud")
                    .font(.callout.weight(.semibold)).foregroundStyle(desk.space == .production ? Color.red : copper)
                Spacer()
                if desk.busy { ProgressView().controlSize(.small) }
                if desk.space != .practice {
                    if let date = desk.updated { Text("Checked " + date.formatted(date: .omitted, time: .shortened)).foregroundStyle(muted) }
                    Button("Refresh", systemImage: "arrow.clockwise") { Task { await desk.refresh() } }.keyboardShortcut("r")
                }
            }
            HStack {
                Text(page.rawValue).font(.system(size: 32, weight: .medium, design: .serif))
                Spacer()
                if page != .restrictions {
                    HStack {
                        Image(systemName: "magnifyingglass")
                        TextField("Bird or course", text: $search).textFieldStyle(.plain)
                        if !search.isEmpty { Button("Clear", systemImage: "xmark.circle.fill") { search = "" }.labelStyle(.iconOnly).buttonStyle(.plain) }
                    }.foregroundStyle(muted).padding(9).frame(width: 210).background(.white, in: RoundedRectangle(cornerRadius: 8))
                }
            }
            Text(page.caption).foregroundStyle(muted)
        }
    }

    private func rows(_ tab: Page) -> [Record] {
        switch tab {
        case .pending: desk.queue.pending(.submission)
        case .published: desk.queue.posts.sorted { $0.created > $1.created }
        case .reports: desk.queue.reports
        case .restrictions: desk.register.blocked.sorted().map { Record(kind: .post, id: $0, tag: "", created: .distantPast, contributor: $0) }
        }
    }

    private func summary(_ item: Record) -> String {
        guard item.validObservation(desk.catalog, now: Date()) else { return "Unverified sighting" }
        return item.bird + " · " + location(item)
    }

    private func location(_ item: Record) -> String {
        let parts = DateComponents(year: item.month / 100, month: item.month % 100)
        guard let date = Calendar(identifier: .gregorian).date(from: parts) else { return item.course }
        return item.course + " · " + date.formatted(.dateTime.month(.wide).year())
    }

    @ViewBuilder private var contents: some View {
        let items = rows(page).filter { item in
            let target = desk.queue.target(item) ?? item
            return search.isEmpty || summary(target).localizedCaseInsensitiveContains(search)
        }
        if items.isEmpty {
            ContentUnavailableView(search.isEmpty ? "No " + page.rawValue.lowercased() : "No matches", systemImage: page.symbol)
        } else {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(items) { item in card(item) }
                }.padding(2)
            }
        }
    }

    private func action(_ decision: Decision, _ item: Record) -> some View {
        Button(decision.rawValue) { desk.pending = Request(action: decision, record: item) }
            .controlSize(.large)
    }

    private func card(_ item: Record) -> some View {
        let post = item.kind == .report ? desk.queue.target(item) : item
        return VStack(alignment: .leading, spacing: 10) {
            if page == .restrictions {
                HStack {
                    Text("Contributor " + String(item.contributor.prefix(8))).font(.headline)
                    Spacer()
                    action(.allow, item)
                }
            } else {
                HStack {
                    if item.kind == .report {
                        Label(item.reasonTitle, systemImage: "flag.fill").foregroundStyle(copper).fontWeight(.semibold)
                    } else {
                        Text(item.kind == .post ? "Published" : "Submitted").foregroundStyle(muted)
                    }
                    Spacer()
                    Text(item.created.formatted(.relative(presentation: .named))).foregroundStyle(muted)
                        .help(item.created.formatted())
                }.font(.callout)
                if let post {
                    let valid = post.validObservation(desk.catalog, now: Date())
                    Text(valid ? post.bird : "Unverified sighting").font(.system(size: 22, weight: .medium, design: .serif))
                    if valid {
                        Text(location(post)).foregroundStyle(muted)
                    }
                    if item.kind == .submission, let issue = desk.queue.issue(item) {
                        Label(issue, systemImage: "exclamationmark.triangle").foregroundStyle(copper)
                    }
                } else { Text("No matching public post. Check the console before dismissing.").foregroundStyle(copper) }
                Divider()
                HStack {
                    if let post, let uuid = UUID(uuidString: post.contributor) {
                        Text("Contributor " + String(uuid.uuidString.prefix(8))).font(.caption).foregroundStyle(muted)
                    }
                    Spacer()
                    if item.kind == .submission {
                        action(.decline, item)
                        Button {
                            desk.pending = Request(action: .publish, record: item)
                        } label: {
                            Text("Publish").fontWeight(.medium).foregroundStyle(.white)
                                .padding(.horizontal, 16).padding(.vertical, 7).background(forest, in: Capsule())
                        }.buttonStyle(.plain).disabled(desk.queue.issue(item) != nil)
                            .opacity(desk.queue.issue(item) == nil ? 1 : 0.35)
                    } else {
                        if item.kind == .report { action(.resolve, item) }
                        if let post {
                            if desk.register.contributors.values.contains(post.contributor), !desk.register.blocked.contains(post.contributor) {
                                action(.restrictAuthor, post)
                            }
                            action(.remove, post).foregroundStyle(Color.red)
                        }
                    }
                }
            }
        }.padding(18).background(.white, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(forest.opacity(0.09)))
    }
}

private struct Connection: View {
    @ObservedObject var desk: Desk
    @Environment(\.dismiss) private var dismiss
    @State private var selected = Space.development
    @State private var publicKey = ""
    @State private var keyID = ""
    @State private var problem = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Connect to CloudKit").font(.title2.bold())
            Picker("Environment", selection: $selected) {
                ForEach(Space.allCases, id: \.self) { Text($0.title) }
            }.pickerStyle(.segmented)
            if selected == .practice {
                Text("Start over with sample data. Your saved CloudKit decisions stay on this Mac.")
            } else {
                Text(selected == .production ? "Production contains real TestFlight and App Store data." : "Start with Development and test with a known submission.")
                    .fontWeight(.medium).foregroundStyle(copper)
                Text("Use a dedicated server-to-server key for iCloud.com.huntermade.featherway. Only connect on your private moderator Mac. Keep the private key in Keychain.")
                Button("Create or show local public key") {
                    do { publicKey = try SigningKey.publicKey(selected); problem = "" }
                    catch { problem = error.localizedDescription }
                }
                if !publicKey.isEmpty {
                    Text(publicKey).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                    Button("Copy public key") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(publicKey, forType: .string)
                    }
                }
                Link("Register the public key in CloudKit Console ↗", destination: console)
                TextField("Key ID from Apple", text: $keyID).textFieldStyle(.roundedBorder)
                Text("Connect reads the public database. Each publication or removal requires your confirmation.").foregroundStyle(muted)
            }
            if !problem.isEmpty { Text(problem).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(selected == .practice ? "Start practice" : "Connect to " + selected.title) {
                    if selected == .practice { desk.practice(); dismiss(); return }
                    let target = selected
                    let id = keyID.trimmingCharacters(in: .whitespacesAndNewlines)
                    UserDefaults.standard.set(id, forKey: "keyID." + target.rawValue)
                    dismiss()
                    Task { await desk.connect(target, keyID: id) }
                }.disabled(selected != .practice && keyID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .buttonStyle(.borderedProminent)
            }
        }.padding(26).frame(width: 560).background(ivory).foregroundStyle(forest).tint(forest)
        .onChange(of: selected, initial: true) { _, space in
            publicKey = ""
            problem = ""
            keyID = UserDefaults.standard.string(forKey: "keyID." + space.rawValue) ?? ""
        }
    }
}
