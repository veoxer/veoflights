using FlightScanner.Data;
using FlightScanner.Features.Integrations;
using Microsoft.EntityFrameworkCore;

namespace FlightScanner.Features.Alerts;

public static class AlertPolicy
{
    /// <summary>Checks whether the user may have one more active alert under the limits set by the administrator.</summary>
    public static async Task<(string? ErrorKey, int Limit)> ValidateAsync(
        ApplicationDbContext db,
        string userId,
        bool flexibleDates)
    {
        var setting = await db.IntegrationSettings
            .AsNoTracking()
            .FirstOrDefaultAsync(item => item.Kind == IntegrationKind.AlertPolicy);
        var policy = setting is null
            ? new AlertPolicyOptions()
            : System.Text.Json.JsonSerializer.Deserialize<AlertPolicyOptions>(
                setting.SettingsJson,
                new System.Text.Json.JsonSerializerOptions(System.Text.Json.JsonSerializerDefaults.Web)) ?? new();

        if (policy.MaxAlertsPerUser <= 0 &&
            policy.MaxFlexibleAlertsPerUser <= 0 &&
            policy.MaxSpecificAlertsPerUser <= 0)
        {
            return (null, 0);
        }

        var activeAlerts = await db.PriceAlerts
            .AsNoTracking()
            .Where(alert => alert.UserId == userId && alert.IsActive)
            .Select(alert => alert.FlexibleDates)
            .ToListAsync();

        if (policy.MaxAlertsPerUser > 0 && activeAlerts.Count >= policy.MaxAlertsPerUser)
        {
            return ("ActiveAlertLimitReached", policy.MaxAlertsPerUser);
        }

        if (flexibleDates &&
            policy.MaxFlexibleAlertsPerUser > 0 &&
            activeAlerts.Count(alert => alert) >= policy.MaxFlexibleAlertsPerUser)
        {
            return ("ActiveFlexibleAlertLimitReached", policy.MaxFlexibleAlertsPerUser);
        }

        if (!flexibleDates &&
            policy.MaxSpecificAlertsPerUser > 0 &&
            activeAlerts.Count(alert => !alert) >= policy.MaxSpecificAlertsPerUser)
        {
            return ("ActiveSpecificAlertLimitReached", policy.MaxSpecificAlertsPerUser);
        }

        return (null, 0);
    }
}
