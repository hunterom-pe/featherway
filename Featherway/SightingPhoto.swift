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
                Image(uiImage: photo)
                    .resizable()
                    .aspectRatio(contentMode: isThumbnail ? .fill : .fit)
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

struct SightingDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let url: URL
    let onUpdate: (SightingDetails) -> Void
    @State private var details: SightingDetails
    @State private var editing = false
    @State private var name = ""
    @State private var course = ""
    @State private var hole: Int?
    @State private var saveFailed = false

    init(url: URL, initial: SightingDetails, onUpdate: @escaping (SightingDetails) -> Void) {
        self.url = url
        self.onUpdate = onUpdate
        _details = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            VStack {
                Text(verbatim: details.name ?? "Your bird photo")
                    .font(.system(.title, design: .serif))
                    .accessibilityAddTraits(.isHeader)
                if let location = details.location {
                    if !location.course.isEmpty { Label(location.course, systemImage: "mappin") }
                    if let hole = location.hole { Label("Hole \(hole)", systemImage: "flag") }
                }
                SightingPhoto(url: url, isThumbnail: false)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }
            .padding()
            .background(HomeView.Palette.ivory)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit") {
                        name = details.name ?? ""
                        course = details.location?.course ?? ""
                        hole = details.location?.hole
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
        let updated = SightingDetails(name: name, location: SightingLocation(course: course, hole: hole))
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
