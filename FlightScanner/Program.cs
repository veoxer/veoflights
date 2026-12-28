using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.HttpOverrides;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using FlightScanner.Features.Alerts;
using FlightScanner.Features.Flights;
using FlightScanner.Features.Localization;
using FlightScanner.Features.Mobile;
using FlightScanner.Features.Notifications;
using FlightScanner.Features.Setup;
using FlightScanner.Data;
using Microsoft.AspNetCore.Localization;
using Microsoft.Extensions.Caching.Memory;
using Npgsql;
using System.Globalization;
using System.Security.Claims;
using System.Threading.RateLimiting;

var builder = WebApplication.CreateBuilder(args);

// Add services to the container.
builder.Services.AddLocalization();
builder.Services.AddProblemDetails();
builder.Services.AddHealthChecks();
builder.Services.AddMemoryCache();
builder.Services.AddHttpClient("flight-provider", client => client.Timeout = TimeSpan.FromSeconds(30));
builder.Services.AddHttpClient("serpapi", client => client.Timeout = TimeSpan.FromSeconds(45));
builder.Services.AddHttpClient("travelpayouts", client => client.Timeout = TimeSpan.FromSeconds(30));
builder.Services.AddHttpClient("location-data", client => client.Timeout = TimeSpan.FromSeconds(90));
builder.Services.AddHttpClient("wikidata-on-demand", client => client.Timeout = TimeSpan.FromSeconds(20));

builder.Services.AddScoped<IdentityErrorDescriber, LocalizedIdentityErrorDescriber>();
builder.Services.AddScoped<SetupState>();
builder.Services.AddScoped<IFlightSearchService, FlightSearchService>();
builder.Services.AddScoped<ITravelpayoutsDiscoveryService, TravelpayoutsDiscoveryService>();
builder.Services.AddScoped<INotificationDispatcher, NotificationDispatcher>();
builder.Services.AddScoped<IPushSender, FirebasePushSender>();
builder.Services.AddSingleton<AccountMailer>();
builder.Services.AddSingleton<StartupInitializer>();
builder.Services.AddHostedService<AlertScannerService>();

// The API accepts tokens only: with no cookies involved, other sites cannot forge its requests.
builder.Services.AddAuthentication(IdentityConstants.BearerScheme)
    .AddBearerToken(IdentityConstants.BearerScheme, options =>
    {
        options.BearerTokenExpiration = TimeSpan.FromHours(1);
        options.RefreshTokenExpiration = TimeSpan.FromDays(60);
    });
builder.Services.AddAuthorization(options => options.AddPolicy(MobileApi.TokenPolicy, policy => policy
    .AddAuthenticationSchemes(IdentityConstants.BearerScheme)
    .RequireAuthenticatedUser()));
builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    options.GlobalLimiter = PartitionedRateLimiter.Create<HttpContext, string>(context =>
        RateLimitPartition.GetFixedWindowLimiter(
            context.User.FindFirstValue(ClaimTypes.NameIdentifier) ??
            context.User.Identity?.Name ??
            context.Connection.RemoteIpAddress?.ToString() ??
            "anonymous",
            _ => new FixedWindowRateLimiterOptions
            {
                PermitLimit = builder.Environment.IsDevelopment() ? 600 : 240,
                Window = TimeSpan.FromMinutes(1),
                QueueLimit = 20,
                QueueProcessingOrder = QueueProcessingOrder.OldestFirst
            }));
});

var connectionString = DatabaseConfiguration.GetPostgresConnectionString(builder.Configuration);
builder.Services.AddDbContext<ApplicationDbContext>(options =>
    options.UseNpgsql(connectionString));
builder.Services.AddDbContextFactory<ApplicationDbContext>(options =>
    options.UseNpgsql(connectionString), ServiceLifetime.Scoped);

builder.Services.AddIdentityCore<ApplicationUser>(options =>
    {
        options.SignIn.RequireConfirmedAccount = false;
        options.Password.RequiredLength = 10;
        options.Password.RequireNonAlphanumeric = true;
        options.User.RequireUniqueEmail = true;
        options.Stores.SchemaVersion = IdentitySchemaVersions.Version3;
    })
    .AddRoles<IdentityRole>()
    .AddEntityFrameworkStores<ApplicationDbContext>()
    .AddSignInManager()
    .AddDefaultTokenProviders();

