//
//  MathSymbols.swift
//  Limelight
//
//  The native (dependency-free) half of the math tool: a palette of Unicode
//  symbols for the picker, plus a LaTeX-shorthand expander so typing "\alpha"
//  or "x^2" becomes "α" / "x²" on commit. Full-fidelity LaTeX (nested fractions,
//  matrices) is handled separately by the KaTeX renderer.
//

import Foundation

enum MathSymbols {

    /// Categorized symbols for the palette popover. Each entry is inserted
    /// verbatim at the cursor.
    static let categories: [(name: String, symbols: [String])] = [
        ("Greek", ["α","β","γ","δ","ε","ζ","η","θ","ι","κ","λ","μ","ν","ξ","π","ρ","σ","τ","φ","χ","ψ","ω",
                   "Γ","Δ","Θ","Λ","Ξ","Π","Σ","Φ","Ψ","Ω"]),
        ("Operators", ["+","−","×","÷","±","∓","·","∗","⋆","√","∛","∝","%"]),
        ("Relations", ["=","≠","≈","≡","≅","≤","≥","≪","≫","∼","∈","∉","≜"]),
        ("Calculus", ["∫","∬","∮","∂","∇","∑","∏","∞","→","lim","′","″"]),
        ("Sets/Logic", ["∪","∩","⊂","⊆","⊃","⊇","∅","∀","∃","¬","∧","∨","⇒","⇔"]),
        ("Sub/Super", ["²","³","ⁿ","ⁱ","₁","₂","ₙ","ₓ","⁺","⁻","°","∘","…"]),
    ]

    /// Shorthand command → symbol. Sorted longest-first at expansion time so a
    /// prefix (\subset) never partially consumes a longer name (\subseteq).
    private static let commands: [String: String] = [
        "alpha":"α","beta":"β","gamma":"γ","delta":"δ","epsilon":"ε","zeta":"ζ","eta":"η",
        "theta":"θ","iota":"ι","kappa":"κ","lambda":"λ","mu":"μ","nu":"ν","xi":"ξ","pi":"π",
        "rho":"ρ","sigma":"σ","tau":"τ","phi":"φ","chi":"χ","psi":"ψ","omega":"ω",
        "Gamma":"Γ","Delta":"Δ","Theta":"Θ","Lambda":"Λ","Xi":"Ξ","Pi":"Π","Sigma":"Σ",
        "Phi":"Φ","Psi":"Ψ","Omega":"Ω",
        "sum":"∑","prod":"∏","int":"∫","iint":"∬","oint":"∮","sqrt":"√","infty":"∞",
        "partial":"∂","nabla":"∇","pm":"±","mp":"∓","times":"×","div":"÷","cdot":"·",
        "ast":"∗","star":"⋆","leq":"≤","geq":"≥","neq":"≠","approx":"≈","equiv":"≡",
        "cong":"≅","propto":"∝","sim":"∼","ll":"≪","gg":"≫","in":"∈","notin":"∉",
        "subset":"⊂","subseteq":"⊆","supset":"⊃","supseteq":"⊇","cup":"∪","cap":"∩",
        "emptyset":"∅","forall":"∀","exists":"∃","neg":"¬","land":"∧","lor":"∨",
        "Rightarrow":"⇒","Leftarrow":"⇐","Leftrightarrow":"⇔","rightarrow":"→",
        "leftarrow":"←","leftrightarrow":"↔","to":"→","mapsto":"↦","ldots":"…",
        "cdots":"⋯","degree":"°","angle":"∠","perp":"⊥","parallel":"∥",
    ]

    /// Expand shorthand: \commands and ^/_ scripts. Unknown tokens are left as-is.
    static func expand(_ input: String) -> String {
        var s = input
        for (cmd, symbol) in commands.sorted(by: { $0.key.count > $1.key.count }) {
            s = s.replacingOccurrences(of: "\\" + cmd, with: symbol)
        }
        return applyScripts(s)
    }

    // MARK: - Super/subscripts

    private static let superscripts: [Character: Character] = [
        "0":"⁰","1":"¹","2":"²","3":"³","4":"⁴","5":"⁵","6":"⁶","7":"⁷","8":"⁸","9":"⁹",
        "+":"⁺","-":"⁻","−":"⁻","=":"⁼","(":"⁽",")":"⁾","n":"ⁿ","i":"ⁱ",
    ]
    private static let subscripts: [Character: Character] = [
        "0":"₀","1":"₁","2":"₂","3":"₃","4":"₄","5":"₅","6":"₆","7":"₇","8":"₈","9":"₉",
        "+":"₊","-":"₋","−":"₋","=":"₌","(":"₍",")":"₎","a":"ₐ","e":"ₑ","o":"ₒ","x":"ₓ",
        "j":"ⱼ","n":"ₙ",
    ]

    /// Convert `^x`, `^{...}`, `_x`, `_{...}` to Unicode when every character has
    /// a super/subscript form; otherwise leave the sequence literal.
    private static func applyScripts(_ s: String) -> String {
        let chars = Array(s)
        var result = ""
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if (c == "^" || c == "_"), i + 1 < chars.count {
                var content = ""
                var j = i + 1
                if chars[j] == "{" {
                    j += 1
                    while j < chars.count && chars[j] != "}" { content.append(chars[j]); j += 1 }
                    if j < chars.count { j += 1 } // consume "}"
                } else {
                    content = String(chars[j]); j += 1
                }
                let table = (c == "^") ? superscripts : subscripts
                if let mapped = map(content, using: table) {
                    result += mapped
                } else {
                    result.append(c)
                    result += content
                }
                i = j
            } else {
                result.append(c)
                i += 1
            }
        }
        return result
    }

    private static func map(_ content: String, using table: [Character: Character]) -> String? {
        var out = ""
        for ch in content {
            guard let mapped = table[ch] else { return nil }
            out.append(mapped)
        }
        return out.isEmpty ? nil : out
    }
}
