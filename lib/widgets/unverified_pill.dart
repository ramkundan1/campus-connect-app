import 'package:flutter/material.dart';

/// Small amber "Unverified" marker — shown on any listing an admin hasn't
/// approved yet, so students can tell it apart from verified ones.
class UnverifiedPill extends StatelessWidget {
  const UnverifiedPill({super.key});

  static const Color _amber = Color(0xFFB45309);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: _amber.withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.hourglass_top_rounded, size: 11, color: _amber),
          SizedBox(width: 3),
          Text(
            'Unverified',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: _amber,
            ),
          ),
        ],
      ),
    );
  }
}
