using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using FirebaseAdmin;
using FirebaseAdmin.Messaging;
using FlightScanner.Data;
using FlightScanner.Features.Integrations;
using Google.Apis.Auth.OAuth2;
using Microsoft.EntityFrameworkCore;

namespace FlightScanner.Features.Notifications;

public sealed record PushMessage(string Title, string Body, IReadOnlyDictionary<string, string> Data);

public enum PushStatus { Sent, NoDevices, Failed }

public sealed record PushResult(PushStatus Status, string? Error = null);

public interface IPushSender
{
    Task<PushResult> SendToUserAsync(string userId, PushMessage message, CancellationToken cancellationToken = default);

    /// <summary>The Firebase project notifications are sent from, or null when no usable key is set.</summary>
    Task<string?> GetProjectIdAsync(CancellationToken cancellationToken = default);
}

/// <summary>Sends push notifications to the Android and iOS apps through Firebase Cloud Messaging.</summary>
public sealed class FirebasePushSender(
    IDbContextFactory<ApplicationDbContext> dbFactory,
    IConfiguration configuration,
    ILogger<FirebasePushSender> logger) : IPushSender
{
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);
    private static readonly Lock AppLock = new();

    public async Task<PushResult> SendToUserAsync(string userId, PushMessage message, CancellationToken cancellationToken = default)
    {
        await using var db = await dbFactory.CreateDbContextAsync(cancellationToken);
        var tokens = await db.MobileDevices.AsNoTracking()
            .Where(device => device.UserId == userId)
            .OrderByDescending(device => device.LastSeenAt)
            .Select(device => device.Token)
            .Take(500)
            .ToListAsync(cancellationToken);
        if (tokens.Count == 0)
        {
            return new PushResult(PushStatus.NoDevices);
        }

        var serviceAccount = await LoadServiceAccountAsync(db, cancellationToken);
        if (string.IsNullOrWhiteSpace(serviceAccount))
        {
            return new PushResult(PushStatus.Failed, "Firebase is not configured.");
        }

        try
        {
            var response = await FirebaseMessaging.GetMessaging(GetApp(serviceAccount)).SendEachForMulticastAsync(new MulticastMessage
            {
#pragma warning disable CS0618 // The Flutter plugin registers devices by token, not by installation id.
                Tokens = tokens,
#pragma warning restore CS0618
                Notification = new Notification { Title = message.Title, Body = message.Body },
                Data = message.Data,
                Android = new AndroidConfig
                {
                    Priority = Priority.High,
                    Notification = new AndroidNotification { ChannelId = "price_alerts" }
                },
                Apns = new ApnsConfig { Aps = new Aps { Sound = "default" } }
            }, cancellationToken);

            // The app was uninstalled or its token was replaced, so this address will never work again.
            var stale = response.Responses
                .Select((result, index) => (result, token: tokens[index]))
                .Where(item => item.result.Exception?.MessagingErrorCode == MessagingErrorCode.Unregistered)
                .Select(item => item.token)
                .ToList();
            if (stale.Count > 0)
            {
                await db.MobileDevices.Where(device => stale.Contains(device.Token)).ExecuteDeleteAsync(cancellationToken);
            }

            if (response.SuccessCount > 0)
            {
                return new PushResult(PushStatus.Sent);
            }

            return stale.Count == tokens.Count
                ? new PushResult(PushStatus.NoDevices)
                : new PushResult(PushStatus.Failed, response.Responses.Select(result => result.Exception?.Message).FirstOrDefault(error => error is not null));
        }
        catch (Exception ex) when (!cancellationToken.IsCancellationRequested)
        {
            logger.LogWarning(ex, "Push notification could not be sent to user {UserId}.", userId);
            return new PushResult(PushStatus.Failed, ex.Message);
        }
    }

    /// <summary>Returns an error message, or null when the text is a usable service account key.</summary>
    public static string? ValidateServiceAccount(string json)
    {
        try
        {
            using var document = JsonDocument.Parse(json);
            var root = document.RootElement;
            var complete = root.ValueKind == JsonValueKind.Object &&
                new[] { "project_id", "private_key", "client_email" }.All(name =>
                    root.TryGetProperty(name, out var value) && value.ValueKind == JsonValueKind.String && value.GetString() != "");
            if (!complete)
            {
                return "FirebaseKeyInvalid";
            }

            CredentialFactory.FromJson<ServiceAccountCredential>(json);
            return null;
        }
        catch (Exception)
        {
            return "FirebaseKeyInvalid";
        }
    }

    private static string DecodeBase64(string value)
    {
        try
        {
            return Encoding.UTF8.GetString(Convert.FromBase64String(value)).TrimStart('\uFEFF');
        }
        catch (FormatException)
        {
            return "";
        }
    }

    public async Task<string?> GetProjectIdAsync(CancellationToken cancellationToken = default)
    {
        await using var db = await dbFactory.CreateDbContextAsync(cancellationToken);
        var key = await LoadServiceAccountAsync(db, cancellationToken);
        if (key == "" || ValidateServiceAccount(key) is not null)
        {
            return null;
        }

        using var document = JsonDocument.Parse(key);
        return document.RootElement.GetProperty("project_id").GetString();
    }

    private async Task<string> LoadServiceAccountAsync(ApplicationDbContext db, CancellationToken cancellationToken)
    {
        var setting = await db.IntegrationSettings.AsNoTracking()
            .FirstOrDefaultAsync(item => item.Kind == IntegrationKind.Firebase, cancellationToken);
        var saved = setting is null ? null : JsonSerializer.Deserialize<FirebaseOptions>(setting.SettingsJson, JsonOptions)?.ServiceAccountJson;
        if (!string.IsNullOrWhiteSpace(saved))
        {
            return saved;
        }

        // Base64 is accepted because it survives being pasted in a one-line field, such as Portainer's.
        var configured = configuration["FIREBASE_SERVICE_ACCOUNT_JSON"]?.Trim();
        if (!string.IsNullOrEmpty(configured))
        {
            return configured.StartsWith('{') ? configured : DecodeBase64(configured);
        }

        var path = configuration["FIREBASE_SERVICE_ACCOUNT_PATH"];
        return !string.IsNullOrWhiteSpace(path) && File.Exists(path)
            ? await File.ReadAllTextAsync(path, cancellationToken)
            : "";
    }

    // One Firebase app per key, so replacing the key in the app takes effect without a restart.
    private static FirebaseApp GetApp(string serviceAccount)
    {
        var name = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(serviceAccount)))[..16];
        lock (AppLock)
        {
            return FirebaseApp.GetInstance(name) ?? FirebaseApp.Create(new AppOptions
            {
                Credential = CredentialFactory.FromJson<ServiceAccountCredential>(serviceAccount).ToGoogleCredential()
            }, name);
        }
    }
}
