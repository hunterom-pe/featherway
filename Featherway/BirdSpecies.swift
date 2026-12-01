import CoreImage
import CoreML

struct BirdSpecies {
    private let model: MLModel
    private let labels: [String?]

    init(modelURL: URL, labelsURL: URL) throws {
        let config = MLModelConfiguration()
        config.computeUnits = .cpuOnly
        model = try MLModel(contentsOf: modelURL, configuration: config)
        labels = try JSONDecoder().decode([String?].self, from: Data(contentsOf: labelsURL))
    }

    func suggestion(for image: CIImage) throws -> String? {
        guard let pixels = CIContext().createCGImage(image, from: image.extent) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let edge = 224
        var rgba = [UInt8](repeating: 0, count: edge * edge * 4)
        try rgba.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: edge, height: edge,
                                          bitsPerComponent: 8, bytesPerRow: edge * 4,
                                          space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            context.interpolationQuality = .high
            context.draw(pixels, in: CGRect(x: 0, y: 0, width: edge, height: edge))
        }

        let input = try MLMultiArray(shape: [1, 224, 224, 3], dataType: .float16)
        let values = input.dataPointer.bindMemory(to: Float16.self, capacity: input.count)
        for index in 0..<(edge * edge) {
            for channel in 0..<3 {
                // The converted AIY model takes RGB normalized to -1...1.
                values[index * 3 + channel] = Float16(rgba[index * 4 + channel]) / 127.5 - 1
            }
        }

        let features = try MLDictionaryFeatureProvider(dictionary: ["hub_input_images": input])
        guard let scores = try model.prediction(from: features).featureValue(for: "prediction")?.multiArrayValue,
              scores.count == labels.count else { throw CocoaError(.fileReadCorruptFile) }
        guard let best = (0..<scores.count).max(by: { scores[$0].doubleValue < scores[$1].doubleValue }),
              scores[best].doubleValue >= 0.6 else { return nil }
        return labels[best]
    }
}
