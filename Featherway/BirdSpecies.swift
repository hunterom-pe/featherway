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

    func suggestions(for image: CIImage, region: CGRect? = nil) throws -> [String] {
        let extent = image.extent
        let crop = region.map {
            CGRect(x: extent.minX + $0.minX * extent.width,
                   y: extent.minY + (1 - $0.maxY) * extent.height,
                   width: $0.width * extent.width, height: $0.height * extent.height)
                .integral.intersection(extent)
        } ?? extent
        guard !crop.isEmpty, let pixels = CIContext().createCGImage(image, from: crop) else {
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
        let predictions = labels.enumerated().map { ($0.element, scores[$0.offset].doubleValue) }
        return Self.rankedSuggestions(predictions)
    }

    static func rankedSuggestions(_ predictions: [(name: String?, score: Double)]) -> [String] {
        let ranked = predictions.filter { $0.score.isFinite && $0.score >= 0.10 }
            .sorted { $0.score > $1.score }
        guard let lead = ranked.first, lead.name != nil, lead.score >= 0.60 else { return [] }

        var seen = Set<String>()
        return Array(ranked.compactMap { prediction in
            guard let name = prediction.name, seen.insert(name).inserted else { return nil }
            return name
        }.prefix(3))
    }
}
