/// A country the phone-number field can use: its name, 2-letter code and
/// international dial code.
class Country {
  final String name;
  final String iso;
  final String dialCode;

  const Country(this.name, this.iso, this.dialCode);

  @override
  bool operator ==(Object other) => other is Country && other.iso == iso;

  @override
  int get hashCode => iso.hashCode;
}

/// The default: Campus Connect is for students in Nepal.
const Country nepal = Country('Nepal', 'NP', '+977');

/// Nepal first, then every other country alphabetically.
const List<Country> countries = [
  nepal,
  Country('Afghanistan', 'AF', '+93'),
  Country('Argentina', 'AR', '+54'),
  Country('Australia', 'AU', '+61'),
  Country('Austria', 'AT', '+43'),
  Country('Bahrain', 'BH', '+973'),
  Country('Bangladesh', 'BD', '+880'),
  Country('Belgium', 'BE', '+32'),
  Country('Bhutan', 'BT', '+975'),
  Country('Brazil', 'BR', '+55'),
  Country('Cambodia', 'KH', '+855'),
  Country('Canada', 'CA', '+1'),
  Country('Chile', 'CL', '+56'),
  Country('China', 'CN', '+86'),
  Country('Colombia', 'CO', '+57'),
  Country('Czechia', 'CZ', '+420'),
  Country('Denmark', 'DK', '+45'),
  Country('Egypt', 'EG', '+20'),
  Country('Ethiopia', 'ET', '+251'),
  Country('Fiji', 'FJ', '+679'),
  Country('Finland', 'FI', '+358'),
  Country('France', 'FR', '+33'),
  Country('Germany', 'DE', '+49'),
  Country('Ghana', 'GH', '+233'),
  Country('Greece', 'GR', '+30'),
  Country('Hong Kong', 'HK', '+852'),
  Country('Hungary', 'HU', '+36'),
  Country('India', 'IN', '+91'),
  Country('Indonesia', 'ID', '+62'),
  Country('Iran', 'IR', '+98'),
  Country('Iraq', 'IQ', '+964'),
  Country('Ireland', 'IE', '+353'),
  Country('Israel', 'IL', '+972'),
  Country('Italy', 'IT', '+39'),
  Country('Japan', 'JP', '+81'),
  Country('Jordan', 'JO', '+962'),
  Country('Kenya', 'KE', '+254'),
  Country('Kuwait', 'KW', '+965'),
  Country('Laos', 'LA', '+856'),
  Country('Lebanon', 'LB', '+961'),
  Country('Malaysia', 'MY', '+60'),
  Country('Maldives', 'MV', '+960'),
  Country('Mauritius', 'MU', '+230'),
  Country('Mexico', 'MX', '+52'),
  Country('Myanmar', 'MM', '+95'),
  Country('Netherlands', 'NL', '+31'),
  Country('New Zealand', 'NZ', '+64'),
  Country('Nigeria', 'NG', '+234'),
  Country('Norway', 'NO', '+47'),
  Country('Oman', 'OM', '+968'),
  Country('Pakistan', 'PK', '+92'),
  Country('Peru', 'PE', '+51'),
  Country('Philippines', 'PH', '+63'),
  Country('Poland', 'PL', '+48'),
  Country('Portugal', 'PT', '+351'),
  Country('Qatar', 'QA', '+974'),
  Country('Romania', 'RO', '+40'),
  Country('Russia', 'RU', '+7'),
  Country('Saudi Arabia', 'SA', '+966'),
  Country('Singapore', 'SG', '+65'),
  Country('South Africa', 'ZA', '+27'),
  Country('South Korea', 'KR', '+82'),
  Country('Spain', 'ES', '+34'),
  Country('Sri Lanka', 'LK', '+94'),
  Country('Sweden', 'SE', '+46'),
  Country('Switzerland', 'CH', '+41'),
  Country('Taiwan', 'TW', '+886'),
  Country('Thailand', 'TH', '+66'),
  Country('Turkey', 'TR', '+90'),
  Country('Ukraine', 'UA', '+380'),
  Country('United Arab Emirates', 'AE', '+971'),
  Country('United Kingdom', 'GB', '+44'),
  Country('United States', 'US', '+1'),
  Country('Vietnam', 'VN', '+84'),
];
