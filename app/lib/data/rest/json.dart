import '../../shared/models/booking.dart';
import '../../shared/models/route.dart' as model;
import '../../shared/models/user.dart';

/// Reading the backend's JSON into the application's models.
///
/// The server numbers its records; the application has used string ids since
/// the mock data (`r1`, `b3`), so numbers become their decimal text here and
/// nowhere else. Times travel as UTC ISO-8601 and are shown in local time.
abstract final class Json {
  static String id(Object? value) => '$value';

  static User user(Map<String, dynamic> json) {
    return User(
      id: id(json['id']),
      name: json['name'] as String,
      // GET /users/{id} leaves the mail out on purpose.
      email: json['email'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String?,
    );
  }

  static model.Route route(Map<String, dynamic> json) {
    return model.Route(
      id: id(json['id']),
      driverId: id(json['driverId']),
      fromCity: json['fromCity'] as String,
      toCity: json['toCity'] as String,
      departureAt: DateTime.parse(json['departureAt'] as String).toLocal(),
      seatsTotal: json['seatsTotal'] as int,
      seatsTaken: json['seatsTaken'] as int,
      price: (json['price'] as num).toDouble(),
    );
  }

  static Booking booking(Map<String, dynamic> json) {
    return Booking(
      id: id(json['id']),
      routeId: id(json['routeId']),
      passengerId: id(json['passengerId']),
      seats: json['seats'] as int,
      status: json['status'] == 'cancelled'
          ? BookingStatus.cancelled
          : BookingStatus.active,
      createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
    );
  }

  /// The `items` of a page in the template's pagination format.
  static List<Map<String, dynamic>> items(Map<String, dynamic> page) {
    return (page['items'] as List<dynamic>).cast<Map<String, dynamic>>();
  }
}
