#if DEBUG
import Foundation
import CoreGraphics

/// Debug only: three MBA course decks with a realistic study history, for testing
/// and for the class demo. The history is produced by the real Scheduler, run
/// over past dates, so every ease, interval and due date is one the app could
/// really have produced.
enum DemoData {

    /// How well the simulated student knows a card. Decides the ratings they give.
    enum Skill: Character {
        case strong = "S"
        case medium = "M"
        case weak = "W"
        case new = "N"      // never studied
    }

    struct DeckPlan {
        let title: String
        let cards: [(front: String, back: String, skill: Skill)]
    }

    /// A deck ready to save: cards with their final schedule and every past review.
    struct SimulatedDeck {
        let title: String
        let createdAt: Date
        let cards: [(card: Card, reviews: [(date: Date, rating: Rating)])]
    }

    static var deckTitles: Set<String> { Set(plans.map(\.title)) }

    // MARK: - Simulation

    /// Builds every demo deck. The same `now` always gives the same result.
    static func simulate(now: Date = .now, calendar: Calendar = .current) -> [SimulatedDeck] {
        plans.map { plan in
            let cards = plan.cards.map { item in
                simulateCard(front: item.front, back: item.back, skill: item.skill,
                             seed: plan.title + "|" + item.front, now: now, calendar: calendar)
            }
            let createdAt = calendar.date(byAdding: .day, value: -28, to: calendar.startOfDay(for: now)) ?? now
            return SimulatedDeck(title: plan.title, createdAt: createdAt, cards: cards)
        }
    }

    /// Studies one card over the past few weeks, the way a student would: on the
    /// day it comes due, at some hour of the day, sometimes a day late.
    static func simulateCard(front: String, back: String, skill: Skill, seed: String,
                             now: Date, calendar: Calendar) -> (card: Card, reviews: [(date: Date, rating: Rating)]) {
        var card = Card(id: nil, deckId: "", front: front, back: back)
        card.dueDate = now
        guard skill != .new else { return (card, []) }

        var random = SplitMix64(seed: ForceLayout.fnv1a64(seed))
        let today = calendar.startOfDay(for: now)
        // First study session 15 to 24 days ago, between 9:00 and 21:00.
        let startDay = calendar.date(byAdding: .day, value: -(15 + Int(random.nextUnit() * 10)), to: today) ?? today
        var studyTime = startDay.addingTimeInterval(TimeInterval(9 * 3600 + Int(random.nextUnit() * 12 * 3600)))

        var reviews: [(date: Date, rating: Rating)] = []
        while studyTime < now {
            let rating = pickRating(for: skill, roll: random.nextUnit())
            card = Scheduler.review(card, rating: rating, now: studyTime, calendar: calendar)
            reviews.append((studyTime, rating))

            // Next session: on the due day (sometimes a day late), at a random hour.
            // A card rated Again comes back 10 minutes later, the same as in the app.
            if rating == .again {
                studyTime = card.dueDate
            } else {
                let lateDays = random.nextUnit() < 0.2 ? 1 : 0
                let day = calendar.date(byAdding: .day, value: lateDays, to: card.dueDate) ?? card.dueDate
                studyTime = day.addingTimeInterval(TimeInterval(9 * 3600 + Int(random.nextUnit() * 12 * 3600)))
            }
        }
        return (card, reviews)
    }

    /// Chance of each rating by skill: (again, hard, good), with easy taking the rest.
    static func pickRating(for skill: Skill, roll: CGFloat) -> Rating {
        let (again, hard, good): (CGFloat, CGFloat, CGFloat) = switch skill {
        case .strong: (0.03, 0.10, 0.60)
        case .medium: (0.15, 0.35, 0.45)
        case .weak, .new: (0.40, 0.35, 0.25)
        }
        if roll < again { return .again }
        if roll < again + hard { return .hard }
        if roll < again + hard + good { return .good }
        return .easy
    }

    // MARK: - Content

