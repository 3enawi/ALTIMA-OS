import Foundation

public enum AltimaLinkConstants {
    public static let serviceType = "_altimalink._tcp"
    public static let multipeerServiceType = "altima-link"
    public static let defaultPort: UInt16 = 47_821
    public static let hotspotDirectPort: UInt16 = 47_822
    public static let hotspotGatewayIP = "172.20.10.1"
    public static let protocolVersion = 2
    public static let maxFrameBytes = 1_048_576 // 1 MiB strict safety cap
}

/// High-frequency pose pushed directly to the 60 FPS CADisplayLink map renderer without SwiftUI redraws.
public struct LiveVehiclePose: Equatable {
    public let latitude: Double
    public let longitude: Double
    public let speedMPS: Double
    public let headingDegrees: Double
    public let timestamp: Date

    public init(latitude: Double, longitude: Double, speedMPS: Double, headingDegrees: Double, timestamp: Date = Date()) {
        self.latitude = latitude
        self.longitude = longitude
        self.speedMPS = speedMPS
        self.headingDegrees = headingDegrees
        self.timestamp = timestamp
    }
}

public enum AltimaLinkFramingError: Error, Equatable, CustomStringConvertible {
    case frameTooLarge(size: Int, maxAllowed: Int)
    case emptyFrame
    case invalidJSON(String)

    public var description: String {
        switch self {
        case let .frameTooLarge(size, maxAllowed):
            return "Frame size \(size) bytes exceeds maximum allowed \(maxAllowed) bytes."
        case .emptyFrame:
            return "Received empty frame payload."
        case let .invalidJSON(details):
            return "Invalid JSON payload: \(details)"
        }
    }
}

public enum AltimaLinkFraming {
    public static func encode(_ message: AltimaLinkMessage) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let body = try encoder.encode(message)
        guard !body.isEmpty else { throw AltimaLinkFramingError.emptyFrame }
        guard body.count <= AltimaLinkConstants.maxFrameBytes else {
            throw AltimaLinkFramingError.frameTooLarge(
                size: body.count,
                maxAllowed: AltimaLinkConstants.maxFrameBytes
            )
        }
        var length = UInt32(body.count).bigEndian
        var frame = Data(capacity: 4 + body.count)
        withUnsafeBytes(of: &length) { frame.append(contentsOf: $0) }
        frame.append(body)
        return frame
    }

    public static func decodePayload(_ data: Data) throws -> AltimaLinkMessage {
        guard !data.isEmpty else { throw AltimaLinkFramingError.emptyFrame }
        guard data.count <= AltimaLinkConstants.maxFrameBytes else {
            throw AltimaLinkFramingError.frameTooLarge(
                size: data.count,
                maxAllowed: AltimaLinkConstants.maxFrameBytes
            )
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(AltimaLinkMessage.self, from: data)
        } catch {
            throw AltimaLinkFramingError.invalidJSON(error.localizedDescription)
        }
    }
}

public struct AltimaLinkFrameBuffer {
    private var buffer = Data()

    public init() {}

    public mutating func append(_ chunk: Data) {
        buffer.append(chunk)
    }

    public var bufferedByteCount: Int {
        buffer.count
    }

    public mutating func reset() {
        buffer.removeAll(keepingCapacity: false)
    }

    /// Extracts all complete length-prefixed messages currently in the buffer.
    public mutating func drainMessages() throws -> [AltimaLinkMessage] {
        var messages: [AltimaLinkMessage] = []
        while buffer.count >= 4 {
            let start = buffer.startIndex
            let b0 = UInt32(buffer[start]) << 24
            let b1 = UInt32(buffer[start + 1]) << 16
            let b2 = UInt32(buffer[start + 2]) << 8
            let b3 = UInt32(buffer[start + 3])
            let payloadLength = Int(b0 | b1 | b2 | b3)

            if payloadLength == 0 {
                buffer.removeSubrange(start..<(start + 4))
                throw AltimaLinkFramingError.emptyFrame
            }
            if payloadLength > AltimaLinkConstants.maxFrameBytes {
                reset()
                throw AltimaLinkFramingError.frameTooLarge(
                    size: payloadLength,
                    maxAllowed: AltimaLinkConstants.maxFrameBytes
                )
            }
            guard buffer.count >= 4 + payloadLength else {
                break // Wait for more chunks
            }
            let payloadStart = start + 4
            let payloadEnd = payloadStart + payloadLength
            let payload = Data(buffer[payloadStart..<payloadEnd])
            buffer.removeSubrange(start..<payloadEnd)
            messages.append(try AltimaLinkFraming.decodePayload(payload))
        }
        return messages
    }
}

