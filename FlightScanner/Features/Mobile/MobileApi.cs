using System.Security.Claims;
using System.Text.Json.Serialization;
using FlightScanner.Data;
using FlightScanner.Features.Alerts;
using FlightScanner.Features.Flights;
using FlightScanner.Features.Integrations;
using FlightScanner.Features.Localization;
using FlightScanner.Features.Notifications;
using Microsoft.AspNetCore.Authentication.BearerToken;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace FlightScanner.Features.Mobile;

/// <summary>JSON API used by the Android and iOS apps.</summary>
public static class MobileApi
{
    public const string TokenPolicy = "MobileToken";

    public static void MapMobileApi(this IEndpointRouteBuilder app)
    {
        var auth = app.MapGroup("/api/mobile/auth").AllowAnonymous();
        auth.MapPost("/login", LoginAsync);
        auth.MapPost("/refresh", RefreshAsync);

        var api = app.MapGroup("/api/mobile").RequireAuthorization(TokenPolicy);
        api.MapGet("/me", GetProfileAsync);
        api.MapPut("/me/culture", SetCultureAsync);
        api.MapPost("/flights/calendar", GetCalendarAsync);
        api.MapPost("/flights/search", SearchAsync);
        api.MapPost("/flights/booking", GetBookingLinksAsync);
        api.MapGet("/alerts", GetAlertsAsync);
        api.MapPost("/alerts", CreateAlertAsync);
        api.MapPost("/alerts/{id:int}/toggle", ToggleAlertAsync);
        api.MapDelete("/alerts/{id:int}", DeleteAlertAsync);
        api.MapPost("/devices", RegisterDeviceAsync);
        api.MapPost("/devices/unregister", UnregisterDeviceAsync);
        api.MapPost("/devices/test", SendTestPushAsync);

        AccountApi.Map(auth, api);
        AdminApi.Map(api);
    }

    private static async Task<IResult> LoginAsync(MobileLogin input, SignInManager<ApplicationUser> signInManager)
    {
        if (string.IsNullOrWhiteSpace(input.Email) || string.IsNullOrEmpty(input.Password))
        {
            return Error("InvalidLogin", StatusCodes.Status401Unauthorized);
        }

        // With the bearer scheme, a successful sign-in writes the access and refresh tokens to the response.
        signInManager.AuthenticationScheme = IdentityConstants.BearerScheme;
        var result = await signInManager.PasswordSignInAsync(input.Email.Trim(), input.Password, isPersistent: false, lockoutOnFailure: true);
        if (result.RequiresTwoFactor)
        {
            if (string.IsNullOrWhiteSpace(input.TwoFactorCode))
            {
                return Error("TwoFactorRequired", StatusCodes.Status401Unauthorized);
            }

            var code = input.TwoFactorCode.Replace(" ", "").Replace("-", "");
            result = code.Length == 6
                ? await signInManager.TwoFactorAuthenticatorSignInAsync(code, isPersistent: false, rememberClient: false)
                : await signInManager.TwoFactorRecoveryCodeSignInAsync(input.TwoFactorCode.Trim());
        }

        return result.Succeeded
            ? Results.Empty
            : Error(result.IsLockedOut ? "LockedOut" : "InvalidLogin", StatusCodes.Status401Unauthorized);
    }

    private static async Task<IResult> RefreshAsync(
        MobileRefresh input,
        SignInManager<ApplicationUser> signInManager,
        IOptionsMonitor<BearerTokenOptions> bearerOptions,
        TimeProvider timeProvider)
    {
        var ticket = bearerOptions.Get(IdentityConstants.BearerScheme).RefreshTokenProtector.Unprotect(input.RefreshToken);
        if (ticket?.Properties.ExpiresUtc is not { } expiresAt || timeProvider.GetUtcNow() >= expiresAt ||
            await signInManager.ValidateSecurityStampAsync(ticket.Principal) is not { } user ||
            await signInManager.UserManager.IsLockedOutAsync(user))
        {
            return Error("LoginExpired", StatusCodes.Status401Unauthorized);
        }

        return Results.SignIn(await signInManager.CreateUserPrincipalAsync(user), authenticationScheme: IdentityConstants.BearerScheme);
    }

