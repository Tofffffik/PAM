// PAM backend template - .NET (Minimal API) port.
//
// Start:  dotnet run
// Env:    PORT (default 8080), JWT_SECRET (default dev-secret-change-me)

using PamBackend;

var port = Environment.GetEnvironmentVariable("PORT") ?? "8080";

var builder = WebApplication.CreateBuilder(args);

// Permissive CORS so a Flutter *web* build can call the API during the labs.
builder.Services.AddCors(options => options.AddDefaultPolicy(policy =>
    policy.AllowAnyOrigin().AllowAnyMethod().AllowAnyHeader()));

// Make binding failures (malformed JSON body, unparseable parameters) THROW
// instead of writing a bare 400 - our error middleware then answers with the
// contract shape {"error":{"code":"VALIDATION_ERROR",...}}.
builder.Services.Configure<RouteHandlerOptions>(o => o.ThrowOnBadRequest = true);

var app = builder.Build();

app.Use(Errors.HandleExceptions); // must be first, so it wraps everything
app.UseCors();
// No UseHttpsRedirection() on purpose: plain HTTP for local lab use.

Db.Init("app.db");          // creates app.db + schema on first start
Files.InitStorage("uploads"); // creates uploads/ on first start
// CarPool demo data on an empty database; SEED=0 starts with no data at all.
if (Environment.GetEnvironmentVariable("SEED") != "0") Seed.IfEmpty();

app.MapGet("/health", () => Results.Json(new { status = "ok" }));
app.MapPost("/auth/register", Auth.Register);
app.MapPost("/auth/login", Auth.Login);
app.MapGet("/me", Auth.Me).AddEndpointFilter(Auth.RequireAuth);

// Notes: the example entity. Register your own routes the same way.
var notes = app.MapGroup("/notes").AddEndpointFilter(Auth.RequireAuth);
notes.MapGet("", Notes.List);
notes.MapPost("", Notes.Create);
notes.MapGet("/{id:long}", Notes.GetOne);
notes.MapPut("/{id:long}", Notes.Update);
notes.MapDelete("/{id:long}", Notes.Delete);

// CarPool: routes are visible to every signed-in user; changes are the
// driver's alone (checked inside the handlers).
var routes = app.MapGroup("/routes").AddEndpointFilter(Auth.RequireAuth);
routes.MapGet("", Routes.List);
routes.MapPost("", Routes.Create);
routes.MapGet("/{id:long}", Routes.GetOne);
routes.MapPut("/{id:long}", Routes.Update);
routes.MapDelete("/{id:long}", Routes.Delete);

// Bookings belong to their passenger: someone else's booking is a 404.
var bookings = app.MapGroup("/bookings").AddEndpointFilter(Auth.RequireAuth);
bookings.MapGet("", Bookings.List);
bookings.MapPost("", Bookings.Create);
bookings.MapGet("/{id:long}", Bookings.GetOne);
bookings.MapPost("/{id:long}/cancel", Bookings.Cancel);

// Public profile of a driver (no email) and the user's own photo.
app.MapGet("/users/{id:long}", Users.GetOne).AddEndpointFilter(Auth.RequireAuth);
app.MapPut("/me/avatar", Users.SetAvatar).AddEndpointFilter(Auth.RequireAuth);

app.MapPost("/files", Files.Upload).AddEndpointFilter(Auth.RequireAuth);
app.MapGet("/files/{id:long}", Files.Download); // public on purpose (images by URL)

// Any unknown route -> 404 in the standard error shape.
app.MapFallback(() => Errors.NotFound("Route not found"));

// The PORT env variable wins over everything else (ASPNETCORE_URLS,
// launchSettings.json) - passing the URL here overrides any configured address.
app.Run($"http://0.0.0.0:{port}");
