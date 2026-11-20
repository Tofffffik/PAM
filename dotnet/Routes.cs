// Routes: trips published by drivers. Built on the pattern of Notes.cs.
//
// Unlike notes, routes are visible to every signed-in user (that is the whole
// point of a ride board); only the driver may change or delete one.
// Free seats are never stored: every query counts them from the active
// bookings, so they cannot drift away from the bookings themselves.

using System.Globalization;
using System.Text.RegularExpressions;
using Microsoft.Data.Sqlite;

namespace PamBackend;

public record RouteDto(
    long Id,
    long DriverId,
    string DriverName,
    string FromCity,
    string ToCity,
    string DepartureAt,
    int SeatsTotal,
    int SeatsTaken,
    int FreeSeats,
    double Price,
    string CreatedAt);

public record RouteInput(
    string? FromCity, string? ToCity, string? DepartureAt, int? SeatsTotal, double? Price);

public static class Routes
{
    // The same limits as the Flutter form (app/lib/shared/validators.dart):
    // the client checks first, the server checks last.
    public const int SeatsMin = 1;
    public const int SeatsMax = 12;
    public const double PriceMax = 1000;
    private const int CityMax = 40;
    private static readonly TimeSpan DepartureLead = TimeSpan.FromMinutes(15);
    private static readonly TimeSpan DepartureHorizon = TimeSpan.FromDays(60);
    private static readonly Regex CityPattern = new(@"^\p{L}[\p{L} .'\-]*$");

    /// <summary>
    /// Every read goes through this query: the route, its driver's name and the
    /// seats held by active bookings. Filters are applied to its columns.
    /// </summary>
    private const string Board = """
        SELECT r.id AS id, r.driver_id AS driver_id, u.name AS driver_name,
               r.from_city AS from_city, r.to_city AS to_city,
               r.from_key AS from_key, r.to_key AS to_key,
               r.departure_at AS departure_at, r.seats_total AS seats_total,
               COALESCE((SELECT SUM(b.seats) FROM bookings b
                         WHERE b.route_id = r.id AND b.status = 'active'), 0) AS seats_taken,
               r.price AS price, r.created_at AS created_at
        FROM routes r JOIN users u ON u.id = r.driver_id
        """;

    private const string Columns =
        "id, driver_id, driver_name, from_city, to_city, departure_at, " +
        "seats_total, seats_taken, price, created_at";

    private static RouteDto ReadRoute(SqliteDataReader r)
    {
        var total = r.GetInt32(6);
        var taken = r.GetInt32(7);
        return new RouteDto(r.GetInt64(0), r.GetInt64(1), r.GetString(2), r.GetString(3),
            r.GetString(4), r.GetString(5), total, taken, Math.Max(total - taken, 0),
            r.GetDouble(8), r.GetString(9));
    }

    /// <summary>A route by id, with its free seats, or null.</summary>
    public static RouteDto? Find(SqliteConnection conn, long id, SqliteTransaction? tx = null)
    {
        using var cmd = conn.Cmd($"SELECT {Columns} FROM ({Board}) WHERE id = $id", ("$id", id));
        cmd.Transaction = tx;
        using var reader = cmd.ExecuteReader();
        return reader.Read() ? ReadRoute(reader) : null;
    }

    /// <summary>Lower-cased city for searching (see from_key in Db.cs).</summary>
    public static string CityKey(string city) => city.Trim().ToLowerInvariant();

    /// <summary>UTC ISO-8601, the storage format of departure_at.</summary>
    public static string ToStorage(DateTimeOffset value) =>
        value.UtcDateTime.ToString("o", CultureInfo.InvariantCulture);

    // -----------------------------------------------------------------------
    // Route handlers
    // -----------------------------------------------------------------------

