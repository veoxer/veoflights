using System.Globalization;
using FlightScanner.Data;
using FlightScanner.Features.Flights;
using FlightScanner.Features.Notifications;
using Microsoft.EntityFrameworkCore;

namespace FlightScanner.Features.Alerts;

public interface INotificationDispatcher
{
    Task DispatchPriceMatchAsync(PriceAlert alert, FlightOffer offer, CancellationToken cancellationToken = default);
}

/// <summary>Tells the phones of an alert's owner that a fare matched.</summary>
public sealed class NotificationDispatcher(
    IDbContextFactory<ApplicationDbContext> dbFactory,
    IPushSender pushSender) : INotificationDispatcher
{
    public async Task DispatchPriceMatchAsync(PriceAlert alert, FlightOffer offer, CancellationToken cancellationToken = default)
    {
        var culture = alert.User?.PreferredCulture is "fr" or "ar" ? alert.User.PreferredCulture : "en";
        var message = new PushMessage(
            BuildTitle(alert, offer, culture),
            BuildBody(alert, offer, culture),
            new Dictionary<string, string> { ["type"] = "price_alert", ["alertId"] = alert.Id.ToString(CultureInfo.InvariantCulture) });
        var result = await pushSender.SendToUserAsync(alert.UserId, message, cancellationToken);

        // A user without the app installed is not a failed delivery.
        if (result.Status == PushStatus.NoDevices)
        {
            return;
        }

        await using var db = await dbFactory.CreateDbContextAsync(cancellationToken);
        db.NotificationAttempts.Add(new NotificationAttempt
        {
            PriceAlertId = alert.Id,
            Channel = "Push",
            Recipient = alert.UserId,
            Subject = message.Title,
            Body = message.Body,
            Succeeded = result.Status == PushStatus.Sent,
            Error = result.Error
        });
        await db.SaveChangesAsync(cancellationToken);
    }

    private static string BuildTitle(PriceAlert alert, FlightOffer offer, string culture)
    {
        var price = $"{offer.Price:0.##} {offer.Currency}";
        return Text(culture,
            $"Flight alert: {alert.Origin} to {alert.Destination} at {price}",
            $"Alerte vol : {alert.Origin} vers {alert.Destination} à {price}",
            $"تنبيه رحلة: {alert.Origin} إلى {alert.Destination} بسعر {price}");
    }

    private static string BuildBody(PriceAlert alert, FlightOffer offer, string culture)
    {
        var dates = offer.ReturnDate is { } returnDate
            ? $"{FormatDate(offer.DepartDate)} – {FormatDate(returnDate)}"
            : FormatDate(offer.DepartDate);
        var stops = offer.Stops <= 0
            ? Text(culture, "Direct", "Direct", "مباشر")
            : string.Format(CultureInfo.InvariantCulture, Text(culture, "{0} stop(s)", "{0} escale(s)", "{0} توقف"), offer.Stops);
        return $"{dates} · {offer.Airline} · {stops}\n{Text(culture, "Your target", "Votre objectif", "السعر المستهدف")}: {TargetText(alert, culture)}\n{Text(culture, "Tap to keep or turn off this alert.", "Touchez pour garder ou désactiver cette alerte.", "اضغط لإبقاء هذا التنبيه أو إيقافه.")}";
    }

    private static string TargetText(PriceAlert alert, string culture)
    {
        var parts = new List<string>();
        if (alert.EffectiveMaxTarget is { } max)
        {
            parts.Add($"{Text(culture, "under", "sous", "أقل من")} {max:0.##} {alert.Currency}");
        }

        if (alert.EffectiveMinTarget is { } min)
        {
            parts.Add($"{Text(culture, "over", "au-dessus de", "أكثر من")} {min:0.##} {alert.Currency}");
        }

        return string.Join(" / ", parts);
    }

    private static string FormatDate(DateOnly date) => date.ToString("dd/MM/yyyy", CultureInfo.InvariantCulture);

    private static string Text(string culture, string en, string fr, string ar) => culture switch
    {
        "fr" => fr,
        "ar" => ar,
        _ => en
    };
}
