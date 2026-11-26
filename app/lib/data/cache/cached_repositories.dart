import '../../core/network/api_exception.dart';
import '../../shared/models/booking.dart';
import '../../shared/models/route.dart' as model;
import '../repositories/booking_repository.dart';
import '../repositories/route_repository.dart';
import '../rest/json.dart';
import 'local_store.dart';

/// Reports whether a load came from the network or from the saved copy.
abstract interface class ConnectionListener {
  void online();

  void showingCopyFrom(DateTime savedAt);
}

/// Routes, remembered on the device.
///
/// Every successful load is saved. When the network is gone the last saved
/// copy is returned instead and the listener is told how old it is, so the
/// board still opens on a bus without coverage. Writing (publishing) needs
/// the server: there is no queue of offline changes — a booking made offline
/// could not be checked against the free seats anyway.
class CachedRouteRepository implements RouteRepository {
  const CachedRouteRepository(this._inner, this._store, this._listener);

  final RouteRepository _inner;
  final LocalStore _store;
  final ConnectionListener _listener;

  @override
  Future<List<model.Route>> fetchRoutes() async {
    try {
      final List<model.Route> routes = await _inner.fetchRoutes();
      _listener.online();
      await _store.write(
        LocalStore.routesKey,
        routes.map(Json.routeToJson).toList(),
      );
      return routes;
    } on ApiException catch (error) {
      final List<model.Route>? copy = _copy(error);
      if (copy == null) rethrow;
      return copy;
    }
  }

  @override
  Future<model.Route?> findRoute(String id) async {
    try {
      return await _inner.findRoute(id);
    } on ApiException catch (error) {
      final List<model.Route>? copy = _copy(error);
      if (copy == null) rethrow;
      for (final model.Route route in copy) {
        if (route.id == id) return route;
      }
      return null;
    }
  }

  @override
  Future<model.Route> publish(RouteDraft draft) => _inner.publish(draft);

  /// The saved routes when [error] is a lost connection and there is a copy.
  List<model.Route>? _copy(ApiException error) {
    if (!error.isNetwork) return null;
    final CachedJson? cached = _store.read(LocalStore.routesKey);
    if (cached == null || cached.data is! List) return null;
    _listener.showingCopyFrom(cached.savedAt);
    return (cached.data! as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(Json.route)
        .toList();
  }
}

/// The passenger's bookings, remembered on the device per account.
class CachedBookingRepository implements BookingRepository {
  const CachedBookingRepository(this._inner, this._store, this._listener);

  final BookingRepository _inner;
  final LocalStore _store;
  final ConnectionListener _listener;

  @override
  Future<List<Booking>> fetchBookings({required String passengerId}) async {
    final String key = LocalStore.bookingsKey(passengerId);
    try {
      final List<Booking> bookings = await _inner.fetchBookings(
        passengerId: passengerId,
      );
      _listener.online();
      await _store.write(key, bookings.map(Json.bookingToJson).toList());
      return bookings;
    } on ApiException catch (error) {
      final CachedJson? cached = error.isNetwork ? _store.read(key) : null;
      if (cached == null || cached.data is! List) rethrow;
      _listener.showingCopyFrom(cached.savedAt);
      return (cached.data! as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(Json.booking)
          .toList();
    }
  }

  @override
  Future<Booking> book({
    required String routeId,
    required String passengerId,
    required int seats,
  }) {
    return _inner.book(
      routeId: routeId,
      passengerId: passengerId,
      seats: seats,
    );
  }

  @override
  Future<Booking> cancel(String bookingId) => _inner.cancel(bookingId);
}