builder.Services.AddScoped<IUserClaimsPrincipalFactory<ApplicationUser>, ApplicationUserClaimsPrincipalFactory>();

var dataProtectionKeysPath = builder.Configuration["FLIGHTSCANNER_DATA_PROTECTION_KEYS_PATH"];
if (!string.IsNullOrWhiteSpace(dataProtectionKeysPath))
{
    builder.Services.AddDataProtection()
        .SetApplicationName("FlightScanner")
        .PersistKeysToFileSystem(new DirectoryInfo(dataProtectionKeysPath));
}

var app = builder.Build();
await app.Services.GetRequiredService<StartupInitializer>().InitializeAsync();

// Configure the HTTP request pipeline.
var supportedCultures = new[] { "en", "fr", "ar" }.Select(culture => new CultureInfo(culture)).ToArray();
app.UseRequestLocalization(new RequestLocalizationOptions
{
    DefaultRequestCulture = new RequestCulture("en"),
    SupportedCultures = supportedCultures,
    SupportedUICultures = supportedCultures
});

app.UseForwardedHeaders(new ForwardedHeadersOptions
{
    ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto
});

app.UseExceptionHandler();
if (!app.Environment.IsDevelopment())
{
    app.UseHsts();
    app.UseHttpsRedirection();
}
app.Use(async (context, next) =>
{
    context.Response.Headers.TryAdd("X-Content-Type-Options", "nosniff");
    await next();
});

app.UseAuthentication();
app.UseRateLimiter();
app.UseAuthorization();

app.MapGet("/", () => "The VeoFlights server is running. Use the mobile app.");
app.MapHealthChecks("/health");

app.MapGet("/api/locations/suggest", async (
    string q,
    IDbContextFactory<ApplicationDbContext> dbFactory,
    IMemoryCache cache,
    CancellationToken cancellationToken) =>
{
    q = q.Trim();
    if (q.Length < 2)
    {
        return Results.Ok(Array.Empty<object>());
    }

    var lowered = q.ToLowerInvariant();
    var culture = CultureInfo.CurrentUICulture.TwoLetterISOLanguageName;
    var cacheKey = $"locations:suggest:{culture}:{lowered}";
    if (cache.TryGetValue<object[]>(cacheKey, out var cachedSuggestions))
    {
        return Results.Ok(cachedSuggestions);
    }

    await using var db = await dbFactory.CreateDbContextAsync(cancellationToken);
    var prefixPattern = $"{EscapeLikePattern(lowered)}%";
    var locations = await QueryLocalizedLocationSuggestionsAsync(db, lowered, prefixPattern, culture, cancellationToken);
    if (culture != "en" && locations.Count < 120)
    {
        var englishLocations = await QueryLocalizedLocationSuggestionsAsync(db, lowered, prefixPattern, "en", cancellationToken);
        locations = locations
            .Concat(englishLocations)
            .GroupBy(location => new { location.Type, location.Code })
            .Select(group => group.First())
            .ToList();
    }

    locations = locations
        .GroupBy(location => new { location.Type, location.Code })
        .Select(group => group.First())
        .ToList();

    var suggestions = locations
        .OrderByDescending(location => location.Code.Equals(q, StringComparison.OrdinalIgnoreCase))
        .ThenByDescending(location => location.Type == LocationType.Country &&
            LocalizedLocationName(location, culture).Equals(q, StringComparison.OrdinalIgnoreCase))
        .ThenByDescending(location => location.Type == LocationType.Country &&
            LocalizedLocationName(location, culture).StartsWith(q, StringComparison.OrdinalIgnoreCase))
        .ThenByDescending(location => location.Type == LocationType.Continent &&
            LocalizedLocationName(location, culture).Equals(q, StringComparison.OrdinalIgnoreCase))
        .ThenByDescending(location => location.Type == LocationType.Continent &&
            LocalizedLocationName(location, culture).StartsWith(q, StringComparison.OrdinalIgnoreCase))
        .ThenByDescending(location => LocalizedLocationName(location, culture).StartsWith(q, StringComparison.OrdinalIgnoreCase))
        .ThenBy(location => location.Type == LocationType.Country ? 0 :
            location.Type == LocationType.City ? 1 :
            location.Type == LocationType.Airport ? 2 : 3)
        .ThenBy(location => LocalizedLocationName(location, culture))
        .Take(12)
        .Select(location => BuildLocationSuggestion(location, culture))
        .ToArray();

    cache.Set(cacheKey, suggestions, TimeSpan.FromMinutes(30));

    return Results.Ok(suggestions);
}).RequireAuthorization(MobileApi.TokenPolicy);

