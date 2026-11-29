import CoreGraphics
import Foundation

/// A meeting read from a calendar image, editable before it is added.
nonisolated struct ScannedMeeting: Identifiable, Hashable {
    var id = UUID()
    var include = true
    var title: String
    /// Time of day (the date comes from the scan's day).
    var start: Date
    var duration: Int
}

nonisolated enum CalendarScanParser {
    struct Item {
        var text: String
        /// Top-left origin, normalized 0...1.
        var rect: CGRect
    }

    /// Reads meetings from a calendar picture. Day views (Teams' time grid, where meetings are
    /// coloured boxes beside an hour axis) are read from the boxes' positions; agenda and list
    /// views from the times written next to each title.
    /// `found` is Vision text with its bottom-left-origin, normalized bounding box.
    static func parse(_ found: [(text: String, rect: CGRect)], image: CGImage? = nil,
                      calendar: Calendar = .current) -> (day: Date?, meetings: [ScannedMeeting]) {
        var items = found.map { Item(text: $0.text.trimmingCharacters(in: .whitespaces),
                                     rect: CGRect(x: $0.rect.minX, y: 1 - $0.rect.maxY,
                                                  width: $0.rect.width, height: $0.rect.height)) }
            .filter { !$0.text.isEmpty }
            .sorted { $0.rect.minY < $1.rect.minY }

        // A phone screenshot's status bar ("7:55", signal bars) is not part of the calendar.
        if let image, Double(image.height) / Double(max(image.width, 1)) > 1.7 {
            items.removeAll { $0.rect.maxY < 0.045 }
        }

        let bitmap = image.flatMap { ScanBitmap($0) }
        var day = bitmap.flatMap { selectedStripDay(items, bitmap: $0, calendar: calendar) }
        if day == nil { day = items.lazy.compactMap { detectDay($0.text, calendar: calendar) }.first }

        if let bitmap, let grid = parseGrid(items, bitmap: bitmap, calendar: calendar), !grid.isEmpty {
            return (day, grid)
        }
        return (day, parseAgenda(items, calendar: calendar))
    }

    // MARK: Day view (time grid)

    private struct Axis {
        /// Normalized y of 00:00 and the height of one minute.
        var origin: Double
        var perMinute: Double
        var labels: Set<Int>
        var gutterX: CGFloat

        func minutes(atY y: Double) -> Double { (y - origin) / perMinute }
    }

    /// The colour behind a piece of text: what most of its box is.
    private static func textFill(_ r: CGRect, bitmap: ScanBitmap) -> RGB? {
        let x0 = bitmap.px(r.minX + r.width * 0.1), x1 = bitmap.px(r.maxX - r.width * 0.1)
        let y0 = bitmap.px(r.minY, vertical: true), y1 = bitmap.px(r.maxY, vertical: true)
        guard x1 > x0 + 2, y1 > y0 else { return nil }
        return bitmap.mode(x: x0...x1, y: y0...y1)
    }

    /// The grid's empty background. Usually the most common colour, but on a busy day the
    /// meeting boxes can cover most of the grid (Outlook's day view on a phone), so of the colours
    /// that cover a good share of it, it is the one with the least text written on it.
    private static func gridBackground(bitmap: ScanBitmap, x: ClosedRange<Int>, y: ClosedRange<Int>,
                                       textFills: [RGB]) -> RGB {
        let colors = bitmap.modes(x: x, y: y)
        guard let top = colors.first else { return RGB(r: 0, g: 0, b: 0) }
        let total = colors.reduce(0) { $0 + $1.count }
        // Neighbouring 16-level buckets are one colour that straddles a bucket edge.
        var merged: [(color: RGB, count: Int)] = []
        for c in colors {
            if let i = merged.firstIndex(where: { $0.color.dist(c.color) < 12 }) {
                merged[i].count += c.count
            } else {
                merged.append(c)
            }
        }
        let large = merged.filter { $0.count * 100 >= total * 12 }
        guard large.count > 1 else { return top.color }
        func texts(_ c: RGB) -> Int { textFills.filter { $0.dist(c) < 14 }.count }
        return large.min { a, b in
            texts(a.color) != texts(b.color) ? texts(a.color) < texts(b.color) : a.count > b.count
        }?.color ?? top.color
    }

    /// "10 AM", "1 PM", "10:00", "Noon".
    static func hourLabel(_ text: String) -> Int? {
        let t = text.trimmingCharacters(in: .whitespaces).lowercased()
        if t == "noon" { return 12 }
        let re = try! NSRegularExpression(pattern: #"^(\d{1,2})(?:[:.]00)?\s*([ap])\.?\s*m\.?$|^(\d{1,2})[:.]00$"#)
        let ns = t as NSString
        guard let m = re.firstMatch(in: t, range: NSRange(location: 0, length: ns.length)) else { return nil }
        if m.range(at: 1).location != NSNotFound, let h = Int(ns.substring(with: m.range(at: 1))), (1...12).contains(h) {
            return to24(h, ns.substring(with: m.range(at: 2)))
        }
        if m.range(at: 3).location != NSNotFound, let h = Int(ns.substring(with: m.range(at: 3))), h <= 23 {
            return h
        }
        return nil
    }

    private static func axis(_ items: [Item], bitmap: ScanBitmap) -> Axis? {
        var labels = items.indices.compactMap { i -> (i: Int, minutes: Double, y: Double)? in
            guard items[i].rect.minX < 0.3, let h = hourLabel(items[i].text) else { return nil }
            return (i, Double(h * 60), Double(items[i].rect.midY))
        }
        guard labels.count >= 2 else { return nil }
        // The hour labels sit in one column.
        let column = median(labels.map { Double(items[$0.i].rect.minX) })
        labels = labels.filter { abs(Double(items[$0.i].rect.minX) - column) < 0.08 }
        guard Set(labels.map(\.minutes)).count >= 2 else { return nil }
        let gutterX = labels.map { items[$0.i].rect.maxX }.max()! + 0.008

        // Teams draws a line at each hour; it may cross the label's middle (phone) or sit at
        // its top (desktop). Use the line when one is found.
        labels = labels.map { l in
            let r = items[l.i].rect
            guard let y = hourLine(near: r, gutterX: gutterX, bitmap: bitmap) else { return l }
            return (l.i, l.minutes, y)
        }

        labels.sort { $0.minutes < $1.minutes }
        var slopes: [Double] = []
        for a in labels.indices {
            for b in labels.indices where b > a && labels[b].minutes > labels[a].minutes {
                slopes.append((labels[b].y - labels[a].y) / (labels[b].minutes - labels[a].minutes))
            }
        }
        let perMinute = median(slopes)
        guard perMinute > 0 else { return nil }
        let origin = median(labels.map { $0.y - perMinute * $0.minutes })
        let fitting = labels.filter { abs($0.y - (origin + perMinute * $0.minutes)) < perMinute * 12 }
        guard fitting.count >= 2 else { return nil }
        return Axis(origin: origin, perMinute: perMinute, labels: Set(labels.map(\.i)), gutterX: gutterX)
    }

    /// A thin horizontal line just beside an hour label.
    private static func hourLine(near r: CGRect, gutterX: CGFloat, bitmap: ScanBitmap) -> Double? {
        let x0 = bitmap.px(gutterX), x1 = bitmap.px(min(gutterX + 0.25, 1)) - 1
        guard x1 > x0 + 10 else { return nil }
        let reach = max(Int(Double(bitmap.px(r.height, vertical: true)) * 1.3), 3)
        let mid = bitmap.px(r.midY, vertical: true)
        let bg = bitmap.mode(x: x0...x1, y: max(mid - reach, 0)...min(mid + reach, bitmap.height - 1))
        var best: (y: Int, score: Int)?
        for y in max(mid - reach, 3)...min(mid + reach, bitmap.height - 4) {
            var score = 0
            for x in stride(from: x0, through: x1, by: 2) {
                let c = bitmap.color(x, y)
                guard c.dist(bg) > 10 else { continue }
                if bitmap.color(x, y - 3).dist(bg) <= 10, bitmap.color(x, y + 3).dist(bg) <= 10 { score += 1 }
            }
            if score > (best?.score ?? 0) { best = (y, score) }
        }
        guard let best, best.score >= (x1 - x0) / 2 * 4 / 10 else { return nil }
        return (Double(best.y) + 0.5) / Double(bitmap.height)
    }

    private static func parseGrid(_ items: [Item], bitmap: ScanBitmap, calendar: Calendar) -> [ScannedMeeting]? {
        guard let axis = axis(items, bitmap: bitmap) else { return nil }
        let H = bitmap.height
        let gutter = bitmap.px(axis.gutterX)
        let labelYs = axis.labels.map { items[$0].rect.midY }
        let gridY = bitmap.px(labelYs.min()!, vertical: true)...bitmap.px(labelYs.max()!, vertical: true)

        let candidates = items.indices.filter { !axis.labels.contains($0) && items[$0].rect.minX >= axis.gutterX - 0.01 }
        let bg = gridBackground(bitmap: bitmap, x: gutter...(bitmap.width - 1), y: gridY,
                                textFills: candidates.filter { j in
                                    let y = bitmap.px(items[j].rect.midY, vertical: true)
                                    return gridY.contains(y)
                                }.compactMap { textFill(items[$0].rect, bitmap: bitmap) })
        var assigned = Set<Int>()
        var meetings: [ScannedMeeting] = []

        for i in candidates where !assigned.contains(i) {
            let r = items[i].rect
            guard r.width > 0.02 else { continue }
            let x0 = bitmap.px(r.minX + r.width * 0.1), x1 = bitmap.px(r.maxX - r.width * 0.1)
            let ty0 = bitmap.px(r.minY, vertical: true), ty1 = bitmap.px(r.maxY, vertical: true)
            guard x1 > x0 + 2, ty1 > ty0, let fill = textFill(r, bitmap: bitmap) else { continue }
            let contrast = fill.dist(bg)
            guard contrast >= 14 else { continue }
            let near = max(6, contrast / 2)
            func isBackground(_ c: RGB) -> Bool { c.dist(bg) < near && c.dist(bg) < c.dist(fill) }
            // A gap between boxes is one long run of background. Dark text on a light box over a
            // dark grid looks like background pixel by pixel, but only in short runs between letters.
            func isGap(_ y: Int) -> Bool {
                var run = 0, longest = 0
                for x in x0...x1 {
                    if isBackground(bitmap.color(x, y)) { run += 1; longest = max(longest, run) } else { run = 0 }
                }
                return longest * 10 >= (x1 - x0 + 1) * 6
            }

            let midRow = (ty0 + ty1) / 2
            guard !isGap(midRow) else { continue }
            var top = midRow, bottom = midRow
            while top > 0, !isGap(top - 1) { top -= 1 }
            while bottom < H - 1, !isGap(bottom + 1) { bottom += 1 }

            // Left and right edges, along a row of plain box colour above the text.
            let row = top + max(1, (ty0 - top) / 2) < ty0 ? top + max(1, (ty0 - top) / 2) : midRow
            var left = x0, right = x1
            while left > gutter, !isBackground(bitmap.color(left - 1, row)) { left -= 1 }
            while right < bitmap.width - 1, !isBackground(bitmap.color(right + 1, row)) { right += 1 }

            // Meeting boxes stop at the hour column; bars that run across it (tab bar, the
            // working-location banner) are not meetings.
            let gutterSamples = stride(from: gutter / 4, to: max(gutter - 2, gutter / 4 + 1), by: 2)
                .map { bitmap.color($0, row) }
            let gutterIsFill = gutterSamples.filter { $0.dist(fill) < max(6, contrast / 3) }.count * 2 > gutterSamples.count
            guard !gutterIsFill else {
                assigned.insert(i)
                continue
            }

            let box = CGRect(x: CGFloat(left) / CGFloat(bitmap.width), y: CGFloat(top) / CGFloat(H),
                             width: CGFloat(right - left + 1) / CGFloat(bitmap.width),
                             height: CGFloat(bottom - top + 1) / CGFloat(H))
            let members = candidates.filter { j in
                !assigned.contains(j) && box.insetBy(dx: -0.004, dy: -0.004)
                    .contains(CGPoint(x: items[j].rect.midX, y: items[j].rect.midY))
            }
            members.forEach { assigned.insert($0) }

            let startMin = axis.minutes(atY: Double(box.minY))
            let endMin = axis.minutes(atY: Double(box.maxY))
            let start = snap(startMin), end = snap(endMin)
            guard start >= 0, start < 24 * 60, end - start >= 5, end - start <= 12 * 60 else { continue }
            // A meeting box lies in the time grid. A region running off the top or bottom of the
            // picture well past the hour labels is the app's header or tab bar, not a meeting.
            let firstLabel = labelYs.min()!, lastLabel = labelYs.max()!
            let hour = CGFloat(axis.perMinute * 60)
            if box.minY < firstLabel - hour * 1.5, top <= 2 || box.minY < 0.1 { continue }
            if box.maxY > lastLabel + hour * 1.5, bottom >= H - 3 { continue }
            let title = boxTitle(members.map { items[$0] })
            guard !title.isEmpty else { continue }
            guard let date = calendar.date(bySettingHour: start / 60, minute: start % 60, second: 0, of: .now) else { continue }
            meetings.append(ScannedMeeting(title: title, start: date, duration: end - start))
        }
        return meetings.sorted { $0.start == $1.start ? $0.title < $1.title : $0.start < $1.start }
    }

    /// Meetings start and end on round times: within 4 minutes of a quarter hour, use it;
    /// otherwise the nearest 5 minutes.
    static func snap(_ minutes: Double) -> Int {
        let quarter = (minutes / 15).rounded() * 15
        if abs(minutes - quarter) <= 4 { return Int(quarter) }
        return Int((minutes / 5).rounded() * 5)
    }

    /// The title is the first line in the box plus any lines it wraps onto (same size, close
    /// below). Smaller text after it — "Microsoft Teams Meeting", the room — is left out.
    private static func boxTitle(_ lines: [Item]) -> String {
        let sorted = lines.sorted {
            abs($0.rect.midY - $1.rect.midY) < min($0.rect.height, $1.rect.height) * 0.5
                ? $0.rect.minX < $1.rect.minX : $0.rect.minY < $1.rect.minY
        }
        var parts: [String] = []
        var height: CGFloat = 0, lastBottom: CGFloat = 0
        for line in sorted {
            let whole = stripIcon(cleanTitle(line.text))
            // A line that is all details ends the title (checked before trimming details off).
            if !parts.isEmpty, isDetailLine(whole) { break }
            let text = stripDetails(whole)
            if parts.isEmpty {
                guard isTitleCandidate(text), !isDetailLine(text) else { continue }
                parts.append(text)
                height = line.rect.height; lastBottom = line.rect.maxY
                continue
            }
            let sameRow = abs(line.rect.midY - (lastBottom - height / 2)) < height * 0.5
            guard sameRow || (abs(line.rect.height - height) < height * 0.3 && line.rect.minY - lastBottom < height * 0.9),
                  !isDetailLine(text), !text.isEmpty else { break }
            parts.append(text)
            lastBottom = max(lastBottom, line.rect.maxY)
        }
        return parts.joined(separator: " ")
    }

    /// Vision often reads the title and the smaller text after it as one line:
    /// "Xstream iOS DSM Microsoft Teams Meeting".
    private static func stripDetails(_ text: String) -> String {
        let cut = text.replacingOccurrences(
            of: #"(?i)[\s;,]+(microsoft teams meeting|microsoft teams|teams meeting|online meeting|zoom meeting|google meet)\b.*$"#,
            with: "", options: .regularExpression)
        return cut.isEmpty ? text : cut
    }

    private static func isDetailLine(_ text: String) -> Bool {
        let t = text.lowercased()
        return ["microsoft teams", "teams meeting", "online meeting", "join", "zoom meeting", "google meet"]
            .contains { t.hasPrefix($0) }
    }

    /// A small icon in front of the text is often read as "0" or "O".
    private static func stripIcon(_ text: String) -> String {
        text.replacingOccurrences(of: #"^[0Oo○◯●•]\s+(?=\S)"#, with: "", options: .regularExpression)
    }

    // MARK: Day from a week strip

    /// Teams on a phone shows the month and a row of dates, with the shown day in a coloured
    /// circle.
    private static func selectedStripDay(_ items: [Item], bitmap: ScanBitmap, calendar: Calendar) -> Date? {
        let english = ["january", "february", "march", "april", "may", "june", "july", "august",
                       "september", "october", "november", "december"]
        let local = calendar.monthSymbols.map { $0.lowercased() }
        var month: (index: Int, year: Int?, item: Item)?
        for item in items.prefix(40) {
            let words = item.text.lowercased().split(separator: " ").map(String.init)
            guard let first = words.first,
                  let m = english.firstIndex(of: first) ?? local.firstIndex(of: first),
                  words.count <= 2 else { continue }
            let year = words.count == 2 ? Int(words[1]) : nil
            if words.count == 2, year == nil { continue }
            month = (m + 1, year, item)
            break
        }
        guard let month else { return nil }
        let numbers = items.filter { item in
            guard let n = Int(item.text), (1...31).contains(n) else { return false }
            return item.rect.minY > month.item.rect.minY - 0.01 && item.rect.minY < month.item.rect.maxY + 0.2
        }
        // The row with most dates.
        guard let anchor = numbers.max(by: { a, b in
            numbers.filter { abs($0.rect.midY - a.rect.midY) < 0.01 }.count
                < numbers.filter { abs($0.rect.midY - b.rect.midY) < 0.01 }.count
        }) else { return nil }
        let row = numbers.filter { abs($0.rect.midY - anchor.rect.midY) < 0.01 }
        guard row.count >= 5 else { return nil }
        let scored = row.map { item -> (Int, Int) in
            let r = item.rect
            let pad = r.height * 0.7
            let x0 = bitmap.px(max(r.minX - pad * 0.5, 0)), x1 = bitmap.px(min(r.maxX + pad * 0.5, 1))
            let y0 = bitmap.px(max(r.minY - pad, 0), vertical: true), y1 = bitmap.px(min(r.maxY + pad, 1), vertical: true)
            var total = 0, count = 0
            for y in stride(from: y0, through: y1, by: 1) {
                for x in stride(from: x0, through: x1, by: 1) {
                    total += bitmap.color(x, y).saturation
                    count += 1
                }
            }
            return (Int(item.text)!, count > 0 ? total / count : 0)
        }.sorted { $0.1 > $1.1 }
        guard let best = scored.first, best.1 >= 35, best.1 > (scored.dropFirst().first?.1 ?? 0) * 2 else { return nil }

        let today = calendar.startOfDay(for: .now)
        let thisYear = calendar.component(.year, from: today)
        let years = month.year.map { [$0] } ?? [thisYear - 1, thisYear, thisYear + 1]
        return years.compactMap { calendar.date(from: DateComponents(year: $0, month: month.index, day: best.0)) }
            .min { abs($0.timeIntervalSince(today)) < abs($1.timeIntervalSince(today)) }
    }

    private static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let s = values.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }

    // MARK: Agenda / list views

    /// A time (or time range) with the meeting title beside it, above it or just below it.
    private static func parseAgenda(_ items: [Item], calendar: Calendar) -> [ScannedMeeting] {
        var meetings: [ScannedMeeting] = []
        var usedTitles = Set<Int>()
        for (i, item) in items.enumerated() {
            guard let times = parseTimes(item.text) else { continue }
            let titleIndex = findTitle(for: i, in: items, excluding: usedTitles)
            var title = titleIndex.map { cleanTitle(items[$0].text) } ?? ""
            // "10:00 AM Design review" on one line.
            if title.isEmpty { title = cleanTitle(times.rest) }
            guard !title.isEmpty else { continue }
            if let titleIndex { usedTitles.insert(titleIndex) }
            let duration = times.duration ?? nearbyDuration(for: i, in: items) ?? 30
            let start = calendar.date(bySettingHour: times.hour, minute: times.minute, second: 0, of: .now) ?? .now
            if !meetings.contains(where: { $0.title == title && $0.start == start }) {
                meetings.append(ScannedMeeting(title: title, start: start, duration: duration))
            }
        }
        return meetings.sorted { $0.start < $1.start }
    }

    // MARK: Times

    struct Times { var hour: Int; var minute: Int; var duration: Int?; var rest: String }

    private static let timeToken = #"(\d{1,2})(?:[:.](\d{2}))?\s*([ap])?\.?\s*m?\.?"#

    static func parseTimes(_ text: String) -> Times? {
        let range = try! NSRegularExpression(
            pattern: "(?i)^\\s*" + timeToken + "\\s*(?:-|–|—|to)\\s*" + timeToken + "(.*)$")
        let single = try! NSRegularExpression(
            pattern: "(?i)^\\s*(\\d{1,2})(?::|\\.)(\\d{2})\\s*([ap])?\\.?\\s*m?\\.?(?=\\s|$)(.*)$|^\\s*(\\d{1,2})\\s*([ap])\\.?m\\.?(?=\\s|$)(.*)$")
        let ns = text as NSString
        func g(_ m: NSTextCheckingResult, _ i: Int) -> String? {
            let r = m.range(at: i)
            return r.location == NSNotFound ? nil : ns.substring(with: r)
        }
        if let m = range.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) {
            guard var h1 = g(m, 1).flatMap(Int.init), var h2 = g(m, 4).flatMap(Int.init) else { return nil }
            let m1 = g(m, 2).flatMap(Int.init) ?? 0, m2 = g(m, 5).flatMap(Int.init) ?? 0
            var p1 = g(m, 3)?.lowercased(), p2 = g(m, 6)?.lowercased()
            guard h1 <= 23, h2 <= 23, m1 < 60, m2 < 60 else { return nil }
            // "11 – 12:30 PM": the start takes the end's period unless that would put it after the end.
            if p1 == nil, let p2 {
                p1 = p2 == "p" && to24(h1, "p") * 60 + m1 <= to24(h2, "p") * 60 + m2 ? "p" : "a"
            }
            if p2 == nil { p2 = p1 }
            h1 = to24(h1, p1); h2 = to24(h2, p2)
            var duration = (h2 * 60 + m2) - (h1 * 60 + m1)
            if duration <= 0 { duration += 24 * 60 }
            return Times(hour: h1, minute: m1, duration: (5...720).contains(duration) ? duration : nil,
                         rest: g(m, 7) ?? "")
        }
        if let m = single.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) {
            if let h = g(m, 1).flatMap(Int.init), let min = g(m, 2).flatMap(Int.init), h <= 23, min < 60 {
                return Times(hour: to24(h, g(m, 3)?.lowercased()), minute: min, duration: nil, rest: g(m, 4) ?? "")
            }
            if let h = g(m, 5).flatMap(Int.init), h <= 12 {
                return Times(hour: to24(h, g(m, 6)?.lowercased()), minute: 0, duration: nil, rest: g(m, 7) ?? "")
            }
        }
        return nil
    }

    /// With no AM/PM, office hours are assumed: 7–11 morning, 12–6 afternoon.
    private static func to24(_ h: Int, _ period: String?) -> Int {
        switch period {
        case "a": return h == 12 ? 0 : h
        case "p": return h == 12 ? 12 : h + 12
        default: return h >= 13 ? h : (h <= 6 || h == 12 ? (h == 12 ? 12 : h + 12) : h)
        }
    }

    static func parseDuration(_ text: String) -> Int? {
        let re = try! NSRegularExpression(pattern: #"(?i)^\s*(?:(\d+)\s*(?:h|hr|hrs|hour|hours))?\s*(?:(\d+)\s*(?:m|min|mins|minutes))?\s*$"#)
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let h = m.range(at: 1).location == NSNotFound ? 0 : Int(ns.substring(with: m.range(at: 1))) ?? 0
        let min = m.range(at: 2).location == NSNotFound ? 0 : Int(ns.substring(with: m.range(at: 2))) ?? 0
        let total = h * 60 + min
        return total > 0 ? total : nil
    }

    // MARK: Titles

    private static let noise: [String] = [
        "join", "microsoft teams meeting", "teams meeting", "microsoft teams", "accepted", "tentative",
        "busy", "free", "organizer", "online meeting", "all day", "today", "tomorrow", "calendar", "new meeting",
        "meet now", "day", "week", "work week", "month", "agenda", "home", "office", "remote", "in office",
        "working remotely", "work from home", "out of office", "chat", "more", "activity",
    ]

    private static func isTitleCandidate(_ text: String) -> Bool {
        let t = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard t.count >= 2, t.rangeOfCharacter(from: .letters) != nil else { return false }
        if noise.contains(t) { return false }
        // The day's heading ("25 Wed", "Wednesday 25") and the app's own buttons.
        if t.range(of: #"^(\d{1,2}\s+)?(mon|tue|wed|thu|fri|sat|sun)[a-z]*\.?(\s+\d{1,2})?$"#, options: .regularExpression) != nil {
            return false
        }
        if t.range(of: #"^\W*\w?\W*(reply|reply all|forward|email|mail|apps|new event)$"#, options: .regularExpression) != nil {
            return false
        }
        if parseTimes(text) != nil || parseDuration(text) != nil { return false }
        if detectDay(text, calendar: .current) != nil, t.count < 24 { return false }
        return true
    }

    private static func findTitle(for i: Int, in items: [Item], excluding used: Set<Int>) -> Int? {
        let time = items[i].rect
        let lineH = max(time.height, 0.012)
        func free(_ j: Int) -> Bool { j != i && !used.contains(j) && isTitleCandidate(items[j].text) }
        // Same row, to the right (agenda lists: "10:00 AM │ Design review").
        let sameRow = items.indices.filter { j in
            free(j) && items[j].rect.minX > time.minX
                && abs(items[j].rect.midY - time.midY) < lineH * 0.8
        }.min { items[$0].rect.minX < items[$1].rect.minX }
        if let sameRow { return sameRow }
        // Just to the right and slightly above (time on the left, title top-aligned).
        let rightAbove = items.indices.filter { j in
            free(j) && items[j].rect.minX > time.maxX - 0.02
                && items[j].rect.midY < time.midY && time.midY - items[j].rect.midY < lineH * 2.2
        }.min { abs(items[$0].rect.midY - time.midY) < abs(items[$1].rect.midY - time.midY) }
        if let rightAbove { return rightAbove }
        // Directly above, overlapping horizontally (title then "10:00 AM - 10:30 AM").
        let above = items.indices.filter { j in
            free(j) && items[j].rect.maxY <= time.minY + lineH * 0.3
                && time.minY - items[j].rect.maxY < lineH * 2.5
                && items[j].rect.minX < time.maxX && items[j].rect.maxX > time.minX
        }.max { items[$0].rect.minY < items[$1].rect.minY }
        if let above { return above }
        // Directly below.
        return items.indices.filter { j in
            free(j) && items[j].rect.minY >= time.maxY - lineH * 0.3
                && items[j].rect.minY - time.maxY < lineH * 1.5
                && items[j].rect.minX < time.maxX + 0.3 && items[j].rect.maxX > time.minX
        }.min { items[$0].rect.minY < items[$1].rect.minY }
    }

    private static func nearbyDuration(for i: Int, in items: [Item]) -> Int? {
        let time = items[i].rect
        let lineH = max(time.height, 0.012)
        return items.indices.lazy
            .filter { j in j != i && abs(items[j].rect.minY - time.maxY) < lineH * 1.6
                && abs(items[j].rect.minX - time.minX) < 0.15 }
            .compactMap { parseDuration(items[$0].text) }
            .first
    }

    private static func cleanTitle(_ text: String) -> String {
        text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "|•·-–—:→>")))
    }

    // MARK: Day

    static func detectDay(_ text: String, calendar: Calendar) -> Date? {
        let lower = text.lowercased()
        if lower == "today" { return calendar.startOfDay(for: .now) }
        if lower == "tomorrow" { return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: .now)) }
        let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
        guard months.contains(where: { lower.contains($0) }),
              lower.rangeOfCharacter(from: .decimalDigits) != nil,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue),
              let match = detector.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let date = match.date else { return nil }
        return calendar.startOfDay(for: date)
    }
}