public struct HelloPayload: Codable, Equatable {
    public let deviceName: String
    public let role: String // "ipad-headunit" or "iphone-companion"
    public let appVersion: String
    public let protocolVersion: Int

    public init(
        deviceName: String,
        role: String,
        appVersion: String = "0.1.0",
        protocolVersion: Int = AltimaLinkConstants.protocolVersion
    ) {
        self.deviceName = deviceName
        self.role = role
        self.appVersion = appVersion
        self.protocolVersion = protocolVersion
    }
}

public struct TelemetryPayload: Codable, Equatable {
    public let isSimulated: Bool?
    public let latitude: Double
    public let longitude: Double
    public let speedMPS: Double
    public let courseDegrees: Double
    public let altitudeMeters: Double
    public let horizontalAccuracy: Double
    public let timestamp: Date

    public init(
        latitude: Double,
        longitude: Double,
        speedMPS: Double,
        courseDegrees: Double,
        altitudeMeters: Double,
        horizontalAccuracy: Double,
        timestamp: Date = Date(),
        isSimulated: Bool? = nil
    ) {
        self.isSimulated = isSimulated
        self.latitude = latitude
        self.longitude = longitude
        self.speedMPS = speedMPS
        self.courseDegrees = courseDegrees
        self.altitudeMeters = altitudeMeters
        self.horizontalAccuracy = horizontalAccuracy
        self.timestamp = timestamp
    }
}

public struct DestinationPayload: Codable, Equatable {
    public static let parkingSource = "ALTIMA Parking"

    public var isValidCoordinate: Bool {
        latitude.isFinite && longitude.isFinite &&
            (-90...90).contains(latitude) && (-180...180).contains(longitude)
    }

    public var googleDirectionsURL: URL? {
        googleDirectionsURL(startNavigation: false)
    }

    public func googleDirectionsURL(startNavigation: Bool, walking: Bool = false) -> URL? {
        guard isValidCoordinate else { return nil }
        var components = URLComponents(string: "https://www.google.com/maps/dir/")
        components?.queryItems = [
            URLQueryItem(name: "api", value: "1"),
            URLQueryItem(name: "destination", value: "\(latitude),\(longitude)"),
            URLQueryItem(name: "travelmode", value: walking ? "walking" : "driving")
        ]
        if startNavigation { components?.queryItems?.append(URLQueryItem(name: "dir_action", value: "navigate")) }
        return components?.url
    }

    public let name: String
    public let address: String
    public let latitude: Double
    public let longitude: Double
    public let source: String

    public init(
        name: String,
        address: String,
        latitude: Double,
        longitude: Double,
        source: String = "ALTIMALink"
    ) {
        self.name = name
        self.address = address
        self.latitude = latitude
        self.longitude = longitude
        self.source = source
    }
}

public struct CastURLPayload: Codable, Equatable {
    public let urlString: String
    public let title: String
    public let platform: String
    public let enqueue: Bool

    public init(urlString: String, title: String, platform: String = "web", enqueue: Bool = false) {
        self.urlString = urlString
        self.title = title
        self.platform = platform
        self.enqueue = enqueue
    }
}

public enum CinemaRemoteCommandKind: String, Codable, Equatable {
    case playPause
    case seekDelta
    case seekAbsolute
    case requestLibrary
    case playLibraryItem
    case openZyryn
    case nextEpisode
    case previousEpisode
    case toggleSubtitles
    case toggleVideoFill
    case setVideoRate
    case subtitleOffsetDelta
    case volumeDelta
    case dimDelta
    case toggleTouchLock
    case toggleHUD
    case toggleNightMode
    case tuneChannel
    case nextChannel
    case previousChannel
    case lastChannel
    case openSection
}

public struct CinemaRemoteCommand: Codable, Equatable {
    public let kind: CinemaRemoteCommandKind
    public let numericValue: Double?
    public let stringValue: String?

    public init(kind: CinemaRemoteCommandKind, numericValue: Double? = nil, stringValue: String? = nil) {
        self.kind = kind
        self.numericValue = numericValue
        self.stringValue = stringValue
    }
}

public struct RemoteMediaItem: Codable, Equatable, Identifiable {
    public let id: String
    public let title: String
}