    private static async Task<IResult> GetProfileAsync(ClaimsPrincipal principal, UserManager<ApplicationUser> users)
    {
        return await users.GetUserAsync(principal) is not { } user
            ? Results.NotFound()
            : Results.Ok(new
            {
                user.Email,
                user.DisplayName,
                Culture = user.PreferredCulture,
                IsAdmin = await users.IsInRoleAsync(user, "Admin"),
                user.TwoFactorEnabled
            });
    }

    private static async Task<IResult> SetCultureAsync(MobileCulture input, ClaimsPrincipal principal, IDbContextFactory<ApplicationDbContext> dbFactory, CancellationToken cancellationToken)
    {
        if (input.Culture is not ("en" or "fr" or "ar"))
        {
            return Error("UnsupportedLanguage");
        }

        await using var db = await dbFactory.CreateDbContextAsync(cancellationToken);
        await db.Users.Where(user => user.Id == UserId(principal))
            .ExecuteUpdateAsync(update => update.SetProperty(user => user.PreferredCulture, input.Culture), cancellationToken);
        return Results.NoContent();
    }

    private static async Task<IResult> GetCalendarAsync(MobileSearch input, IFlightSearchService search, IDbContextFactory<ApplicationDbContext> dbFactory, CancellationToken cancellationToken)
    {
        await using var db = await dbFactory.CreateDbContextAsync(cancellationToken);
        var (query, error) = await BuildQueryAsync(input with { Flexible = true }, db, cancellationToken);
        return error is not null
            ? Error(error)
            : await GuardProviderAsync(async () => Results.Ok(await search.GetMonthCalendarAsync(query!, cancellationToken)));
    }

    private static async Task<IResult> SearchAsync(MobileSearch input, IFlightSearchService search, IDbContextFactory<ApplicationDbContext> dbFactory, CancellationToken cancellationToken)
    {
        await using var db = await dbFactory.CreateDbContextAsync(cancellationToken);
        var (query, error) = await BuildQueryAsync(input with { Flexible = false }, db, cancellationToken);
        return error is not null
            ? Error(error)
            : await GuardProviderAsync(async () => Results.Ok(await search.SearchAsync(query!, cancellationToken)));
    }

    private static async Task<IResult> GetBookingLinksAsync(MobileBooking input, IFlightSearchService search, CancellationToken cancellationToken)
    {
        var currency = input.Currency?.Trim().ToUpperInvariant();
        return string.IsNullOrWhiteSpace(input.BookingToken) || input.BookingToken.Length > 8192 || !IsAirport(input.Origin) || !IsAirport(input.Destination)
            ? Results.BadRequest()
            : await GuardProviderAsync(async () => Results.Ok(await search.GetBookingLinksAsync(new BookingRequest(
                input.BookingToken, input.Origin, input.Destination, input.DepartDate, input.ReturnDate,
                new TripPassengers(Math.Clamp(input.Adults, 1, 9), Math.Clamp(input.Children, 0, 9), input.Cabin),
                currency is { Length: 3 } && currency.All(char.IsAsciiLetterUpper) ? currency : "MAD"), cancellationToken)));

        static bool IsAirport(string? code) => code is { Length: 3 } && code.All(char.IsAsciiLetterUpper);
    }

    private static async Task<IResult> GetAlertsAsync(ClaimsPrincipal principal, IDbContextFactory<ApplicationDbContext> dbFactory, CancellationToken cancellationToken)
    {
        await using var db = await dbFactory.CreateDbContextAsync(cancellationToken);
        var userId = UserId(principal);
        var alerts = await db.PriceAlerts.AsNoTracking()
            .Where(alert => alert.UserId == userId)
            .OrderByDescending(alert => alert.IsActive)
            .ThenByDescending(alert => alert.CreatedAt)
            .ToListAsync(cancellationToken);
        return Results.Ok(alerts.Select(ToResponse));
    }

