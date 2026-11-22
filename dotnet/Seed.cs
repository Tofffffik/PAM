// Demo data for a fresh database: the same people, routes and bookings the
// Flutter app showed on its mock data, so the app looks alive on first start.
//
// Runs only when the users table is empty. Departure times are counted from
// the moment of seeding; delete app.db and restart to get fresh dates.
// Every demo account has the password Demo1234.

using System.Globalization;

namespace PamBackend;

public static class Seed
{
    public const string DemoPassword = "Demo1234";

    private static readonly (string Email, string Name)[] People =
    [
        ("andrei.munteanu@student.utm.md", "Андрей Мунтяну"),
        ("victor.rusu@student.utm.md", "Виктор Русу"),
        ("dana.cibotaru@student.utm.md", "Дана Чиботару"),
        ("sergiu.lungu@student.utm.md", "Сергей Лунгу"),
    ];

    // (driver index, from, to, day offset, hour, minute, seats, price).
    // Day 0 uses hours from now instead of a clock time (see TodayAt).
    private static readonly (int Driver, string From, string To, int Day, int Hour, int Minute,
        int Seats, double Price)[] Trips =
    [
        (1, "Кишинёв", "Бэлць", 0, 2, 0, 4, 180),   // two seats left
        (2, "Кишинёв", "Кагул", 0, 3, 20, 3, 200),  // sold out
        (1, "Бэлць", "Кишинёв", 1, 7, 30, 4, 180),
        (3, "Кишинёв", "Орхей", 1, 9, 15, 3, 90),
        (0, "Кишинёв", "Унгень", 1, 15, 20, 4, 120), // Андрей drives this one
        (2, "Унгень", "Кишинёв", 2, 8, 0, 3, 120),
        (3, "Кишинёв", "Бэлць", 2, 16, 45, 5, 170),
        (1, "Кагул", "Кишинёв", 3, 6, 50, 4, 200),
        (2, "Орхей", "Кишинёв", 3, 18, 30, 2, 90),  // one seat left
        (0, "Кишинёв", "Бэлць", 4, 12, 0, 12, 160), // a minibus
    ];

    // (trip index, passenger index, seats, active).
    private static readonly (int Trip, int Passenger, int Seats, bool Active)[] Reservations =
    [
        (0, 0, 1, true), (2, 0, 2, true), (3, 0, 1, false), (6, 0, 1, true),
        (0, 2, 1, true), (1, 3, 2, true), (1, 1, 1, true), (6, 2, 1, true),
        (8, 3, 1, true), (4, 2, 2, true), (9, 3, 3, true),
    ];

    public static void IfEmpty()
    {
        using var conn = Db.Open();
        using (var count = conn.Cmd("SELECT COUNT(*) FROM users"))
        {
            if ((long)count.ExecuteScalar()! > 0) return;
        }

        using var tx = conn.BeginTransaction();
        long Insert(string sql, params (string, object?)[] args)
        {
            using (var cmd = conn.Cmd(sql, args))
            {
                cmd.Transaction = tx;
                cmd.ExecuteNonQuery();
            }
            using var last = conn.Cmd("SELECT last_insert_rowid()");
            last.Transaction = tx;
            return (long)last.ExecuteScalar()!;
        }

        var now = DateTimeOffset.Now;
        var userIds = People.Select(p => Insert(
            "INSERT INTO users (email, password_hash, name, created_at) " +
            "VALUES ($email, $hash, $name, $createdAt)",
            ("$email", p.Email), ("$hash", Auth.HashPassword(DemoPassword)),
            ("$name", p.Name), ("$createdAt", Db.NowIso()))).ToList();

        var routeIds = Trips.Select(t =>
        {
            var departure = t.Day == 0
                ? RoundUp(now.AddHours(t.Hour).AddMinutes(t.Minute))
                : new DateTimeOffset(now.Date.AddDays(t.Day).AddHours(t.Hour).AddMinutes(t.Minute),
                    now.Offset);
            return Insert(
                "INSERT INTO routes (driver_id, from_city, to_city, from_key, to_key, " +
                "departure_at, seats_total, price, created_at) " +
                "VALUES ($driver, $from, $to, $fromKey, $toKey, $departure, $seats, $price, $createdAt)",
                ("$driver", userIds[t.Driver]), ("$from", t.From), ("$to", t.To),
                ("$fromKey", Routes.CityKey(t.From)), ("$toKey", Routes.CityKey(t.To)),
                ("$departure", Routes.ToStorage(departure)), ("$seats", t.Seats),
                ("$price", t.Price), ("$createdAt", Db.NowIso()));
        }).ToList();

        for (var i = 0; i < Reservations.Length; i++)
        {
            var r = Reservations[i];
            // Booked over the last couple of days, newest last.
            var createdAt = now.AddHours(-48 + i * 4).UtcDateTime.ToString("o", CultureInfo.InvariantCulture);
            Insert(
                "INSERT INTO bookings (route_id, passenger_id, seats, status, created_at) " +
                "VALUES ($route, $passenger, $seats, $status, $createdAt)",
                ("$route", routeIds[r.Trip]), ("$passenger", userIds[r.Passenger]),
                ("$seats", r.Seats), ("$status", r.Active ? "active" : "cancelled"),
                ("$createdAt", createdAt));
        }

        tx.Commit();
    }

    /// <summary>Up to the next five minutes: «17:40», not «17:43».</summary>
    private static DateTimeOffset RoundUp(DateTimeOffset value)
    {
        var minutes = (int)Math.Ceiling(value.Minute / 5.0) * 5;
        return new DateTimeOffset(value.Year, value.Month, value.Day, value.Hour, 0, 0, value.Offset)
            .AddMinutes(minutes);
    }
}
