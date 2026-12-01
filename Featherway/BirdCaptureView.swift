import AVFoundation
import SwiftUI
import UIKit
import CoreImage

struct BirdCaptureView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var stage = Stage.checking

    let recentCourses: [String]
    let savedBirdNames: [String]
    let onSave: (URL) -> Void
    @State private var course = ""
    @State private var hole: Int?
    @State private var notes = ""
    @State private var birdName = ""
    @State private var saving = false
    @State private var saveFailed = false

    init(round: ActiveRound?, recentCourses: [String], savedBirdNames: [String], initialPhoto: UIImage?, onSave: @escaping (URL) -> Void) {
        _stage = State(initialValue: initialPhoto.map(Stage.review) ?? .checking)
        _course = State(initialValue: round?.course ?? "")
        self.recentCourses = recentCourses
        self.savedBirdNames = savedBirdNames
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
                VStack(spacing: 0) {
                    HStack {
                        Image(.heronMark)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 29, height: 42)
                            .accessibilityHidden(true)
                        Text("Featherway")
                            .font(.system(.title, design: .serif))
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .foregroundStyle(HomeView.Palette.ivory)
                    .background(HomeView.Palette.forest)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            holePicker
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .clipShape(.rect(cornerRadius: 16))
                                .accessibilityLabel("Your captured photo")
                            Text("Your bird photo")
                                .font(.system(.largeTitle, design: .serif))
                                .accessibilityAddTraits(.isHeader)
                            TextField("Bird name (optional)", text: $birdName)
                                .textFieldStyle(.roundedBorder)
                                .textInputAutocapitalization(.words)
                                .submitLabel(.done)
                                .disabled(saving)
                            SavedBirdNameChoices(names: savedBirdNames, selection: $birdName)
                                .disabled(saving)
                            BirdIdentificationControl(birdName: $birdName) { image }
                                .disabled(saving)
                            TextField("Golf course (optional)", text: $course)
                                .textFieldStyle(.roundedBorder)
                                .textInputAutocapitalization(.words)
                                .submitLabel(.done)
                                .disabled(saving)
                            RecentCourseChoices(courses: recentCourses, selection: $course)
                                .disabled(saving)
                            TextField("Field notes (optional)", text: $notes, axis: .vertical)
                                .lineLimit(2...6)
                                .textFieldStyle(.roundedBorder)
                                .disabled(saving)
                        }
                        .padding()
                    }
                    Button(saving ? "Saving…" : "Save Sighting") {
                        guard !saving else { return }
                        saving = true
                        Task {
                            do {
                                let url = try await Self.save(image, name: birdName, notes: notes, location: SightingLocation(course: course, hole: hole))
                                onSave(url)
                                dismiss()
                            } catch {
                                saving = false
                                saveFailed = true
                            }
                        }
                    }
                    .disabled(saving)
                        .foregroundStyle(HomeView.Palette.ivory)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .padding(.top, 8)
                    Button("Discard Photo", role: .cancel) { dismiss() }
                        .disabled(saving)
                        .padding(.top, 20)
                        .padding(.bottom, 6)
                }
                .interactiveDismissDisabled(saving)
                .alert("Couldn’t save the sighting", isPresented: $saveFailed) {
                    Button("OK") {}
                } message: {
                    Text("Check the available storage on this iPhone and try again. Your photo is still here.")
                }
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

    nonisolated private static func save(_ image: UIImage, name: String, notes: String, location: SightingLocation?) async throws -> URL {
        guard let jpeg = image.jpegData(compressionQuality: 0.9) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return try SightingFiles.local.save(jpeg, name: name, location: location, notes: notes)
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
    let loadImage: () async -> UIImage?
    @State private var startedAutomatically = false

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
                Button("Suggest Bird Name", systemImage: "sparkles") {
                    identifyBird(centerCrop: false)
                }
            case .checking:
                ProgressView("Checking photo…")
            case .noMatch(let centerCrop):
                Text("No confident bird match. You can enter a name or save it blank.")
                    .font(.footnote)
                if !centerCrop {
                    Button("Try Center Crop", systemImage: "crop") {
                        identifyBird(centerCrop: true)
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
        }
        .task(id: autoStart) {
            guard autoStart, !startedAutomatically else { return }
            startedAutomatically = true
            identifyBird(centerCrop: false)
        }
    }

    private func identifyBird(centerCrop: Bool) {
        identification = .checking
        Task {
            do {
                guard let image = await loadImage() else { throw CocoaError(.fileReadCorruptFile) }
                let names = try await Self.suggestBirds(in: image, centerCrop: centerCrop)
                identification = names.isEmpty ? .noMatch(centerCrop: centerCrop) : .suggested(names)
            } catch {
                identification = .failed
            }
        }
    }

    nonisolated private static func suggestBirds(in image: UIImage, centerCrop: Bool) async throws -> [String] {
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
        return try classifier.suggestions(for: pixels.oriented(orientation), centerCrop: centerCrop)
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