    private static async Task<IResult> CreateAlertAsync(MobileAlert input, ClaimsPrincipal principal, IDbContextFactory<ApplicationDbContext> dbFactory, CancellationToken cancellationToken)
    {
        if (input.MaxPrice is null && input.MinPrice is null || input.MaxPrice is <= 0 or > 99_999_999 || input.MinPrice is <= 0 or > 99_999_999)
        {
            return Error("AlertTargetRequired");
        }

        if (input.MinPrice > input.MaxPrice)
        {
            return Error("AlertMinGreaterThanMax");
        }

        await using var db = await dbFactory.CreateDbContextAsync(cancellationToken);
        var (query, error) = await BuildQueryAsync(input.Search, db, cancellationToken);
        if (error is not null)
        {
            return Error(error);
        }

        var userId = UserId(principal);
        var (policyError, limit) = await AlertPolicy.ValidateAsync(db, userId, query!.FlexibleDates);
        if (policyError is not null)
        {
            return Results.Json(new { error = policyError, message = string.Format(UiText.T(policyError), limit) }, statusCode: StatusCodes.Status409Conflict);
        }

        var alert = new PriceAlert
        {
            UserId = userId,
            OriginType = query.OriginType,
            Origin = query.Origin,
            DestinationType = query.DestinationType,
            Destination = query.Destination,
            DepartFrom = query.DepartFrom,
            DepartTo = query.DepartTo,
            ReturnFrom = query.ReturnFrom,
            ReturnTo = query.ReturnTo,
            FlexibleDates = query.FlexibleDates,
            FlexibleYear = query.FlexibleYear,
            FlexibleMonth = query.FlexibleMonth,
            FlexibleStayDays = query.FlexibleStayDays,
            Adults = query.Adults,
            Children = query.Children,
            Cabin = query.Cabin,
            DirectOnly = query.DirectOnly,
            MaxStops = query.MaxStops,
            Currency = query.Currency,
            TargetMode = input.MaxPrice is null ? "Min" : "Max",
            TargetPrice = input.MaxPrice ?? input.MinPrice ?? 0,
            MaxTargetPrice = input.MaxPrice,
            MinTargetPrice = input.MinPrice
        };
        db.PriceAlerts.Add(alert);
        await db.SaveChangesAsync(cancellationToken);
        return Results.Ok(ToResponse(alert));
    }

    private static async Task<IResult> ToggleAlertAsync(int id, ClaimsPrincipal principal, IDbContextFactory<ApplicationDbContext> dbFactory, CancellationToken cancellationToken)
    {
        await using var db = await dbFactory.CreateDbContextAsync(cancellationToken);
        var userId = UserId(principal);
        var alert = await db.PriceAlerts.FirstOrDefaultAsync(item => item.Id == id && item.UserId == userId, cancellationToken);
        if (alert is null)
        {
            return Results.NotFound();
        }

        if (!alert.IsActive)
        {
            var (policyError, limit) = await AlertPolicy.ValidateAsync(db, userId, alert.FlexibleDates);
            if (policyError is not null)
            {
                return Results.Json(new { error = policyError, message = string.Format(UiText.T(policyError), limit) }, statusCode: StatusCodes.Status409Conflict);
            }
        }

        alert.IsActive = !alert.IsActive;
        await db.SaveChangesAsync(cancellationToken);
        return Results.Ok(ToResponse(alert));
    }

    private static async Task<IResult> DeleteAlertAsync(int id, ClaimsPrincipal principal, IDbContextFactory<ApplicationDbContext> dbFactory, CancellationToken cancellationToken)
    {
        await using var db = await dbFactory.CreateDbContextAsync(cancellationToken);
        var userId = UserId(principal);
        var deleted = await db.PriceAlerts.Where(item => item.Id == id && item.UserId == userId).ExecuteDeleteAsync(cancellationToken);
        return deleted == 0 ? Results.NotFound() : Results.NoContent();
    }

