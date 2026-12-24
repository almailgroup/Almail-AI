import Foundation

/// A run of math as it appears on screen. Raised and lowered parts that have no
/// character of their own, such as x^{√2}, carry a level instead.
struct MathRun: Equatable, Sendable {
    var text: String
    /// Above 0 is raised, below 0 is lowered.
    var level = 0
}

/// Turns TeX into text people can read, such as "x² + √(a/b)".
struct ReadableMath {
    /// Small characters such as ² survive copying. On screen a level looks better, because
    /// fonts draw those characters at different sizes and don't have them all.
    static func runs(_ tex: String, usesSmallCharacters: Bool = true) -> [MathRun] {
        var reader = ReadableMath(tex, usesSmallCharacters: usesSmallCharacters)
        var runs: [MathRun] = []
        for run in reader.read(until: nil) {
            if let last = runs.last, last.level == run.level {
                runs[runs.count - 1].text += run.text
            } else {
                runs.append(run)
            }
        }
        return tidy(runs)
    }

    /// The same as plain text, for copying and for VoiceOver.
    static func text(_ tex: String) -> String {
        runs(tex).map { $0.level == 0 ? $0.text : ($0.level > 0 ? "^" : "_") + ($0.text.count > 1 ? "(\($0.text))" : $0.text) }.joined()
    }

    private let all: [Character]
    private var index = 0
    private var depth = 0

    private let usesSmallCharacters: Bool

    private init(_ tex: String, usesSmallCharacters: Bool) {
        self.usesSmallCharacters = usesSmallCharacters
        all = Array(tex)
    }

    // MARK: Reading

    private mutating func read(until end: Character?) -> [MathRun] {
        var runs: [MathRun] = []
        depth += 1
        defer { depth -= 1 }
        while index < all.count {
            if all[index] == end {
                index += 1
                break
            }
            runs += piece()
        }
        return runs
    }

    /// One symbol, command or group.
    private mutating func piece() -> [MathRun] {
        let character = all[index]
        index += 1
        switch character {
        case "{" where depth < 40: return read(until: "}")
        case "\\": return command()
        case "^", "_": return script(raised: character == "^")
        case "-": return [MathRun(text: "−")]
        case "'": return [MathRun(text: "′")]
        case "&": return [MathRun(text: " ")]
        case "~", "\n": return [MathRun(text: " ")]
        case "=", "<", ">": return [MathRun(text: " \(character) ")]
        case "%":
            return [MathRun(text: "%")]
        case "{", "}": return []
        default: return [MathRun(text: String(character))]
        }
    }

    /// What a command acts on: a group, a command or a single character.
    private mutating func argument() -> [MathRun] {
        while index < all.count, all[index] == " " { index += 1 }
        return index < all.count ? piece() : []
    }

    private mutating func plainArgument() -> String {
        Self.tidy(argument()).map(\.text).joined()
    }

    /// The letters between braces, as they are.
    private mutating func name() -> String {
        guard index < all.count, all[index] == "{", let end = all[index...].firstIndex(of: "}") else { return "" }
        defer { index = end + 1 }
        return String(all[index + 1..<end])
    }

