import Foundation

enum SetupStep: String, Codable, CaseIterable, Identifiable {
    case welcome, birthday, experience, goals, source, motivation, focus, obstacles, showcase, horizon
    case pinMap, weight, target, commitment, compounds, shelf, glpSurvey, frequency, doseTime, firstPage, letter
    case trust, reminders, referral, ready, building, plan, account, paywall
    // December 2026 route. Appended so existing raw values and drafts are untouched.
    case schedules, baseline, firstDose
    var id: String { rawValue }

    /// Every screen in the order a person meets it, retired ones placed where
    /// their answers used to be collected. A saved draft that stopped on a
    /// retired screen resumes at the next screen in this order.
    static let flowOrder: [SetupStep] = [
        .welcome, .birthday, .experience, .source, .compounds, .shelf, .frequency, .doseTime, .schedules,
        .goals, .motivation, .focus, .horizon, .obstacles, .showcase, .weight, .target, .commitment,
        .pinMap, .glpSurvey, .firstPage, .letter, .baseline, .trust, .reminders, .referral, .ready,
        .building, .plan, .firstDose, .account, .paywall,
    ]

    /// Steps that count towards the progress bar. The welcome, loader, reveal,
    /// account gate and paywall sit outside the questionnaire.
    var showsProgress: Bool { ![.welcome, .building, .plan, .account, .paywall].contains(self) }
    var showsBack: Bool { ![.welcome, .building].contains(self) }
}

/// One vial collected during setup. Amounts and lots are exactly what the person typed.
struct SetupVial: Codable, Equatable, Hashable {
    var labelAmount: Double?
    var labelUnit: DoseUnit = .mg
    var lot = ""
    var mixed = false

    var hasLabel: Bool {
        guard let labelAmount else { return false }
        return labelAmount.isFinite && labelAmount > 0 && labelAmount <= TrackedPeptide.maximumAmount
    }

    var isValid: Bool {
        lot.count <= VaultDetails.limit && lot.rangeOfCharacter(from: .controlCharacters) == nil
            && (labelAmount == nil || hasLabel)
    }
}

enum PeptideExperience: String, Codable, CaseIterable, Identifiable {
    case planning, starting, experienced
    var id: String { rawValue }
    var title: String { switch self { case .planning: "About to start"; case .starting: "Just started"; case .experienced: "Been at it a while" } }
    var detail: String {
        switch self {
        case .planning: "I’ve bought peptides or I’m planning to."
        case .starting: "I’m in my first few weeks."
        case .experienced: "I know my protocol. I want it organised."
        }
    }
    var symbol: String { switch self { case .planning: "shippingbox"; case .starting: "leaf"; case .experienced: "square.stack.3d.up" } }
}

enum SetupGoal: String, Codable, CaseIterable, Identifiable {
    case weightLoss, recovery, skin, longevity, muscle, energy
    var id: String { rawValue }
    var title: String {
        switch self {
        case .weightLoss: "Weight loss"
        case .recovery: "Injury & recovery"
        case .skin: "Skin & anti-ageing"
        case .longevity: "Longevity"
        case .muscle: "Muscle & performance"
        case .energy: "Energy & sleep"
        }
    }
    var symbol: String {
        switch self {
        case .weightLoss: "scalemass"
        case .recovery: "bandage"
        case .skin: "sparkles"
        case .longevity: "hourglass"
        case .muscle: "figure.strengthtraining.traditional"
        case .energy: "moon.zzz"
        }
    }
    /// Used in the plan headline, e.g. "Better recovery starts with a plan".
    var ambition: String {
        switch self {
        case .weightLoss: "Losing weight"
        case .recovery: "Better recovery"
        case .skin: "Healthier skin"
        case .longevity: "Ageing well"
        case .muscle: "Building strength"
        case .energy: "Better energy and sleep"
        }
    }
}

enum HeardFrom: String, Codable, CaseIterable, Identifiable {
    case tiktok, instagram, youtube, x, reddit, google, appStore, podcast, friend, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .tiktok: "TikTok"
        case .instagram: "Instagram"
        case .youtube: "YouTube"
        case .x: "X"
        case .reddit: "Reddit"
        case .google: "Google"
        case .appStore: "App Store"
        case .podcast: "Podcast"
        case .friend: "Friend or family"
        case .other: "Other"
        }
    }
    var symbol: String {
        switch self {
        case .tiktok: "music.note"
        case .instagram: "camera"
        case .youtube: "play.rectangle.fill"
        case .x: "xmark"
        case .reddit: "bubble.left.and.bubble.right.fill"
        case .google: "magnifyingglass"
        case .appStore: "bag.fill"
        case .podcast: "mic.fill"
        case .friend: "person.2.fill"
        case .other: "ellipsis"
        }
    }
}

enum DoseFrequency: String, Codable, CaseIterable, Identifiable {
    case daily, fewPerWeek, weekly, varies, later
    var id: String { rawValue }
    var title: String { switch self { case .daily: "Every day"; case .fewPerWeek: "A few times a week"; case .weekly: "Once a week"; case .varies: "Different days for each peptide"; case .later: "Set my schedule later" } }
    var detail: String { switch self { case .daily: "Choose a daily time"; case .fewPerWeek: "Choose the days in your protocol"; case .weekly: "One dose day each week"; case .varies: "Choose days and a time separately"; case .later: "Keep the peptide in your tracker without a due time" } }
    var symbol: String { switch self { case .daily: "sun.max"; case .fewPerWeek: "calendar"; case .weekly: "calendar.badge.clock"; case .varies: "square.grid.2x2"; case .later: "clock" } }
}

