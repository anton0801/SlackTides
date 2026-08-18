import Foundation
import SwiftUI
import UIKit
import PDFKit

/// Export writes files into the app's own temporary folder and hands them to the
/// system share sheet. Nothing is uploaded.
enum Export {

    // MARK: CSV

    @MainActor
    static func catchesCSV(store: AppStore) -> URL? {
        var rows: [String] = [
            ["Date", "Time", "Spot", "Species", "Length cm", "Weight kg", "Depth m",
             "Method", "Lure", "Line", "Released", "Pressure hPa", "Pressure 3h",
             "Wind m/s", "Wind direction", "Air C", "Water C", "Moon %", "Tide", "Notes"]
                .joined(separator: ",")
        ]

        for record in store.recentCatches.reversed() {
            let snapshot = record.snapshot
            let fields: [String] = [
                Fmt.dayMonth(record.time),
                Fmt.clock(record.time),
                store.spot(record.spotID)?.name ?? "",
                record.species,
                record.lengthCm.map { Fmt.one($0) } ?? "",
                record.weightKg.map { Fmt.one($0) } ?? "",
                record.depthM.map { Fmt.one($0) } ?? "",
                record.method,
                record.lure,
                record.line,
                record.released ? "released" : "kept",
                snapshot?.pressureHpa.map { Fmt.one($0) } ?? "",
                snapshot?.pressureChange3h.map { Fmt.one($0) } ?? "",
                snapshot?.windSpeedMs.map { Fmt.one($0) } ?? "",
                snapshot?.windDirectionDeg.map { Fmt.compass($0) } ?? "",
                snapshot?.airTempC.map { Fmt.one($0) } ?? "",
                snapshot?.waterTempC.map { Fmt.one($0) } ?? "",
                snapshot?.moonIllumination.map { Fmt.zero($0 * 100) } ?? "",
                snapshot?.tideStage?.title ?? "",
                record.notes
            ]
            rows.append(fields.map(escape).joined(separator: ","))
        }

        return write(rows.joined(separator: "\n"), name: "slack-tide-catches.csv")
    }

    @MainActor
    static func tripsCSV(store: AppStore) -> URL? {
        var rows: [String] = [
            ["Date", "Trip", "Spots", "Status", "Hours", "Catches", "Missed",
             "Predicted window", "Best hour", "What worked", "What did not"]
                .joined(separator: ",")
        ]
        for trip in store.data.trips.sorted(by: { $0.date < $1.date }) {
            let recap = trip.recap
            let fields: [String] = [
                Fmt.dayMonth(trip.date),
                trip.name,
                trip.spotIDs.compactMap { store.spot($0)?.name }.joined(separator: " / "),
                trip.status.title,
                recap.map { Fmt.one($0.hoursOnWater) } ?? "",
                "\(store.catches(forTrip: trip.id).count)",
                recap.map { "\($0.missedTakes)" } ?? "",
                recap?.predictedWindowText ?? "",
                recap?.actualBestHour.map { String(format: "%02d:00", $0) } ?? "",
                recap?.whatWorked ?? "",
                recap?.whatDidNot ?? ""
            ]
            rows.append(fields.map(escape).joined(separator: ","))
        }
        return write(rows.joined(separator: "\n"), name: "slack-tide-trips.csv")
    }

    private static func escape(_ value: String) -> String {
        let cleaned = value.replacingOccurrences(of: "\n", with: " ")
        if cleaned.contains(",") || cleaned.contains("\"") {
            return "\"\(cleaned.replacingOccurrences(of: "\"", with: "\"\""))\""
        }
        return cleaned
    }

    private static func write(_ text: String, name: String) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try text.data(using: .utf8)?.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    // MARK: PDF

    @MainActor
    static func summaryPDF(store: AppStore) -> URL? {
        let pageSize = CGSize(width: 595, height: 842)   // A4 at 72 dpi
        let margin: CGFloat = 44
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: pageSize))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("slack-tide-record.pdf")

        let title = [NSAttributedString.Key.font: UIFont.systemFont(ofSize: 26, weight: .black)]
        let heading = [NSAttributedString.Key.font: UIFont.systemFont(ofSize: 13, weight: .bold)]
        let body = [NSAttributedString.Key.font: UIFont.systemFont(ofSize: 11, weight: .regular)]

        do {
            try renderer.writePDF(to: url) { context in
                var y: CGFloat = margin
                context.beginPage()

                func line(_ text: String, _ attributes: [NSAttributedString.Key: Any], gap: CGFloat = 4) {
                    let height = (text as NSString).boundingRect(
                        with: CGSize(width: pageSize.width - margin * 2, height: .greatestFiniteMagnitude),
                        options: .usesLineFragmentOrigin, attributes: attributes, context: nil).height
                    if y + height > pageSize.height - margin {
                        context.beginPage()
                        y = margin
                    }
                    (text as NSString).draw(
                        with: CGRect(x: margin, y: y, width: pageSize.width - margin * 2, height: height),
                        options: .usesLineFragmentOrigin, attributes: attributes, context: nil)
                    y += height + gap
                }

                line("SLACK TIDE", title, gap: 2)
                line("Your record, exported \(Fmt.fullDate(Date()))", body, gap: 18)

                line("SPOTS", heading, gap: 8)
                if store.data.spots.isEmpty {
                    line("None.", body, gap: 12)
                } else {
                    for spot in store.data.spots {
                        let rating = store.spotRating(spot.id).map { "\($0)" } ?? "no rating yet"
                        line("\(spot.name) — \(spot.waterType.title), \(store.visitCount(atSpot: spot.id)) trips, "
                             + "\(store.catches(atSpot: spot.id).count) fish, rating \(rating)", body)
                    }
                    y += 8
                }

                line("TRIPS", heading, gap: 8)
                if store.data.trips.isEmpty {
                    line("None.", body, gap: 12)
                } else {
                    for trip in store.data.trips.sorted(by: { $0.date > $1.date }) {
                        line("\(Fmt.fullDate(trip.date)) — \(trip.name) — \(trip.status.title) — "
                             + "\(store.catches(forTrip: trip.id).count) fish", body)
                        if let recap = trip.recap, !recap.whatWorked.isEmpty {
                            line("    worked: \(recap.whatWorked)", body)
                        }
                    }
                    y += 8
                }

                line("CATCHES", heading, gap: 8)
                if store.data.catches.isEmpty {
                    line("None.", body)
                } else {
                    for record in store.recentCatches {
                        var text = "\(Fmt.dayMonth(record.time)) \(Fmt.clock(record.time)) — \(record.species)"
                        if let size = record.sizeText { text += " (\(size))" }
                        text += " — \(store.spot(record.spotID)?.name ?? "unknown spot")"
                        text += record.released ? " — released" : " — kept"
                        if let pressure = record.snapshot?.pressureHpa {
                            text += " — \(Fmt.zero(pressure)) hPa"
                            if let change = record.snapshot?.pressureChange3h {
                                text += " (\(Fmt.signed(change)) in 3 h)"
                            }
                        }
                        line(text, body)
                    }
                }

                y += 14
                line("Conditions stored with each catch are what this app learns from. "
                     + "Tide times, where present, are worked out from the moon and a lunitidal interval "
                     + "and are not an official tide table.", body)
            }
            return url
        } catch {
            return nil
        }
    }
}

struct ShareFileSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) { }
}
