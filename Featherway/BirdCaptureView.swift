import AVFoundation
import SwiftUI
import UIKit
import CoreImage

struct BirdCaptureView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var stage = Stage.checking

    let round: ActiveRound?
    let recentCourses: [String]
    let savedBirdNames: [String]
    let freeRoam: Bool
    let onSave: (URL) -> Void
    @State private var course = ""
    @State private var hole: Int?
    @State private var observedAt = Date.now
    @State private var notes = ""
    @State private var birdName = ""
    @State private var saving = false
    @State private var saveFailed = false
    @State private var showingLocation = false
    @State private var showingDetails = false

    init(round: ActiveRound?, recentCourses: [String], savedBirdNames: [String], initialPhoto: UIImage?,
         freeRoam: Bool, onSave: @escaping (URL) -> Void) {
        _stage = State(initialValue: initialPhoto.map(Stage.review) ?? .checking)
        _course = State(initialValue: round?.course ?? "")
        _hole = State(initialValue: round?.lastSavedHole)
        self.round = round
        self.recentCourses = recentCourses
        self.savedBirdNames = savedBirdNames
        self.freeRoam = freeRoam
        self.onSave = onSave
    }

    private enum Stage {
        case checking, camera, denied, restricted, unavailable, failed
        case review(UIImage)
    }

    var body: some View {
        Group {
            switch stage {
            case .checking:
                ProgressView("Opening camera…")
                    .task { await checkCamera() }
            case .camera:
                BirdCamera(onCancel: { dismiss() }) { image in
                    stage = image.map(Stage.review) ?? .failed
                }
                .ignoresSafeArea()
            case .review(let image):
                review(image)
            case .denied:
                notice("Camera access is off", "Turn on Camera in Featherway’s Settings to take a bird photo.", settings: true)
            case .restricted:
                notice("Camera access is restricted", "This iPhone’s restrictions prevent Featherway from using the camera.")
            case .unavailable:
                notice("Camera unavailable", "Open Featherway on an iPhone with an available camera.")
            case .failed:
                notice("Photo unavailable", "Return home and try taking another photo.")
            }
        }
        .foregroundStyle(HomeView.Palette.forest)
        .tint(HomeView.Palette.forest)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(HomeView.Palette.ivory.ignoresSafeArea())
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, case .denied = stage,
               AVCaptureDevice.authorizationStatus(for: .video) != .denied {
                stage = .checking
            }
        }
    }

    private func review(_ image: UIImage) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(.heronMark)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 21, height: 30)
                    .accessibilityHidden(true)
                Text("Review Sighting")
                    .font(.system(.title2, design: .serif).weight(.medium))
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .foregroundStyle(HomeView.Palette.ivory)
            .background(HomeView.Palette.forest, ignoresSafeAreaEdges: [])

            ScrollView {
                VStack(spacing: 12) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 190)
                        .background(HomeView.Palette.stone)
                        .clipShape(.rect(cornerRadius: 16))
                        .accessibilityLabel("Photo being reviewed")

                    reviewCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Bird name")
                                .font(.subheadline.weight(.medium))
                            TextField("Enter a bird name", text: $birdName)
                                .font(.system(.title2, design: .serif).weight(.medium))
                                .textInputAutocapitalization(.words)
                                .submitLabel(.done)
                                .accessibilityLabel("Bird name")
                            SavedBirdNameChoices(names: savedBirdNames, selection: $birdName)
                            Divider()
                            BirdIdentificationControl(birdName: $birdName, reviewStyle: true) { image }
                            if birdName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text("You can save without a name.")
                                    .font(.footnote)
                                    .foregroundStyle(HomeView.Palette.sage)
                            }
                        }
                    }

                    if !freeRoam {
                        reviewCard {
                            DisclosureGroup(isExpanded: $showingLocation) {
                                VStack(alignment: .leading, spacing: 10) {
                                    TextField("Golf course (optional)", text: $course)
                                        .textFieldStyle(.roundedBorder)
                                        .textInputAutocapitalization(.words)
                                        .submitLabel(.done)
                                    RecentCourseChoices(courses: recentCourses, selection: $course)
                                    holePicker
                                    if hole != nil {
                                        Button("Clear Hole") { hole = nil }
                                            .frame(minHeight: 44)
                                    }
                                }
                                .padding(.top, 10)
                            } label: {
                                reviewRow("Course & Hole", detail: locationSummary, icon: "flag")
                            }
                        }
                    }

                    reviewCard {
                        DisclosureGroup(isExpanded: $showingDetails) {
                            VStack(alignment: .leading, spacing: 10) {
                                DatePicker("Sighting date", selection: $observedAt)
                                TextField("Field notes (optional)", text: $notes, axis: .vertical)
                                    .lineLimit(2...6)
                                    .textFieldStyle(.roundedBorder)
                            }
                            .padding(.top, 10)
                        } label: {
                            reviewRow("Sighting Details",
                                      detail: observedAt.formatted(date: .abbreviated, time: .shortened),
                                      icon: "calendar")
                        }
                    }
                }
                .padding(14)
                .disabled(saving)
            }
            .scrollDismissesKeyboard(.interactively)
            reviewActions(image)
        }
        .interactiveDismissDisabled(saving)
        .alert("Couldn’t save the sighting", isPresented: $saveFailed) {
            Button("OK") {}
        } message: {
            Text("Check the available storage on this iPhone and try again. Your photo is still here.")
        }
    }

    private var locationSummary: String {
        let location = SightingLocation(course: course, hole: hole)
        return location?.displayText ?? "Add course or hole"
    }

    private func reviewCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HomeView.Palette.stone.opacity(0.30), in: .rect(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(HomeView.Palette.sage.opacity(0.24))
                    .allowsHitTesting(false)
            }
    }

    private func reviewRow(_ title: String, detail: String, icon: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(.headline, design: .serif))
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(HomeView.Palette.sage)
            }
        } icon: {
            Image(systemName: icon)
                .foregroundStyle(HomeView.Palette.copper)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func reviewActions(_ image: UIImage) -> some View {
        VStack(spacing: 4) {
            Button {
                saveSighting(image)
            } label: {
                Label(saving ? "Saving…" : "Save Sighting", systemImage: "checkmark.circle")
                    .font(.system(.title3, design: .serif).weight(.semibold))
                    .foregroundStyle(HomeView.Palette.ivory)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(HomeView.Palette.copper, in: .rect(cornerRadius: 14))
            }
            .buttonStyle(.plain)

            Button("Discard Photo", role: .cancel) { dismiss() }
                .font(.subheadline.weight(.medium))
                .frame(minHeight: 44)
        }
        .disabled(saving)
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .background(alignment: .top) {
            HomeView.Palette.ivory
                .overlay(alignment: .top) {
                    Divider().overlay(HomeView.Palette.sage.opacity(0.18))
                }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private func saveSighting(_ image: UIImage) {
        guard !saving else { return }
        saving = true
        Task {
            do {
                let location = SightingLocation(course: course, hole: hole)
                let roundID = location?.courseKey == round?.courseKey ? round?.id : nil
                let url = try await Self.save(image, name: birdName, notes: notes,
                                              observedAt: observedAt, location: location, roundID: roundID)
                onSave(url)
                dismiss()
            } catch {
                saving = false
                saveFailed = true
            }
        }
    }

    private var holePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Hole number (optional)")
                .font(.system(.headline, design: .serif))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 6)], spacing: 6) {
                ForEach(1...18, id: \.self) { number in
                    Button {
                        hole = hole == number ? nil : number
                    } label: {
                        Text(number.formatted())
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(hole == number ? HomeView.Palette.ivory : HomeView.Palette.forest)
                            .background(hole == number ? HomeView.Palette.copper : HomeView.Palette.stone,
                                        in: .rect(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Hole \(number)")
                    .accessibilityAddTraits(hole == number ? .isSelected : [])
                }
            }
        }
        .disabled(saving)
    }

    nonisolated private static func save(_ image: UIImage, name: String, notes: String, observedAt: Date, location: SightingLocation?, roundID: UUID?) async throws -> URL {
        guard let jpeg = image.jpegData(compressionQuality: 0.9) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return try SightingFiles.local.save(jpeg, name: name, location: location, notes: notes, observedAt: observedAt, roundID: roundID)
    }

    @MainActor
    private func checkCamera() async {
        if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
            guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
                stage = .unavailable
                return
            }
            _ = await AVCaptureDevice.requestAccess(for: .video)
        }
        guard !Task.isCancelled else { return }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: stage = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .unavailable
        case .denied: stage = .denied
        case .restricted: stage = .restricted
        default: stage = .unavailable
        }
    }

    private func notice(_ title: String, _ message: String, settings: Bool = false) -> some View {
        ContentUnavailableView {
            Label(title, systemImage: "camera")
        } description: {
            Text(message)
        } actions: {
            if settings, let url = URL(string: UIApplication.openSettingsURLString) {
                Button("Open Settings") { openURL(url) }
            }
            Button("Back to Home") { dismiss() }
        }
    }
}

