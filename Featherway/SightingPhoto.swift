import ImageIO
import SwiftUI

struct SightingPhoto: View {
    let url: URL
    let isThumbnail: Bool
    @State private var photo: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let photo {
                if isThumbnail {
                    Image(uiImage: photo).resizable().scaledToFill()
                } else {
                    ZoomablePhoto(image: photo)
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

    private static func load(_ url: URL, maximumSize: Int) async -> UIImage? {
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

struct SightingDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let url: URL
    let onUpdate: (SightingDetails) -> Void
    let onOpenCourseHistory: (SightingLocation) -> Void
    let onOpenBirdGallery: () -> Void
    @State private var details: SightingDetails
    @State private var editing = false
    @State private var notes = ""
    @State private var name = ""
    @State private var course = ""
    @State private var hole: Int?
    @State private var saveFailed = false

    init(url: URL, initial: SightingDetails, onUpdate: @escaping (SightingDetails) -> Void,
         onOpenCourseHistory: @escaping (SightingLocation) -> Void,
         onOpenBirdGallery: @escaping () -> Void) {
        self.url = url
        self.onUpdate = onUpdate
        self.onOpenCourseHistory = onOpenCourseHistory
        self.onOpenBirdGallery = onOpenBirdGallery
        _details = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            VStack {
                if let name = details.name {
                    Button(action: onOpenBirdGallery) {
                        HStack {
                            Text(verbatim: name)
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: 44)
                    }
                    .font(.system(.title, design: .serif))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityHint("Opens this bird’s photos in My Birds.")
                } else {
                    Text("Your bird photo")
                        .font(.system(.title, design: .serif))
                        .accessibilityAddTraits(.isHeader)
                }
                if let date = SightingFiles.savedAt(for: url) {
                    Text(date.formatted(date: .long, time: .shortened))
                        .font(.subheadline)
                        .foregroundStyle(HomeView.Palette.sage)
                }
                if let location = details.location {
                    if !location.courseKey.isEmpty {
                        Button {
                            onOpenCourseHistory(location)
                        } label: {
                            HStack {
                                Label(location.course, systemImage: "mappin")
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .accessibilityHidden(true)
                            }
                            .frame(minHeight: 44)
                        }
                        .accessibilityHint("Opens History filtered to this course.")
                    }
                    if let hole = location.hole { Label("Hole \(hole)", systemImage: "flag") }
                }
                SightingPhoto(url: url, isThumbnail: false)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if let notes = details.notes {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Field notes").font(.headline)
                        ScrollView {
                            Text(verbatim: notes)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 120)
                        .scrollBounceBehavior(.basedOnSize)
                    }
                }
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }
            .padding()
            .background(HomeView.Palette.ivory)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ShareLink(item: url) {
                        Label("Share photo", systemImage: "square.and.arrow.up")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit") {
                        name = details.name ?? ""
                        course = details.location?.course ?? ""
                        hole = details.location?.hole
                        notes = details.notes ?? ""
                        editing = true
                    }
                }
            }
        }
        .tint(HomeView.Palette.forest)
        .sheet(isPresented: $editing) {
            NavigationStack {
                Form {
                    Section("Bird name") { TextField("Optional", text: $name) }
                    Section("Golf course") { TextField("Optional", text: $course) }
                    Picker("Hole", selection: $hole) {
                        Text("None").tag(nil as Int?)
                        ForEach(1...18, id: \.self) { number in
                            Text(number.formatted()).tag(Optional(number))
                        }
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
                        Button("Cancel") { editing = false }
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

    private func save() {
        let updated = SightingDetails(name: name, location: SightingLocation(course: course, hole: hole), notes: notes)
        do {
            try SightingFiles.update(updated, for: url)
            details = updated
            onUpdate(updated)
            editing = false
        } catch {
            saveFailed = true
        }
    }
}