enum SetupMotivation: String, Codable, CaseIterable {
    case starting, reset, scattered, appointment
    var title: String { switch self {
    case .starting: "I’m starting something new"
    case .reset: "I want a fresh start"
    case .scattered: "My notes are all over the place"
    case .appointment: "I want to feel ready for appointments"
    } }
    var symbol: String { switch self {
    case .starting: "sunrise"; case .reset: "arrow.counterclockwise"
    case .scattered: "doc.on.doc"; case .appointment: "person.2"
    } }
    var introduction: String { switch self {
    case .starting: "Your first entry can be as simple as how you feel today."
    case .reset: "Start with today. There’s no backlog to fill in."
    case .scattered: "Keep doses, notes and check-ins together from here on."
    case .appointment: "Bring your history to your next visit with a summary you can review first."
    } }
}

enum SetupFocus: String, Codable, CaseIterable {
    case family, evenings, walking, clothes, routine
    var title: String { switch self {
    case .family: "Keeping up with my kids"
    case .evenings: "Having energy after work"
    case .walking: "Enjoying long walks again"
    case .clothes: "Feeling comfortable in my clothes"
    case .routine: "Making time for myself"
    } }
    var symbol: String { switch self {
    case .family: "figure.and.child.holdinghands"; case .evenings: "sun.horizon"
    case .walking: "figure.walk"; case .clothes: "tshirt"; case .routine: "cup.and.saucer"
    } }
    var example: String { switch self {
    case .family: "We raced to the swings. I was the one who asked to go again."
    case .evenings: "I said yes to dinner after work. We stayed until closing."
    case .walking: "I took the long way home. I’d forgotten how lovely it is by the river."
    case .clothes: "I wore my favourite jeans to lunch and forgot all about them. I just enjoyed lunch."
    case .routine: "I took my coffee outside and read a chapter before anyone else woke up."
    } }
    var question: String { switch self {
    case .family: "Was there a moment with the kids you want to remember?"
    case .evenings: "How did you spend your evenings this week?"
    case .walking: "Was there a walk you especially enjoyed?"
    case .clothes: "Was there a day you felt comfortable in what you wore?"
    case .routine: "When did you have a moment to yourself this week?"
    } }
    var reminder: String { switch self {
    case .family: "Remember why you started. You wanted more time playing with the kids."
    case .evenings: "Remember those evenings you wanted to have for yourself."
    case .walking: "Remember how much you love a long walk."
    case .clothes: "You deserve to feel comfortable in your clothes today, too."
    case .routine: "Making a little time for yourself counts."
    } }
}

enum SetupHorizon: String, Codable, CaseIterable {
    case moments, feelings, history
    var title: String { switch self {
    case .moments: "Little moments I might forget"
    case .feelings: "How I felt from week to week"
    case .history: "A clear record of my routine"
    } }
    var symbol: String { switch self {
    case .moments: "book"; case .feelings: "heart"; case .history: "calendar"
    } }
    var plan: String { switch self {
    case .moments: "Look back on ordinary days that felt a little easier."
    case .feelings: "Check in on energy, mood and symptoms in Progress."
    case .history: "Look back at each recorded dose in your calendar."
    } }
}

enum FirstPage: String, Codable, CaseIterable {
    case hopeful, nervous, curious, steady
    var text: String { switch self {
    case .hopeful: "I’m hopeful about what’s ahead."
    case .nervous: "I’m a little nervous about this."
    case .curious: "I’m curious to see what I notice."
    case .steady: "I’m taking it one day at a time."
    } }
    var symbol: String { switch self {
    case .hopeful: "sun.max"; case .nervous: "wind"; case .curious: "sparkle.magnifyingglass"; case .steady: "leaf"
    } }
}

enum SetupObstacle: String, Codable, CaseIterable, Identifiable {
    case forgetting, schedules, tracking, response, progress
    var id: String { rawValue }
    var title: String {
        switch self {
        case .forgetting: "Forgetting a dose"
        case .schedules: "Mixing up my schedules"
        case .tracking: "Losing track of what I took"
        case .response: "Forgetting how I felt"
        case .progress: "Losing sight of my progress"
        }
    }
    var symbol: String {
        switch self {
        case .forgetting: "alarm"
        case .schedules: "calendar"
        case .tracking: "checklist"
        case .response: "waveform.path.ecg"
        case .progress: "chart.line.uptrend.xyaxis"
        }
    }
}

/// Public-catalogue reference signals for a peptide. Tracking context only —
/// never dosing guidance, efficacy claims, or medical advice.
struct PeptideReference: Equatable {
    /// Relative research-mention interest (0…100).
    var researchAttention: Int
    /// Relative published-study volume band (0…100).
    var studyVolume: Int
    /// Relative practical tracking interest in community catalogues (0…100).
    var practicalUse: Int

    var points: [(label: String, value: Int)] {
        [("Research", researchAttention), ("Studies", studyVolume), ("Tracking", practicalUse)]
    }

    static let disclaimer = "Reference signals from public catalogues for context only. Not medical advice, efficacy claims, or dosing guidance."
}

struct Peptide: Identifiable, Hashable {
    let name: String
    let category: String
    var id: String { name }

