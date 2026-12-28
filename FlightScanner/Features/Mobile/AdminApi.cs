using System.Net.Mail;
using System.Security.Claims;
using FlightScanner.Data;
using FlightScanner.Features.Alerts;
using FlightScanner.Features.Flights;
using FlightScanner.Features.Integrations;
using FlightScanner.Features.Notifications;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;

namespace FlightScanner.Features.Mobile;

/// <summary>Server settings and users, for administrators. Saved keys and passwords are never sent back.</summary>
public static class AdminApi
{
    public static void Map(RouteGroupBuilder api)
    {
        var admin = api.MapGroup("/admin").AddEndpointFilter(RequireAdminAsync);
        admin.MapGet("/settings", GetSettingsAsync);
        admin.MapPut("/flights", SaveFlightsAsync);
        admin.MapGet("/flights/keys", GetKeysAsync);
        admin.MapPost("/flights/keys", AddKeysAsync);
        admin.MapDelete("/flights/keys/{id}", DeleteKeyAsync);
        admin.MapPut("/travelpayouts", SaveTravelpayoutsAsync);
        admin.MapPut("/firebase", SaveFirebaseAsync);
        admin.MapPut("/email", SaveEmailAsync);
        admin.MapPut("/limits", SaveLimitsAsync);
        admin.MapGet("/users", GetUsersAsync);
        admin.MapPost("/users", CreateUserAsync);
        admin.MapPut("/users/{id}", UpdateUserAsync);
    }

    /// <summary>Asks the database instead of the token, so a removed administrator loses access at once.</summary>
    private static async ValueTask<object?> RequireAdminAsync(EndpointFilterInvocationContext context, EndpointFilterDelegate next)
    {
        var users = context.HttpContext.RequestServices.GetRequiredService<UserManager<ApplicationUser>>();
        return await users.GetUserAsync(context.HttpContext.User) is { } user &&
            !await users.IsLockedOutAsync(user) && await users.IsInRoleAsync(user, "Admin")
                ? await next(context)
                : MobileApi.Error("AdminOnly", StatusCodes.Status403Forbidden);
    }

    private static async Task<IResult> GetSettingsAsync(
        ApplicationDbContext db, IConfiguration configuration, IPushSender push, CancellationToken cancellationToken)
    {
        var (flights, flightsEnabled) = await db.ReadSettingAsync<FlightProviderOptions>(IntegrationKind.FlightProvider, cancellationToken);
        var (travelpayouts, _) = await db.ReadSettingAsync<TravelpayoutsOptions>(IntegrationKind.Travelpayouts, cancellationToken);
        var (limits, _) = await db.ReadSettingAsync<AlertPolicyOptions>(IntegrationKind.AlertPolicy, cancellationToken);
        var email = await ReadEmailAsync(db, configuration, cancellationToken);
        return Results.Ok(new
        {
            Flights = new { Enabled = flightsEnabled, ScanMinutes = AlertScanOptions.NormalizeMinutes(flights.AlertScanIntervalMinutes) },
            TravelpayoutsSaved = travelpayouts.ApiToken != "",
            FirebaseProject = await push.GetProjectIdAsync(cancellationToken),
            Email = new { email.SmtpHost, email.SmtpPort, email.UseStartTls, email.FromAddress, email.UserName, PasswordSaved = email.Password != "" },
            Limits = limits
        });
    }

    private static async Task<IResult> SaveFlightsAsync(FlightsInput input, ApplicationDbContext db, CancellationToken cancellationToken)
    {
        var (options, _) = await db.ReadSettingAsync<FlightProviderOptions>(IntegrationKind.FlightProvider, cancellationToken);
        options.AlertScanIntervalMinutes = AlertScanOptions.NormalizeMinutes(input.ScanMinutes);
        await db.SaveSettingAsync(IntegrationKind.FlightProvider, options, input.Enabled, cancellationToken);
        return Results.NoContent();
    }

    private static async Task<IResult> GetKeysAsync(IFlightSearchService flights, CancellationToken cancellationToken) =>
        Results.Ok(await flights.GetQuotaAsync(cancellationToken));

    private static Task<IResult> AddKeysAsync(KeysInput input, ApplicationDbContext db, CancellationToken cancellationToken)
    {
        var added = FlightSearchService.SplitKeys(input.Keys);
        return added.Count == 0 || added.Any(key => key.Length > 128 || !key.All(char.IsAsciiLetterOrDigit))
            ? Task.FromResult(MobileApi.Error("ApiKeyInvalid"))
            : ChangeKeysAsync(db, keys => keys.Union(added), cancellationToken);
    }

    private static Task<IResult> DeleteKeyAsync(string id, ApplicationDbContext db, CancellationToken cancellationToken) =>
        ChangeKeysAsync(db, keys => keys.Where(key => FlightSearchService.KeyId(key) != id), cancellationToken);

    private static async Task<IResult> ChangeKeysAsync(
        ApplicationDbContext db, Func<IEnumerable<string>, IEnumerable<string>> change, CancellationToken cancellationToken)
    {
        var (options, enabled) = await db.ReadSettingAsync<FlightProviderOptions>(IntegrationKind.FlightProvider, cancellationToken);
        var keys = change(FlightSearchService.GetSerpApiApiKeys(options)).ToList();
        options.ProviderType = "SerpApi";
        options.SerpApiApiKeys = string.Join('\n', keys);
        options.SerpApiApiKey = keys.FirstOrDefault() ?? "";
        await db.SaveSettingAsync(IntegrationKind.FlightProvider, options, enabled, cancellationToken);
        return Results.NoContent();
    }