app.MapGet("/api/flights/return-options", async (
    string departureToken,
    string? currency,
    string? departureId,
    string? arrivalId,
    DateOnly? outboundDate,
    DateOnly? returnDate,
    int? adults,
    int? children,
    CabinClass? cabin,
    IFlightSearchService flightSearch,
    CancellationToken cancellationToken) =>
{
    if (string.IsNullOrWhiteSpace(departureToken) || departureToken.Length > 4096)
    {
        return Results.BadRequest();
    }

    var offers = await flightSearch.GetReturnFlightsAsync(departureToken, currency ?? "MAD", departureId, arrivalId, outboundDate, returnDate,
        new TripPassengers(Math.Clamp(adults ?? 1, 1, 9), Math.Clamp(children ?? 0, 0, 9), cabin ?? CabinClass.Economy), cancellationToken);
    return Results.Ok(offers);
}).RequireAuthorization(MobileApi.TokenPolicy);

app.MapMobileApi();
app.MapBookingPage();

app.Run();

static string LocalizedLocationName(FlightLocation location, string culture)
{
    return culture switch
    {
        "fr" when !string.IsNullOrWhiteSpace(location.NameFr) => location.NameFr,
        "ar" when !string.IsNullOrWhiteSpace(location.NameAr) => location.NameAr,
        _ => location.Name
    };
}

static string LocalizedCountryName(FlightLocation location, string culture)
{
    return culture switch
    {
        "fr" when !string.IsNullOrWhiteSpace(location.CountryNameFr) => location.CountryNameFr,
        "ar" when !string.IsNullOrWhiteSpace(location.CountryNameAr) => location.CountryNameAr,
        _ => location.CountryName ?? ""
    };
}

static string LocalizedContinent(FlightLocation location, string culture)
{
    return culture switch
    {
        "fr" when !string.IsNullOrWhiteSpace(location.ContinentFr) => location.ContinentFr,
        "ar" when !string.IsNullOrWhiteSpace(location.ContinentAr) => location.ContinentAr,
        _ => location.Continent
    };
}

static string LocalizedLocationType(LocationType type)
{
    return type switch
    {
        LocationType.Airport => UiText.T("Airport"),
        LocationType.City => UiText.T("City"),
        LocationType.Country => UiText.T("Country"),
        LocationType.Continent => UiText.T("Continent"),
        _ => type.ToString()
    };
}

static object BuildLocationSuggestion(FlightLocation location, string culture)
{
    return new
    {
        value = location.Type == LocationType.Airport ? location.Code : LocalizedLocationName(location, culture),
        type = location.Type.ToString(),
        typeLabel = LocalizedLocationType(location.Type),
        code = location.Code,
        primary = location.Type == LocationType.Airport
            ? $"{location.Code} · {LocalizedLocationName(location, culture)}"
            : LocalizedLocationName(location, culture),
        secondary = location.Type switch
        {
            LocationType.Continent => UiText.T("Continent"),
            LocationType.Country => $"{LocalizedContinent(location, culture)} · {UiText.T("Country")}",
            _ => $"{LocalizedCountryName(location, culture)} · {LocalizedContinent(location, culture)}"
        }
    };
}

