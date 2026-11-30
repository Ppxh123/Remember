abstract interface class LocalPreferences {
  Future<String?> readPreference(String key);
  Future<void> writePreference(String key, String value);
}

const appearancePreference = 'appearance';
const expiryWarningPreference = 'expiry_warning_days';
const defaultExpiryWarning = 7;
