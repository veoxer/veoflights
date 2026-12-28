using System.Text.Json;
using FlightScanner.Data;
using Microsoft.EntityFrameworkCore;

namespace FlightScanner.Features.Integrations;

/// <summary>Reads and writes the settings an administrator can change.</summary>
public static class IntegrationStore
{
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);

    public static async Task<(T Options, bool Enabled)> ReadSettingAsync<T>(
        this ApplicationDbContext db, IntegrationKind kind, CancellationToken cancellationToken = default) where T : new()
    {
        var setting = await db.IntegrationSettings.AsNoTracking().FirstOrDefaultAsync(item => item.Kind == kind, cancellationToken);
        return setting is null
            ? (new T(), false)
            : (JsonSerializer.Deserialize<T>(setting.SettingsJson, JsonOptions) ?? new T(), setting.Enabled);
    }

    public static async Task SaveSettingAsync<T>(
        this ApplicationDbContext db, IntegrationKind kind, T options, bool enabled = true, CancellationToken cancellationToken = default)
    {
        var setting = await db.IntegrationSettings.FirstOrDefaultAsync(item => item.Kind == kind, cancellationToken);
        if (setting is null)
        {
            setting = new IntegrationSetting { Kind = kind };
            db.IntegrationSettings.Add(setting);
        }

        setting.Enabled = enabled;
        setting.SettingsJson = JsonSerializer.Serialize(options, JsonOptions);
        setting.UpdatedAt = DateTimeOffset.UtcNow;
        await db.SaveChangesAsync(cancellationToken);
    }
}
