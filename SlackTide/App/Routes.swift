import SwiftUI

enum Route: Hashable {
    case spot(UUID)
    case window(UUID, Date)
    case trip(UUID)
    case recap(UUID)
    case weather(UUID)
    case catchDetail(UUID)
    case allCatches
    case history
    case map
    case regulations
    case companions
    case settings
    case account
    case gearCategory(GearCategory)
    case kit(UUID)
    case spotStats(UUID)
}

/// One place that knows what every pushed screen is, so no tab invents its own.
struct AppRoutes: ViewModifier {
    func body(content: Content) -> some View {
        content.navigationDestination(for: Route.self) { route in
            switch route {
            case .spot(let id):
                SpotDetailView(spotID: id)
            case .window(let id, let day):
                BiteWindowView(spotID: id, day: day)
            case .trip(let id):
                TripDetailView(tripID: id)
            case .recap(let id):
                TripRecapView(tripID: id)
            case .weather(let id):
                WeatherWaterView(spotID: id)
            case .catchDetail(let id):
                CatchDetailView(catchID: id)
            case .allCatches:
                CatchLogView()
            case .history:
                HistoryView()
            case .map:
                SpotMapView()
            case .regulations:
                RegulationsView()
            case .companions:
                CompanionsView()
            case .settings:
                SettingsView()
            case .account:
                AccountView()
            case .gearCategory(let category):
                GearCategoryView(category: category)
            case .kit(let id):
                KitDetailView(kitID: id)
            case .spotStats(let id):
                SpotStatsView(spotID: id)
            }
        }
    }
}

extension View {
    func appRoutes() -> some View {
        modifier(AppRoutes())
    }
}

/// A row that opens something. Used everywhere a card is a link.
struct RouteCard<Content: View>: View {
    let route: Route
    var accent: Color? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        NavigationLink(value: route) {
            WaveCard(accent: accent) { content() }
        }
        .buttonStyle(PressableCardStyle())
    }
}
