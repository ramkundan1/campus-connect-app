import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../utils/profile_utils.dart';

/// First / middle / last name inputs with the shared validation.
/// First and last are required; middle is optional.
class NameFields extends StatelessWidget {
  final TextEditingController first;
  final TextEditingController middle;
  final TextEditingController last;
  final bool enabled;

  const NameFields({
    super.key,
    required this.first,
    required this.middle,
    required this.last,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextFormField(
          controller: first,
          enabled: enabled,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: 'First name *'),
          validator: (value) => validateRequiredName(value, 'First name'),
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: middle,
          enabled: enabled,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: 'Middle name (optional)'),
          validator: (value) => validateOptionalName(value, 'Middle name'),
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: last,
          enabled: enabled,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: 'Last name *'),
          validator: (value) => validateRequiredName(value, 'Last name'),
        ),
      ],
    );
  }
}

/// Date-of-birth picker. Pass a null [onChanged] to show it read-only
/// (locked) — a date of birth can never be edited once it is saved.
class DobField extends StatelessWidget {
  final DateTime? value;
  final ValueChanged<DateTime>? onChanged;

  const DobField({super.key, required this.value, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final locked = onChanged == null;

    return FormField<DateTime>(
      // A new key when the value changes from outside rebuilds the field
      // with that value (and clears any old error).
      key: ValueKey<DateTime?>(value),
      initialValue: value,
      validator: (picked) => picked == null ? 'Select your date of birth' : null,
      builder: (state) {
        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: locked
              ? null
              : () async {
                  final now = DateTime.now();
                  final picked = await showDatePicker(
                    context: state.context,
                    initialDate: value ?? DateTime(now.year - 18, now.month, now.day),
                    firstDate: DateTime(now.year - 100, 1, 1),
                    lastDate: now,
                    helpText: 'Date of birth',
                  );
                  if (picked == null) return;
                  state.didChange(picked);
                  onChanged!(picked);
                },
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: 'Date of birth *',
              errorText: state.errorText,
              suffixIcon: Icon(
                locked ? Icons.lock_rounded : Icons.calendar_today_rounded,
                size: 18,
              ),
            ),
            child: Text(
              value == null ? 'Select date' : DateFormat('MMMM d, yyyy').format(value!),
              style: TextStyle(
                color: value == null ? Colors.grey.shade500 : null,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Amber notice box used for the "this can't be undone / is locked" warnings.
class WarningNote extends StatelessWidget {
  final String message;
  final IconData icon;

  const WarningNote({
    super.key,
    required this.message,
    this.icon = Icons.info_outline_rounded,
  });

  static const Color _amber = Color(0xFFB45309);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _amber.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _amber.withOpacity(0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: _amber),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12.5, height: 1.35, color: _amber),
            ),
          ),
        ],
      ),
    );
  }
}