    private static async Task<IResult> SaveTravelpayoutsAsync(SecretInput input, ApplicationDbContext db, CancellationToken cancellationToken)
    {
        var token = input.Value?.Trim() ?? "";
        if (token.Length > 512)
        {
            return MobileApi.Error("ApiKeyInvalid");
        }

        await db.SaveSettingAsync(IntegrationKind.Travelpayouts, new TravelpayoutsOptions { ApiToken = token }, token != "", cancellationToken);
        return Results.NoContent();
    }

    private static async Task<IResult> SaveFirebaseAsync(SecretInput input, ApplicationDbContext db, CancellationToken cancellationToken)
    {
        var key = input.Value?.Trim() ?? "";
        if (key != "" && FirebasePushSender.ValidateServiceAccount(key) is { } error)
        {
            return MobileApi.Error(error);
        }

        await db.SaveSettingAsync(IntegrationKind.Firebase, new FirebaseOptions { ServiceAccountJson = key }, true, cancellationToken);
        return Results.NoContent();
    }

    private static async Task<IResult> SaveEmailAsync(
        EmailInput input, ApplicationDbContext db, IConfiguration configuration, CancellationToken cancellationToken)
    {
        if (string.IsNullOrWhiteSpace(input.SmtpHost) || input.SmtpPort is < 1 or > 65535 || !MailAddress.TryCreate(input.FromAddress, out _))
        {
            return MobileApi.Error("EmailSettingsInvalid");
        }

        var saved = await ReadEmailAsync(db, configuration, cancellationToken);
        await db.SaveSettingAsync(IntegrationKind.Email, new EmailOptions
        {
            SmtpHost = input.SmtpHost.Trim(),
            SmtpPort = input.SmtpPort,
            UseStartTls = input.UseStartTls,
            FromAddress = input.FromAddress!.Trim(),
            UserName = input.UserName?.Trim() ?? "",
            Password = string.IsNullOrEmpty(input.Password) ? saved.Password : input.Password.Trim()
        }, true, cancellationToken);
        return Results.NoContent();
    }

    private static async Task<IResult> SaveLimitsAsync(AlertPolicyOptions input, ApplicationDbContext db, CancellationToken cancellationToken)
    {
        input.MaxAlertsPerUser = Math.Max(0, input.MaxAlertsPerUser);
        input.MaxFlexibleAlertsPerUser = Math.Max(0, input.MaxFlexibleAlertsPerUser);
        input.MaxSpecificAlertsPerUser = Math.Max(0, input.MaxSpecificAlertsPerUser);
        await db.SaveSettingAsync(IntegrationKind.AlertPolicy, input, true, cancellationToken);
        return Results.NoContent();
    }

    private static async Task<IResult> GetUsersAsync(ApplicationDbContext db, ClaimsPrincipal principal, CancellationToken cancellationToken)
    {
        var self = principal.FindFirstValue(ClaimTypes.NameIdentifier);
        var admins = await (from link in db.UserRoles
                            join role in db.Roles on link.RoleId equals role.Id
                            where role.Name == "Admin"
                            select link.UserId).ToHashSetAsync(cancellationToken);
        var users = await db.Users.AsNoTracking().OrderBy(user => user.Email).ToListAsync(cancellationToken);
        return Results.Ok(users.Select(user => new
        {
            user.Id,
            user.Email,
            user.DisplayName,
            IsAdmin = admins.Contains(user.Id),
            IsLocked = user.LockoutEnd > DateTimeOffset.UtcNow,
            IsSelf = user.Id == self
        }));
    }

    private static async Task<IResult> CreateUserAsync(NewUserInput input, UserManager<ApplicationUser> users)
    {
        var (_, error) = await AccountApi.CreateUserAsync(users, input.DisplayName, input.Email, input.Password, input.IsAdmin);
        return error ?? Results.NoContent();
    }

    private static async Task<IResult> UpdateUserAsync(string id, UserChange input, ClaimsPrincipal principal, UserManager<ApplicationUser> users)
    {
        if (await users.FindByIdAsync(id) is not { } user)
        {
            return Results.NotFound();
        }

        // Otherwise the last administrator could lock everyone out of these settings.
        if (user.Id == users.GetUserId(principal))
        {
            return MobileApi.Error("CannotChangeSelf");
        }

        if (input.IsAdmin is { } admin && admin != await users.IsInRoleAsync(user, "Admin"))
        {
            await (admin ? users.AddToRoleAsync(user, "Admin") : users.RemoveFromRoleAsync(user, "Admin"));
        }

        if (input.IsLocked is { } locked)
        {
            await users.SetLockoutEnabledAsync(user, true);
            await users.SetLockoutEndDateAsync(user, locked ? DateTimeOffset.UtcNow.AddYears(100) : null);
        }

        return Results.NoContent();
    }

    private static async Task<EmailOptions> ReadEmailAsync(ApplicationDbContext db, IConfiguration configuration, CancellationToken cancellationToken) =>
        EmailOptionsResolver.MergeWithConfigurationFallback(
            await db.IntegrationSettings.AsNoTracking().Where(item => item.Kind == IntegrationKind.Email)
                .Select(item => item.SettingsJson).FirstOrDefaultAsync(cancellationToken),
            configuration);

    private sealed record FlightsInput(bool Enabled, int ScanMinutes);
    private sealed record KeysInput(string? Keys);
    private sealed record SecretInput(string? Value);
    private sealed record EmailInput(string? SmtpHost, int SmtpPort, bool UseStartTls, string? FromAddress, string? UserName, string? Password);
    private sealed record NewUserInput(string? DisplayName, string? Email, string? Password, bool IsAdmin);
    private sealed record UserChange(bool? IsAdmin, bool? IsLocked);
}
