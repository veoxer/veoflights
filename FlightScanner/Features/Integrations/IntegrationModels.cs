using System.ComponentModel.DataAnnotations;

namespace FlightScanner.Features.Integrations;

public enum IntegrationKind
{
    FlightProvider = 0,
    Email = 1,
    WhatsApp = 2,
    // 3 was browser (VAPID) push, removed together with the PWA. Do not reuse the number.
    AlertPolicy = 4,
    Travelpayouts = 5,
    Firebase = 6
}

public sealed class IntegrationSetting
{
    public int Id { get; set; }
    public IntegrationKind Kind { get; set; }
    public bool Enabled { get; set; }
    public string SettingsJson { get; set; } = "{}";
    public DateTimeOffset UpdatedAt { get; set; } = DateTimeOffset.UtcNow;
}

/// <summary>A phone that receives push notifications for one signed-in user.</summary>
public sealed class MobileDevice
{
    public int Id { get; set; }
    [MaxLength(450)]
    public string UserId { get; set; } = "";
    [MaxLength(512)]
    public string Token { get; set; } = "";
    [MaxLength(16)]
    public string Platform { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset LastSeenAt { get; set; } = DateTimeOffset.UtcNow;
}

public sealed class FlightProviderOptions
{
    public string ProviderType { get; set; } = "SerpApi";
    public string EndpointUrl { get; set; } = "";
    public string HttpMethod { get; set; } = "POST";
    public string HeadersJson { get; set; } = "{}";
    public string BodyTemplate { get; set; } = "";
    public string PriceJsonPath { get; set; } = "$.offers[0].price";
    public string CurrencyJsonPath { get; set; } = "$.offers[0].currency";
    public string UrlJsonPath { get; set; } = "$.offers[0].url";
    public string SerpApiApiKey { get; set; } = "";
    public string SerpApiApiKeys { get; set; } = "";
    public int AlertScanIntervalMinutes { get; set; } = 180;
}

public sealed class TravelpayoutsOptions
{
    public string ApiToken { get; set; } = "";
}

public sealed class EmailOptions
{
    public string SmtpHost { get; set; } = "smtp.gmail.com";
    public int SmtpPort { get; set; } = 587;
    public bool UseStartTls { get; set; } = true;
    public string FromAddress { get; set; } = "";
    public string UserName { get; set; } = "";
    public string Password { get; set; } = "";
}

public sealed class WhatsAppOptions
{
    public string BaseUrl { get; set; } = "";
    public string SessionId { get; set; } = "";
    public string ApiKey { get; set; } = "";
    public string To { get; set; } = "";
}

public sealed class FirebaseOptions
{
    /// <summary>The service account key downloaded from the Firebase console, as JSON.</summary>
    public string ServiceAccountJson { get; set; } = "";
}

public sealed class AlertPolicyOptions
{
    public int MaxAlertsPerUser { get; set; }
    public int MaxFlexibleAlertsPerUser { get; set; }
    public int MaxSpecificAlertsPerUser { get; set; }
}
