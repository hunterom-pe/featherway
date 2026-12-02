import ImageIO
import SwiftUI
import UniformTypeIdentifiers

struct SightingPhoto: View {
    let url: URL
    let isThumbnail: Bool
    var allowsZoom = true
    @State private var photo: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let photo {
                if isThumbnail {
                    Image(uiImage: photo).resizable().scaledToFill()
                } else if allowsZoom {
                    ZoomablePhoto(image: photo)
                } else {
                    Image(uiImage: photo).resizable().scaledToFit()
                }
            } else if failed {
                Label("Photo unavailable", systemImage: "photo")
            } else {
                ProgressView()
            }
        }
        .task(id: url) {
            let image = await Self.load(url, maximumSize: isThumbnail ? 400 : 2400)
            guard !Task.isCancelled else { return }
            photo = image
            failed = image == nil
        }
    }

    static func load(_ url: URL, maximumSize: Int) async -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumSize
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: image)
    }
}

private struct ZoomablePhoto: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> PhotoScrollView {
        PhotoScrollView(frame: .zero)
    }

    func updateUIView(_ view: PhotoScrollView, context: Context) {
        if view.photo.image !== image {
            view.photo.image = image
            view.resetFit()
        }
    }
}

private final class PhotoScrollView: UIScrollView, UIScrollViewDelegate {
    let photo = UIImageView()
    private var fittedSize = CGSize.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        maximumZoomScale = 4
        contentInsetAdjustmentBehavior = .never
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        clipsToBounds = true
        addSubview(photo)
        photo.isAccessibilityElement = true
        photo.accessibilityLabel = "Sighting photo"
        photo.accessibilityTraits = .image
        let tap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom(_:)))
        tap.numberOfTapsRequired = 2
        addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) { nil }

    func resetFit() {
        fittedSize = .zero
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let image = photo.image, bounds.width > 0, bounds.height > 0 else { return }
        let needsFit = fittedSize != bounds.size
        if needsFit {
            fittedSize = bounds.size
            setZoomScale(1, animated: false)
            let fit = min(bounds.width / image.size.width, bounds.height / image.size.height)
            let size = CGSize(width: image.size.width * fit, height: image.size.height * fit)
            photo.frame = CGRect(origin: .zero, size: size)
            contentSize = size
        }
        let horizontal = max(0, (bounds.width - photo.frame.width) / 2)
        let vertical = max(0, (bounds.height - photo.frame.height) / 2)
        let inset = UIEdgeInsets(top: vertical, left: horizontal, bottom: vertical, right: horizontal)
        if contentInset != inset { contentInset = inset }
        if needsFit { contentOffset = CGPoint(x: -horizontal, y: -vertical) }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { photo }

    @objc private func toggleZoom(_ tap: UITapGestureRecognizer) {
        let animated = !UIAccessibility.isReduceMotionEnabled
        if zoomScale > minimumZoomScale {
            setZoomScale(minimumZoomScale, animated: animated)
        } else {
            let point = tap.location(in: photo)
            let size = CGSize(width: bounds.width / 2, height: bounds.height / 2)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                            width: size.width, height: size.height), animated: animated)
        }
    }
}

struct FeatherwayShareCard: Identifiable, Transferable {
    let id = UUID()
    let image: UIImage
    let jpeg: Data
    var filename = "Featherway Sighting"

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .jpeg) { card in card.jpeg }
            .suggestedFileName { card in card.filename }
    }
}