    /// Broad reference catalogue for search. Custom names remain allowed.
    static let library: [Peptide] = [
        Peptide(name: "Semaglutide", category: "GLP-1"),
        Peptide(name: "Tirzepatide", category: "GLP-1 / GIP"),
        Peptide(name: "Retatrutide", category: "GLP-1 / GIP / GCG"),
        Peptide(name: "Liraglutide", category: "GLP-1"),
        Peptide(name: "Dulaglutide", category: "GLP-1"),
        Peptide(name: "Exenatide", category: "GLP-1"),
        Peptide(name: "Cagrilintide", category: "Amylin"),
        Peptide(name: "BPC-157", category: "Recovery"),
        Peptide(name: "TB-500", category: "Recovery"),
        Peptide(name: "Thymosin Beta-4", category: "Recovery"),
        Peptide(name: "KPV", category: "Recovery"),
        Peptide(name: "GHK-Cu", category: "Skin"),
        Peptide(name: "AHK-Cu", category: "Skin"),
        Peptide(name: "Snap-8", category: "Skin"),
        Peptide(name: "Argireline", category: "Skin"),
        Peptide(name: "Ipamorelin", category: "GH secretagogue"),
        Peptide(name: "CJC-1295", category: "GH secretagogue"),
        Peptide(name: "CJC-1295 DAC", category: "GH secretagogue"),
        Peptide(name: "Tesamorelin", category: "GH secretagogue"),
        Peptide(name: "Sermorelin", category: "GH secretagogue"),
        Peptide(name: "GHRP-2", category: "GH secretagogue"),
        Peptide(name: "GHRP-6", category: "GH secretagogue"),
        Peptide(name: "Hexarelin", category: "GH secretagogue"),
        Peptide(name: "MK-677", category: "GH secretagogue"),
        Peptide(name: "MOTS-c", category: "Metabolic"),
        Peptide(name: "AOD-9604", category: "Metabolic"),
        Peptide(name: "5-Amino-1MQ", category: "Metabolic"),
        Peptide(name: "SLU-PP-332", category: "Metabolic"),
        Peptide(name: "NAD+", category: "Longevity"),
        Peptide(name: "NMN", category: "Longevity"),
        Peptide(name: "NR", category: "Longevity"),
        Peptide(name: "Epitalon", category: "Longevity"),
        Peptide(name: "FOXO4-DRI", category: "Longevity"),
        Peptide(name: "Humanin", category: "Longevity"),
        Peptide(name: "PT-141", category: "Sexual health"),
        Peptide(name: "Melanotan II", category: "Sexual health"),
        Peptide(name: "Oxytocin", category: "Sexual health"),
        Peptide(name: "Semax", category: "Cognitive"),
        Peptide(name: "Selank", category: "Cognitive"),
        Peptide(name: "Dihexa", category: "Cognitive"),
        Peptide(name: "P21", category: "Cognitive"),
        Peptide(name: "Noopept", category: "Cognitive"),
        Peptide(name: "Pinealon", category: "Cognitive"),
        Peptide(name: "DSIP", category: "Sleep"),
        Peptide(name: "Epithalon", category: "Longevity"),
        Peptide(name: "Thymosin Alpha-1", category: "Immune"),
        Peptide(name: "LL-37", category: "Immune"),
        Peptide(name: "Thymalin", category: "Immune"),
        Peptide(name: "SS-31", category: "Mitochondrial"),
        Peptide(name: "Methylene Blue", category: "Mitochondrial"),
        Peptide(name: "IGF-1 LR3", category: "Growth factor"),
        Peptide(name: "PEG-MGF", category: "Growth factor"),
        Peptide(name: "Follistatin 344", category: "Growth factor"),
        Peptide(name: "ACE-031", category: "Growth factor"),
        Peptide(name: "Kisspeptin-10", category: "Hormonal"),
        Peptide(name: "Gonadorelin", category: "Hormonal"),
        Peptide(name: "HCG", category: "Hormonal"),
        Peptide(name: "VIP", category: "Gut / immune"),
        Peptide(name: "Larazotide", category: "Gut / immune"),
        Peptide(name: "BPC-157 Oral", category: "Recovery"),
        Peptide(name: "Cerebrolysin", category: "Cognitive"),
        Peptide(name: "PNC-27", category: "Research"),
        Peptide(name: "ARA-290", category: "Recovery"),
        Peptide(name: "BAM-15", category: "Metabolic"),
        Peptide(name: "Cardarine", category: "Metabolic"),
        Peptide(name: "GW501516", category: "Metabolic"),
        Peptide(name: "Tesofensine", category: "Metabolic"),
        Peptide(name: "Survodutide", category: "GLP-1 / GCG"),
        Peptide(name: "Mazdutide", category: "GLP-1 / GCG"),
        Peptide(name: "Orforglipron", category: "GLP-1"),
        Peptide(name: "MariTide", category: "GLP-1 / GIP"),
    ]
    /// Shown when search is empty. First twelve of the catalogue.
    static let popular = Array(library.prefix(12))

    static func category(for name: String) -> String {
        library.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.category ?? "Custom"
    }

    /// Common GLP-1 brand-name aliases used only to aid search matching.
    private static let searchAliases: [String: [String]] = [
        "Tirzepatide": ["Zepbound", "Mounjaro"],
        "Semaglutide": ["Wegovy", "Ozempic", "Rybelsus"],
        "Liraglutide": ["Saxenda", "Victoza"],
        "Dulaglutide": ["Trulicity"],
    ]

