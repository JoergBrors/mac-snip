import Foundation
import ImageIO

/// Reads EXIF, GPS, TIFF, IPTC and XMP metadata of image data with ImageIO.
enum MetadataInspector {
    static let maximumEntries = 200
    static let maximumValueLength = 300

    static func inspect(_ data: Data) -> FileMetadata? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        var result = FileMetadata()
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        let groups: [(CFString, String)] = [
            (kCGImagePropertyExifDictionary, "EXIF"), (kCGImagePropertyGPSDictionary, "GPS"),
            (kCGImagePropertyTIFFDictionary, "TIFF"), (kCGImagePropertyIPTCDictionary, "IPTC"),
        ]
        for (key, name) in groups {
            guard let dictionary = properties[key] as? [CFString: Any] else { continue }
            for (entry, value) in dictionary.sorted(by: { ($0.key as String) < ($1.key as String) }) {
                result.entries.append(MetadataEntry(group: name, key: entry as String, value: describe(value)))
            }
        }
        if let xmp = CGImageSourceCopyMetadataAtIndex(source, 0, nil) {
            CGImageMetadataEnumerateTagsUsingBlock(xmp, nil, nil) { path, tag in
                if let value = CGImageMetadataTagCopyValue(tag) {
                    result.entries.append(MetadataEntry(group: "XMP", key: path as String, value: describe(value)))
                }
                return true
            }
        }
        result.gps = coordinate(properties[kCGImagePropertyGPSDictionary] as? [CFString: Any])
        result.entries = Array(result.entries.prefix(maximumEntries))
        return result.entries.isEmpty ? nil : result
    }

    static func coordinate(_ gps: [CFString: Any]?) -> Coordinate? {
        guard let gps, let lat = gps[kCGImagePropertyGPSLatitude] as? Double,
              let lon = gps[kCGImagePropertyGPSLongitude] as? Double else { return nil }
        let south = (gps[kCGImagePropertyGPSLatitudeRef] as? String) == "S"
        let west = (gps[kCGImagePropertyGPSLongitudeRef] as? String) == "W"
        let result = Coordinate(latitude: south ? -abs(lat) : lat, longitude: west ? -abs(lon) : lon)
        return abs(result.latitude) <= 90 && abs(result.longitude) <= 180 ? result : nil
    }

    private static func describe(_ value: Any) -> String {
        let text: String
        if let list = value as? [Any] {
            text = list.map { describe($0) }.joined(separator: ", ")
        } else if CFGetTypeID(value as CFTypeRef) == CGImageMetadataTagGetTypeID() {
            let tag = value as! CGImageMetadataTag // checked by type identifier above
            text = CGImageMetadataTagCopyValue(tag).map { describe($0) } ?? ""
        } else if let dictionary = value as? [String: Any] {
            text = dictionary.sorted { $0.key < $1.key }.map { "\($0.key)=\(describe($0.value))" }.joined(separator: ", ")
        } else {
            text = "\(value)"
        }
        return String(text.prefix(maximumValueLength))
    }
}
