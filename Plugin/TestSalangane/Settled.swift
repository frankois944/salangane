import Foundation

/// What one photo of a screen gives.
enum Look<Picture: Equatable> {
    /// The app has not said where its views are: it is not drawn yet.
    case noPlaces
    /// A single color, as while an app opens.
    case blank
    case picture(Picture)
}

/// Looks until two pictures in a row are the same.
///
/// It gives up after a time, not after a number of looks: a simulator can take minutes to open an app, on a busy Mac.
/// Three looks at least, even when they take all that time.
func settled<Picture: Equatable>(within seconds: TimeInterval, pause: () -> Void, now: () -> Date = Date.init, look: () throws -> Look<Picture>) throws -> Picture {
    let end = now() + seconds
    var last: Picture?, wasBlank = false, looks = 0
    repeat {
        pause()
        looks += 1
        switch try look() {
        case .noPlaces: break
        case .blank: wasBlank = true
        case .picture(let picture):
            if picture == last { return picture }
            last = picture
        }
    } while looks < 3 || now() < end
    let reason = last != nil ? "it never stopped moving" : wasBlank ? "it stayed blank" : "the app never wrote its places"
    throw Failure("\(reason), for \(Int(seconds)) seconds")
}
