using System.Net.Mail;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using FlightScanner.Data;
using FlightScanner.Features.Notifications;
using FlightScanner.Features.Setup;
using Microsoft.AspNetCore.Identity;
using Microsoft.Extensions.Caching.Memory;

namespace FlightScanner.Features.Mobile;

/// <summary>Creating an account, and what users can change on their own one.</summary>
public static class AccountApi
{
    private const int MaxCodeAttempts = 5;
    private static readonly TimeSpan CodeLifetime = TimeSpan.FromMinutes(15);
    private static readonly SemaphoreSlim FirstAccountLock = new(1, 1);

    public static void Map(RouteGroupBuilder auth, RouteGroupBuilder api)
    {
        auth.MapPost("/register", RegisterAsync);
        auth.MapPost("/password/forgot", ForgotPasswordAsync);
        auth.MapPost("/password/reset", ResetPasswordAsync);
        api.MapPost("/me/password", ChangePasswordAsync);
        api.MapPost("/me/two-factor/disable", DisableTwoFactorAsync);
        api.MapPost("/me/delete", DeleteAccountAsync);
    }

    private static async Task<IResult> RegisterAsync(
        MobileRegistration input, UserManager<ApplicationUser> users, SignInManager<ApplicationUser> signIn, SetupState setup)
    {
        await FirstAccountLock.WaitAsync();
        try
        {
            // The first account of a new server is its administrator.
            var isFirst = !await setup.IsCompleteAsync();
            var (user, error) = await CreateUserAsync(users, input.DisplayName, input.Email, input.Password, isFirst);
            if (user is null)
            {
                return error!;
            }

            if (isFirst)
            {
                await setup.MarkCompleteAsync();
            }

            return await SignInAsync(signIn, user);
        }
        finally
        {
            FirstAccountLock.Release();
        }
    }

    internal static async Task<(ApplicationUser? User, IResult? Error)> CreateUserAsync(
        UserManager<ApplicationUser> users, string? displayName, string? email, string? password, bool admin)
    {
        email = email?.Trim() ?? "";
        if (!MailAddress.TryCreate(email, out var address) || address.Address != email)
        {
            return (null, MobileApi.Error("EmailRequired"));
        }

        var user = new ApplicationUser
        {
            UserName = email,
            Email = email,
            DisplayName = string.IsNullOrWhiteSpace(displayName) ? null : displayName.Trim(),
            PreferredCulture = System.Globalization.CultureInfo.CurrentUICulture.TwoLetterISOLanguageName
        };
        var result = await users.CreateAsync(user, password ?? "");
        if (!result.Succeeded)
        {
            return (null, IdentityError(result));
        }

        await users.AddToRolesAsync(user, admin ? ["User", "Admin"] : ["User"]);
        return (user, null);
    }

    private static async Task<IResult> ForgotPasswordAsync(
        MobileEmail input, UserManager<ApplicationUser> users, AccountMailer mailer, IMemoryCache cache, CancellationToken cancellationToken)
    {
        if (!await mailer.IsConfiguredAsync(cancellationToken))
        {
            return MobileApi.Error("EmailNotConfigured", StatusCodes.Status503ServiceUnavailable);
        }

        // The answer is the same for unknown addresses, so it does not reveal who has an account.
        var user = await users.FindByEmailAsync(input.Email?.Trim() ?? "");
        if (user is null || cache.TryGetValue($"reset-sent:{user.Id}", out _))
        {
            return Results.NoContent();
        }

        var code = RandomNumberGenerator.GetInt32(100_000_000).ToString("D8", System.Globalization.CultureInfo.InvariantCulture);
        cache.Set($"reset-sent:{user.Id}", true, TimeSpan.FromMinutes(1));
        cache.Set($"reset:{user.Id}", new ResetCode(Hash(code)), CodeLifetime);
        mailer.SendResetCodeInBackground(user, code);
        return Results.NoContent();
    }