    /// Finance mostly strong, Marketing in the middle, Operations weak, with a few
    /// links between courses built in (CLV and NPV, inventory and working capital,
    /// capacity and break-even, elasticity and revenue).
    static let plans: [DeckPlan] = [
        DeckPlan(title: "Corporate Finance", cards: [
            ("What does Net Present Value (NPV) measure?", "The value today of a project's future cash flows, discounted at the cost of capital, minus the initial investment.", .strong),
            ("What is the NPV decision rule?", "Accept projects with a positive NPV, because they add value for shareholders.", .strong),
            ("Why is a dollar today worth more than a dollar next year?", "The time value of money: today's dollar can be invested to earn a return, and future cash is less certain.", .strong),
            ("What is the discount rate in an NPV analysis?", "The required return that reflects the project's risk, often the firm's cost of capital.", .strong),
            ("What does WACC stand for and represent?", "Weighted Average Cost of Capital: the blended after-tax cost of a firm's debt and equity.", .strong),
            ("Why is the cost of debt adjusted for taxes in WACC?", "Interest is tax deductible, so the after-tax cost of debt is the rate times (1 minus the tax rate).", .medium),
            ("What does CAPM estimate?", "The cost of equity: the risk-free rate plus beta times the market risk premium.", .strong),
            ("What does beta measure?", "How much a stock's returns move with the overall market, which is its systematic risk.", .strong),
            ("What is free cash flow?", "Operating cash flow minus capital expenditures and increases in working capital: cash available to investors.", .strong),
            ("What is net working capital?", "Current assets minus current liabilities: the money tied up in running daily operations.", .medium),
            ("What is the cash conversion cycle?", "Days of inventory plus days of receivables minus days of payables: how long cash is tied up in operations.", .medium),
            ("How does holding more inventory affect free cash flow?", "It increases working capital, which reduces free cash flow.", .medium),
            ("What is the payback period?", "The time it takes for a project's cash inflows to recover the initial investment.", .strong),
            ("What is the main weakness of the payback period?", "It ignores the time value of money and any cash flows after the payback date.", .strong),
            ("What does the break-even point tell you?", "The sales volume at which total revenue equals total costs, so profit is zero.", .strong),
            ("How do you calculate break-even units?", "Fixed costs divided by the contribution margin per unit (price minus variable cost).", .strong),
            ("What is the Internal Rate of Return (IRR)?", "The discount rate that makes a project's NPV equal zero.", .medium),
            ("What is terminal value in a DCF model?", "The value of all cash flows beyond the forecast period, often from a growing perpetuity formula.", .medium),
        ]),
        DeckPlan(title: "Marketing Strategy", cards: [
            ("What does STP stand for in marketing?", "Segmentation, Targeting and Positioning: the core sequence of marketing strategy.", .medium),
            ("What is market segmentation?", "Dividing a market into groups of customers with similar needs or behaviors.", .medium),
            ("What is targeting?", "Choosing which segments to serve, based on their attractiveness and the firm's strengths.", .medium),
            ("What is positioning?", "The distinct place a brand aims to hold in target customers' minds relative to competitors.", .strong),
            ("What is a value proposition?", "The specific benefits a product promises its target customers, and why they should choose it.", .medium),
            ("What are the 4 Ps of the marketing mix?", "Product, Price, Place and Promotion.", .strong),
            ("What does price elasticity of demand measure?", "The percentage change in quantity demanded for a one percent change in price.", .weak),
            ("If demand is elastic, what happens to revenue when price rises?", "Revenue falls, because quantity drops by a larger percentage than the price rises.", .weak),
            ("What is contribution margin in pricing?", "Price minus variable cost per unit: what each sale contributes to fixed costs and profit.", .medium),
            ("What is Customer Lifetime Value (CLV)?", "The present value of the profits a customer will generate over the whole relationship.", .strong),
            ("Why does CLV use a discount rate?", "Future profits are worth less today, so they are discounted like any other cash flow.", .medium),
            ("How does churn affect CLV?", "Higher churn shortens the expected customer lifetime, which lowers CLV.", .medium),
            ("What is Customer Acquisition Cost (CAC)?", "Total sales and marketing spend divided by the number of new customers won.", .medium),
            ("What is a healthy ratio of CLV to CAC?", "CLV should be about three times CAC or more.", .weak),
            ("What is the CAC payback period?", "The months of gross profit from a customer needed to recover the cost of acquiring them.", .medium),
            ("What is brand equity?", "The extra value a brand name adds, such as customers' willingness to pay a price premium.", .strong),
            ("What is penetration pricing?", "Setting a low initial price to win market share quickly.", .medium),
            ("What is price skimming?", "Starting with a high price for early adopters, then lowering it over time.", .medium),
        ]),
        DeckPlan(title: "Operations Management", cards: [
            ("What does Little's Law state?", "Average inventory equals throughput times flow time (I = R x T).", .weak),
            ("What is throughput?", "The rate at which a process produces finished units, such as units per hour.", .weak),
            ("What is flow time?", "The total time a unit spends in the process from start to finish.", .weak),
            ("What is a bottleneck?", "The process step with the lowest capacity, which limits the output of the whole system.", .weak),
            ("How should you increase a process's capacity?", "Add capacity at the bottleneck. Improving other steps does not raise output.", .medium),
            ("What is capacity utilization?", "Actual output divided by the maximum possible output.", .weak),
            ("Why do waiting times explode near 100% utilization?", "With variability, queues grow sharply as utilization approaches full capacity.", .weak),
            ("What does EOQ stand for, and what does it balance?", "Economic Order Quantity: it balances ordering costs against inventory holding costs.", .medium),
            ("What is the EOQ formula?", "The square root of (2 x annual demand x cost per order, divided by the holding cost per unit per year).", .new),
            ("What is safety stock?", "Extra inventory held to protect against variability in demand or lead time.", .weak),
            ("What is lead time?", "The time between placing an order and receiving it.", .medium),
            ("What is the reorder point?", "Demand during the lead time plus safety stock. When inventory falls to it, place an order.", .weak),
            ("What are inventory turns?", "Cost of goods sold divided by average inventory: how often inventory is sold and replaced.", .weak),
            ("How do inventory turns relate to days of inventory?", "Days of inventory equals 365 divided by inventory turns.", .new),
            ("What is Six Sigma?", "A quality method that reduces process variation to about 3.4 defects per million opportunities.", .weak),
            ("What does Lean manufacturing aim to eliminate?", "Waste: any activity that uses resources without adding value for the customer.", .new),
            ("Why do high fixed capacity costs matter?", "They raise the break-even volume, so utilization drives profitability.", .medium),
            ("What is the bullwhip effect?", "Small swings in customer demand grow into larger swings in orders further up the supply chain.", .weak),
        ]),
    ]
}
#endif