    /// The brand name that brought up a result, when the peptide's own name and
    /// category don't contain the search. Lets the picker explain the match.
    static func matchedAlias(for name: String, query: String) -> String? {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !name.localizedCaseInsensitiveContains(q),
              !category(for: name).localizedCaseInsensitiveContains(q) else { return nil }
        return searchAliases[name]?.first { $0.localizedCaseInsensitiveContains(q) }
    }

    static func matches(_ query: String) -> [Peptide] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return popular }
        return library.filter { peptide in
            peptide.name.localizedCaseInsensitiveContains(q)
                || peptide.category.localizedCaseInsensitiveContains(q)
                || (searchAliases[peptide.name]?.contains { $0.localizedCaseInsensitiveContains(q) } ?? false)
        }
    }

    /// Curated reference bands for known names; category defaults otherwise.
    static func reference(for name: String) -> PeptideReference {
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let known = referenceTable[key] { return known }
        return categoryDefaults[category(for: name)] ?? PeptideReference(researchAttention: 35, studyVolume: 30, practicalUse: 35)
    }

    private static let referenceTable: [String: PeptideReference] = [
        "semaglutide": .init(researchAttention: 96, studyVolume: 94, practicalUse: 92),
        "tirzepatide": .init(researchAttention: 94, studyVolume: 90, practicalUse: 93),
        "retatrutide": .init(researchAttention: 82, studyVolume: 70, practicalUse: 78),
        "liraglutide": .init(researchAttention: 88, studyVolume: 92, practicalUse: 70),
        "dulaglutide": .init(researchAttention: 80, studyVolume: 85, practicalUse: 62),
        "bpc-157": .init(researchAttention: 72, studyVolume: 48, practicalUse: 88),
        "tb-500": .init(researchAttention: 58, studyVolume: 36, practicalUse: 80),
        "ghk-cu": .init(researchAttention: 64, studyVolume: 52, practicalUse: 76),
        "ipamorelin": .init(researchAttention: 60, studyVolume: 44, practicalUse: 74),
        "cjc-1295": .init(researchAttention: 55, studyVolume: 40, practicalUse: 70),
        "cjc-1295 dac": .init(researchAttention: 52, studyVolume: 38, practicalUse: 66),
        "tesamorelin": .init(researchAttention: 70, studyVolume: 68, practicalUse: 58),
        "mots-c": .init(researchAttention: 62, studyVolume: 50, practicalUse: 64),
        "epitalon": .init(researchAttention: 48, studyVolume: 34, practicalUse: 60),
        "epithalon": .init(researchAttention: 48, studyVolume: 34, practicalUse: 60),
        "pt-141": .init(researchAttention: 68, studyVolume: 60, practicalUse: 72),
        "semax": .init(researchAttention: 50, studyVolume: 42, practicalUse: 58),
        "selank": .init(researchAttention: 46, studyVolume: 38, practicalUse: 54),
        "ss-31": .init(researchAttention: 66, studyVolume: 55, practicalUse: 60),
        "thymosin alpha-1": .init(researchAttention: 74, studyVolume: 72, practicalUse: 56),
        "nad+": .init(researchAttention: 78, studyVolume: 70, practicalUse: 82),
        "mk-677": .init(researchAttention: 58, studyVolume: 45, practicalUse: 76),
    ]

    private static let categoryDefaults: [String: PeptideReference] = [
        "GLP-1": .init(researchAttention: 85, studyVolume: 80, practicalUse: 78),
        "GLP-1 / GIP": .init(researchAttention: 88, studyVolume: 82, practicalUse: 84),
        "GLP-1 / GIP / GCG": .init(researchAttention: 80, studyVolume: 68, practicalUse: 76),
        "GLP-1 / GCG": .init(researchAttention: 78, studyVolume: 70, practicalUse: 72),
        "Recovery": .init(researchAttention: 55, studyVolume: 40, practicalUse: 72),
        "Skin": .init(researchAttention: 50, studyVolume: 42, practicalUse: 65),
        "GH secretagogue": .init(researchAttention: 52, studyVolume: 40, practicalUse: 68),
        "Metabolic": .init(researchAttention: 58, studyVolume: 45, practicalUse: 62),
        "Longevity": .init(researchAttention: 55, studyVolume: 42, practicalUse: 60),
        "Cognitive": .init(researchAttention: 48, studyVolume: 38, practicalUse: 52),
        "Immune": .init(researchAttention: 60, studyVolume: 55, practicalUse: 50),
        "Custom": .init(researchAttention: 30, studyVolume: 25, practicalUse: 30),
    ]
}

/// Answers from first-run setup. Persisted on every change so the flow resumes
/// exactly, then copied into the journal as the person's profile on completion.
struct SetupDraft: Codable, Equatable {
    static let compoundLimit = 12
    static let compoundNameLimit = 40
    static let referralLimit = 24
    static let weightRange = 30.0...250.0

