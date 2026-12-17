import Foundation

/// What one home session holds, as the engine's `workoutContent` returns it
/// (contract/schemas/workout-content.schema.json): movements from the library,
/// each with its sets, its range of reps or seconds, its rest and, for a
/// backpack movement, the kilograms in the backpack.
struct WorkoutContent: Codable, Equatable, Sendable {
    /// How much slower each rep is lowered in the slow step (the engine's SLOW_EXTRA_SECONDS).
    static let slowExtraSeconds = 2
    var sessionId: SessionID?
    var focus: String
    var minutes: Int
    var items: [Item]

    struct Item: Codable, Equatable, Sendable, Identifiable {
        var movementId: MovementID
        var sets: Int
        /// The lowest and highest reps a set aims for; nil for a hold.
        var reps: [Int]?
        /// The shortest and longest hold, in seconds; nil for reps.
        var seconds: [Int]?
        /// Kilograms in the backpack.
        var load: Double?
        /// Seconds of rest between sets.
        var rest: Int
        /// Not done before: the page asks first whether the person can do one.
        var isNew: Bool
        /// The slow step: every rep lowered two seconds slower than the movement's usual tempo.
        var slow: Bool?

        var id: MovementID { movementId }
        var range: [Int] { reps ?? seconds ?? [1, 1] }
        var low: Int { range.first ?? 1 }
        var high: Int { range.last ?? 1 }
        var isHold: Bool { seconds != nil }
        /// "8–12 reps", "20–40 seconds", with "each side" when the movement has two.
        func target(sides: Int) -> String {
            let bothSides = sides == Movement.bothSides
            if isHold {
                return bothSides ? String(localized: "\(low)–\(high) seconds each side") : String(localized: "\(low)–\(high) seconds")
            }
            return bothSides ? String(localized: "\(low)–\(high) reps each side") : String(localized: "\(low)–\(high) reps")
        }
    }
}

extension WorkoutContent.Item {
    /// A set is counted in reps or held for seconds, never both and never neither.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            movementId: try values.checked(.movementId, "not a movement id") { (id: MovementID) in ContractValues.isMovementId(id.text) },
            sets: try values.checked(.sets, "no set at all") { $0 > 0 },
            reps: try values.decodeIfPresent([Int].self, forKey: .reps),
            seconds: try values.decodeIfPresent([Int].self, forKey: .seconds),
            load: try values.checkedIfPresent(.load, "not what a backpack holds", ContractValues.backpackKg.contains),
            rest: try values.decode(Int.self, forKey: .rest),
            isNew: try values.decode(Bool.self, forKey: .isNew),
            slow: try values.decodeIfPresent(Bool.self, forKey: .slow))
        if (reps == nil) == (seconds == nil) { throw values.refusal(.reps, "either reps or seconds") }
    }
}

extension WorkoutContent {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            sessionId: try values.decodeIfPresent(SessionID.self, forKey: .sessionId),
            focus: try values.checked(.focus, "not on the list", ContractValues.focuses.contains),
            minutes: try values.decode(Int.self, forKey: .minutes),
            items: try values.decode([Item].self, forKey: .items))
    }
}

/// One movement of the library (recommend-agent/data/movements.json), as the
/// engine's `movementLibrary` returns it. Every word the workout page shows
/// about a movement comes from here, so it reads the same on every day.
struct Movement: Codable, Equatable, Sendable, Identifiable {
    var id: MovementID
    var name: String
    var pattern: String
    var position: String
    var equipment: [String]
    var level: Int
    var balance: Bool
    var entry: Bool
    var setup: String
    var steps: [String]
    var feel: String
    var pass: String
    var mistakes: [String]
    var easier: MovementID?
    var harder: MovementID?
    var tempo: Tempo?
    var dose: Dose
    var sides: Int
    var rest: Int
    /// Starting kilograms in the backpack, for a backpack movement.
    var load: Double?
    /// Pictures of the movement in the app bundle (Resources/Movements), start on the left and end on the right.
    var images: [String]?

    struct Tempo: Codable, Equatable, Sendable {
        var down: Int
        var hold: Int
        var up: Int
    }
    struct Dose: Codable, Equatable, Sendable {
        var sets: Int
        var reps: [Int]?
        var seconds: [Int]?
    }

    /// `sides` of a movement done on each side in turn.
    static let bothSides = 2

    /// One numbered step of a movement, told apart by its words.
    struct Step: Equatable, Identifiable, Sendable {
        var number: Int
        var text: String
        var id: String
    }

    /// The steps numbered from 1, each with an identity that stays when another step is added or removed.
    var numberedSteps: [Step] {
        zip(steps, TextIdentity.ids(steps)).enumerated().map { place, step in
            Step(number: place + 1, text: step.0, id: step.1)
        }
    }

    var usesBackpack: Bool { equipment.contains("backpack") }
    /// "Down in 3 seconds, hold 1, up in 1." for a movement with a tempo.
    var tempoLine: String? {
        tempo.map { String(localized: "Down in \($0.down) seconds, hold \($0.hold), up in \($0.up).") }
    }
}

/// The backpack's weight said as water, since a litre of water is a kilogram and bottles need no scale:
/// "4 litres of water in the backpack (two 2-litre bottles)".
enum BackpackWater {
    /// What a backpack holds safely, in kilograms (the engine's LOAD_MAX_KG).
    static let maxKg: Double = 12
    /// What a backpack movement starts with when the library gives no weight.
    static let startKg: Double = 2
    /// "Too easy" on a backpack movement, or at the end of a session: this many more kilograms.
    static let easierStepKg: Double = 2
    /// "Too hard" on a backpack movement: this many fewer kilograms, down to `leastKg`.
    static let harderStepKg: Double = 1
    static let leastKg: Double = 1

    static func words(_ kg: Double) -> String {
        let litres = kg.formatted(.number.precision(.fractionLength(0...1)))
        let water = kg == 1 ? String(localized: "\(litres) litre of water in the backpack") : String(localized: "\(litres) litres of water in the backpack")
        return water + (bottles(kg).map { " (\($0))" } ?? "")
    }

    /// The big bottle, in litres: whole litres are said as these and at most one 1-litre bottle.
    static let bigBottleLitres = 2

    /// Whole litres as 2-litre and 1-litre bottles; nil for a part litre or a single 1-litre bottle.
    static func bottles(_ kg: Double) -> String? {
        guard kg >= Double(bigBottleLitres), kg <= maxKg, kg == kg.rounded() else { return nil }
        let twos = Int(kg) / bigBottleLitres
        let ones = Int(kg) % bigBottleLitres
        let big =
            switch twos {
            case 1: String(localized: "one 2-litre bottle")
            case 2: String(localized: "two 2-litre bottles")
            case 3: String(localized: "three 2-litre bottles")
            case 4: String(localized: "four 2-litre bottles")
            case 5: String(localized: "five 2-litre bottles")
            default: String(localized: "six 2-litre bottles")
            }
        return ones == 1 ? String(localized: "\(big) and one 1-litre bottle") : big
    }
}
