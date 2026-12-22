import Foundation

/// The front and back figures of the web app's muscles card (`sessions/muscles-card.tsx`): SVG paths in a
/// 200x400 box. Each path is the viewer's left half; the figure mirrors it about x = 100.
public enum BodyFigure {
    public struct Region: Sendable, Equatable {
        public let muscle: Muscle
        public let path: String

        init(_ muscle: Muscle, _ path: String) {
            self.muscle = muscle
            self.path = path
        }
    }

    /// A step of a path. Only the absolute commands the figures use.
    public enum Element: Sendable, Equatable {
        case move(x: Double, y: Double)
        case line(x: Double, y: Double)
        case curve(x1: Double, y1: Double, x2: Double, y2: Double, x: Double, y: Double)
        case quad(x1: Double, y1: Double, x: Double, y: Double)
        case close
    }

    /// Nil for a path with anything else in it.
    public static func elements(_ path: String) -> [Element]? {
        var tokens: [String] = []
        var number = ""
        for character in path {
            if character.isASCII && (character.isNumber || character == "." || (character == "-" && number.isEmpty)) {
                number.append(character)
                continue
            }
            if !number.isEmpty {
                tokens.append(number)
                number = ""
            }
            if character == "-" {
                number = "-"
            } else if character.isLetter {
                tokens.append(String(character))
            }
        }
        if !number.isEmpty { tokens.append(number) }

        let arity = ["M": 2, "L": 2, "H": 1, "V": 1, "C": 6, "Q": 4, "Z": 0]
        var result: [Element] = []
        var command = ""
        var index = 0
        var x = 0.0
        var y = 0.0
        while index < tokens.count {
            if arity[tokens[index]] != nil {
                command = tokens[index]
                index += 1
            }
            guard let count = arity[command], index + count <= tokens.count else { return nil }
            let values = tokens[index..<index + count].compactMap { Double($0) }
            guard values.count == count else { return nil }
            index += count
            switch command {
            case "M", "L":
                (x, y) = (values[0], values[1])
                result.append(command == "M" ? .move(x: x, y: y) : .line(x: x, y: y))
                // Further pairs after a move are lines.
                command = "L"
            case "H":
                x = values[0]
                result.append(.line(x: x, y: y))
            case "V":
                y = values[0]
                result.append(.line(x: x, y: y))
            case "C":
                (x, y) = (values[4], values[5])
                result.append(.curve(x1: values[0], y1: values[1], x2: values[2], y2: values[3], x: x, y: y))
            case "Q":
                (x, y) = (values[2], values[3])
                result.append(.quad(x1: values[0], y1: values[1], x: x, y: y))
            default:
                result.append(.close)
                command = ""
            }
        }
        return result
    }

    public static let silhouette = """
        M100 12C89 12 83 20 83 31C83 40 86 46 91 50L92 54C88 58 84 62 76 64C64 66 56 70 53 80\
        C50 90 49 100 48 112C46 126 44 138 42 150C39 166 36 180 34 196C33 204 32 210 31 216\
        C28 224 27 232 30 238C34 240 37 236 38 228C39 222 40 216 42 210C46 196 50 180 54 164\
        C56 154 58 146 60 138C61 128 62 118 64 110L66 104C67 120 68 136 70 150C70 160 68 170 68 180\
        C67 196 66 212 66 228C66 248 68 266 70 282C70 296 68 312 70 330C72 348 74 362 76 372\
        C76 380 73 386 78 390L94 390C96 384 94 376 92 370C90 352 92 334 92 318C92 304 90 294 92 284\
        C94 266 96 248 98 232C99 222 100 214 100 206Z
        """

