import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../shared/models/booking.dart';
import '../repositories/booking_repository.dart';
import 'json.dart';

/// Bookings through `/bookings`. The server answers a refused booking with a
/// 409 and a code; here it becomes the same [BookingRefused] the mock throws,
/// so the booking screen does not know which one it talks to.
class RestBookingRepository implements BookingRepository {
  const RestBookingRepository(this._api);

  final ApiClient _api;

  static const int _pageSize = 100;

  /// The server knows the passenger from the token; [passengerId] only keeps
  /// the interface the mock shares.
  @override
  Future<List<Booking>> fetchBookings({required String passengerId}) async {
    final List<Booking> bookings = <Booking>[];
    for (int page = 1; ; page++) {
      final Map<String, dynamic> body = await _api.get(
        '/bookings',
        query: <String, Object>{'page': page, 'limit': _pageSize},
      );
      bookings.addAll(Json.items(body).map(Json.booking));
      if (bookings.length >= (body['total'] as int) ||
          Json.items(body).isEmpty) {
        return bookings;
      }
    }
  }

  @override
  Future<Booking> book({
    required String routeId,
    required String passengerId,
    required int seats,
  }) async {
    final int? id = int.tryParse(routeId);
    if (id == null) throw const BookingRefused(BookingRefusal.routeNotFound);
    try {
      return Json.booking(
        await _api.post('/bookings', <String, Object>{
          'routeId': id,
          'seats': seats,
        }),
      );
    } on ApiException catch (error) {
      throw _refusal(error) ?? error;
    }
  }

  @override
  Future<Booking> cancel(String bookingId) async {
    return Json.booking(await _api.post('/bookings/$bookingId/cancel'));
  }

  static BookingRefused? _refusal(ApiException error) {
    switch (error.code) {
      case 'NOT_ENOUGH_SEATS':
        final Object? left = error.details['seatsLeft'];
        return BookingRefused(
          BookingRefusal.notEnoughSeats,
          seatsLeft: left is int ? left : 0,
        );
      case 'OWN_ROUTE':
        return const BookingRefused(BookingRefusal.ownRoute);
      case 'ROUTE_DEPARTED':
        return const BookingRefused(BookingRefusal.departed);
      case 'NOT_FOUND':
        return const BookingRefused(BookingRefusal.routeNotFound);
      case 'VALIDATION_ERROR':
        return const BookingRefused(BookingRefusal.invalidSeats);
    }
    return null;
  }
}
