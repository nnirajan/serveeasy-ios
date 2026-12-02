/// All route paths in one place. Paths double as deep-link paths:
/// `serveeasy://bookings/42` arrives at go_router as `/bookings/42`.
abstract final class Routes {
  static const splash = '/splash';
  static const login = '/login';

  /// Nested under login, so it's pushed ON TOP of login: back button and
  /// iOS swipe-back return to login instead of replacing it.
  static const register = '/login/register';

  // Tabs (StatefulShellRoute branches).
  static const services = '/services';
  static const nearby = '/nearby';
  static const bookings = '/bookings';
  static const profile = '/profile';

  // Children. Relative segments are used in the route table; these helpers
  // build full locations for `context.go(...)`.
  static String serviceDetail(String id) => '$services/$id';
  static String createBooking(String serviceId) => '$services/$serviceId/book';
  static String bookingDetail(String id) => '$bookings/$id';

  /// My bookings on a given tab: `upcoming`, `completed` or `cancelled`.
  /// (A String, not the bookings enum: core never imports features.)
  static String bookingsTab(String tab) => '$bookings?tab=$tab';
}