    private static async Task<IResult> RegisterDeviceAsync(MobileDeviceInput input, ClaimsPrincipal principal, IDbContextFactory<ApplicationDbContext> dbFactory, CancellationToken cancellationToken)
    {
        if (string.IsNullOrWhiteSpace(input.Token) || input.Token.Length > 512 || input.Platform is not ("android" or "ios"))
        {
            return Results.BadRequest();
        }

        // A phone belongs to whoever signed in last, so a shared device never receives someone else's alerts.
        await using var db = await dbFactory.CreateDbContextAsync(cancellationToken);
        var now = DateTimeOffset.UtcNow;
        await db.Database.ExecuteSqlInterpolatedAsync($"""
            INSERT INTO "MobileDevices" ("UserId", "Token", "Platform", "CreatedAt", "LastSeenAt")
            VALUES ({UserId(principal)}, {input.Token}, {input.Platform}, {now}, {now})
            ON CONFLICT ("Token") DO UPDATE
            SET "UserId" = excluded."UserId", "Platform" = excluded."Platform", "LastSeenAt" = excluded."LastSeenAt"
            """, cancellationToken);
        return Results.NoContent();
    }

    private static async Task<IResult> UnregisterDeviceAsync(MobileDeviceInput input, ClaimsPrincipal principal, IDbContextFactory<ApplicationDbContext> dbFactory, CancellationToken cancellationToken)
    {
        await using var db = await dbFactory.CreateDbContextAsync(cancellationToken);
        var userId = UserId(principal);
        await db.MobileDevices.Where(device => device.Token == input.Token && device.UserId == userId).ExecuteDeleteAsync(cancellationToken);
        return Results.NoContent();
    }

    private static async Task<IResult> SendTestPushAsync(ClaimsPrincipal principal, IPushSender pushSender, CancellationToken cancellationToken)
    {
        var message = new PushMessage("VeoFlights", UiText.T("TestPushBody"), new Dictionary<string, string> { ["type"] = "test" });
        var result = await pushSender.SendToUserAsync(UserId(principal), message, cancellationToken);
        return result.Status == PushStatus.Sent
            ? Results.NoContent()
            : Error(result.Status == PushStatus.NoDevices ? "PushNoDevices" : "PushFailed", StatusCodes.Status409Conflict);
    }

    private static async Task<(FlightSearchQuery? Query, string? Error)> BuildQueryAsync(MobileSearch input, ApplicationDbContext db, CancellationToken cancellationToken)
    {
        var originCode = input.OriginCode?.Trim().ToUpperInvariant() ?? "";
        var destinationCode = input.DestinationCode?.Trim().ToUpperInvariant() ?? "";
        var known = await db.FlightLocations.AsNoTracking()
            .Where(location => location.Type == input.OriginType && location.Code == originCode ||
                location.Type == input.DestinationType && location.Code == destinationCode)
            .Select(location => new { location.Type, location.Code })
            .ToListAsync(cancellationToken);
        if (!known.Any(location => location.Type == input.OriginType && location.Code == originCode) ||
            !known.Any(location => location.Type == input.DestinationType && location.Code == destinationCode))
        {
            return (null, "ChooseSuggestedLocation");
        }

        var today = DateOnly.FromDateTime(DateTime.Today);
        DateOnly depart;
        DateOnly? returnDate;
        int? stayDays = null;
        if (input.Flexible)
        {
            if (input.Month is not (>= 1 and <= 12) || input.Year is not { } year || year < today.Year || year > today.Year + 1 ||
                new DateOnly(year, input.Month.Value, 1).AddMonths(1) <= today)
            {
                return (null, "FlexibleDateInvalid");
            }

            depart = new DateOnly(year, input.Month.Value, 1);
            depart = depart < today ? today : depart;
            stayDays = input.RoundTrip ? Math.Clamp(input.StayDays ?? 7, 1, 60) : null;
            returnDate = stayDays is { } days ? depart.AddDays(days) : null;
        }
        else
        {
            if (input.DepartDate is not { } date || date < today)
            {
                return (null, "DepartDatePast");
            }

            if (input.RoundTrip && (input.ReturnDate is null || input.ReturnDate < date))
            {
                return (null, "ReturnBeforeDeparture");
            }

            depart = date;
            returnDate = input.RoundTrip ? input.ReturnDate : null;
        }

        var currency = input.Currency?.Trim().ToUpperInvariant();
        return (new FlightSearchQuery(
            input.OriginType, originCode, input.DestinationType, destinationCode,
            depart, depart, returnDate, returnDate,
            input.Flexible,
            input.Flexible ? input.Year : null,
            input.Flexible ? input.Month : null,
            null,
            stayDays,
            Math.Clamp(input.Adults, 1, 9),
            Math.Clamp(input.Children, 0, 9),
            0,
            input.Cabin,
            input.MaxStops == 0,
            input.MaxStops is { } stops ? Math.Clamp(stops, 0, 2) : null,
            0,
            null, null, null, null,
            currency is { Length: 3 } && currency.All(char.IsAsciiLetterUpper) ? currency : "MAD"), null);
    }

