/// A trip published by a driver.
///
/// Free seats are not stored anywhere: whoever loads the route counts the
/// seats held by its active bookings into [seatsTaken] — the backend in its
/// SQL query, the mock repository from its in-memory bookings. A passenger
/// only ever sees their own bookings, so the count cannot be made here.
class Route {
  const Route({
    required this.id,
    required this.driverId,
    required this.fromCity,
    required this.toCity,
    required this.departureAt,
    required this.seatsTotal,
    required this.price,
    this.seatsTaken = 0,
  });

  final String id;
  final String driverId;
  final String fromCity;
  final String toCity;
  final DateTime departureAt;
  final int seatsTotal;
  final double price;

  /// Seats held by the active bookings of this route when it was loaded.
  /// Cancelled bookings hold none.
  final int seatsTaken;

  int get freeSeats {
    final int free = seatsTotal - seatsTaken;
    return free < 0 ? 0 : free;
  }

  /// The same route with a fresh count of taken seats.
  Route withSeatsTaken(int taken) {
    return Route(
      id: id,
      driverId: driverId,
      fromCity: fromCity,
      toCity: toCity,
      departureAt: departureAt,
      seatsTotal: seatsTotal,
      price: price,
      seatsTaken: taken,
    );
  }
}