    private mutating func command() -> [MathRun] {
        guard index < all.count else { return [] }
        var name = ""
        while index < all.count, all[index].isASCII, all[index].isLetter {
            name.append(all[index])
            index += 1
        }
        guard !name.isEmpty else {
            let mark = all[index]
            index += 1
            switch mark {
            case "\\":
                // "\\[4pt]" sets a gap between lines.
                if index < all.count, all[index] == "[", let end = all[index...].firstIndex(of: "]") { index = end + 1 }
                return [MathRun(text: "\n")]
            case ",", ";", ":", " ", ">": return [MathRun(text: " ")]
            case "!": return []
            case "|": return [MathRun(text: "‖")]
            default: return [MathRun(text: String(mark))]
            }
        }
        if index < all.count, all[index] == "*" { index += 1 }
        // A space after a command only marks where its name ends.
        while index < all.count, all[index] == " " { index += 1 }

        if let symbol = Self.symbols[name] { return [MathRun(text: symbol)] }
        if let accent = Self.accents[name] {
            let text = plainArgument()
            return [MathRun(text: text.count == 1 ? text + accent : text)]
        }
        switch name {
        case "frac", "dfrac", "tfrac", "cfrac":
            let (top, bottom) = (argument(), argument())
            return Self.wrapped(top) + [MathRun(text: "/")] + Self.wrapped(bottom)
        case "binom", "dbinom", "tbinom":
            let (top, bottom) = (plainArgument(), plainArgument())
            return [MathRun(text: "C(\(top), \(bottom))")]
        case "sqrt":
            var root = "√"
            if index < all.count, all[index] == "[" {
                index += 1
                let degree = Self.tidy(read(until: "]")).map(\.text).joined()
                root = degree == "3" ? "∛" : degree == "4" ? "∜" : (Self.mapped(degree, Self.raised) ?? "") + "√"
            }
            return [MathRun(text: root)] + Self.wrapped(argument())
        case "text", "textbf", "textit", "textrm", "mathrm", "mathbf", "mathit", "mathsf", "mathtt", "mathcal", "operatorname", "boldsymbol", "bm", "mbox":
            // Words keep their spaces and hyphens.
            guard index < all.count, all[index] == "{" else { return argument() }
            let words = self.name()
            return words.contains("\\") || words.contains("_") || words.contains("^") ? ReadableMath.runs(words, usesSmallCharacters: usesSmallCharacters) : [MathRun(text: words)]
        case "mathbb":
            let letters = self.name()
            return [MathRun(text: String(letters.map { Self.blackboard[$0] ?? $0 }))]
        case "overset", "stackrel", "underset":
            let mark = argument()
            return argument() + mark.map { MathRun(text: $0.text, level: name == "underset" ? -1 : 1) }
        case "begin", "end":
            let environment = self.name()
            if environment == "array" { _ = self.name() }
            let brackets = ["pmatrix": ("(", ")"), "bmatrix": ("[", "]"), "vmatrix": ("|", "|"), "cases": ("{ ", "")][environment]
            return brackets.map { [MathRun(text: name == "begin" ? $0.0 : $0.1)] } ?? []
        case "left", "right", "big", "Big", "bigg", "Bigg", "bigl", "bigr", "Bigl", "Bigr", "middle":
            // The bracket itself follows. A full stop stands for none.
            if index < all.count, all[index] == "." { index += 1 }
            return []
        case "displaystyle", "textstyle", "scriptstyle", "limits", "nolimits", "nonumber", "hline", "notag": return []
        case "tag":
            return [MathRun(text: "  (\(plainArgument()))")]
        case "color": _ = self.name(); return []
        case "not":
            let next = plainArgument().trimmingCharacters(in: .whitespaces)
            return [MathRun(text: " \(["=": "≠", "∈": "∉", "⊂": "⊄", "≡": "≢"][next] ?? "not \(next)") ")]
        case "boxed", "phantom", "underbrace", "overbrace", "cancel", "underline": return argument()
        case "pmod": return [MathRun(text: " (mod \(plainArgument()))")]
        // Functions, such as \sin and \log, read well as their names.
        default: return [MathRun(text: name + (index < all.count && (all[index].isLetter || all[index].isNumber || all[index] == "\\") ? " " : ""))]
        }
    }

    private mutating func script(raised: Bool) -> [MathRun] {
        let runs = Self.tidy(argument())
        let text = runs.map(\.text).joined()
        let tight = text.filter { $0 != " " }
        if usesSmallCharacters, runs.allSatisfy({ $0.level == 0 }), let small = Self.mapped(tight, raised ? Self.raised : Self.lowered) {
            return [MathRun(text: small)]
        }
        // Small text has no room for the spaces around a sign, as in i=1.
        return runs.map { MathRun(text: $0.text.replacingOccurrences(of: " ([=<>→≤≥∈]) ", with: "$1", options: .regularExpression), level: $0.level + (raised ? 1 : -1)) }
    }

    // MARK: Writing

    /// Brackets around anything that would read wrongly without them, as in (a + b)/2.
    private static func wrapped(_ runs: [MathRun]) -> [MathRun] {
        let runs = tidy(runs)
        let text = runs.map(\.text).joined()
        let isSimple = text.allSatisfy { $0.isLetter || $0.isNumber || ".,′".contains($0) || raised.values.contains($0) || lowered.values.contains($0) }
        return isSimple ? runs : [MathRun(text: "(")] + runs + [MathRun(text: ")")]
    }

    private static func mapped(_ text: String, _ table: [Character: Character]) -> String? {
        var result = ""
        for character in text {
            guard let small = table[character] else { return nil }
            result.append(small)
        }
        return result.isEmpty ? nil : result
    }

    /// Single spaces, and none at the ends.
    private static func tidy(_ runs: [MathRun]) -> [MathRun] {
        var result: [MathRun] = []
        var last: Character = "\n"
        for var run in runs {
            var text = ""
            for character in run.text {
                if character == " ", " \n([".contains(last) { continue }
                if ")]".contains(character), last == " ", !text.isEmpty { text.removeLast() }
                if character == "\n" {
                    if last == "\n" { continue }
                    if last == " ", !text.isEmpty { text.removeLast() }
                }
                text.append(character)
                last = character
            }
            run.text = text
            if !text.isEmpty { result.append(run) }
        }
        while let end = result.last {
            let text = String(end.text.reversed().drop { $0 == " " || $0 == "\n" }.reversed())
            if text.isEmpty { result.removeLast(); continue }
            result[result.count - 1].text = text
            break
        }
        return result
    }

    // MARK: Symbols

    private static func table(_ from: String, _ to: String) -> [Character: Character] {
        Dictionary(uniqueKeysWithValues: zip(from, to))
    }

