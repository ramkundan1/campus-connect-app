import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

import '../config/account_policy.dart';
import '../utils/profile_utils.dart';

enum UserRole { student, business, admin }

UserRole userRoleFromString(String value) {
  switch (value) {
    case 'business':
      return UserRole.business;
    case 'admin':
      return UserRole.admin;
    case 'student':
    default:
      return UserRole.student;
  }
}

String userRoleToString(UserRole role) {
  switch (role) {
    case UserRole.business:
      return 'business';
    case UserRole.admin:
      return 'admin';
    case UserRole.student:
      return 'student';
  }
}

class AppUser {
  final String uid;

  /// Full display name. Once the profile is complete this is always
  /// "first middle last" (kept in step by every name write).
  final String name;
  final String email;
  final String? phone;
  final String? photoUrl;
  final UserRole role;
  final DateTime createdAt;

  final String firstName;
  final String middleName; // optional — empty when there isn't one
  final String lastName;

  /// Date of birth as a UTC date. Set once, never changes.
  final DateTime? dob;

  /// When the name was last changed (null = never changed).
  final DateTime? nameChangedAt;

  AppUser({
    required this.uid,
    required this.name,
    required this.email,
    this.phone,
    this.photoUrl,
    required this.role,
    required this.createdAt,
    this.firstName = '',
    this.middleName = '',
    this.lastName = '',
    this.dob,
    this.nameChangedAt,
  });

  bool get isBusiness => role == UserRole.business;
  bool get isAdmin => role == UserRole.admin;

  /// Accounts made with Google, and older accounts, may lack a date of birth,
  /// a split name or a phone number and are asked to finish their profile.
  bool get needsProfileCompletion =>
      dob == null ||
      firstName.isEmpty ||
      lastName.isEmpty ||
      (phone ?? '').isEmpty;

  bool get isUnderMinimumAge {
    final birthDate = dob;
    return birthDate != null && !meetsMinimumAge(birthDate);
  }

  /// The earliest moment the name may be changed again (null = right now).
  DateTime? get nameLockedUntil {
    final changed = nameChangedAt;
    if (changed == null) return null;
    return changed.add(const Duration(days: AccountPolicy.nameChangeCooldownDays));
  }

  bool get canChangeName {
    final until = nameLockedUntil;
    return until == null || !DateTime.now().isBefore(until);
  }

  factory AppUser.fromMap(String uid, Map<String, dynamic> map) {
    return AppUser(
      uid: uid,
      name: map['name'] ?? '',
      email: map['email'] ?? '',
      phone: map['phone'],
      photoUrl: map['photoUrl'],
      role: userRoleFromString(map['role'] ?? 'student'),
      createdAt: map['createdAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['createdAt'])
          : DateTime.now(),
      firstName: map['firstName'] ?? '',
      middleName: map['middleName'] ?? '',
      lastName: map['lastName'] ?? '',
      dob: _readDob(map['dob']),
      nameChangedAt: _readTimestamp(map['nameChangedAt']),
    );
  }

  Map<String, dynamic> toMap() {
    final birthDate = dob;
    return {
      'name': name,
      'email': email,
      'phone': phone,
      'photoUrl': photoUrl,
      'role': userRoleToString(role),
      'createdAt': createdAt.millisecondsSinceEpoch,
      if (firstName.isNotEmpty) 'firstName': firstName,
      if (firstName.isNotEmpty) 'middleName': middleName,
      if (lastName.isNotEmpty) 'lastName': lastName,
      if (birthDate != null)
        'dob': Timestamp.fromDate(
          DateTime.utc(birthDate.year, birthDate.month, birthDate.day),
        ),
    };
  }

  static DateTime? _readTimestamp(dynamic value) {
    if (value is Timestamp) return value.toDate();
    return null;
  }

  // Stored as midnight UTC of the birth date; read back in UTC so the day
  // never shifts with the phone's time zone.
  static DateTime? _readDob(dynamic value) {
    if (value is! Timestamp) return null;
    final utc = value.toDate().toUtc();
    return DateTime.utc(utc.year, utc.month, utc.day);
  }
}