static Task<List<FlightLocation>> QueryLocalizedLocationSuggestionsAsync(
    ApplicationDbContext db,
    string lowered,
    string prefixPattern,
    string culture,
    CancellationToken cancellationToken)
{
    return culture switch
    {
        "fr" => db.FlightLocations
            .FromSqlInterpolated($"""
                SELECT *
                FROM "FlightLocations"
                WHERE lower("Code") LIKE {prefixPattern} ESCAPE '\'
                    OR lower(coalesce("CountryCode", '')) LIKE {prefixPattern} ESCAPE '\'
                    OR lower(coalesce("NameFr", "Name")) LIKE {prefixPattern} ESCAPE '\'
                    OR lower(coalesce("CountryNameFr", "CountryName", '')) LIKE {prefixPattern} ESCAPE '\'
                    OR lower(coalesce("ContinentFr", "Continent")) LIKE {prefixPattern} ESCAPE '\'
                ORDER BY
                    CASE
                        WHEN lower("Code") = {lowered} THEN 0
                        WHEN lower(coalesce("NameFr", "Name")) = {lowered} THEN 1
                        WHEN lower("Code") LIKE {prefixPattern} ESCAPE '\' THEN 2
                        WHEN lower(coalesce("NameFr", "Name")) LIKE {prefixPattern} ESCAPE '\' THEN 3
                        WHEN lower(coalesce("CountryNameFr", "CountryName", '')) LIKE {prefixPattern} ESCAPE '\' THEN 4
                        WHEN lower(coalesce("ContinentFr", "Continent")) LIKE {prefixPattern} ESCAPE '\' THEN 5
                        ELSE 6
                    END,
                    CASE "Type" WHEN 2 THEN 0 WHEN 1 THEN 1 WHEN 0 THEN 2 WHEN 3 THEN 3 ELSE 4 END,
                    coalesce("NameFr", "Name"),
                    "Code"
                LIMIT 300
                """)
            .AsNoTracking()
            .ToListAsync(cancellationToken),
        "ar" => db.FlightLocations
            .FromSqlInterpolated($"""
                SELECT *
                FROM "FlightLocations"
                WHERE lower("Code") LIKE {prefixPattern} ESCAPE '\'
                    OR lower(coalesce("CountryCode", '')) LIKE {prefixPattern} ESCAPE '\'
                    OR lower(coalesce("NameAr", "Name")) LIKE {prefixPattern} ESCAPE '\'
                    OR lower(coalesce("CountryNameAr", "CountryName", '')) LIKE {prefixPattern} ESCAPE '\'
                    OR lower(coalesce("ContinentAr", "Continent")) LIKE {prefixPattern} ESCAPE '\'
                ORDER BY
                    CASE
                        WHEN lower("Code") = {lowered} THEN 0
                        WHEN lower(coalesce("NameAr", "Name")) = {lowered} THEN 1
                        WHEN lower("Code") LIKE {prefixPattern} ESCAPE '\' THEN 2
                        WHEN lower(coalesce("NameAr", "Name")) LIKE {prefixPattern} ESCAPE '\' THEN 3
                        WHEN lower(coalesce("CountryNameAr", "CountryName", '')) LIKE {prefixPattern} ESCAPE '\' THEN 4
                        WHEN lower(coalesce("ContinentAr", "Continent")) LIKE {prefixPattern} ESCAPE '\' THEN 5
                        ELSE 6
                    END,
                    CASE "Type" WHEN 2 THEN 0 WHEN 1 THEN 1 WHEN 0 THEN 2 WHEN 3 THEN 3 ELSE 4 END,
                    coalesce("NameAr", "Name"),
                    "Code"
                LIMIT 300
                """)
            .AsNoTracking()
            .ToListAsync(cancellationToken),
        _ => db.FlightLocations
            .FromSqlInterpolated($"""
                SELECT *
                FROM "FlightLocations"
                WHERE lower("Code") LIKE {prefixPattern} ESCAPE '\'
                    OR lower(coalesce("CountryCode", '')) LIKE {prefixPattern} ESCAPE '\'
                    OR lower("Name") LIKE {prefixPattern} ESCAPE '\'
                    OR lower(coalesce("CountryName", '')) LIKE {prefixPattern} ESCAPE '\'
                    OR lower("Continent") LIKE {prefixPattern} ESCAPE '\'
                ORDER BY
                    CASE
                        WHEN lower("Code") = {lowered} THEN 0
                        WHEN lower("Name") = {lowered} THEN 1
                        WHEN lower("Code") LIKE {prefixPattern} ESCAPE '\' THEN 2
                        WHEN lower("Name") LIKE {prefixPattern} ESCAPE '\' THEN 3
                        WHEN lower(coalesce("CountryName", '')) LIKE {prefixPattern} ESCAPE '\' THEN 4
                        WHEN lower("Continent") LIKE {prefixPattern} ESCAPE '\' THEN 5
                        ELSE 6
                    END,
                    CASE "Type" WHEN 2 THEN 0 WHEN 1 THEN 1 WHEN 0 THEN 2 WHEN 3 THEN 3 ELSE 4 END,
                    "Name",
                    "Code"
                LIMIT 300
                """)
            .AsNoTracking()
            .ToListAsync(cancellationToken)
    };
}

