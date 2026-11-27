import AppKit

// Usage: make_slide_pdf <output.pdf>
let out = URL(fileURLWithPath: CommandLine.arguments[1])
var box = CGRect(x: 0, y: 0, width: 792, height: 612)   // US Letter, landscape
guard let context = CGContext(out as CFURL, mediaBox: &box, nil) else { fatalError("no context") }
context.beginPDFPage(nil)
NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)

func draw(_ text: String, size: CGFloat, weight: NSFont.Weight = .regular, x: CGFloat, y: CGFloat, color: NSColor = .black) {
    (text as NSString).draw(at: CGPoint(x: x, y: y),
                            withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
}

NSColor(srgbRed: 0.31, green: 0.27, blue: 0.9, alpha: 1).setFill()
CGRect(x: 0, y: 560, width: 792, height: 52).fill()
draw("MBA Core: Managerial Economics, Week 6", size: 16, weight: .semibold, x: 40, y: 576, color: .white)
draw("Pricing and Break-even Analysis", size: 34, weight: .bold, x: 40, y: 500)

let bullets = [
    "Contribution margin = Price - Variable cost per unit",
    "Break-even units = Fixed costs / Contribution margin per unit",
    "Example: $120,000 fixed costs, $50 price, $30 variable cost = 6,000 units",
    "Margin of safety = (Actual sales - Break-even sales) / Actual sales",
    "Elastic demand: a price cut can raise revenue but lowers the margin on every unit",
    "Adding capacity raises fixed costs, which raises the break-even volume",
    "Acquisition cost is recovered from contribution margin over time",
]
var y: CGFloat = 440
for bullet in bullets {
    draw("\u{2022}  " + bullet, size: 19, x: 52, y: y)
    y -= 48
}
draw("Key idea: price, cost structure and volume decisions connect finance, marketing and operations.", size: 15, weight: .medium, x: 40, y: 60, color: .darkGray)

NSGraphicsContext.current = nil
context.endPDFPage()
context.closePDF()
