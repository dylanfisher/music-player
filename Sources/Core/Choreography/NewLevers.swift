/// The levers that landed at 0 and wait on the owner's try, raised together to their tops
/// over the values as they are, so one action shows them all. The tuning panel's Actions
/// offer it; Reset All Values puts them back at 0. Populations is left out while it is on
/// hold. A lever leaves this list when its default moves off 0 or it is dropped.
package enum NewLevers {
    package static let title = "Raise the New Levers"

    static let levers: [Tune] = [
        .flashTravel, .boundOutline, .swimmersJoin, .formVariety, .flockOrder, .densityDrag,
        .pulseAnswer, .acidRise, .swellAnswer, .spaceAnswer, .crashAnswer, .momentAnswer,
        .rhythmAnswer, .turnAnswer, .tomClapAnswer, .arcAnswer, .entranceAnswer,
    ]

    /// `current` with every new lever at 1, the top of each one's range.
    package static func values(over current: TuningValues) -> TuningValues {
        var values = current
        for lever in levers {
            switch TuningValues.value("1", of: lever) {
            case .success(let value): values[lever] = value
            case .failure(let problem): preconditionFailure("\(title): \(problem)")
            }
        }
        return values
    }
}
