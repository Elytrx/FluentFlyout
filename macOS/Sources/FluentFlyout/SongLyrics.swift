import Foundation

enum LyricsMode: String, CaseIterable {
    case off, automatic, musicLibrary

    var label: String {
        switch self {
        case .off: return "Off"
        case .automatic: return "Automatic"
        case .musicLibrary: return "Music Library Only"
        }
    }
}

struct SongLyrics: Equatable, Sendable {
    struct Line: Equatable, Identifiable, Sendable {
        let id: Int
        let text: String
        let time: TimeInterval?
    }

    private let cues: [Line]
    let lines: [Line]
    var isTimed: Bool { cues.first?.time != nil }

    init?(synced: String?, plain: String?) {
        // Music's custom lyrics field can also contain LRC timestamps.
        let timed = Self.timedLines(synced ?? plain ?? "")
        if timed.contains(where: { !$0.text.isEmpty }) {
            cues = timed
            lines = timed.filter { !$0.text.isEmpty }
        } else {
            let rows = (plain ?? "").split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            guard !rows.isEmpty else { return nil }
            cues = []
            lines = rows.enumerated().map { Line(id: $0.offset, text: $0.element, time: nil) }
        }
    }

    func activeLine(at seconds: TimeInterval) -> Int? {
        var low = 0
        var high = cues.count
        while low < high {
            let center = low + (high - low) / 2
            if let time = cues[center].time, time <= seconds {
                low = center + 1
            } else {
                high = center
            }
        }
        guard low > 0, !cues[low - 1].text.isEmpty else { return nil }
        return cues[low - 1].id
    }

    private static func timedLines(_ source: String) -> [Line] {
        var offset: TimeInterval = 0
        var lines: [TimeInterval: [String]] = [:]
        for rawLine in source.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "\u{FEFF}")))
            var rest = trimmed[...]
            var times: [TimeInterval] = []
            while rest.first == "[", let end = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<end]
                guard let separator = tag.firstIndex(of: ":") else { break }
                let prefix = tag[..<separator]
                let suffix = tag[tag.index(after: separator)...]
                if prefix.lowercased() == "offset", let milliseconds = Double(suffix), milliseconds.isFinite {
                    offset = milliseconds / 1_000
                    break
                }
                guard let minutes = Int(prefix), minutes >= 0,
                      let seconds = Double(suffix), seconds >= 0, seconds < 60 else { break }
                times.append(Double(minutes) * 60 + seconds)
                rest = rest[rest.index(after: end)...]
            }
            let text = rest.trimmingCharacters(in: .whitespacesAndNewlines)
            for time in times { lines[time, default: []].append(text) }
        }
        return lines.sorted { $0.key < $1.key }.enumerated().map { index, cue in
            Line(id: index, text: cue.value.filter { !$0.isEmpty }.joined(separator: "\n"),
                 time: cue.key + offset)
        }
    }
}
