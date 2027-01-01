import Foundation

// MARK: - Deterministic Unit-Aware Calculation Engine
// Powers `/calc` blocks AND deterministic arithmetic checks inside Quizzes & AI Math Tutor.

public struct PhysicalDimension: Sendable, Equatable, Hashable {
    public var length: Int    // meter
    public var mass: Int      // kilogram
    public var time: Int      // second

    public init(length: Int = 0, mass: Int = 0, time: Int = 0) {
        self.length = length
        self.mass = mass
        self.time = time
    }

    public static let dimensionless = PhysicalDimension()
    public static let meter = PhysicalDimension(length: 1)
    public static let kilogram = PhysicalDimension(mass: 1)
    public static let second = PhysicalDimension(time: 1)
    public static let hertz = PhysicalDimension(time: -1)
    public static let velocity = PhysicalDimension(length: 1, time: -1)
    public static let accel = PhysicalDimension(length: 1, time: -2)
    public static let force = PhysicalDimension(length: 1, mass: 1, time: -2)
    public static let energy = PhysicalDimension(length: 2, mass: 1, time: -2)
    public static let power = PhysicalDimension(length: 2, mass: 1, time: -3)

    public var isDimensionless: Bool { length == 0 && mass == 0 && time == 0 }

    public var canonicalUnitLabel: String {
        switch self {
        case .dimensionless: return ""
        case .meter: return "m"
        case .kilogram: return "kg"
        case .second: return "s"
        case .hertz: return "Hz"
        case .velocity: return "m/s"
        case .accel: return "m/s^2"
        case .force: return "N"
        case .energy: return "J"
        case .power: return "W"
        default:
            var parts: [String] = []
            if mass != 0 { parts.append(mass == 1 ? "kg" : "kg^\(mass)") }
            if length != 0 { parts.append(length == 1 ? "m" : "m^\(length)") }
            if time != 0 { parts.append(time == 1 ? "s" : "s^\(time)") }
            return parts.joined(separator: "·")
        }
    }

    public func adding(_ other: PhysicalDimension) -> PhysicalDimension {
        PhysicalDimension(length: length + other.length, mass: mass + other.mass, time: time + other.time)
    }

    public func subtracting(_ other: PhysicalDimension) -> PhysicalDimension {
        PhysicalDimension(length: length - other.length, mass: mass - other.mass, time: time - other.time)
    }
}

public struct UnitValue: Sendable, Equatable {
    public let siValue: Double
    public let dimension: PhysicalDimension

    public init(siValue: Double, dimension: PhysicalDimension = .dimensionless) {
        self.siValue = siValue
        self.dimension = dimension
    }

    public func formatted(targetUnit: String? = nil) -> String {
        if let target = targetUnit, let spec = UnitCalcEngine.unitTable[target] {
            let scaled = siValue / spec.factorToSI
            return "\(Self.formatNumber(scaled)) \(target)"
        }
        let unit = dimension.canonicalUnitLabel
        return unit.isEmpty ? Self.formatNumber(siValue) : "\(Self.formatNumber(siValue)) \(unit)"
    }

    static func formatNumber(_ v: Double) -> String {
        if abs(v - v.rounded()) < 1e-9 && abs(v) < 1e12 {
            return String(format: "%.0f", v.rounded())
        }
        return String(format: "%.4g", v)
    }
}

public struct CalcEvaluation: Sendable, Equatable {
    public let expression: String
    public let result: UnitValue
    public let displayString: String
    public let steps: [String]
}

public enum UnitCalcError: Swift.Error, Sendable, Equatable {
    case invalidSyntax(String)
    case incompatibleDimensions(lhs: PhysicalDimension, rhs: PhysicalDimension)
    case unknownUnit(String)
    case divisionByZero
    case nonDimensionlessExponent
    case nonEvenRootDimension(PhysicalDimension)
    case negativeRoot
}

public enum UnitCalcEngine {
    struct UnitSpec: Sendable {
        let factorToSI: Double
        let dim: PhysicalDimension
    }

    static let unitTable: [String: UnitSpec] = [
        "m": UnitSpec(factorToSI: 1, dim: .meter),
        "cm": UnitSpec(factorToSI: 0.01, dim: .meter),
        "mm": UnitSpec(factorToSI: 0.001, dim: .meter),
        "km": UnitSpec(factorToSI: 1000, dim: .meter),
        "kg": UnitSpec(factorToSI: 1, dim: .kilogram),
        "g": UnitSpec(factorToSI: 0.001, dim: .kilogram),
        "s": UnitSpec(factorToSI: 1, dim: .second),
        "ms": UnitSpec(factorToSI: 0.001, dim: .second),
        "min": UnitSpec(factorToSI: 60, dim: .second),
        "hr": UnitSpec(factorToSI: 3600, dim: .second),
        "N": UnitSpec(factorToSI: 1, dim: .force),
        "kN": UnitSpec(factorToSI: 1000, dim: .force),
        "J": UnitSpec(factorToSI: 1, dim: .energy),
        "kJ": UnitSpec(factorToSI: 1000, dim: .energy),
        "W": UnitSpec(factorToSI: 1, dim: .power),
        "kW": UnitSpec(factorToSI: 1000, dim: .power),
        "Hz": UnitSpec(factorToSI: 1, dim: .hertz),
        "rad": UnitSpec(factorToSI: 1, dim: .dimensionless),
        "deg": UnitSpec(factorToSI: Double.pi / 180.0, dim: .dimensionless),
    ]