public struct PlaybackStatusPayload: Codable, Equatable {
    public let title: String
    public let subtitle: String
    public let isPlaying: Bool
    public let currentTime: Double
    public let duration: Double
    public let subtitleEnabled: Bool
    public let subtitleOffset: Double
    public let dimLevel: Double
    public let touchLocked: Bool
    public let activeSection: String
    public let library: [RemoteMediaItem]?
    public let volume: Double?
    public let videoRate: Double?
    public let videoFillsScreen: Bool?
    public let favoriteChannels: [RemoteMediaItem]?
    public let channelError: String?

    public init(
        title: String,
        subtitle: String,
        isPlaying: Bool,
        currentTime: Double,
        duration: Double,
        subtitleEnabled: Bool,
        subtitleOffset: Double,
        dimLevel: Double,
        touchLocked: Bool,
        activeSection: String,
        volume: Double? = nil,
        videoRate: Double? = nil,
        videoFillsScreen: Bool? = nil,
        favoriteChannels: [RemoteMediaItem]? = nil,
        channelError: String? = nil,
        library: [RemoteMediaItem]? = nil
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isPlaying = isPlaying
        self.currentTime = currentTime
        self.duration = duration
        self.subtitleEnabled = subtitleEnabled
        self.subtitleOffset = subtitleOffset
        self.dimLevel = dimLevel
        self.touchLocked = touchLocked
        self.activeSection = activeSection
        self.library = library
        self.volume = volume
        self.videoRate = videoRate
        self.videoFillsScreen = videoFillsScreen
        self.favoriteChannels = favoriteChannels
        self.channelError = channelError
    }
}

public enum AltimaLinkMessage: Codable, Equatable {
    case hello(HelloPayload)
    case ping(Date)
    case pong(Date)
    case telemetry(TelemetryPayload)
    case heading(Double)
    case destination(DestinationPayload)
    case castURL(CastURLPayload)
    case remoteCommand(CinemaRemoteCommand)
    case playbackStatus(PlaybackStatusPayload)

    private enum CodingKeys: String, CodingKey {
        case type
        case hello
        case timestamp
        case telemetry
        case headingDegrees
        case destination
        case castURL
        case remoteCommand
        case playbackStatus
    }

    private enum MessageType: String, Codable {
        case hello, ping, pong, telemetry, heading, destination, castURL, remoteCommand, playbackStatus
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(MessageType.self, forKey: .type)
        switch type {
        case .hello:
            self = .hello(try container.decode(HelloPayload.self, forKey: .hello))
        case .ping:
            self = .ping(try container.decode(Date.self, forKey: .timestamp))
        case .pong:
            self = .pong(try container.decode(Date.self, forKey: .timestamp))
        case .telemetry:
            self = .telemetry(try container.decode(TelemetryPayload.self, forKey: .telemetry))
        case .heading:
            self = .heading(try container.decode(Double.self, forKey: .headingDegrees))
        case .destination:
            self = .destination(try container.decode(DestinationPayload.self, forKey: .destination))
        case .castURL:
            self = .castURL(try container.decode(CastURLPayload.self, forKey: .castURL))
        case .remoteCommand:
            self = .remoteCommand(try container.decode(CinemaRemoteCommand.self, forKey: .remoteCommand))
        case .playbackStatus:
            self = .playbackStatus(try container.decode(PlaybackStatusPayload.self, forKey: .playbackStatus))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .hello(payload):
            try container.encode(MessageType.hello, forKey: .type)
            try container.encode(payload, forKey: .hello)
        case let .ping(ts):
            try container.encode(MessageType.ping, forKey: .type)
            try container.encode(ts, forKey: .timestamp)
        case let .pong(ts):
            try container.encode(MessageType.pong, forKey: .type)
            try container.encode(ts, forKey: .timestamp)
        case let .telemetry(payload):
            try container.encode(MessageType.telemetry, forKey: .type)
            try container.encode(payload, forKey: .telemetry)
        case let .heading(deg):
            try container.encode(MessageType.heading, forKey: .type)
            try container.encode(deg, forKey: .headingDegrees)
        case let .destination(payload):
            try container.encode(MessageType.destination, forKey: .type)
            try container.encode(payload, forKey: .destination)
        case let .castURL(payload):
            try container.encode(MessageType.castURL, forKey: .type)
            try container.encode(payload, forKey: .castURL)
        case let .remoteCommand(payload):
            try container.encode(MessageType.remoteCommand, forKey: .type)
            try container.encode(payload, forKey: .remoteCommand)
        case let .playbackStatus(payload):
            try container.encode(MessageType.playbackStatus, forKey: .type)
            try container.encode(payload, forKey: .playbackStatus)
        }
    }
}