    var step: SetupStep = .welcome
    var quickSetup = false
    var experience: PeptideExperience?
    var goals: Set<SetupGoal> = [] {
        // Baseline ratings only exist for measures the current goals ask about.
        didSet { baselineRatings = baselineRatings.filter { key, _ in checkInMeasures.contains { $0.rawValue == key } } }
    }
    var motivation: SetupMotivation?
    var focus: SetupFocus?
    var horizon: SetupHorizon?
    var includeReflection = false
    var firstPage: FirstPage?
    var letter = ""
    var remindAtMilestones = false
    var heardFrom: HeardFrom?
    /// New setups store only the adult confirmation. Keep dates from earlier journals readable.
    var birthDate: Date?
    var confirmedAdult = false
    var usesMetric = Locale.current.measurementSystem == .metric
    var weightKg = 80.0
    var targetKg = 75.0
    var hasChosenTarget = false
    var compounds: [String] = [] {
        didSet {
            peptideSchedules = peptideSchedules.filter { compounds.contains($0.key) }
            lastInjections = lastInjections.filter { compounds.contains($0.key) }
            setupVials = setupVials.filter { compounds.contains($0.key) }
        }
    }
    /// First shelf entries keyed by peptide name. Optional; skip leaves the Vault empty.
    var setupVials: [String: SetupVial] = [:]
    var sharedWeekdays: Set<Int> = []
    var peptideSchedules: [String: DoseSchedule] = [:]
    var lastInjections: [String: SetupInjection] = [:]
    var frequency: DoseFrequency?
    var doseHour = 8
    var doseMinute = 0
    var obstacles: Set<SetupObstacle> = []
    var remindersRequested: Bool?
    /// "Before you start" ratings keyed by `FeelingEntry.Measure` raw value. Optional.
    var baselineRatings: [String: Int] = [:]
    var referralCode = ""
    var plan: OnboardingPlan = .annual
    /// Collected before paywall; Firebase account is created on successful purchase.
    var accountEmail = ""

    init() {}

    init(from decoder: Decoder) throws {
        // Every field is optional on disk, and retired screens or answers fall back
        // to defaults, so older drafts still open.
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let base = SetupDraft()
        step = (try? c.decodeIfPresent(SetupStep.self, forKey: .step)) ?? base.step
        quickSetup = try c.decodeIfPresent(Bool.self, forKey: .quickSetup) ?? false
        experience = (try? c.decodeIfPresent(PeptideExperience.self, forKey: .experience)) ?? nil
        if let goalValues = try c.decodeIfPresent([String].self, forKey: .goals) {
            goals = Set(goalValues.compactMap(SetupGoal.init(rawValue:)))
        } else {
            goals = try c.decodeIfPresent(Set<SetupGoal>.self, forKey: .goals) ?? []
        }
        motivation = try c.decodeIfPresent(SetupMotivation.self, forKey: .motivation)
        focus = try c.decodeIfPresent(SetupFocus.self, forKey: .focus)
        horizon = try c.decodeIfPresent(SetupHorizon.self, forKey: .horizon)
        includeReflection = try c.decodeIfPresent(Bool.self, forKey: .includeReflection) ?? false
        firstPage = try c.decodeIfPresent(FirstPage.self, forKey: .firstPage)
        letter = try c.decodeIfPresent(String.self, forKey: .letter) ?? ""
        remindAtMilestones = try c.decodeIfPresent(Bool.self, forKey: .remindAtMilestones) ?? false
        heardFrom = try c.decodeIfPresent(HeardFrom.self, forKey: .heardFrom)
        birthDate = try c.decodeIfPresent(Date.self, forKey: .birthDate)
        confirmedAdult = try c.decodeIfPresent(Bool.self, forKey: .confirmedAdult) ?? false
        usesMetric = try c.decodeIfPresent(Bool.self, forKey: .usesMetric) ?? base.usesMetric
        weightKg = try c.decodeIfPresent(Double.self, forKey: .weightKg) ?? base.weightKg
        targetKg = try c.decodeIfPresent(Double.self, forKey: .targetKg) ?? base.targetKg
        hasChosenTarget = try c.decodeIfPresent(Bool.self, forKey: .hasChosenTarget) ?? false
        compounds = try c.decodeIfPresent([String].self, forKey: .compounds) ?? []
        sharedWeekdays = try c.decodeIfPresent(Set<Int>.self, forKey: .sharedWeekdays) ?? []
        peptideSchedules = try c.decodeIfPresent([String: DoseSchedule].self, forKey: .peptideSchedules) ?? [:]
        lastInjections = try c.decodeIfPresent([String: SetupInjection].self, forKey: .lastInjections) ?? [:]
        setupVials = try c.decodeIfPresent([String: SetupVial].self, forKey: .setupVials) ?? [:]
        frequency = try c.decodeIfPresent(DoseFrequency.self, forKey: .frequency)
        doseHour = try c.decodeIfPresent(Int.self, forKey: .doseHour) ?? base.doseHour
        doseMinute = try c.decodeIfPresent(Int.self, forKey: .doseMinute) ?? base.doseMinute
        obstacles = Set(((try? c.decodeIfPresent([String].self, forKey: .obstacles)) ?? nil ?? []).compactMap(SetupObstacle.init(rawValue:)))
        remindersRequested = try c.decodeIfPresent(Bool.self, forKey: .remindersRequested)
        baselineRatings = (try? c.decodeIfPresent([String: Int].self, forKey: .baselineRatings)) ?? nil ?? [:]
        referralCode = try c.decodeIfPresent(String.self, forKey: .referralCode) ?? ""
        plan = try c.decodeIfPresent(OnboardingPlan.self, forKey: .plan) ?? .annual
        accountEmail = try c.decodeIfPresent(String.self, forKey: .accountEmail) ?? ""
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(step, forKey: .step)
        if quickSetup { try c.encode(true, forKey: .quickSetup) }
        try c.encodeIfPresent(experience, forKey: .experience)
        try c.encode(goals.map(\.rawValue).sorted(), forKey: .goals)
        try c.encodeIfPresent(motivation, forKey: .motivation)
        try c.encodeIfPresent(focus, forKey: .focus)
        try c.encodeIfPresent(horizon, forKey: .horizon)
        if includeReflection { try c.encode(true, forKey: .includeReflection) }
        try c.encodeIfPresent(firstPage, forKey: .firstPage)
        if !letter.isEmpty { try c.encode(letter, forKey: .letter) }
        if remindAtMilestones { try c.encode(true, forKey: .remindAtMilestones) }
        try c.encodeIfPresent(heardFrom, forKey: .heardFrom)
        try c.encodeIfPresent(birthDate, forKey: .birthDate)
        if confirmedAdult { try c.encode(true, forKey: .confirmedAdult) }
        try c.encode(usesMetric, forKey: .usesMetric)
        try c.encode(weightKg, forKey: .weightKg)
        try c.encode(targetKg, forKey: .targetKg)
        try c.encode(hasChosenTarget, forKey: .hasChosenTarget)
        try c.encode(compounds, forKey: .compounds)
        if !sharedWeekdays.isEmpty { try c.encode(sharedWeekdays, forKey: .sharedWeekdays) }
        if !peptideSchedules.isEmpty { try c.encode(peptideSchedules, forKey: .peptideSchedules) }
        if !lastInjections.isEmpty { try c.encode(lastInjections, forKey: .lastInjections) }
        if !setupVials.isEmpty { try c.encode(setupVials, forKey: .setupVials) }
        try c.encodeIfPresent(frequency, forKey: .frequency)
        try c.encode(doseHour, forKey: .doseHour)
        try c.encode(doseMinute, forKey: .doseMinute)
        try c.encode(obstacles.map(\.rawValue).sorted(), forKey: .obstacles)
        try c.encodeIfPresent(remindersRequested, forKey: .remindersRequested)
        if !baselineRatings.isEmpty { try c.encode(baselineRatings, forKey: .baselineRatings) }
        try c.encode(referralCode, forKey: .referralCode)
        try c.encode(plan, forKey: .plan)
        try c.encode(accountEmail, forKey: .accountEmail)
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case step, quickSetup, experience, goals, heardFrom, birthDate, confirmedAdult, usesMetric, weightKg, targetKg, hasChosenTarget
        case motivation, focus, horizon, includeReflection, firstPage, letter, remindAtMilestones
        case sharedWeekdays, peptideSchedules, lastInjections, setupVials
        case compounds, frequency, doseHour, doseMinute, obstacles, remindersRequested, referralCode, plan, accountEmail
        case baselineRatings
    }

