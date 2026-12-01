import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import '../utils/countries.dart';
import '../utils/profile_utils.dart';

/// Phone number input: a country-code button (Nepal +977 by default; tap it to
/// pick another country) next to the number itself.
class PhoneField extends StatelessWidget {
  final Country country;
  final TextEditingController controller;
  final ValueChanged<Country> onCountryChanged;
  final bool enabled;

  const PhoneField({
    super.key,
    required this.country,
    required this.controller,
    required this.onCountryChanged,
    this.enabled = true,
  });

  Future<void> _pickCountry(BuildContext context) async {
    final picked = await showModalBottomSheet<Country>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _CountrySheet(selected: country),
    );
    if (picked != null) onCountryChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: enabled ? () => _pickCountry(context) : null,
          child: Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFD0D5DD)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(country.iso,
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                const SizedBox(width: 6),
                Text(country.dialCode,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                const Icon(Icons.arrow_drop_down_rounded, size: 22),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextFormField(
            controller: controller,
            enabled: enabled,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]'))],
            decoration: const InputDecoration(labelText: 'Phone number *'),
            validator: (value) => validatePhoneNumber(country, value),
          ),
        ),
      ],
    );
  }
}

class _CountrySheet extends StatefulWidget {
  final Country selected;

  const _CountrySheet({required this.selected});

  @override
  State<_CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<_CountrySheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final shown = countries.where((country) {
      if (query.isEmpty) return true;
      return country.name.toLowerCase().contains(query) ||
          country.dialCode.contains(query) ||
          country.iso.toLowerCase() == query;
    }).toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                autofocus: false,
                onChanged: (value) => setState(() => _query = value),
                decoration: const InputDecoration(
                  hintText: 'Search country or code',
                  prefixIcon: Icon(Icons.search_rounded, size: 20),
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: shown.length,
                itemBuilder: (context, index) {
                  final country = shown[index];
                  final isSelected = country == widget.selected;
                  return ListTile(
                    title: Text(country.name),
                    trailing: Text(
                      country.dialCode,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: isSelected ? AppTheme.primary : null,
                      ),
                    ),
                    selected: isSelected,
                    onTap: () => Navigator.of(context).pop(country),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