    public static let front: [Region] = [
        Region(.neck, "M92 50C92 54 91 57 88 60C92 62 96 64 99 66V52C96 52 94 51 92 50Z"),
        Region(.traps, "M87 61C84 63 80 64 77 65C84 66 91 67 97 67C94 65 90 63 87 61Z"),
        Region(.shoulders, "M75 67C64 67 57 73 55 84C54 92 55 98 57 102C61 95 65 89 69 85C73 80 76 74 78 69Z"),
        Region(.chest, "M99 70H81C74 77 70 86 70 96C74 104 83 108 92 106C95 105.5 97 104.5 99 103.5Z"),
        Region(.biceps, "M58 105C56 113 55 122 56 131C57 139 59 143 61 141C63 133 64 123 65 114C64 108 61 105 58 105Z"),
        Region(.forearms, "M45 152C41 166 38 181 36 196C38 200 41 200 43 198C47 185 51 172 55 160C57 154 56 150 53 148C50 148 47 149 45 152Z"),
        Region(.abdominals, "M89 111H98.5V125H88.5Q88 117 89 111Z"),
        Region(.abdominals, "M88.5 128H98.5V143H88Z"),
        Region(.abdominals, "M88 146H98.5V161H88.5Z"),
        Region(.abdominals, "M88.5 164H98.5V190C94 186 91 180 89.5 172Z"),
        Region(.abdominals, "M71 110C72.5 128 74.5 146 77 160C80 168 84 170 86 166C84.5 150 84 132 85 114C80 110 75 108 71 110Z"),
        Region(.abductors, "M69.5 178C68 186 67.5 194 68 202C70.5 197 74 190 78 185C76 180 73 177 69.5 178Z"),
        Region(.quadriceps, "M71 188C67 207 67 227 69 246C71 262 75 274 81 278C87 276 90.5 268 92 256C93.5 236 93.5 214 91.5 197C87 189 80 185 71 188Z"),
        Region(.adductors, "M93.5 201C97 207 98.5 215 98.5 226C97 236 95.5 244 93.5 250C94 233 94.5 216 93.5 201Z"),
        Region(.calves, "M72.5 296C70.5 312 70.5 328 72.5 344C74.5 350 77.5 350 78.5 344C79.5 328 79.5 312 78.5 300C76.5 294 74.5 294 72.5 296Z"),
        Region(.calves, "M89.5 298C91.5 312 91.5 326 89.5 340C87.5 344 85.5 342 85.5 336C84.5 322 85.5 308 87.5 298C88 296 89 296 89.5 298Z"),
    ]

    public static let back: [Region] = [
        Region(.neck, "M92 50L99 52V58C96 58 93.5 58.5 91 60C91.5 57 92 54 92 50Z"),
        Region(.traps, "M99 54C95 58 89 62 78 66C85 71 91 80 95 92C97 99 98 106 99 112Z"),
        Region(.shoulders, "M76 67C64 67 57 73 55 84C55 92 56 98 58 100C62 92 68 85 74 79C76 75 77.5 71 78 68Z"),
        Region(.middleBack, "M79 71C77 79 77 87 80 95C84 103 89 109 95 112C93.5 100 90 86 83 74C81.5 72 80 71 79 71Z"),
        Region(.lats, "M67 99C68 117 72 134 78 148C83 156 88 160 92 161C93 147 92.5 133 90 121C87 111 83 104 79 99C75 97 71 97 67 99Z"),
        Region(.lowerBack, "M93 146C91 158 91 170 93 180C95 184 97.5 186 99 186V138C96.5 140 94.5 142 93 146Z"),
        Region(.triceps, "M57 103C55 113 54 124 55 134C57 142 60 146 62 142C64 132 64.5 121 64.5 111C63 105 60 102.5 57 103Z"),
        Region(.forearms, "M45 152C41 166 38 181 36 196C38 200 41 200 43 198C47 185 51 172 55 160C57 154 56 150 53 148C50 148 47 149 45 152Z"),
        Region(.abductors, "M68.5 172C67 177 67 183 68.5 188C72 184 78 180.5 84 178.5C80 174 74 171.5 68.5 172Z"),
        Region(.glutes, "M70 183C66.5 195 66.5 208 72 218C80 226 91 226 99 220V188C92 183 80 179.5 70 183Z"),
        Region(.hamstrings, "M70.5 225C68.5 241 68.5 257 72.5 270C76 280 80 284 84 282C88 276 91.5 262 93.5 248C94.5 238 94.5 230 93.5 225C86 228.5 78 228.5 70.5 225Z"),
        Region(.adductors, "M95 227C97.5 233 98.5 241 98.5 249C96.5 257 95.5 262 94.5 266C94.5 252 95.5 239 95 227Z"),
        Region(.calves, "M72.5 292C68.5 304 68.5 318 72.5 330C76 338 81 338 84 332C86 338 90 338 91.5 328C93.5 314 92 301 88 292C83.5 288 76.5 288 72.5 292Z"),
    ]
}
