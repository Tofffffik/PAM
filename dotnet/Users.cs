// Public profiles and the profile photo.
//
// Passengers see the driver's name and photo, never their email: GET /me is
// the only place an email is returned, and only to its owner.
// The photo is a file uploaded through the template's POST /files; this
// module only remembers which upload is the user's avatar.

using Microsoft.Data.Sqlite;

namespace PamBackend;

public record PublicUser(long Id, string Name, string? AvatarUrl);
public record AvatarInput(long? FileId);

public static class Users
{
    private static PublicUser? Find(SqliteConnection conn, long id)
    {
        using var cmd = conn.Cmd(
            "SELECT u.id, u.name, a.file_id FROM users u " +
            "LEFT JOIN user_avatars a ON a.user_id = u.id WHERE u.id = $id",
            ("$id", id));
        using var reader = cmd.ExecuteReader();
        if (!reader.Read()) return null;
        var avatar = reader.IsDBNull(2) ? null : $"/files/{reader.GetInt64(2)}";
        return new PublicUser(reader.GetInt64(0), reader.GetString(1), avatar);
    }

    /// <summary>GET /users/{id} -> 200 {id, name, avatarUrl} | 404</summary>
    public static IResult GetOne(long id)
    {
        using var conn = Db.Open();
        var user = Find(conn, id);
        return user is null ? Errors.NotFound("User not found") : Results.Json(user);
    }

    /// <summary>
    /// PUT /me/avatar  {fileId} -> 200 {id, name, avatarUrl}
    /// The file must be the user's own upload and an image.
    /// {fileId: null} removes the photo.
    /// </summary>
    public static IResult SetAvatar(HttpContext context, AvatarInput input)
    {
        var userId = Auth.CurrentUserId(context);
        using var conn = Db.Open();

        if (input.FileId is not { } fileId)
        {
            using var remove = conn.Cmd("DELETE FROM user_avatars WHERE user_id = $userId",
                ("$userId", userId));
            remove.ExecuteNonQuery();
            return Results.Json(Find(conn, userId)!);
        }

        using (var file = conn.Cmd(
                   "SELECT mime_type FROM files WHERE id = $id AND user_id = $userId",
                   ("$id", fileId), ("$userId", userId)))
        {
            // Someone else's upload is indistinguishable from a missing one.
            if (file.ExecuteScalar() is not string mimeType) return Errors.NotFound("File not found");
            if (!mimeType.StartsWith("image/"))
                return Errors.Validation("The avatar must be an image");
        }

        using (var upsert = conn.Cmd(
                   "INSERT INTO user_avatars (user_id, file_id) VALUES ($userId, $fileId) " +
                   "ON CONFLICT (user_id) DO UPDATE SET file_id = excluded.file_id",
                   ("$userId", userId), ("$fileId", fileId)))
        {
            upsert.ExecuteNonQuery();
        }
        return Results.Json(Find(conn, userId)!);
    }
}