    public static func evaluate(_ rawExpression: String) throws -> CalcEvaluation {
        let parts = rawExpression.components(separatedBy: "->")
        let expr = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
        let targetUnit = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespacesAndNewlines) : nil

        guard !expr.isEmpty else { throw UnitCalcError.invalidSyntax("Empty expression") }

        var steps: [String] = ["Input: \(expr)"]
        let tokens = try tokenize(expr)
        var parser = Parser(tokens: tokens)
        let value = try parser.parseExpression(steps: &steps)
        if !parser.isAtEnd {
            throw UnitCalcError.invalidSyntax("Unexpected token")
        }

        if let tu = targetUnit {
            guard let spec = unitTable[tu] else { throw UnitCalcError.unknownUnit(tu) }
            guard spec.dim == value.dimension else {
                throw UnitCalcError.incompatibleDimensions(lhs: value.dimension, rhs: spec.dim)
            }
            steps.append("Convert \(value.formatted()) → \(tu)")
        }
        let formatted = value.formatted(targetUnit: targetUnit)
        steps.append("Result: \(formatted)")
        return CalcEvaluation(expression: rawExpression, result: value, displayString: formatted, steps: steps)
    }

    public static func verifyNumericAnswer(expression: String, claimedValue: Double, tolerance: Double = 0.01) -> Bool {
        guard let eval = try? evaluate(expression) else { return false }
        let parts = expression.components(separatedBy: "->")
        let actualValue: Double
        if parts.count > 1 {
            let targetUnit = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
            guard let spec = unitTable[targetUnit] else { return false }
            actualValue = eval.result.siValue / spec.factorToSI
        } else {
            actualValue = eval.result.siValue
        }
        return abs(actualValue - claimedValue) <= tolerance
    }

    private enum Token: Sendable {
        case number(Double)
        case ident(String)
        case op(Character)
        case lparen, rparen
    }

    private static func tokenize(_ s: String) throws -> [Token] {
        var tokens: [Token] = []
        let chars = Array(s)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c.isWhitespace { i += 1; continue }
            if c.isNumber || c == "." {
                var num = ""
                while i < chars.count && (chars[i].isNumber || chars[i] == ".") {
                    num.append(chars[i]); i += 1
                }
                guard let v = Double(num) else { throw UnitCalcError.invalidSyntax(num) }
                tokens.append(.number(v))
            } else if c.isLetter {
                var id = ""
                while i < chars.count && chars[i].isLetter {
                    id.append(chars[i]); i += 1
                }
                tokens.append(.ident(id))
            } else if "+-*/^".contains(c) {
                tokens.append(.op(c)); i += 1
            } else if c == "(" {
                tokens.append(.lparen); i += 1
            } else if c == ")" {
                tokens.append(.rparen); i += 1
            } else {
                throw UnitCalcError.invalidSyntax(String(c))
            }
        }
        return tokens
    }

    private struct Parser {
        let tokens: [Token]
        var pos = 0

        var isAtEnd: Bool { pos >= tokens.count }
        var current: Token? { pos < tokens.count ? tokens[pos] : nil }

        mutating func parseExpression(steps: inout [String]) throws -> UnitValue {
            var left = try parseTerm(steps: &steps)
            while case .op(let op) = current, op == "+" || op == "-" {
                pos += 1
                let right = try parseTerm(steps: &steps)
                guard left.dimension == right.dimension else {
                    throw UnitCalcError.incompatibleDimensions(lhs: left.dimension, rhs: right.dimension)
                }
                let res = op == "+" ? (left.siValue + right.siValue) : (left.siValue - right.siValue)
                steps.append("\(left.formatted()) \(op) \(right.formatted()) = \(UnitValue(siValue: res, dimension: left.dimension).formatted())")
                left = UnitValue(siValue: res, dimension: left.dimension)
            }
            return left
        }

        mutating func parseTerm(steps: inout [String]) throws -> UnitValue {
            var left = try parsePower(steps: &steps)
            while case .op(let op) = current, op == "*" || op == "/" {
                pos += 1
                let right = try parsePower(steps: &steps)
                if op == "*" {
                    left = UnitValue(siValue: left.siValue * right.siValue, dimension: left.dimension.adding(right.dimension))
                } else {
                    guard abs(right.siValue) > 1e-12 else { throw UnitCalcError.divisionByZero }
                    left = UnitValue(siValue: left.siValue / right.siValue, dimension: left.dimension.subtracting(right.dimension))
                }
            }
            return left
        }

        mutating func parsePower(steps: inout [String]) throws -> UnitValue {
            var base = try parseUnary(steps: &steps)
            if case .op("^") = current {
                pos += 1
                let exp = try parsePower(steps: &steps)
                guard exp.dimension.isDimensionless else { throw UnitCalcError.nonDimensionlessExponent }
                let eInt = Int(exp.siValue.rounded())
                let newDim = PhysicalDimension(
                    length: base.dimension.length * eInt,
                    mass: base.dimension.mass * eInt,
                    time: base.dimension.time * eInt
                )
                base = UnitValue(siValue: pow(base.siValue, exp.siValue), dimension: newDim)
            }
            return base
        }

        mutating func parseUnary(steps: inout [String]) throws -> UnitValue {
            if case .op("-") = current {
                pos += 1
                let v = try parseUnary(steps: &steps)
                return UnitValue(siValue: -v.siValue, dimension: v.dimension)
            }
            return try parsePrimary(steps: &steps)
        }

        mutating func parsePrimary(steps: inout [String]) throws -> UnitValue {
            guard let tok = current else { throw UnitCalcError.invalidSyntax("Unexpected EOF") }
            switch tok {
            case .number(let n):
                pos += 1
                var value = UnitValue(siValue: n)
                // Optional attached unit identifier (e.g., `5 km`, `9 m^2`, `1 s^2`).
                // Bind `^` tightly to the unit so `9 m^2` means `9 * (m^2)`, not `(9 m)^2`.
                if case .ident(let unitName) = current, let spec = UnitCalcEngine.unitTable[unitName] {
                    pos += 1
                    var unitDim = spec.dim
                    var unitScale = spec.factorToSI
                    if case .op("^") = current {
                        pos += 1
                        let exp = try parseUnary(steps: &steps)
                        guard exp.dimension.isDimensionless else { throw UnitCalcError.nonDimensionlessExponent }
                        let eInt = Int(exp.siValue.rounded())
                        unitDim = PhysicalDimension(
                            length: spec.dim.length * eInt,
                            mass: spec.dim.mass * eInt,
                            time: spec.dim.time * eInt
                        )
                        unitScale = pow(spec.factorToSI, exp.siValue)
                    }
                    value = UnitValue(siValue: n * unitScale, dimension: unitDim)
                }
                return value
            case .ident(let name):
                pos += 1
                if name == "pi" { return UnitValue(siValue: Double.pi) }
                if name == "e" { return UnitValue(siValue: exp(1)) }
                if let spec = UnitCalcEngine.unitTable[name] {
                    return UnitValue(siValue: spec.factorToSI, dimension: spec.dim)
                }
                if case .lparen = current {
                    pos += 1
                    let arg = try parseExpression(steps: &steps)
                    guard case .rparen = current else { throw UnitCalcError.invalidSyntax("Missing ')'") }
                    pos += 1
                    switch name {
                    case "sqrt":
                        guard arg.siValue >= 0 else { throw UnitCalcError.negativeRoot }
                        guard arg.dimension.length % 2 == 0,
                              arg.dimension.mass % 2 == 0,
                              arg.dimension.time % 2 == 0 else {
                            throw UnitCalcError.nonEvenRootDimension(arg.dimension)
                        }
                        return UnitValue(
                            siValue: sqrt(arg.siValue),
                            dimension: PhysicalDimension(
                                length: arg.dimension.length / 2,
                                mass: arg.dimension.mass / 2,
                                time: arg.dimension.time / 2
                            )
                        )
                    case "sin": return UnitValue(siValue: sin(arg.siValue))
                    case "cos": return UnitValue(siValue: cos(arg.siValue))
                    case "tan": return UnitValue(siValue: tan(arg.siValue))
                    case "log": return UnitValue(siValue: log10(arg.siValue))
                    case "ln": return UnitValue(siValue: log(arg.siValue))
                    case "abs": return UnitValue(siValue: abs(arg.siValue), dimension: arg.dimension)
                    default: throw UnitCalcError.invalidSyntax("Unknown function \(name)")
                    }
                }
                throw UnitCalcError.unknownUnit(name)
            case .lparen:
                pos += 1
                let inner = try parseExpression(steps: &steps)
                guard case .rparen = current else { throw UnitCalcError.invalidSyntax("Missing ')'") }
                pos += 1
                return inner
            default:
                throw UnitCalcError.invalidSyntax("Unexpected token")
            }
        }
    }
}