    private static async Task<IResult> GuardProviderAsync(Func<Task<IResult>> action)
    {
        try
        {
            return await action();
        }
        catch (FlightSearchUnavailableException ex)
        {
            return Error(ex.Reason == FlightSearchFailureReason.NotConfigured ? "ProviderNotConfigured" : "ProviderUnavailable", StatusCodes.Status503ServiceUnavailable);
        }
    }

    private static object ToResponse(PriceAlert alert) => new
    {
        alert.Id,
        alert.Origin,
        alert.Destination,
        alert.DepartFrom,
        alert.ReturnFrom,
        alert.FlexibleDates,
        alert.FlexibleYear,
        alert.FlexibleMonth,
        alert.FlexibleStayDays,
        alert.Adults,
        alert.Children,
        Cabin = alert.Cabin.ToString(),
        alert.MaxStops,
        alert.Currency,
        MaxPrice = alert.EffectiveMaxTarget,
        MinPrice = alert.EffectiveMinTarget,
        alert.IsActive,
        alert.LastCheckedAt,
        alert.LastObservedPrice,
        alert.LastMatchedAt
    };

    private static string UserId(ClaimsPrincipal principal) => principal.FindFirstValue(ClaimTypes.NameIdentifier)!;

    internal static IResult Error(string key, int statusCode = StatusCodes.Status400BadRequest) =>
        Results.Json(new { error = key, message = UiText.T(key) }, statusCode: statusCode);
}

public sealed record MobileLogin(string Email, string Password, string? TwoFactorCode);
public sealed record MobileRefresh(string RefreshToken);
public sealed record MobileCulture(string Culture);
public sealed record MobileDeviceInput(string Token, string Platform);
public sealed record MobileAlert(MobileSearch Search, decimal? MaxPrice, decimal? MinPrice);

public sealed record MobileBooking(
    string BookingToken,
    string Origin,
    string Destination,
    DateOnly DepartDate,
    DateOnly? ReturnDate,
    int Adults,
    int Children,
    [property: JsonConverter(typeof(JsonStringEnumConverter<CabinClass>))] CabinClass Cabin,
    string? Currency);

public sealed record MobileSearch(
    [property: JsonConverter(typeof(JsonStringEnumConverter<LocationType>))] LocationType OriginType,
    string OriginCode,
    [property: JsonConverter(typeof(JsonStringEnumConverter<LocationType>))] LocationType DestinationType,
    string DestinationCode,
    bool RoundTrip,
    bool Flexible,
    DateOnly? DepartDate,
    DateOnly? ReturnDate,
    int? Year,
    int? Month,
    int? StayDays,
    int Adults,
    int Children,
    [property: JsonConverter(typeof(JsonStringEnumConverter<CabinClass>))] CabinClass Cabin,
    int? MaxStops,
    string? Currency);
