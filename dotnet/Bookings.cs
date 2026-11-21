// Bookings: seat reservations made by passengers.
//
// A booking is checked against the free seats at the moment it is written,
// inside one IMMEDIATE transaction: SQLite takes the write lock before the
// seats are counted, so two passengers cannot both take the last seat.
// Cancelling switches the status; the row is never deleted.

using System.Globalization;
using Microsoft.Data.Sqlite;

namespace PamBackend;

public record BookingDto(
    long Id, long RouteId, long PassengerId, int Seats, string Status, string CreatedAt,
    RouteDto Route);

public record BookingInput(long? RouteId, int? Seats);

public static class Bookings
{
    private const string Columns =
        "id, route_id, passenger_id, seats, status, created_at";

    private static BookingDto? Find(SqliteConnection conn, long passengerId, long id,
        SqliteTransaction? tx = null)
    {
        using var cmd = conn.Cmd(
            $"SELECT {Columns} FROM bookings WHERE id = $id AND passenger_id = $userId",
            ("$id", id), ("$userId", passengerId));
        cmd.Transaction = tx;
        using var reader = cmd.ExecuteReader();
        if (!reader.Read()) return null;
        var routeId = reader.GetInt64(1);
        // The route comes along, with its free seats after this booking.
        return new BookingDto(reader.GetInt64(0), routeId, reader.GetInt64(2),
            reader.GetInt32(3), reader.GetString(4), reader.GetString(5),
            Routes.Find(conn, routeId, tx)!);
    }

    /// <summary>
    /// GET /bookings?page=1&amp;limit=20&amp;status=  -> {items, page, limit, total}
    /// The current user's bookings as a passenger, newest first.
    /// </summary>
    public static IResult List(HttpContext context, int page = 1, int limit = 20, string status = "")
    {
        page = Math.Max(page, 1);
        limit = Math.Clamp(limit, 1, 100);
        var userId = Auth.CurrentUserId(context);
        var filter = Errors.Trimmed(status);
        if (filter is not (null or "active" or "cancelled"))
            return Errors.Validation("status must be active or cancelled");

        const string where = "passenger_id = $userId AND ($status IS NULL OR status = $status)";
        using var conn = Db.Open();
        long total;
        using (var count = conn.Cmd($"SELECT COUNT(*) FROM bookings WHERE {where}",
                   ("$userId", userId), ("$status", filter)))
        {
            total = (long)count.ExecuteScalar()!;
        }

        var ids = new List<long>();
        using (var cmd = conn.Cmd(
                   $"SELECT id FROM bookings WHERE {where} " +
                   "ORDER BY created_at DESC, id DESC LIMIT $limit OFFSET $offset",
                   ("$userId", userId), ("$status", filter),
                   ("$limit", limit), ("$offset", (page - 1) * limit)))
        using (var reader = cmd.ExecuteReader())
        {
            while (reader.Read()) ids.Add(reader.GetInt64(0));
        }
        var items = ids.Select(id => Find(conn, userId, id)!).ToList();
        return Results.Json(new { items, page, limit, total });
    }

    /// <summary>GET /bookings/{id} -> 200 booking | 404 (someone else's looks missing)</summary>
    public static IResult GetOne(HttpContext context, long id)
    {
        using var conn = Db.Open();
        var booking = Find(conn, Auth.CurrentUserId(context), id);
        return booking is null ? Errors.NotFound("Booking not found") : Results.Json(booking);
    }

    /// <summary>
    /// POST /bookings  {routeId, seats} -> 201 booking
    /// | 400 seats outside 1..12 | 404 no such route
    /// | 409 OWN_ROUTE | 409 ROUTE_DEPARTED | 409 NOT_ENOUGH_SEATS {details: {seatsLeft}}
    /// </summary>
    public static IResult Create(HttpContext context, BookingInput input)
    {
        if (input.RouteId is not { } routeId) return Errors.Validation("routeId is required");
        if (input.Seats is not { } seats || seats < Routes.SeatsMin || seats > Routes.SeatsMax)
        {
            return Errors.Validation(
                $"seats must be from {Routes.SeatsMin} to {Routes.SeatsMax}");
        }
        var userId = Auth.CurrentUserId(context);

        using var conn = Db.Open();
        // BEGIN IMMEDIATE (the Microsoft.Data.Sqlite default): the write lock
        // is held from the seat count to the insert.
        using var tx = conn.BeginTransaction();

        var route = Routes.Find(conn, routeId, tx);
        if (route is null) return Errors.NotFound("Route not found");
        if (route.DriverId == userId)
            return Errors.Conflict("OWN_ROUTE", "A driver cannot book their own route");
        if (DateTimeOffset.Parse(route.DepartureAt, CultureInfo.InvariantCulture) <= DateTimeOffset.UtcNow)
            return Errors.Conflict("ROUTE_DEPARTED", "The route has already left");
        if (seats > route.FreeSeats)
        {
            return Errors.Conflict("NOT_ENOUGH_SEATS",
                $"Only {route.FreeSeats} seat(s) left on this route",
                new { seatsLeft = route.FreeSeats });
        }

        using (var insert = conn.Cmd(
                   "INSERT INTO bookings (route_id, passenger_id, seats, status, created_at) " +
                   "VALUES ($routeId, $userId, $seats, 'active', $createdAt)",
                   ("$routeId", routeId), ("$userId", userId), ("$seats", seats),
                   ("$createdAt", Db.NowIso())))
        {
            insert.Transaction = tx;
            insert.ExecuteNonQuery();
        }
        long newId;
        using (var last = conn.Cmd("SELECT last_insert_rowid()"))
        {
            // Inside a transaction every command has to carry it.
            last.Transaction = tx;
            newId = (long)last.ExecuteScalar()!;
        }
        var booking = Find(conn, userId, newId, tx)!;
        tx.Commit();
        return Results.Created($"/bookings/{booking.Id}", booking);
    }

    /// <summary>
    /// POST /bookings/{id}/cancel -> 200 booking (status "cancelled") | 404.
    /// Idempotent: cancelling a cancelled booking changes nothing.
    /// </summary>
    public static IResult Cancel(HttpContext context, long id)
    {
        var userId = Auth.CurrentUserId(context);
        using var conn = Db.Open();
        if (Find(conn, userId, id) is null) return Errors.NotFound("Booking not found");

        using (var update = conn.Cmd(
                   "UPDATE bookings SET status = 'cancelled' WHERE id = $id", ("$id", id)))
        {
            update.ExecuteNonQuery();
        }
        return Results.Json(Find(conn, userId, id)!);
    }
}
