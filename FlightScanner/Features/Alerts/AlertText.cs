using System.Globalization;
using FlightScanner.Features.Localization;

namespace FlightScanner.Features.Alerts;

/// <summary>Describes an alert in the current language.</summary>
public static class AlertText
{
    public static string Dates(PriceAlert alert)
    {
        var culture = CultureInfo.CurrentUICulture;
        if (!alert.FlexibleDates || alert.FlexibleMonth is not (>= 1 and <= 12) || alert.FlexibleYear is null)
        {
            var depart = alert.DepartFrom.ToString("d MMM yyyy", culture);
            return alert.ReturnFrom is { } back ? $"{depart} – {back.ToString("d MMM yyyy", culture)}" : depart;
        }

        var parts = new List<string>
        {
            new DateOnly(alert.FlexibleYear.Value, alert.FlexibleMonth.Value, 1).ToString("MMMM yyyy", culture),
            alert.FlexibleDepartureDay is { } day ? culture.DateTimeFormat.GetDayName(day) : UiText.T("AnyDay")
        };
        if (alert.ReturnFrom is not null)
        {
            parts.Add(string.Format(culture, UiText.T("StayNights"), alert.FlexibleStayDays ?? 1));
        }

        return string.Join(", ", parts);
    }

    /// <summary>Wrapped in a left-to-right isolate, because ≤ would otherwise be mirrored in Arabic.</summary>
    public static string Target(PriceAlert alert) => "\u2066" + TargetRange(alert) + "\u2069";

    private static string TargetRange(PriceAlert alert) => (alert.EffectiveMinTarget, alert.EffectiveMaxTarget) switch
    {
        ({ } min, { } max) => $"{Price(min)}–{Price(max)} {alert.Currency}",
        ({ } min, null) => $"≥ {Price(min)} {alert.Currency}",
        (null, { } max) => $"≤ {Price(max)} {alert.Currency}",
        _ => "–"
    };

    public static string LastPrice(PriceAlert alert) => alert.LastObservedPrice is { } price
        ? $"{Price(price)} {alert.Currency}"
        : UiText.T("NotChecked");

    private static string Price(decimal value) => value.ToString("N0", CultureInfo.CurrentCulture);
}