private struct BirdCamera: UIViewControllerRepresentable {
    let onCancel: () -> Void
    let onPhoto: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let camera: BirdCamera

        init(_ camera: BirdCamera) { self.camera = camera }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            camera.onCancel()
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            camera.onPhoto(info[.originalImage] as? UIImage)
        }
    }
}

struct RecentCourseChoices: View {
    let courses: [String]
    @Binding var selection: String

    var body: some View {
        if !courses.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("Recent courses")
                    .font(.caption)
                    .foregroundStyle(HomeView.Palette.sage)
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(courses, id: \.self) { course in
                            Button {
                                selection = course
                            } label: {
                                Text(verbatim: course)
                                    .font(.subheadline)
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 44)
                                    .background(HomeView.Palette.stone, in: .capsule)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }
}

struct BirdIdentificationControl: View {
    @Binding var birdName: String
    var autoStart = false
    var reviewStyle = false
    let loadImage: () async -> UIImage?
    @State private var startedAutomatically = false
    @State private var choosingRegion = false

    @State private var identification = Identification.idle

    private enum Identification {
        case idle, checking, noMatch(centerCrop: Bool), failed, suggested([String])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch identification {
            case .idle, .failed:
                if case .failed = identification {
                    Text("Couldn’t check this photo. Try again or enter a name.")
                        .font(.footnote)
                }
                suggestButton
            case .checking:
                ProgressView("Checking photo…")
            case .noMatch(let centerCrop):
                Text("No confident bird match. You can enter a name or save it blank.")
                    .font(.footnote)
                if !centerCrop {
                    Button("Try Center Crop", systemImage: "crop") {
                        identifyBird(region: CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5))
                    }
                    .accessibilityHint("Checks the center of the photo for a bird.")
                }
            case .suggested(let names):
                VStack(alignment: .leading, spacing: 8) {
                    Text(names.count == 1 ? "Possible match" : "Possible matches")
                        .font(.subheadline.weight(.semibold))
                    ForEach(names, id: \.self) { name in
                        Button {
                            birdName = name
                            identification = .idle
                        } label: {
                            Label(name, systemImage: "plus.circle")
                                .frame(minHeight: 44)
                        }
                        .accessibilityHint("Fills in the bird name.")
                    }
                    Button("Skip") { identification = .idle }
                        .frame(minHeight: 44)
                }
                .buttonStyle(.bordered)
            }
            if case .checking = identification {
                EmptyView()
            } else {
                Button("Choose Photo Area", systemImage: "viewfinder") { choosingRegion = true }
                    .font(reviewStyle ? .subheadline : nil)
                    .frame(minHeight: reviewStyle ? 44 : nil, alignment: .leading)
                    .buttonStyle(.borderless)
            }
        }
        .sheet(isPresented: $choosingRegion) {
            BirdRegionPicker(loadImage: loadImage) { image, region in
                choosingRegion = false
                identifyBird(region: region, source: image)
            }
        }
        .task(id: autoStart) {
            guard autoStart, !startedAutomatically else { return }
            startedAutomatically = true
            identifyBird()
        }
    }

    @ViewBuilder
    private var suggestButton: some View {
        let button = Button {
            identifyBird()
        } label: {
            Label("Suggest Bird Name", systemImage: "sparkles")
        }
        if reviewStyle {
            button
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.large)
        } else {
            button
        }
    }

    private func identifyBird(region: CGRect? = nil, source: UIImage? = nil) {
        identification = .checking
        Task {
            do {
                let image: UIImage?
                if let source { image = source } else { image = await loadImage() }
                guard let image else { throw CocoaError(.fileReadCorruptFile) }
                let names = try await Self.suggestBirds(in: image, region: region)
                identification = names.isEmpty ? .noMatch(centerCrop: region != nil) : .suggested(names)
            } catch {
                identification = .failed
            }
        }
    }

    nonisolated private static func suggestBirds(in image: UIImage, region: CGRect?) async throws -> [String] {
        // The camera can deliver upright display orientation separately from the pixel data.
        let orientation: CGImagePropertyOrientation = switch image.imageOrientation {
        case .up: .up
        case .upMirrored: .upMirrored
        case .down: .down
        case .downMirrored: .downMirrored
        case .left: .left
        case .leftMirrored: .leftMirrored
        case .right: .right
        case .rightMirrored: .rightMirrored
        @unknown default: .up
        }

        let pixels = image.cgImage.map { CIImage(cgImage: $0) } ?? image.ciImage
        guard let pixels,
              let model = Bundle.main.url(forResource: "FeatherwayBirdSpecies", withExtension: "mlmodelc"),
              let labels = Bundle.main.url(forResource: "BirdSpeciesLabels", withExtension: "json") else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let classifier = try BirdSpecies(modelURL: model, labelsURL: labels)
        return try classifier.suggestions(for: pixels.oriented(orientation), region: region)
    }
}

