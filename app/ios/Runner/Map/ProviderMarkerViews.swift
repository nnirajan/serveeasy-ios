import MapKit
import UIKit

// MARK: - Brand colour
extension UIColor {
	/// The app's primary colour, light and dark variants (#006A6A / #80D5D4,
	/// the same values Flutter's theme generates). Reuses the launch-screen
	/// colour asset so there is one source for it on the native side.
	static let brandPrimary = UIColor(named: "LaunchBackground") ?? .systemTeal
}

// MARK: - ProviderMarkerView
/// A provider pin: brand-coloured balloon with a category icon.
///
/// Clustering (built into MapKit since iOS 11, no library): pins with the
/// same `clusteringIdentifier` that would overlap are merged into one
/// `MKClusterAnnotation`, drawn by `ProviderClusterView` with a count.
final class ProviderMarkerView: MKMarkerAnnotationView {
	static let clusteringID = "provider"

	// MARK: - Initialization
	/// `clusteringIdentifier` MUST be set here, not in `prepareForDisplay`:
	/// MapKit decides what to cluster before that runs. Set too late,
	/// overlapping pins aren't clustered, they're HIDDEN by collision.
	override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
		super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
		clusteringIdentifier = Self.clusteringID
	}

	@available(*, unavailable)
	required init?(coder: NSCoder) {
		fatalError("init(coder:) is not used")
	}

	// MARK: - MKAnnotationView
	/// Called by MapKit right before the view appears, also after reuse:
	/// configure everything that depends on `annotation` here.
	override func prepareForDisplay() {
		super.prepareForDisplay()
		// Below clusters, so a cluster always wins a collision.
		displayPriority = .defaultHigh
		markerTintColor = .brandPrimary
		canShowCallout = true
		// Provider name under the pin when there's room.
		titleVisibility = .adaptive
		let category = (annotation as? ProviderAnnotation)?.category
		glyphImage = UIImage(systemName: Self.symbolName(for: category))
	}

	/// Server category → SF Symbol. Unknown categories get a generic pin,
	/// so a new category on the server never breaks the map.
	static func symbolName(for category: String?) -> String {
		switch category?.lowercased() {
		case "cleaning": return "sparkles"
		case "plumbing": return "wrench.and.screwdriver.fill"
		case "electrical": return "bolt.fill"
		case "beauty": return "scissors"
		case "gardening": return "leaf.fill"
		case "moving", "removals": return "shippingbox.fill"
		default: return "mappin"
		}
	}
}

// MARK: - ProviderClusterView
/// Several overlapping providers as one balloon showing how many.
/// Tapping it zooms in to split it (handled in the map delegate).
final class ProviderClusterView: MKMarkerAnnotationView {
	// MARK: - Initialization
	override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
		super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
		// A round hit area matches the balloon, so clusters don't
		// collide with pins they don't visually touch.
		collisionMode = .circle
	}

	@available(*, unavailable)
	required init?(coder: NSCoder) {
		fatalError("init(coder:) is not used")
	}

	// MARK: - MKAnnotationView
	override func prepareForDisplay() {
		super.prepareForDisplay()
		// NOT `.required`: required views skip collision handling entirely,
		// so a cluster could never absorb more pins or merge with another
		// cluster (it stopped growing at 3). Same priority as pins → MapKit
		// keeps re-clustering as you zoom out, up to one balloon of all.
		displayPriority = .defaultHigh
		markerTintColor = .brandPrimary
		titleVisibility = .hidden
		subtitleVisibility = .hidden
		if let cluster = annotation as? MKClusterAnnotation {
			glyphText = String(cluster.memberAnnotations.count)
		}
	}
}