static string EscapeLikePattern(string value)
{
    return value
        .Replace("\\", "\\\\")
        .Replace("%", "\\%")
        .Replace("_", "\\_");
}

internal static class DatabaseConfiguration
{
    public static string GetPostgresConnectionString(IConfiguration configuration)
    {
        var explicitConnectionString = configuration.GetConnectionString("DefaultConnection");
        if (!string.IsNullOrWhiteSpace(explicitConnectionString))
        {
            return explicitConnectionString;
        }

        var databaseUrl = configuration["FLIGHTSCANNER_DATABASE_URL"]
            ?? configuration["DATABASE_URL"]
            ?? configuration["POSTGRES_URL"];

        if (!string.IsNullOrWhiteSpace(databaseUrl))
        {
            return ConvertDatabaseUrl(databaseUrl);
        }

        var host = Require(configuration, "POSTGRES_HOST");
        var database = Require(configuration, "POSTGRES_DB");
        var username = Require(configuration, "POSTGRES_USER");
        var password = Require(configuration, "POSTGRES_PASSWORD");

        var builder = new NpgsqlConnectionStringBuilder
        {
            Host = host,
            Database = database,
            Username = username,
            Password = password,
            Port = int.TryParse(configuration["POSTGRES_PORT"], out var port) ? port : 5432,
            SslMode = Enum.TryParse<SslMode>(configuration["POSTGRES_SSL_MODE"], ignoreCase: true, out var sslMode)
                ? sslMode
                : SslMode.Disable,
            Pooling = true
        };

        return builder.ConnectionString;
    }

    private static string ConvertDatabaseUrl(string databaseUrl)
    {
        var uri = new Uri(databaseUrl);
        var userInfo = uri.UserInfo.Split(':', 2);

        var builder = new NpgsqlConnectionStringBuilder
        {
            Host = uri.Host,
            Port = uri.Port > 0 ? uri.Port : 5432,
            Database = uri.AbsolutePath.TrimStart('/'),
            Username = Uri.UnescapeDataString(userInfo.ElementAtOrDefault(0) ?? ""),
            Password = Uri.UnescapeDataString(userInfo.ElementAtOrDefault(1) ?? ""),
            Pooling = true
        };

        var query = Microsoft.AspNetCore.WebUtilities.QueryHelpers.ParseQuery(uri.Query);
        if (query.TryGetValue("sslmode", out var sslMode) &&
            Enum.TryParse<SslMode>(sslMode.ToString(), ignoreCase: true, out var parsedSslMode))
        {
            builder.SslMode = parsedSslMode;
        }

        return builder.ConnectionString;
    }

    private static string Require(IConfiguration configuration, string key)
    {
        var value = configuration[key];
        if (string.IsNullOrWhiteSpace(value))
        {
            throw new InvalidOperationException(
                $"Missing required PostgreSQL configuration. Set {key}, or set FLIGHTSCANNER_DATABASE_URL.");
        }

        return value;
    }
}