    private static let raised = table("0123456789+−=()abcdefghijklmnoprstuvwxyzABDEGHIJKLMNOPRTUVWαβγδθ′", "⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻⁼⁽⁾ᵃᵇᶜᵈᵉᶠᵍʰⁱʲᵏˡᵐⁿᵒᵖʳˢᵗᵘᵛʷˣʸᶻᴬᴮᴰᴱᴳᴴᴵᴶᴷᴸᴹᴺᴼᴾᴿᵀᵁⱽᵂᵅᵝᵞᵟᶿ′")
    private static let lowered = table("0123456789+−=()aehijklmnoprstuvxβγρφχ", "₀₁₂₃₄₅₆₇₈₉₊₋₌₍₎ₐₑₕᵢⱼₖₗₘₙₒₚᵣₛₜᵤᵥₓᵦᵧᵨᵩᵪ")
    private static let blackboard = table("RNZQCPEF", "ℝℕℤℚℂℙ𝔼𝔽")
    private static let accents = [
        "hat": "\u{302}", "widehat": "\u{302}", "bar": "\u{304}", "overline": "\u{304}", "vec": "\u{20D7}",
        "tilde": "\u{303}", "widetilde": "\u{303}", "dot": "\u{307}", "ddot": "\u{308}",
    ]
    private static let symbols = [
        "alpha": "α", "beta": "β", "gamma": "γ", "delta": "δ", "epsilon": "ε", "varepsilon": "ε", "zeta": "ζ", "eta": "η",
        "theta": "θ", "vartheta": "ϑ", "iota": "ι", "kappa": "κ", "lambda": "λ", "mu": "μ", "nu": "ν", "xi": "ξ", "pi": "π",
        "rho": "ρ", "sigma": "σ", "tau": "τ", "upsilon": "υ", "phi": "φ", "varphi": "φ", "chi": "χ", "psi": "ψ", "omega": "ω",
        "Gamma": "Γ", "Delta": "Δ", "Theta": "Θ", "Lambda": "Λ", "Xi": "Ξ", "Pi": "Π", "Sigma": "Σ", "Phi": "Φ", "Psi": "Ψ", "Omega": "Ω",
        "times": " × ", "cdot": " · ", "div": " ÷ ", "pm": " ± ", "mp": " ∓ ", "ast": " ∗ ", "star": " ⋆ ", "circ": "°", "bullet": " • ",
        "oplus": " ⊕ ", "otimes": " ⊗ ", "cap": " ∩ ", "cup": " ∪ ", "setminus": " ∖ ", "land": " ∧ ", "wedge": " ∧ ", "lor": " ∨ ", "vee": " ∨ ",
        "leq": " ≤ ", "le": " ≤ ", "geq": " ≥ ", "ge": " ≥ ", "neq": " ≠ ", "ne": " ≠ ", "approx": " ≈ ", "equiv": " ≡ ", "sim": " ∼ ", "simeq": " ≃ ",
        "cong": " ≅ ", "propto": " ∝ ", "ll": " ≪ ", "gg": " ≫ ", "lt": " < ", "gt": " > ", "in": " ∈ ", "notin": " ∉ ", "ni": " ∋ ", "subset": " ⊂ ",
        "subseteq": " ⊆ ", "supset": " ⊃ ", "supseteq": " ⊇ ", "mid": " | ", "nmid": " ∤ ", "parallel": " ∥ ", "perp": " ⊥ ",
        "to": " → ", "rightarrow": " → ", "leftarrow": " ← ", "gets": " ← ", "longrightarrow": " → ", "leftrightarrow": " ↔ ", "mapsto": " ↦ ",
        "Rightarrow": " ⇒ ", "implies": " ⇒ ", "Leftarrow": " ⇐ ", "Leftrightarrow": " ⇔ ", "iff": " ⇔ ", "uparrow": "↑", "downarrow": "↓",
        "sum": "∑", "prod": "∏", "int": "∫", "iint": "∬", "iiint": "∭", "oint": "∮", "partial": "∂", "nabla": "∇", "infty": "∞",
        "forall": "∀", "exists": "∃", "neg": "¬", "lnot": "¬", "emptyset": "∅", "varnothing": "∅", "angle": "∠", "triangle": "△", "square": "□",
        "therefore": "∴ ", "because": "∵ ", "ldots": "…", "dots": "…", "cdots": "⋯", "vdots": "⋮", "ddots": "⋱", "prime": "′", "degree": "°",
        "hbar": "ℏ", "ell": "ℓ", "Re": "Re", "Im": "Im", "aleph": "ℵ", "quad": "  ", "qquad": "  ", "checkmark": "✓", "bmod": " mod ", "mod": " mod ",
        "langle": "⟨", "rangle": "⟩", "lfloor": "⌊", "rfloor": "⌋", "lceil": "⌈", "rceil": "⌉", "vert": "|", "lvert": "|", "rvert": "|",
        "Vert": "‖", "lVert": "‖", "rVert": "‖", "lbrace": "{", "rbrace": "}", "colon": ": ", "backslash": "\\",
    ]
}