struct SavedBirdNameChoices: View {
    let names: [String]
    @Binding var selection: String

    var body: some View {
        let query = selection.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty, !names.contains(query) {
            let matches = names.filter { $0.localizedStandardContains(query) }.prefix(3)
            if !matches.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Saved bird names")
                        .font(.caption)
                        .foregroundStyle(HomeView.Palette.sage)
                    ForEach(matches, id: \.self) { name in
                        Button {
                            selection = name
                        } label: {
                            Text(verbatim: name)
                                .frame(minHeight: 44, alignment: .leading)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
    }
}

private struct BirdRegionPicker: View {
    @Environment(\.dismiss) private var dismiss
    let loadImage: () async -> UIImage?
    let onCheck: (UIImage, CGRect) -> Void
    @State private var image: UIImage?
    @State private var loadFailed = false
    @State private var x = 0.5
    @State private var y = 0.5
    @State private var size = 0.5

    private var region: CGRect {
        let left = min(max(x - size / 2, 0), 1 - size)
        let top = min(max(y - size / 2, 0), 1 - size)
        return CGRect(x: left, y: top, width: size, height: size)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let image {
                        Text("Tap or drag the box over the bird.")
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .overlay {
                                GeometryReader { geometry in
                                    let width = geometry.size.width
                                    let height = geometry.size.height
                                    Rectangle()
                                        .strokeBorder(.white, lineWidth: 3)
                                        .shadow(color: .black, radius: 2)
                                        .frame(width: width * region.width, height: height * region.height)
                                        .position(x: width * region.midX, y: height * region.midY)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                        .contentShape(Rectangle())
                                        .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                                            guard width > 0, height > 0 else { return }
                                            x = min(max(value.location.x / width, 0), 1)
                                            y = min(max(value.location.y / height, 0), 1)
                                        })
                                }
                            }
                            .accessibilityHidden(true)
                        Slider(value: $size, in: 0.15...0.9) { Text("Box size") }
                        if UIAccessibility.isVoiceOverRunning {
                            Slider(value: $x, in: 0...1) { Text("Horizontal position") }
                            Slider(value: $y, in: 0...1) { Text("Vertical position") }
                        }
                    } else if loadFailed {
                        ContentUnavailableView("Couldn’t open the photo", systemImage: "photo")
                    } else {
                        ProgressView("Opening photo…")
                    }
                }
                .padding()
            }
            .background(HomeView.Palette.ivory)
            .navigationTitle("Choose Photo Area")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Check Area") {
                        if let image { onCheck(image, region) }
                    }
                    .disabled(image == nil)
                }
            }
            .task {
                image = await loadImage()
                loadFailed = image == nil
            }
        }
        .tint(HomeView.Palette.forest)
    }
}
