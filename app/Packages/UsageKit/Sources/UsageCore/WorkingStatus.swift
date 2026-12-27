import Foundation

public enum AppLanguage: String, CaseIterable, Sendable {
    case system, en, tr
}

/// Rotating playful status verbs (inspired by Claude Code's spinner verbs) and turn timer shown
/// next to the menu bar text while an AI session is actively working.
public enum WorkingStatus {
    public static let englishVerbs: [String] = [
        "Accomplishing…", "Alchemizing…", "Bamboozling…", "Befuddling…", "Booping…",
        "Brewing…", "Calibrating…", "Cogitating…", "Combobulating…", "Concocting…",
        "Crunching…", "Crystallizing…", "Deliberating…", "Discombobulating…", "Distilling…",
        "Flibbertigibbeting…", "Frolicking…", "Gallivanting…", "Harmonizing…", "Hullaballooing…",
        "Improvising…", "Juggling…", "Lollygagging…", "Marinating…", "Mulling…",
        "Noodling…", "Orchestrating…", "Percolating…", "Polishing…", "Pondering…",
        "Pontificating…", "Puzzling…", "Recombobulating…", "Reticulating…", "Ruminating…",
        "Schlepping…", "Simmering…", "Spelunking…", "Sublimating…", "Transmuting…",
    ]

    public static let turkishVerbs: [String] = [
        "Demliyor…", "Fokurduyor…", "Harmanlıyor…", "Kurcalıyor…", "Çalkalıyor…",
        "Damıtıyor…", "Yoğuruyor…", "Tıngırdatıyor…", "Kafa yoruyor…", "İnce eliyor…",
        "Sık dokuyor…", "Kıvama getiriyor…", "Düğümlüyor…", "Çözümlüyor…", "Bileyliyor…",
        "Törpülüyor…", "Köpürtüyor…", "Kurguluyor…", "Kıvılcımlıyor…", "Filizlendiriyor…",
        "Kristalleştiriyor…", "Pişiriyor…", "Süzüyor…", "Parlatıyor…", "Rötuşluyor…",
        "Derinlere dalıyor…", "Mırıldanıyor…", "Tartıp biçiyor…", "Ayar çekiyor…", "Sihir karıştırıyor…",
        "İlham topluyor…", "Zihin yürütüyor…", "Tüttürüyor…", "Örüyor…", "Karıştırıyor…",
        "Cila atıyor…", "Isıtıyor…", "Şekillendiriyor…", "Eşeliyor…", "Tasarlıyor…",
    ]

    public static func verbs(for language: AppLanguage) -> [String] {
        switch language {
        case .tr:
            return turkishVerbs
        case .en:
            return englishVerbs
        case .system:
            let isTurkish = Locale.preferredLanguages.first?.lowercased().hasPrefix("tr") == true
            return isTurkish ? turkishVerbs : englishVerbs
        }
    }

    public static func verb(startedAt: Date, now: Date, language: AppLanguage) -> String {
        let list = verbs(for: language)
        let elapsedSeconds = max(0, Int(now.timeIntervalSince(startedAt)))
        let seed = abs(Int(startedAt.timeIntervalSince1970))
        return list[(seed + elapsedSeconds / 4) % list.count]
    }

    public static func elapsed(since startedAt: Date, now: Date) -> String {
        let total = max(0, Int(now.timeIntervalSince(startedAt)))
        if total >= 3600 {
            return "\(total / 3600):" + String(format: "%02d:%02d", (total % 3600) / 60, total % 60)
        }
        return "\(total / 60):" + String(format: "%02d", total % 60)
    }

    public struct Options: Sendable {
        public let showText: Bool
        public let showTimer: Bool
        public let language: AppLanguage

        public init(showText: Bool, showTimer: Bool, language: AppLanguage) {
            self.showText = showText
            self.showTimer = showTimer
            self.language = language
        }
    }

    public static func menuLabel(
        base: String?,
        startedAt: Date?,
        now: Date = .now,
        options: Options
    ) -> String? {
        guard let startedAt, options.showText || options.showTimer else { return base }
        var parts: [String] = []
        if options.showText {
            parts.append(verb(startedAt: startedAt, now: now, language: options.language))
        }
        if options.showTimer {
            parts.append(elapsed(since: startedAt, now: now))
        }
        let live = parts.joined(separator: " ")
        guard let base, !base.isEmpty else { return live }
        return "\(base) · \(live)"
    }
}
