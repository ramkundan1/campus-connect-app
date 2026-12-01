/// Who may use Campus Connect, and how profiles behave. One place, so the
/// rules read the same everywhere (the database rules mirror these numbers).
class AccountPolicy {
  const AccountPolicy._();

  /// Youngest age allowed to use the app.
  static const int minimumAgeYears = 16;

  /// After changing their name, a user must wait this long to change it again.
  static const int nameChangeCooldownDays = 60;

}