    // MARK: Flow

    var tracksWeightGoal: Bool { goals.contains(.weightLoss) }

    /// True when this saved profile came through the retired guided route that
    /// asked for a current and goal weight. Read the profile, never the current
    /// route: setup no longer shows those screens, but old goals still count.
    var legacyRouteAskedForWeight: Bool { tracksWeightGoal && !quickSetup }
    /// A goal weight the person chose in the retired guided route.
    var recordedWeightTarget: Bool { hasChosenTarget && legacyRouteAskedForWeight }

    var showsGoalCalendar: Bool { !quickSetup && tracksWeightGoal && hasChosenTarget }

    /// Progress Recap prompt. A chosen focus is enough — the optional “Add to
    /// Progress” toggle only marks intent during setup; the question itself
    /// should still show so the answer isn’t stranded.
    /// Retired with the GLP-1 journal copy. Weekly check-ins (Phase 3) replace
    /// the free-text question; old drafts keep their `focus` answer on disk only.
    var weeklyQuestion: String? { nil }

    /// First Progress segment after onboarding, matching the horizon they picked.
    var preferredProgressSegment: String? {
        switch horizon {
        case .moments: "history"
        case .feelings: "checkins"
        case .history: "history"
        case nil: nil
        }
    }

    /// The weekly check-in measures this person chose through their goals.
    var checkInMeasures: [FeelingEntry.Measure] { FeelingEntry.Measure.measures(for: goals) }

    /// Default feelings measure from goals, so non-weight goals still shape Progress.
    var preferredFeelingMeasure: String {
        (checkInMeasures.first ?? .energy).rawValue
    }

    var letterIdeas: [String] {
        [focus?.reminder ?? "You can always start again from today.",
         "One difficult week doesn’t erase how far you’ve come.",
         "Talk to yourself the way you’d talk to a friend."]
    }

    mutating func setLetter(_ value: String) {
        letter = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if letter.isEmpty { remindAtMilestones = false }
    }

    mutating func clearGuidedAnswers() {
        motivation = nil; focus = nil; horizon = nil; includeReflection = false
        firstPage = nil; setLetter("")
        obstacles = []; goals = []; experience = nil; hasChosenTarget = false
    }