// MARK: - Pixels

nonisolated struct RGB: Hashable {
    var r: Int, g: Int, b: Int
    func dist(_ o: RGB) -> Int { max(abs(r - o.r), abs(g - o.g), abs(b - o.b)) }
    var saturation: Int { max(r, g, b) - min(r, g, b) }
}

/// An RGB copy of an image, at most `maxSide` pixels on its long side.
nonisolated struct ScanBitmap {
    let width: Int
    let height: Int
    private let data: [UInt8]

    init?(_ image: CGImage, maxSide: Int = 1400) {
        let scale = min(1, Double(maxSide) / Double(max(image.width, image.height)))
        let w = max(1, Int(Double(image.width) * scale)), h = max(1, Int(Double(image.height) * scale))
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let ok = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }
        width = w; height = h; data = bytes
    }

    /// Row 0 is the top of the image.
    func color(_ x: Int, _ y: Int) -> RGB {
        let x = min(max(x, 0), width - 1), y = min(max(y, 0), height - 1)
        let i = (y * width + x) * 4
        return RGB(r: Int(data[i]), g: Int(data[i + 1]), b: Int(data[i + 2]))
    }

    func px(_ v: CGFloat, vertical: Bool = false) -> Int {
        let n = vertical ? height : width
        return min(max(Int(v * CGFloat(n)), 0), n - 1)
    }

    /// The most common colour in a region (averaged within its 16-level bucket).
    func mode(x: ClosedRange<Int>, y: ClosedRange<Int>) -> RGB {
        let step = max(1, Int((Double(x.count * y.count) / 40_000).squareRoot()))
        var buckets: [Int: (n: Int, r: Int, g: Int, b: Int)] = [:]
        for yy in stride(from: y.lowerBound, through: y.upperBound, by: step) {
            for xx in stride(from: x.lowerBound, through: x.upperBound, by: step) {
                let c = color(xx, yy)
                let key = (c.r >> 4) << 8 | (c.g >> 4) << 4 | (c.b >> 4)
                var e = buckets[key] ?? (0, 0, 0, 0)
                e.n += 1; e.r += c.r; e.g += c.g; e.b += c.b
                buckets[key] = e
            }
        }
        guard let top = buckets.values.max(by: { $0.n < $1.n }) else { return RGB(r: 0, g: 0, b: 0) }
        return RGB(r: top.r / top.n, g: top.g / top.n, b: top.b / top.n)
    }

    /// Every colour in a region with how many samples it has, most common first.
    func modes(x: ClosedRange<Int>, y: ClosedRange<Int>) -> [(color: RGB, count: Int)] {
        let step = max(1, Int((Double(x.count * y.count) / 40_000).squareRoot()))
        var buckets: [Int: (n: Int, r: Int, g: Int, b: Int)] = [:]
        for yy in stride(from: y.lowerBound, through: y.upperBound, by: step) {
            for xx in stride(from: x.lowerBound, through: x.upperBound, by: step) {
                let c = color(xx, yy)
                let key = (c.r >> 4) << 8 | (c.g >> 4) << 4 | (c.b >> 4)
                var e = buckets[key] ?? (0, 0, 0, 0)
                e.n += 1; e.r += c.r; e.g += c.g; e.b += c.b
                buckets[key] = e
            }
        }
        return buckets.values
            .map { (RGB(r: $0.r / $0.n, g: $0.g / $0.n, b: $0.b / $0.n), $0.n) }
            .sorted { $0.1 > $1.1 }
    }
}