struct SightingDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let url: URL
    let savedBirdNames: [String]
    let onUpdate: (SightingDetails) -> Void
    let onDelete: () -> Void
    let onOpenLocationHistory: (String?, Int?) -> Void
    let onOpenDayHistory: (Date) -> Void
    let onOpenBirdGallery: () -> Void
    @State private var details: SightingDetails
    private enum EditorMode: Identifiable {
        case edit, identify

        var id: Self { self }
    }

    @State private var editorMode: EditorMode?
    @State private var observedDay = Date.now
    @State private var observedTime = Date.now
    @State private var notes = ""
    @State private var name = ""
    @State private var course = ""
    @State private var hole: Int?
    @State private var saveFailed = false
    @State private var confirmingDelete = false
    @State private var deleteFailed = false
    @State private var shareCard: FeatherwayShareCard?
    @State private var preparingCard = false
    @State private var shareFailed = false
    @State private var showingFullPhoto = false

    init(url: URL, initial: SightingDetails, savedBirdNames: [String], onUpdate: @escaping (SightingDetails) -> Void,
         onDelete: @escaping () -> Void,
         onOpenLocationHistory: @escaping (String?, Int?) -> Void,
         onOpenDayHistory: @escaping (Date) -> Void,
         onOpenBirdGallery: @escaping () -> Void) {
        self.url = url
        self.savedBirdNames = savedBirdNames
        self.onUpdate = onUpdate
        self.onDelete = onDelete
        self.onOpenLocationHistory = onOpenLocationHistory
        self.onOpenDayHistory = onOpenDayHistory
        self.onOpenBirdGallery = onOpenBirdGallery
        _details = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Button {
                        showingFullPhoto = true
                    } label: {
                        SightingPhoto(url: url, isThumbnail: false, allowsZoom: false)
                            .frame(maxWidth: .infinity, minHeight: 160, maxHeight: 280)
                            .background(HomeView.Palette.stone)
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .font(.footnote.weight(.semibold))
                                    .padding(9)
                                    .background(HomeView.Palette.ivory, in: .circle)
                                    .padding(10)
                            }
                            .clipShape(.rect(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open sighting photo")
                    .accessibilityHint("Opens the full photo with zoom controls.")

                    detailCard {
                        if let name = details.name {
                            detailLink(name, icon: "bird", action: onOpenBirdGallery)
                                .font(.system(.title2, design: .serif).weight(.medium))
                                .accessibilityAddTraits(.isHeader)
                                .accessibilityHint("Opens this bird’s photos in My Birds.")
                        } else {
                            Text("Unnamed sighting")
                                .font(.system(.title2, design: .serif).weight(.medium))
                                .accessibilityAddTraits(.isHeader)
                            Button("Identify Bird", systemImage: "sparkles") {
                                openEditor(identify: true)
                            }
                            .buttonStyle(.bordered)
                            .disabled(preparingCard)
                        }
                    }

                    if let location = details.location, !location.displayText.isEmpty {
                        detailCard {
                            Text("Course & Hole")
                                .font(.system(.headline, design: .serif))
                                .accessibilityAddTraits(.isHeader)
                            if !location.courseKey.isEmpty {
                                detailLink(location.course, icon: "mappin") {
                                    onOpenLocationHistory(location.courseKey, nil)
                                }
                                .accessibilityHint("Opens History filtered to this course.")
                            }
                            if let hole = location.hole {
                                detailLink("Hole \(hole)", icon: "flag") {
                                    onOpenLocationHistory(location.courseKey.isEmpty ? nil : location.courseKey, hole)
                                }
                                .accessibilityHint("Opens matching sightings in History.")
                            }
                        }
                    }

                    let date = details.observedAt ?? SightingFiles.savedAt(for: url)
                    if date != nil || details.notes != nil {
                        detailCard {
                            Text("Sighting Details")
                                .font(.system(.headline, design: .serif))
                                .accessibilityAddTraits(.isHeader)
                            if let date {
                                detailLink(date.formatted(date: .long, time: .shortened), icon: "calendar") {
                                    onOpenDayHistory(date)
                                }
                                .accessibilityHint("Opens this day in History.")
                            }
                            if let notes = details.notes {
                                Divider()
                                Text("Field notes").font(.subheadline.weight(.semibold))
                                Text(verbatim: notes)
                            }
                        }
                    }
                }
                .padding(14)
            }
            .background(HomeView.Palette.ivory)
            .navigationTitle("Sighting")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        preparingCard = true
                        Task { await prepareShareCard() }
                    } label: {
                        Label("Share sighting", systemImage: "square.and.arrow.up")
                    }
                    .disabled(preparingCard)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit") { openEditor() }
                        .disabled(preparingCard)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Delete Sighting", systemImage: "trash", role: .destructive) {
                            confirmingDelete = true
                        }
                    } label: {
                        Label("More sighting actions", systemImage: "ellipsis.circle")
                    }
                    .disabled(preparingCard)
                }
            }
        }
        .tint(HomeView.Palette.forest)
        .fullScreenCover(isPresented: $showingFullPhoto) {
            NavigationStack {
                SightingPhoto(url: url, isThumbnail: false)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(HomeView.Palette.ivory)
                    .navigationTitle("Sighting Photo")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { showingFullPhoto = false }
                        }
                    }
            }
            .tint(HomeView.Palette.forest)
        }
        .confirmationDialog("Delete this sighting?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete Sighting", role: .destructive) {
                do {
                    try SightingFiles.delete(url)
                    onDelete()
                } catch {
                    deleteFailed = true
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently removes the photo and its saved details from Featherway.")
        }
        .alert("Couldn’t delete the sighting", isPresented: $deleteFailed) {
            Button("OK") {}
        } message: {
            Text("Try again from the sighting.")
        }
        .sheet(item: $shareCard) { card in
            NavigationStack {
                VStack(spacing: 16) {
                    Image(uiImage: card.image)
                        .resizable()
                        .scaledToFit()
                        .accessibilityLabel("Featherway sighting card")
                    ShareLink(item: card, preview: SharePreview("Featherway sighting", image: Image(uiImage: card.image))) {
                        Label("Share Card", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(HomeView.Palette.ivory)
                .navigationTitle("Share Sighting")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { shareCard = nil }
                    }
                }
            }
            .tint(HomeView.Palette.forest)
        }
        .alert("Couldn’t prepare the share card", isPresented: $shareFailed) {
            Button("OK") {}
        } message: {
            Text("Try sharing this sighting again.")
        }
        .sheet(item: $editorMode) { mode in
            NavigationStack {
                Form {
                    Section("Bird name") {
                        TextField("Optional", text: $name)
                        SavedBirdNameChoices(names: savedBirdNames, selection: $name)
                        BirdIdentificationControl(birdName: $name, autoStart: mode == .identify) {
                            await SightingPhoto.load(url, maximumSize: 2400)
                        }
                    }
                    Section("Golf course") { TextField("Optional", text: $course) }
                    Picker("Hole", selection: $hole) {
                        Text("None").tag(nil as Int?)
                        ForEach(1...18, id: \.self) { number in
                            Text(number.formatted()).tag(Optional(number))
                        }
                    }
                    Section("When you saw it") {
                        DatePicker("Date", selection: $observedDay, displayedComponents: .date)
                        DatePicker("Time", selection: $observedTime, displayedComponents: .hourAndMinute)
                            .datePickerStyle(.wheel)
                    }
                    Section("Field notes") {
                        TextField("Optional", text: $notes, axis: .vertical)
                            .lineLimit(2...6)
                            .textInputAutocapitalization(.sentences)
                    }
                }
                .textInputAutocapitalization(.words)
                .scrollContentBackground(.hidden)
                .background(HomeView.Palette.ivory)
                .navigationTitle("Edit sighting")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { editorMode = nil }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { save() }
                    }
                }
                .alert("Couldn’t save changes", isPresented: $saveFailed) {
                    Button("OK") {}
                } message: {
                    Text("Your edits are still here. Check available storage and try again.")
                }
            }
            .tint(HomeView.Palette.forest)
        }
    }

    private func detailCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6, content: content)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HomeView.Palette.stone.opacity(0.30), in: .rect(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(HomeView.Palette.sage.opacity(0.24))
                    .allowsHitTesting(false)
            }
    }

    private func detailLink(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Label {
                    Text(verbatim: title)
                } icon: {
                    Image(systemName: icon)
                        .foregroundStyle(HomeView.Palette.copper)
                        .accessibilityHidden(true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @MainActor
    private func prepareShareCard() async {
        defer { preparingCard = false }
        guard let photo = await SightingPhoto.load(url, maximumSize: 1200) else {
            shareFailed = true
            return
        }
        let renderer = ImageRenderer(content:
            VStack(alignment: .leading, spacing: 12) {
                Label("Featherway", systemImage: "bird")
                    .font(.system(.headline, design: .serif))
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 480)
                    .clipShape(.rect(cornerRadius: 12))
                Text(verbatim: details.name ?? "Bird sighting")
                    .font(.system(size: 32, weight: .semibold, design: .serif))
                if let location = details.location, !location.displayText.isEmpty {
                    Text(verbatim: location.displayText)
                        .font(.system(size: 18))
                }
            }
            .foregroundStyle(HomeView.Palette.forest)
            .padding(24)
            .frame(width: 480, alignment: .leading)
            .background(HomeView.Palette.ivory)
            .environment(\.colorScheme, .light)
            .environment(\.dynamicTypeSize, .large)
        )
        renderer.scale = 2
        guard let image = renderer.uiImage, let jpeg = image.jpegData(compressionQuality: 0.9) else {
            shareFailed = true
            return
        }
        shareCard = FeatherwayShareCard(image: image, jpeg: jpeg)
    }

    private func openEditor(identify: Bool = false) {
        name = details.name ?? ""
        course = details.location?.course ?? ""
        hole = details.location?.hole
        notes = details.notes ?? ""
        let date = details.observedAt ?? SightingFiles.savedAt(for: url) ?? .now
        observedDay = date
        observedTime = date
        editorMode = identify ? .identify : .edit
    }

    private func save() {
        let observedAt = SightingFiles.sightingTimestamp(day: observedDay, time: observedTime)
        let updated = SightingDetails(name: name, location: SightingLocation(course: course, hole: hole), notes: notes, observedAt: observedAt, roundID: details.roundID)
        do {
            try SightingFiles.update(updated, for: url)
            details = updated
            onUpdate(updated)
            editorMode = nil
        } catch {
            saveFailed = true
        }
    }
}