    /// Screens no longer shown in onboarding. The cases stay so a saved draft
    /// that stopped on one of them decodes cleanly and moves to the next screen.
    /// December 2026: one route built around the first week. Attribution,
    /// weight goals, vials, the shared frequency question and the unused
    /// motivation/focus/horizon/obstacle questions are retired.
    static let retiredSteps: Set<SetupStep> = [
        .source, .pinMap, .glpSurvey, .referral, .ready, .building, .firstPage, .letter,
        .showcase, .weight, .target, .commitment, .obstacles, .trust, .shelf, .plan,
        .motivation, .focus, .horizon, .frequency, .doseTime,
    ]
    /// The one setup route, in order. Some screens drop out depending on answers.
    static let route: [SetupStep] = [
        .welcome, .birthday, .experience, .compounds, .schedules, .goals, .baseline,
        .reminders, .firstDose, .account, .paywall,
    ]
    /// Every screen setup can show, in order.
    static var shownSteps: [SetupStep] { route }

    var steps: [SetupStep] {
        Self.route.filter { candidate in
            switch candidate {
            case .schedules, .firstDose: !compounds.isEmpty
            case .baseline: !checkInMeasures.isEmpty
            // True only with a peptide and a schedule to list, so Reminders is
            // never an empty screen.
            case .reminders: hasScheduledPeptides
            default: true
            }
        }
    }

    func step(after current: SetupStep) -> SetupStep? {
        let visible = steps, all = SetupStep.flowOrder
        guard let index = visible.firstIndex(of: current) else {
            let position = all.firstIndex(of: current) ?? 0
            return visible.first { (all.firstIndex(of: $0) ?? 0) > position }
        }
        return index + 1 < visible.count ? visible[index + 1] : nil
    }

    func step(before current: SetupStep) -> SetupStep? {
        let visible = steps, all = SetupStep.flowOrder
        guard let index = visible.firstIndex(of: current) else {
            let position = all.firstIndex(of: current) ?? 0
            return visible.last { (all.firstIndex(of: $0) ?? 0) < position }
        }
        guard index > 0 else { return nil }
        let previous = visible[index - 1]
        return previous == .building && index >= 2 ? visible[index - 2] : previous
    }

    /// 0...1 across the visible questionnaire steps only.
    var progress: Double {
        let questions = steps.filter(\.showsProgress)
        guard let index = questions.firstIndex(of: step) else { return step == .welcome ? 0 : 1 }
        return Double(index + 1) / Double(questions.count + 1)
    }

    func canContinue(at step: SetupStep, now: Date = .now) -> Bool {
        switch step {
        case .experience: experience != nil
        // Optional: without goals there is simply no weekly check-in.
        case .goals: true
        case .birthday: isAdult(now: now)
        case .weight: Self.weightRange.contains(weightKg)
        case .target: Self.weightRange.contains(targetKg)
        case .frequency: frequency != nil
        case .schedules: compounds.allSatisfy { peptideSchedules[$0]?.isValid == true }
        case .baseline: baselineRatings.allSatisfy { (1...5).contains($0.value) }
        case .shelf: setupVials.values.allSatisfy(\.isValid)
        case .doseTime:
            if compounds.isEmpty { true }
            else if frequency == .weekly { sharedWeekdays.count == 1 }
            else if frequency == .fewPerWeek { sharedWeekdays.count >= 2 }
            else { true }
        case .referral, .plan: referralCode.isEmpty || Self.validReferral(referralCode)
        case .account: Self.validEmail(accountEmail)
        default: true
        }
    }

    // MARK: Derived values

    static func age(for birthday: Date, now: Date = .now, calendar: Calendar = .current) -> Int? {
        let day = calendar.startOfDay(for: birthday)
        let today = calendar.startOfDay(for: now)
        guard day <= today else { return nil }
        return calendar.dateComponents([.year], from: day, to: today).year
    }

    static func adultAge(for birthday: Date, now: Date = .now) -> Int? {
        guard let years = age(for: birthday, now: now), (18...110).contains(years) else { return nil }
        return years
    }

    func isAdult(now: Date = .now) -> Bool {
        guard let birthDate else { return confirmedAdult }
        return Self.adultAge(for: birthDate, now: now) != nil
    }

    /// Only the explicit confirmation survives setup. Recheck on tap, including across midnight.
    mutating func confirmAge(_ years: Int, birthday: Date, now: Date = .now) -> Bool {
        guard Self.adultAge(for: birthday, now: now) == years else { return false }
        birthDate = nil
        confirmedAdult = true
        return true
    }

    var weightUnit: WeightUnit { usesMetric ? .kg : .lb }

    /// Signed change towards the target in kilograms, rounded to 0.1.
    var targetChange: Double { ((targetKg - weightKg) * 10).rounded() / 10 }

    var targetDirection: String {
        if abs(targetChange) < 0.5 { return "Maintain weight" }
        return targetChange < 0 ? "Lose weight" : "Gain weight"
    }

    func formattedWeight(_ kilograms: Double) -> String {
        let value = weightUnit.display(kilograms)
        return "\(value.formatted(.number.precision(.fractionLength(1)))) \(weightUnit.rawValue)"
    }

    var formattedChange: String {
        let value = abs(weightUnit.display(weightKg + targetChange) - weightUnit.display(weightKg))
        return "\(value.formatted(.number.precision(.fractionLength(0...1)))) \(weightUnit.rawValue)"
    }

    /// Days and times are only asked once the person has a peptide and hasn't
    /// chosen "Later". Otherwise every schedule stays unset for them to fill in,
    /// so Along never applies a schedule they didn't choose.
    var asksForSchedule: Bool { !compounds.isEmpty && frequency != nil && frequency != .later }