    /// <summary>
    /// GET /routes?page=1&amp;limit=20&amp;from=&amp;to=&amp;departFrom=&amp;departTo=
    ///             &amp;seatsOnly=false&amp;maxPrice=&amp;mine=false
    /// -> {items, page, limit, total}, earliest departure first.
    /// departFrom/departTo are ISO instants: the client sends the bounds of the
    /// day in its own time zone, so "today" means the passenger's today.
    /// </summary>
    public static IResult List(HttpContext context,
        int page = 1, int limit = 20, string from = "", string to = "",
        string departFrom = "", string departTo = "", bool seatsOnly = false,
        double? maxPrice = null, bool mine = false)
    {
        page = Math.Max(page, 1);
        limit = Math.Clamp(limit, 1, 100);

        var conditions = new List<string>();
        var args = new List<(string, object?)>();
        if (Errors.Trimmed(from) is { } fromCity)
        {
            conditions.Add("from_key = $from");
            args.Add(("$from", CityKey(fromCity)));
        }
        if (Errors.Trimmed(to) is { } toCity)
        {
            conditions.Add("to_key = $to");
            args.Add(("$to", CityKey(toCity)));
        }
        if (Errors.Trimmed(departFrom) is { } lower)
        {
            if (!TryParseInstant(lower, out var at))
                return Errors.Validation("departFrom must be an ISO-8601 date-time");
            conditions.Add("departure_at >= $departFrom");
            args.Add(("$departFrom", ToStorage(at)));
        }
        if (Errors.Trimmed(departTo) is { } upper)
        {
            if (!TryParseInstant(upper, out var at))
                return Errors.Validation("departTo must be an ISO-8601 date-time");
            conditions.Add("departure_at < $departTo");
            args.Add(("$departTo", ToStorage(at)));
        }
        if (seatsOnly) conditions.Add("seats_total > seats_taken");
        if (maxPrice is { } max)
        {
            conditions.Add("price <= $maxPrice");
            args.Add(("$maxPrice", max));
        }
        if (mine)
        {
            conditions.Add("driver_id = $userId");
            args.Add(("$userId", Auth.CurrentUserId(context)));
        }
        var where = conditions.Count == 0 ? "" : "WHERE " + string.Join(" AND ", conditions);

        using var conn = Db.Open();
        long total;
        using (var count = conn.Cmd($"SELECT COUNT(*) FROM ({Board}) {where}", args.ToArray()))
        {
            total = (long)count.ExecuteScalar()!;
        }

        var items = new List<RouteDto>();
        using var cmd = conn.Cmd(
            $"SELECT {Columns} FROM ({Board}) {where} " +
            "ORDER BY departure_at, id LIMIT $limit OFFSET $offset",
            [.. args, ("$limit", limit), ("$offset", (page - 1) * limit)]);
        using var reader = cmd.ExecuteReader();
        while (reader.Read()) items.Add(ReadRoute(reader));

        return Results.Json(new { items, page, limit, total });
    }

    /// <summary>GET /routes/{id} -> 200 route | 404</summary>
    public static IResult GetOne(long id)
    {
        using var conn = Db.Open();
        var route = Find(conn, id);
        return route is null ? Errors.NotFound("Route not found") : Results.Json(route);
    }

    /// <summary>POST /routes  {fromCity, toCity, departureAt, seatsTotal, price} -> 201 route</summary>
    public static IResult Create(HttpContext context, RouteInput input)
    {
        if (Validate(input, out var valid) is { } error) return error;
        var driverId = Auth.CurrentUserId(context);

        using var conn = Db.Open();
        using (var insert = conn.Cmd(
                   "INSERT INTO routes (driver_id, from_city, to_city, from_key, to_key, " +
                   "departure_at, seats_total, price, created_at) " +
                   "VALUES ($driverId, $from, $to, $fromKey, $toKey, $departure, $seats, $price, $createdAt)",
                   ("$driverId", driverId), ("$from", valid.From), ("$to", valid.To),
                   ("$fromKey", CityKey(valid.From)), ("$toKey", CityKey(valid.To)),
                   ("$departure", ToStorage(valid.Departure)), ("$seats", valid.Seats),
                   ("$price", valid.Price), ("$createdAt", Db.NowIso())))
        {
            insert.ExecuteNonQuery();
        }
        var route = Find(conn, conn.LastInsertRowId())!;
        return Results.Created($"/routes/{route.Id}", route);
    }

    /// <summary>PUT /routes/{id}  (driver only) -> 200 updated route | 403 | 404</summary>
    public static IResult Update(HttpContext context, long id, RouteInput input)
    {
        using var conn = Db.Open();
        var existing = Find(conn, id);
        if (existing is null) return Errors.NotFound("Route not found");
        if (existing.DriverId != Auth.CurrentUserId(context))
            return Errors.Forbidden("Only the driver can change this route");

        if (Validate(input, out var valid) is { } error) return error;
        if (valid.Seats < existing.SeatsTaken)
        {
            return Errors.Validation(
                $"seatsTotal cannot be less than the {existing.SeatsTaken} seats already booked");
        }

        using (var update = conn.Cmd(
                   "UPDATE routes SET from_city = $from, to_city = $to, from_key = $fromKey, " +
                   "to_key = $toKey, departure_at = $departure, seats_total = $seats, " +
                   "price = $price WHERE id = $id",
                   ("$from", valid.From), ("$to", valid.To),
                   ("$fromKey", CityKey(valid.From)), ("$toKey", CityKey(valid.To)),
                   ("$departure", ToStorage(valid.Departure)), ("$seats", valid.Seats),
                   ("$price", valid.Price), ("$id", id)))
        {
            update.ExecuteNonQuery();
        }
        return Results.Json(Find(conn, id)!);
    }

