// SQLite setup. The database file is created automatically on first start.
//
// To add your own entity: add a CREATE TABLE below, then copy the pattern
// of Notes.cs for its routes.

using Microsoft.Data.Sqlite;

namespace PamBackend;

public static class Db
{
    private static string _connectionString = "";

    /// <summary>Creates the database (and its schema) on first run.</summary>
    public static void Init(string path)
    {
        _connectionString = $"Data Source={path}";
        using var conn = Open();
        using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            CREATE TABLE IF NOT EXISTS users (
              id            INTEGER PRIMARY KEY AUTOINCREMENT,
              email         TEXT    NOT NULL UNIQUE,
              password_hash TEXT    NOT NULL,
              name          TEXT    NOT NULL,
              created_at    TEXT    NOT NULL
            );

            CREATE TABLE IF NOT EXISTS notes (
              id         INTEGER PRIMARY KEY AUTOINCREMENT,
              user_id    INTEGER NOT NULL REFERENCES users (id),
              title      TEXT    NOT NULL,
              content    TEXT    NOT NULL DEFAULT '',
              created_at TEXT    NOT NULL
            );

            CREATE TABLE IF NOT EXISTS files (
              id         INTEGER PRIMARY KEY AUTOINCREMENT,
              user_id    INTEGER NOT NULL REFERENCES users (id),
              name       TEXT    NOT NULL,
              mime_type  TEXT    NOT NULL,
              size       INTEGER NOT NULL,
              path       TEXT    NOT NULL,
              created_at TEXT    NOT NULL
            );

            -- CarPool --------------------------------------------------------

            -- A trip published by a driver. Free seats are NOT a column: they
            -- are counted from the active bookings in every query (Routes.cs).
            -- from_key / to_key hold the lower-cased city for searching:
            -- SQLite's lower() only folds ASCII, Cyrillic needs .NET.
            -- departure_at is UTC ISO-8601 ("o"), so text order = time order.
            CREATE TABLE IF NOT EXISTS routes (
              id           INTEGER PRIMARY KEY AUTOINCREMENT,
              driver_id    INTEGER NOT NULL REFERENCES users (id),
              from_city    TEXT    NOT NULL,
              to_city      TEXT    NOT NULL,
              from_key     TEXT    NOT NULL,
              to_key       TEXT    NOT NULL,
              departure_at TEXT    NOT NULL,
              seats_total  INTEGER NOT NULL CHECK (seats_total BETWEEN 1 AND 12),
              price        REAL    NOT NULL CHECK (price > 0),
              created_at   TEXT    NOT NULL
            );
            CREATE INDEX IF NOT EXISTS ix_routes_departure ON routes (departure_at);
            CREATE INDEX IF NOT EXISTS ix_routes_driver ON routes (driver_id);

            -- A seat reservation. Cancelling switches the status; the row stays.
            CREATE TABLE IF NOT EXISTS bookings (
              id           INTEGER PRIMARY KEY AUTOINCREMENT,
              route_id     INTEGER NOT NULL REFERENCES routes (id),
              passenger_id INTEGER NOT NULL REFERENCES users (id),
              seats        INTEGER NOT NULL CHECK (seats BETWEEN 1 AND 12),
              status       TEXT    NOT NULL CHECK (status IN ('active', 'cancelled')),
              created_at   TEXT    NOT NULL
            );
            CREATE INDEX IF NOT EXISTS ix_bookings_route ON bookings (route_id, status);
            CREATE INDEX IF NOT EXISTS ix_bookings_passenger ON bookings (passenger_id);

            -- Profile photo: points at an uploaded file. A table of its own so
            -- the template's users table stays exactly as the contract has it.
            CREATE TABLE IF NOT EXISTS user_avatars (
              user_id INTEGER PRIMARY KEY REFERENCES users (id),
              file_id INTEGER NOT NULL REFERENCES files (id)
            );
            """;
        cmd.ExecuteNonQuery();
    }

    /// <summary>
    /// Opens a connection for one request. Always wrap it in `using` -
    /// Microsoft.Data.Sqlite pools connections, so this is cheap.
    /// </summary>
    public static SqliteConnection Open()
    {
        var conn = new SqliteConnection(_connectionString);
        conn.Open();
        return conn;
    }

    /// <summary>Current UTC time in ISO-8601, the format used for all timestamps.</summary>
    public static string NowIso() => DateTime.UtcNow.ToString("o");
}

/// <summary>
/// Two small helpers that keep the ADO.NET boilerplate out of the handlers
/// (the equivalent of Dart's `db.select(sql, args)`).
/// </summary>
public static class SqliteExtensions
{
    /// <summary>A parameterized command in one call. NEVER interpolate user
    /// input into the SQL string itself - always use parameters.</summary>
    public static SqliteCommand Cmd(this SqliteConnection conn, string sql,
        params (string Name, object? Value)[] args)
    {
        var cmd = conn.CreateCommand();
        cmd.CommandText = sql;
        foreach (var (name, value) in args)
            cmd.Parameters.AddWithValue(name, value ?? DBNull.Value);
        return cmd;
    }

    /// <summary>The id generated by the last INSERT on this connection.</summary>
    public static long LastInsertRowId(this SqliteConnection conn)
    {
        using var cmd = conn.Cmd("SELECT last_insert_rowid()");
        return (long)cmd.ExecuteScalar()!;
    }
}
