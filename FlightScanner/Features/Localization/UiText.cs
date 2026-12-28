using System.Globalization;

namespace FlightScanner.Features.Localization;

public static class UiText
{
    private static readonly Dictionary<string, Dictionary<string, string>> Values = new(StringComparer.OrdinalIgnoreCase)
    {
        ["en"] = new(StringComparer.OrdinalIgnoreCase)
        {
            ["InvalidLogin"] = "Wrong email or password.",
            ["EmailRequired"] = "Enter a valid email address.",
            ["EmailNotConfigured"] = "This server cannot send emails yet. Ask an administrator.",
            ["ResetCodeInvalid"] = "That code is wrong or has expired. Request a new one.",
            ["WrongPassword"] = "That password is not correct.",
            ["LastAdmin"] = "You are the only administrator. Make someone else an administrator first.",
            ["AdminOnly"] = "Only administrators can do this.",
            ["ApiKeyInvalid"] = "That does not look like a valid key.",
            ["EmailSettingsInvalid"] = "Enter the mail server, its port and a valid sender address.",
            ["CannotChangeSelf"] = "You cannot change your own access.",
            ["EmailResetIntro"] = "Enter this code in the app to choose a new password. It works for 15 minutes.",
            ["Search"] = "Search",
            ["Airport"] = "Airport",
            ["City"] = "City",
            ["Continent"] = "Continent",
            ["Country"] = "Country",
            ["Return"] = "Return",
            ["Adults"] = "Adults",
            ["Children"] = "Children",
            ["Currency"] = "Currency",
            ["Stops"] = "stops",
            ["ProviderUnavailable"] = "Flight search is unavailable right now. Please try again later.",
            ["ProviderNotConfigured"] = "Live flight search is not configured. Ask an administrator to check the flight provider settings.",
            ["ReturnBeforeDeparture"] = "Return date must be on or after the departure date.",
            ["LoginExpired"] = "Login expired. Please sign in again.",
            ["FlexibleDateInvalid"] = "Choose a month to search.",
            ["ChooseSuggestedLocation"] = "Choose a suggested location.",
            ["DepartDatePast"] = "Depart date cannot be earlier than today.",
            ["Layover"] = "Layover",
            ["Overnight"] = "Overnight",
            ["PriceAlerts"] = "Price alerts",
            ["Admin"] = "Admin",
            ["User"] = "User",
            ["Provider"] = "Provider",
            ["AlertTargetRequired"] = "Enter a max fare, min fare, or both before saving an alert.",
            ["FlexibleDates"] = "Whole month",
            ["SetupComplete"] = "Setup is already complete.",
            ["EmailResetSubject"] = "Reset your VeoFlights password",
            ["EmailResetTitle"] = "Reset your password",
            ["EmailIgnoreNote"] = "If you did not request this, you can safely ignore this email.",
            ["PasswordTooShort"] = "Passwords must be at least {0} characters.",
            ["PasswordRequiresUniqueChars"] = "Passwords must use at least {0} different characters.",
            ["PasswordRequiresNonAlphanumeric"] = "Passwords must contain at least one symbol.",
            ["PasswordRequiresDigit"] = "Passwords must contain at least one digit.",
            ["PasswordRequiresLower"] = "Passwords must contain at least one lowercase letter.",
            ["PasswordRequiresUpper"] = "Passwords must contain at least one uppercase letter.",
            ["DuplicateEmail"] = "Email '{0}' is already taken.",
            ["DuplicateUserName"] = "Username '{0}' is already taken.",
            ["InvalidEmail"] = "Email '{0}' is invalid.",
            ["ActiveAlertLimitReached"] = "You can only have {0} active alerts at a time.",
            ["ActiveFlexibleAlertLimitReached"] = "You can only have {0} active flexible-date alerts at a time.",
            ["ActiveSpecificAlertLimitReached"] = "You can only have {0} active specific-date alerts at a time.",
            ["AlertMinGreaterThanMax"] = "Minimum fare cannot be greater than maximum fare.",
            ["Direct"] = "Direct",
            ["FirebaseKeyInvalid"] = "That is not a valid Firebase service account key. Paste the full JSON file.",
            ["TestPushBody"] = "Notifications are working on this device.",
            ["PushNoDevices"] = "No device is registered. Sign in to the mobile app and allow notifications first.",
            ["PushFailed"] = "Firebase did not accept the notification. Check the service account key.",
            ["TwoFactorRequired"] = "Enter the code from your authenticator app.",
            ["LockedOut"] = "Too many failed attempts. Try again in a few minutes.",
            ["UnsupportedLanguage"] = "That language is not supported."
        },
        ["fr"] = new(StringComparer.OrdinalIgnoreCase)
        {
            ["InvalidLogin"] = "E-mail ou mot de passe incorrect.",
            ["EmailRequired"] = "Entrez une adresse e-mail valide.",
            ["EmailNotConfigured"] = "Ce serveur ne peut pas encore envoyer d’e-mails. Contactez un administrateur.",
            ["ResetCodeInvalid"] = "Ce code est incorrect ou a expiré. Demandez-en un nouveau.",
            ["WrongPassword"] = "Ce mot de passe est incorrect.",
            ["LastAdmin"] = "Vous êtes le seul administrateur. Nommez d’abord un autre administrateur.",
            ["AdminOnly"] = "Réservé aux administrateurs.",
            ["ApiKeyInvalid"] = "Cette clé ne semble pas valide.",
            ["EmailSettingsInvalid"] = "Entrez le serveur de messagerie, son port et une adresse d’expéditeur valide.",
            ["CannotChangeSelf"] = "Vous ne pouvez pas modifier vos propres droits.",
            ["EmailResetIntro"] = "Saisissez ce code dans l’application pour choisir un nouveau mot de passe. Il est valable 15 minutes.",
            ["Search"] = "Rechercher",
            ["Airport"] = "Aéroport",
            ["City"] = "Ville",
            ["Continent"] = "Continent",
            ["Country"] = "Pays",
            ["Return"] = "Aller-retour",
            ["Adults"] = "Adultes",
            ["Children"] = "Enfants",
            ["Currency"] = "Devise",
            ["Stops"] = "escales",
            ["ProviderUnavailable"] = "La recherche de vols est indisponible pour le moment. Réessayez plus tard.",
            ["ProviderNotConfigured"] = "La recherche de vols n’est pas configurée. Demandez à un administrateur de vérifier les paramètres du fournisseur.",
            ["ReturnBeforeDeparture"] = "Le retour doit être le même jour que le départ ou plus tard.",
            ["LoginExpired"] = "Session expirée. Veuillez vous reconnecter.",
            ["FlexibleDateInvalid"] = "Choisissez un mois.",
            ["ChooseSuggestedLocation"] = "Choisissez un lieu suggéré.",
            ["DepartDatePast"] = "La date de départ ne peut pas être antérieure à aujourd’hui.",
            ["Layover"] = "Escale",
            ["Overnight"] = "Nuit sur place",
            ["PriceAlerts"] = "Alertes de prix",
            ["Admin"] = "Admin",
            ["User"] = "Utilisateur",
            ["Provider"] = "Fournisseur",
            ["AlertTargetRequired"] = "Entrez un prix max, un prix min ou les deux avant d’enregistrer une alerte.",
            ["FlexibleDates"] = "Mois entier",
            ["SetupComplete"] = "La configuration est déjà terminée.",
            ["EmailResetSubject"] = "Réinitialisez votre mot de passe VeoFlights",
            ["EmailResetTitle"] = "Réinitialisez votre mot de passe",
            ["EmailIgnoreNote"] = "Si vous n’êtes pas à l’origine de cette demande, vous pouvez ignorer cet email.",
            ["PasswordTooShort"] = "Le mot de passe doit contenir au moins {0} caractères.",
            ["PasswordRequiresUniqueChars"] = "Le mot de passe doit utiliser au moins {0} caractères différents.",
            ["PasswordRequiresNonAlphanumeric"] = "Le mot de passe doit contenir au moins un symbole.",
            ["PasswordRequiresDigit"] = "Le mot de passe doit contenir au moins un chiffre.",
            ["PasswordRequiresLower"] = "Le mot de passe doit contenir au moins une lettre minuscule.",
            ["PasswordRequiresUpper"] = "Le mot de passe doit contenir au moins une lettre majuscule.",
            ["DuplicateEmail"] = "L’adresse email « {0} » est déjà utilisée.",
            ["DuplicateUserName"] = "Le nom d’utilisateur « {0} » est déjà utilisé.",
            ["InvalidEmail"] = "L’adresse email « {0} » est invalide.",
            ["ActiveAlertLimitReached"] = "Vous pouvez avoir seulement {0} alertes actives à la fois.",
            ["ActiveFlexibleAlertLimitReached"] = "Vous pouvez avoir seulement {0} alertes flexibles actives à la fois.",
            ["ActiveSpecificAlertLimitReached"] = "Vous pouvez avoir seulement {0} alertes à dates spécifiques actives à la fois.",
            ["AlertMinGreaterThanMax"] = "Le prix min ne peut pas être supérieur au prix max.",
            ["Direct"] = "Direct",
            ["FirebaseKeyInvalid"] = "Cette clé de compte de service Firebase n'est pas valide. Collez le fichier JSON complet.",
            ["TestPushBody"] = "Les notifications fonctionnent sur cet appareil.",
            ["PushNoDevices"] = "Aucun appareil enregistré. Connectez-vous d'abord à l'application mobile et autorisez les notifications.",
            ["PushFailed"] = "Firebase a refusé la notification. Vérifiez la clé du compte de service.",
            ["TwoFactorRequired"] = "Saisissez le code de votre application d'authentification.",
            ["LockedOut"] = "Trop de tentatives échouées. Réessayez dans quelques minutes.",
            ["UnsupportedLanguage"] = "Cette langue n'est pas prise en charge."
        },
        ["ar"] = new(StringComparer.OrdinalIgnoreCase)
        {
            ["InvalidLogin"] = "البريد الإلكتروني أو كلمة المرور غير صحيحة.",
            ["EmailRequired"] = "أدخل بريداً إلكترونياً صالحاً.",
            ["EmailNotConfigured"] = "لا يمكن لهذا الخادم إرسال رسائل بعد. تواصل مع المسؤول.",
            ["ResetCodeInvalid"] = "الرمز غير صحيح أو انتهت صلاحيته. اطلب رمزاً جديداً.",
            ["WrongPassword"] = "كلمة المرور غير صحيحة.",
            ["LastAdmin"] = "أنت المسؤول الوحيد. عيّن مسؤولاً آخر أولاً.",
            ["AdminOnly"] = "هذا متاح للمسؤولين فقط.",
            ["ApiKeyInvalid"] = "لا يبدو أن هذا المفتاح صالح.",
            ["EmailSettingsInvalid"] = "أدخل خادم البريد ومنفذه وعنوان مرسل صالحاً.",
            ["CannotChangeSelf"] = "لا يمكنك تغيير صلاحياتك.",
            ["EmailResetIntro"] = "أدخل هذا الرمز في التطبيق لاختيار كلمة مرور جديدة. الرمز صالح لمدة 15 دقيقة.",
            ["Search"] = "البحث",
            ["Airport"] = "مطار",
            ["City"] = "مدينة",
            ["Continent"] = "قارة",
            ["Country"] = "دولة",
            ["Return"] = "ذهاب وعودة",
            ["Adults"] = "البالغون",
            ["Children"] = "الأطفال",
            ["Currency"] = "العملة",
            ["Stops"] = "توقفات",
            ["ProviderUnavailable"] = "البحث عن الرحلات غير متاح الآن. حاول مرة أخرى لاحقاً.",
            ["ProviderNotConfigured"] = "لم يتم إعداد البحث المباشر عن الرحلات. اطلب من المسؤول التحقق من إعدادات المزود.",
            ["ReturnBeforeDeparture"] = "يجب أن يكون تاريخ العودة في يوم المغادرة أو بعده.",
            ["LoginExpired"] = "انتهت الجلسة. يرجى تسجيل الدخول مرة أخرى.",
            ["FlexibleDateInvalid"] = "اختر شهرًا للبحث.",
            ["ChooseSuggestedLocation"] = "اختر موقعاً من الاقتراحات.",
            ["DepartDatePast"] = "لا يمكن أن يكون تاريخ المغادرة قبل اليوم.",
            ["Layover"] = "توقف",
            ["Overnight"] = "ليلي",
            ["PriceAlerts"] = "تنبيهات الأسعار",
            ["Admin"] = "مدير",
            ["User"] = "المستخدم",
            ["Provider"] = "المزود",
            ["AlertTargetRequired"] = "أدخل أقصى سعر أو أدنى سعر أو كليهما قبل حفظ التنبيه.",
            ["FlexibleDates"] = "شهر كامل",
            ["SetupComplete"] = "تم الإعداد مسبقاً.",
            ["EmailResetSubject"] = "إعادة تعيين كلمة مرور VeoFlights",
            ["EmailResetTitle"] = "إعادة تعيين كلمة المرور",
            ["EmailIgnoreNote"] = "إذا لم تطلب ذلك، يمكنك تجاهل هذه الرسالة بأمان.",
            ["PasswordTooShort"] = "يجب أن تتكون كلمة المرور من {0} أحرف على الأقل.",
            ["PasswordRequiresUniqueChars"] = "يجب أن تستخدم كلمة المرور {0} أحرف مختلفة على الأقل.",
            ["PasswordRequiresNonAlphanumeric"] = "يجب أن تحتوي كلمة المرور على رمز واحد على الأقل.",
            ["PasswordRequiresDigit"] = "يجب أن تحتوي كلمة المرور على رقم واحد على الأقل.",
            ["PasswordRequiresLower"] = "يجب أن تحتوي كلمة المرور على حرف صغير واحد على الأقل.",
            ["PasswordRequiresUpper"] = "يجب أن تحتوي كلمة المرور على حرف كبير واحد على الأقل.",
            ["DuplicateEmail"] = "البريد الإلكتروني '{0}' مستخدم بالفعل.",
            ["DuplicateUserName"] = "اسم المستخدم '{0}' مستخدم بالفعل.",
            ["InvalidEmail"] = "البريد الإلكتروني '{0}' غير صالح.",
            ["ActiveAlertLimitReached"] = "يمكنك امتلاك {0} تنبيهات نشطة فقط في نفس الوقت.",
            ["ActiveFlexibleAlertLimitReached"] = "يمكنك امتلاك {0} تنبيهات مرنة نشطة فقط في نفس الوقت.",
            ["ActiveSpecificAlertLimitReached"] = "يمكنك امتلاك {0} تنبيهات بتواريخ محددة نشطة فقط في نفس الوقت.",
            ["AlertMinGreaterThanMax"] = "لا يمكن أن يكون أدنى سعر أكبر من أقصى سعر.",
            ["Direct"] = "مباشر",
            ["FirebaseKeyInvalid"] = "مفتاح حساب خدمة Firebase غير صالح. الصق ملف JSON كاملًا.",
            ["TestPushBody"] = "الإشعارات تعمل على هذا الجهاز.",
            ["PushNoDevices"] = "لا يوجد جهاز مسجل. سجّل الدخول إلى تطبيق الهاتف واسمح بالإشعارات أولًا.",
            ["PushFailed"] = "لم يقبل Firebase الإشعار. تحقق من مفتاح حساب الخدمة.",
            ["TwoFactorRequired"] = "أدخل الرمز من تطبيق المصادقة.",
            ["LockedOut"] = "محاولات فاشلة كثيرة. حاول مرة أخرى بعد بضع دقائق.",
            ["UnsupportedLanguage"] = "هذه اللغة غير مدعومة."
        }
    };

    public static string T(string key)
    {
        var culture = CultureInfo.CurrentUICulture.TwoLetterISOLanguageName;
        return T(key, culture);
    }

    public static string T(string key, string? culture)
    {
        culture = NormalizeCulture(culture);
        if (Values.TryGetValue(culture, out var localized) && localized.TryGetValue(key, out var value))
        {
            return value;
        }

        return Values["en"].TryGetValue(key, out var fallback) ? fallback : key;
    }

    private static string NormalizeCulture(string? culture)
    {
        return culture?.Equals("fr", StringComparison.OrdinalIgnoreCase) == true
            ? "fr"
            : culture?.Equals("ar", StringComparison.OrdinalIgnoreCase) == true
                ? "ar"
                : "en";
    }
}