    /// <summary>
    /// DELETE /routes/{id}  (driver only) -> 204 | 403 | 404 | 409 ROUTE_HAS_BOOKINGS.
    /// A route passengers still count on cannot vanish; they cancel first.
    /// </summary>
    public static IResult Delete(HttpContext context, long id)
    {
        using var conn = Db.Open();
        var existing = Find(conn, id);
        if (existing is null) return Errors.NotFound("Route not found");
        if (existing.DriverId != Auth.CurrentUserId(context))
            return Errors.Forbidden("Only the driver can delete this route");
        if (existing.SeatsTaken > 0)
        {
            return Errors.Conflict("ROUTE_HAS_BOOKINGS",
                "The route has active bookings and cannot be deleted");
        }

        using var tx = conn.BeginTransaction();
        using (var bookings = conn.Cmd("DELETE FROM bookings WHERE route_id = $id", ("$id", id)))
        {
            bookings.Transaction = tx;
            bookings.ExecuteNonQuery();
        }
        using (var route = conn.Cmd("DELETE FROM routes WHERE id = $id", ("$id", id)))
        {
            route.Transaction = tx;
            route.ExecuteNonQuery();
        }
        tx.Commit();
        return Results.NoContent();
    }

    // -----------------------------------------------------------------------
    // Validation
    // -----------------------------------------------------------------------

    private record ValidRoute(string From, string To, DateTimeOffset Departure, int Seats, double Price);

    /// <summary>Returns the error to answer with, or null and the cleaned values.</summary>
    private static IResult? Validate(RouteInput input, out ValidRoute valid)
    {
        valid = null!;
        var from = Errors.Trimmed(input.FromCity);
        var to = Errors.Trimmed(input.ToCity);
        if (CityError("fromCity", from) is { } fromError) return Errors.Validation(fromError);
        if (CityError("toCity", to) is { } toError) return Errors.Validation(toError);
        if (CityKey(from!) == CityKey(to!))
            return Errors.Validation("fromCity and toCity must be different cities");

        if (Errors.Trimmed(input.DepartureAt) is not { } departureText ||
            !TryParseInstant(departureText, out var departure))
        {
            return Errors.Validation("departureAt must be an ISO-8601 date-time with an offset");
        }
        var now = DateTimeOffset.UtcNow;
        if (departure < now + DepartureLead)
            return Errors.Validation("departureAt must be at least 15 minutes ahead");
        if (departure > now + DepartureHorizon)
            return Errors.Validation("departureAt must be within 60 days");

        if (input.SeatsTotal is not { } seats || seats < SeatsMin || seats > SeatsMax)
            return Errors.Validation($"seatsTotal must be from {SeatsMin} to {SeatsMax}");

        if (input.Price is not { } price || double.IsNaN(price) || price <= 0 || price > PriceMax)
            return Errors.Validation($"price must be more than 0 and at most {PriceMax}");
        if (Math.Round(price, 2) != price)
            return Errors.Validation("price can have at most two decimal places");

        valid = new ValidRoute(from!, to!, departure, seats, price);
        return null;
    }

    private static string? CityError(string field, string? city)
    {
        if (city is null) return $"{field} is required";
        if (city.Length < 2 || city.Length > CityMax)
            return $"{field} must be from 2 to {CityMax} characters";
        if (!CityPattern.IsMatch(city))
            return $"{field} may contain only letters, spaces, dots, hyphens and apostrophes";
        return null;
    }

    /// <summary>
    /// Parses an ISO-8601 instant. A value without an offset is rejected:
    /// "17:40" means nothing to a server that does not know the user's zone.
    /// </summary>
    private static bool TryParseInstant(string text, out DateTimeOffset value)
    {
        var hasOffset = text.EndsWith('Z') || Regex.IsMatch(text, @"[+\-]\d{2}:?\d{2}$");
        return DateTimeOffset.TryParse(text, CultureInfo.InvariantCulture,
            DateTimeStyles.None, out value) && hasOffset;
    }
}