    /// Each peptide's own schedule. Drafts saved before per-peptide schedules
    /// fall back to their shared answer, which setup now asks them to re-check.
    func schedule(for name: String) -> DoseSchedule {
        if let own = peptideSchedules[name], own.isValid { return own }
        guard asksForSchedule else { return .unscheduled }
        let time = DoseTime(hour: doseHour, minute: doseMinute)
        switch frequency {
        case .daily: return .daily(at: time)
        case .weekly, .fewPerWeek:
            guard !sharedWeekdays.isEmpty, canContinue(at: .doseTime) else { return .unscheduled }
            return .on(sharedWeekdays, at: time)
        case .varies: return peptideSchedules[name] ?? .unscheduled
        case .later, nil: return .unscheduled
        }
    }

    var hasScheduledPeptides: Bool { compounds.contains { schedule(for: $0).kind != .unscheduled } }

    var reminderSummary: String {
        guard remindersRequested == true else { return "Reminders off" }
        return hasScheduledPeptides ? "Reminders at your scheduled times" : "Reminders start when you add a schedule"
    }

    /// "Your first week: 2 peptides, reminders at 8:00 and 9:00." Shown on the paywall.
    var firstWeekSummary: String {
        let count = compounds.count
        var text = "Your first week: " + (count == 0 ? "no peptides yet" : "\(count) \(count == 1 ? "peptide" : "peptides")")
        let times = Set(compounds.flatMap { name -> [DoseTime] in
            let schedule = schedule(for: name)
            return schedule.kind == .unscheduled ? [] : schedule.sortedTimes
        }).sorted()
        if remindersRequested == true, !times.isEmpty {
            let words = times.map(\.text)
            text += ", reminders at " + (words.count == 1 ? words[0] : words.dropLast().joined(separator: ", ") + " and " + words[words.count - 1])
        }
        return text + "."
    }

    /// Peptides the free plan pauses after setup: everything after the first one.
    var pausedOnFreePlan: [String] { Array(compounds.dropFirst(AlongPlus.freeActivePeptides)) }

    var primaryGoal: SetupGoal? { SetupGoal.allCases.first { goals.contains($0) } }

    var doseTime: Date {
        Calendar.current.date(bySettingHour: doseHour, minute: doseMinute, second: 0, of: .now) ?? .now
    }

    /// Starts the goal ruler at the current weight, so Along never assumes how
    /// much someone wants to lose.
    mutating func prepareTarget() {
        guard !hasChosenTarget else { return }
        targetKg = min(Self.weightRange.upperBound, max(Self.weightRange.lowerBound, weightKg))
    }

    mutating func toggleCompound(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let index = compounds.firstIndex(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            compounds.remove(at: index)
        } else if Self.validCompound(trimmed), compounds.count < Self.compoundLimit {
            compounds.append(trimmed)
        }
    }

    func contains(_ compound: String) -> Bool {
        compounds.contains { $0.caseInsensitiveCompare(compound) == .orderedSame }
    }


    // MARK: Validation

    static func validCompound(_ name: String) -> Bool {
        !name.isEmpty && name.count <= compoundNameLimit && name.unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) }
    }

    static func validReferral(_ code: String) -> Bool {
        code.count <= referralLimit && !code.isEmpty
            && code.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_" }
    }

    static func validEmail(_ email: String) -> Bool {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count <= 254, trimmed.contains("@") else { return false }
        let parts = trimmed.split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, parts[1].contains(".") else { return false }
        return trimmed.unicodeScalars.allSatisfy { !CharacterSet.whitespacesAndNewlines.contains($0) }
    }

    #if DEBUG
    static func example(at step: SetupStep) -> SetupDraft {
        var draft = SetupDraft()
        draft.step = step
        draft.confirmedAdult = true
        draft.experience = .planning; draft.goals = [.weightLoss, .recovery]
        draft.compounds = ["Tirzepatide", "BPC-157"]
        draft.peptideSchedules = [
            "Tirzepatide": .on([1], at: DoseTime(hour: 9, minute: 0)),
            "BPC-157": .daily(at: DoseTime(hour: 8, minute: 0)),
        ]
        draft.baselineRatings = ["Appetite": 3, "Energy": 2, "Recovery": 2]
        return draft
    }
    #endif

    var isValid: Bool {
        JournalValidation.text(letter, limit: 300) && letter.utf8.count <= 1200
            && (birthDate?.timeIntervalSinceReferenceDate.isFinite ?? true)
            && Self.weightRange.contains(weightKg) && Self.weightRange.contains(targetKg)
            && compounds.count <= Self.compoundLimit && compounds.allSatisfy(Self.validCompound)
            && Set(compounds.map { $0.lowercased() }).count == compounds.count
            && sharedWeekdays.isSubset(of: Set(1...7))
            && peptideSchedules.allSatisfy { compounds.contains($0.key) && $0.value.isValid }
            && baselineRatings.count <= 3
            && baselineRatings.allSatisfy { FeelingEntry.Measure(rawValue: $0.key) != nil && (1...5).contains($0.value) }
            && lastInjections.allSatisfy { compounds.contains($0.key) && DayIdentity.isPlausible($0.value.dayKey, for: $0.value.takenAt) }
            && Set(lastInjections.values.map(\.id)).count == lastInjections.count
            && setupVials.keys.allSatisfy { compounds.contains($0) }
            && setupVials.values.allSatisfy(\.isValid)
            && (0...23).contains(doseHour) && (0...59).contains(doseMinute)
            && (referralCode.isEmpty || Self.validReferral(referralCode))
    }
}