    private static async Task<IResult> ResetPasswordAsync(MobilePasswordReset input, UserManager<ApplicationUser> users, IMemoryCache cache)
    {
        var user = await users.FindByEmailAsync(input.Email?.Trim() ?? "");
        if (user is null || !cache.TryGetValue<ResetCode>($"reset:{user.Id}", out var saved) || saved is null ||
            Interlocked.Increment(ref saved.Attempts) > MaxCodeAttempts ||
            !CryptographicOperations.FixedTimeEquals(saved.Hash, Hash(input.Code?.Trim() ?? "")))
        {
            return MobileApi.Error("ResetCodeInvalid");
        }

        var result = await users.ResetPasswordAsync(user, await users.GeneratePasswordResetTokenAsync(user), input.Password ?? "");
        if (!result.Succeeded)
        {
            // The code was right, so a password that is too weak does not use up an attempt.
            Interlocked.Decrement(ref saved.Attempts);
            return IdentityError(result);
        }

        cache.Remove($"reset:{user.Id}");
        // An administrator's lock has no end date in sight; only the short one for wrong passwords is lifted.
        if (user.LockoutEnd < DateTimeOffset.UtcNow.AddDays(1))
        {
            await users.SetLockoutEndDateAsync(user, null);
        }

        return Results.NoContent();
    }

    private static async Task<IResult> ChangePasswordAsync(
        MobilePasswordChange input, ClaimsPrincipal principal, UserManager<ApplicationUser> users, SignInManager<ApplicationUser> signIn)
    {
        if (await users.GetUserAsync(principal) is not { } user)
        {
            return Results.NotFound();
        }

        var result = await users.ChangePasswordAsync(user, input.CurrentPassword ?? "", input.NewPassword ?? "");
        // Other phones are signed out, so this one gets new tokens.
        return result.Succeeded ? await SignInAsync(signIn, user) : IdentityError(result);
    }

    private static async Task<IResult> DisableTwoFactorAsync(
        MobilePassword input, ClaimsPrincipal principal, UserManager<ApplicationUser> users, SignInManager<ApplicationUser> signIn)
    {
        if (await users.GetUserAsync(principal) is not { } user || !await users.CheckPasswordAsync(user, input.Password ?? ""))
        {
            return MobileApi.Error("WrongPassword");
        }

        await users.SetTwoFactorEnabledAsync(user, false);
        return await SignInAsync(signIn, user);
    }

    private static async Task<IResult> DeleteAccountAsync(MobilePassword input, ClaimsPrincipal principal, UserManager<ApplicationUser> users)
    {
        if (await users.GetUserAsync(principal) is not { } user || !await users.CheckPasswordAsync(user, input.Password ?? ""))
        {
            return MobileApi.Error("WrongPassword");
        }

        if (await users.IsInRoleAsync(user, "Admin") && (await users.GetUsersInRoleAsync("Admin")).Count == 1)
        {
            return MobileApi.Error("LastAdmin");
        }

        var result = await users.DeleteAsync(user);
        return result.Succeeded ? Results.NoContent() : IdentityError(result);
    }

    /// <summary>With the bearer scheme, signing in writes the access and refresh tokens to the response.</summary>
    private static async Task<IResult> SignInAsync(SignInManager<ApplicationUser> signIn, ApplicationUser user) =>
        Results.SignIn(await signIn.CreateUserPrincipalAsync(user), authenticationScheme: IdentityConstants.BearerScheme);

    private static IResult IdentityError(IdentityResult result) => Results.Json(
        new
        {
            error = result.Errors.First().Code,
            // The email is also the user name, so a duplicate is reported twice.
            message = string.Join(" ", result.Errors.Where(error => error.Code != nameof(IdentityErrorDescriber.DuplicateUserName)).Select(error => error.Description))
        },
        statusCode: StatusCodes.Status400BadRequest);

    private static byte[] Hash(string code) => SHA256.HashData(Encoding.UTF8.GetBytes(code));

    private sealed class ResetCode(byte[] hash)
    {
        public readonly byte[] Hash = hash;
        public int Attempts;
    }
}

public sealed record MobileRegistration(string? DisplayName, string? Email, string? Password);
public sealed record MobileEmail(string? Email);
public sealed record MobilePassword(string? Password);
public sealed record MobilePasswordReset(string? Email, string? Code, string? Password);
public sealed record MobilePasswordChange(string? CurrentPassword, string? NewPassword);
