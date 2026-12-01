import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/notice.dart';
import '../models/exam_paper.dart';
import '../models/room_listing.dart';
import '../models/restaurant_listing.dart';
import '../models/review.dart';
import '../utils/profile_utils.dart';
import '../models/page_result.dart';

/// Every "list" query here is paginated (limit + startAfter) rather
/// than fetching a whole collection. Loading 500 notices at once is
/// exactly the kind of thing that makes an app feel laggy — the UI
/// jank comes from Flutter having to build/measure hundreds of
/// widgets in one frame, not from Firestore itself being slow.
class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  static const int pageSize = 15;

  // ============================================================
  // NOTICES
  // ============================================================

  Future<PageResult<Notice>> fetchNotices({DocumentSnapshot? startAfter}) async {
    Query query = _db
        .collection('notices')
        .orderBy('postedAt', descending: true)
        .limit(pageSize);

    if (startAfter != null) {
      query = query.startAfterDocument(startAfter);
    }

    final snapshot = await query.get();

    final items = snapshot.docs
        .map((doc) => Notice.fromMap(doc.id, doc.data() as Map<String, dynamic>))
        .toList();

    return PageResult(
      items: items,
      lastDoc: snapshot.docs.isEmpty ? null : snapshot.docs.last,
      hasMore: snapshot.docs.length == pageSize,
    );
  }

  Future<void> postNotice(Notice notice) {
    return _db.collection('notices').add(notice.toMap());
  }

  // ============================================================
  // EXAM PAPERS — grouped by exam type, then by date section
  // ============================================================

  /// Returns the distinct exam dates (most recent first) that have
  /// at least one paper of [examType] — this drives the "date-wise
  /// folder" list the user taps into.
  Future<List<DateTime>> fetchExamDateSections(ExamType examType) async {
    final snapshot = await _db
        .collection('examPapers')
        .where('examType', isEqualTo: examTypeToString(examType))
        .orderBy('examDate', descending: true)
        .get();

    final seen = <int>{};
    final dates = <DateTime>[];

    for (final doc in snapshot.docs) {
      final millis = doc.data()['examDate'] as int?;
      if (millis == null) continue;

      final date = DateTime.fromMillisecondsSinceEpoch(millis);
      final dayKey = DateTime(date.year, date.month, date.day).millisecondsSinceEpoch;

      if (seen.add(dayKey)) {
        dates.add(DateTime(date.year, date.month, date.day));
      }
    }

    return dates;
  }

  /// Papers for one specific date section (e.g. everything filed
  /// under "2026-04-12" for Regular exams).
  Future<List<ExamPaper>> fetchExamPapersForDate({
    required ExamType examType,
    required DateTime date,
  }) async {
    final startOfDay = DateTime(date.year, date.month, date.day);
    final endOfDay = startOfDay.add(const Duration(days: 1));

    final snapshot = await _db
        .collection('examPapers')
        .where('examType', isEqualTo: examTypeToString(examType))
        .where('examDate', isGreaterThanOrEqualTo: startOfDay.millisecondsSinceEpoch)
        .where('examDate', isLessThan: endOfDay.millisecondsSinceEpoch)
        .orderBy('examDate')
        .get();

    return snapshot.docs
        .map((doc) => ExamPaper.fromMap(doc.id, doc.data()))
        .toList();
  }

  Future<void> uploadExamPaperRecord(ExamPaper paper) {
    return _db.collection('examPapers').add(paper.toMap());
  }

  // ============================================================
  // ROOMS
  // ============================================================

  Future<PageResult<RoomListing>> fetchRooms({
    DocumentSnapshot? startAfter,
    bool onlyAvailable = false,
  }) async {
    Query query = _db.collection('rooms');

    if (onlyAvailable) {
      query = query.where('availability', isEqualTo: 'available');
    }

    // Verified listings first, then highest-rated within each
    // group — replaces plain newest-first so trustworthy, popular
    // listings surface at the top instead of just recent ones.
    query = query
        .orderBy('verified', descending: true)
        .orderBy('avgRating', descending: true)
        .limit(pageSize);

    if (startAfter != null) {
      query = query.startAfterDocument(startAfter);
    }

    final snapshot = await query.get();

    final items = snapshot.docs
        .map((doc) => RoomListing.fromMap(doc.id, doc.data() as Map<String, dynamic>))
        .toList();

    return PageResult(
      items: items,
      lastDoc: snapshot.docs.isEmpty ? null : snapshot.docs.last,
      hasMore: snapshot.docs.length == pageSize,
    );
  }

  /// Creates the room listing and returns its DocumentReference —
  /// used when the screen needs the new doc's ID immediately after
  /// (e.g. to upload photos to `room_photos/{roomId}/...` and then
  /// patch photoUrls back onto the same doc).
  Future<DocumentReference> createRoomListingAndGetRef(RoomListing room) {
    return _db.collection('rooms').add(room.toMap());
  }

  Future<void> updateRoomAvailability(String roomId, RoomAvailability availability) {
    return _db.collection('rooms').doc(roomId).update({
      'availability':
          availability == RoomAvailability.occupied ? 'occupied' : 'available',
    });
  }

  /// Re-reads one listing — used to refresh a detail screen after an
  /// edit or a new review. Returns null if it no longer exists.
  Future<RoomListing?> fetchRoomById(String roomId) async {
    final doc = await _db.collection('rooms').doc(roomId).get();
    if (!doc.exists) return null;
    return RoomListing.fromMap(doc.id, doc.data()!);
  }

  /// Partial update — only the fields passed are written, so rating,
  /// owner, and creation data can't be clobbered by an edit.
  Future<void> updateRoomDetails(String roomId, Map<String, dynamic> fields) {
    return _db.collection('rooms').doc(roomId).update(fields);
  }

  Future<void> deleteRoomListing(String roomId) {
    return _db.collection('rooms').doc(roomId).delete();
  }

  Future<void> setRoomVerified(String roomId, bool verified) {
    return _db.collection('rooms').doc(roomId).update({'verified': verified});
  }

  // ============================================================
  // RESTAURANTS
  // ============================================================

  Future<PageResult<RestaurantListing>> fetchRestaurants({DocumentSnapshot? startAfter}) async {
    // Same verified-then-rating ordering as fetchRooms.
    Query query = _db
        .collection('restaurants')
        .orderBy('verified', descending: true)
        .orderBy('avgRating', descending: true)
        .limit(pageSize);

    if (startAfter != null) {
      query = query.startAfterDocument(startAfter);
    }

    final snapshot = await query.get();

    final items = snapshot.docs
        .map((doc) =>
            RestaurantListing.fromMap(doc.id, doc.data() as Map<String, dynamic>))
        .toList();

    return PageResult(
      items: items,
      lastDoc: snapshot.docs.isEmpty ? null : snapshot.docs.last,
      hasMore: snapshot.docs.length == pageSize,
    );
  }

  Future<DocumentReference> createRestaurantListingAndGetRef(
      RestaurantListing restaurant) {
    return _db.collection('restaurants').add(restaurant.toMap());
  }

  Future<RestaurantListing?> fetchRestaurantById(String restaurantId) async {
    final doc = await _db.collection('restaurants').doc(restaurantId).get();
    if (!doc.exists) return null;
    return RestaurantListing.fromMap(doc.id, doc.data()!);
  }

  /// Partial update — see [updateRoomDetails].
  Future<void> updateRestaurantDetails(
      String restaurantId, Map<String, dynamic> fields) {
    return _db.collection('restaurants').doc(restaurantId).update(fields);
  }

  Future<void> deleteRestaurantListing(String restaurantId) {
    return _db.collection('restaurants').doc(restaurantId).delete();
  }

  Future<void> setRestaurantVerified(String restaurantId, bool verified) {
    return _db
        .collection('restaurants')
        .doc(restaurantId)
        .update({'verified': verified});
  }

  // ============================================================
  // ADMIN VERIFICATION QUEUE
  // ============================================================

  Future<List<RoomListing>> fetchUnverifiedRooms() async {
    final snapshot = await _db
        .collection('rooms')
        .where('verified', isEqualTo: false)
        .orderBy('createdAt', descending: true)
        .get();

    return snapshot.docs.map((doc) => RoomListing.fromMap(doc.id, doc.data())).toList();
  }

  Future<List<RestaurantListing>> fetchUnverifiedRestaurants() async {
    final snapshot = await _db
        .collection('restaurants')
        .where('verified', isEqualTo: false)
        .orderBy('createdAt', descending: true)
        .get();

    return snapshot.docs
        .map((doc) => RestaurantListing.fromMap(doc.id, doc.data()))
        .toList();
  }

  Future<List<ExamPaper>> fetchUnverifiedExamPapers() async {
    final snapshot = await _db
        .collection('examPapers')
        .where('verified', isEqualTo: false)
        .orderBy('uploadedAt', descending: true)
        .get();

    return snapshot.docs.map((doc) => ExamPaper.fromMap(doc.id, doc.data())).toList();
  }

  Future<void> setExamPaperVerified(String paperId, bool verified) {
    return _db.collection('examPapers').doc(paperId).update({'verified': verified});
  }

  // ============================================================
  // REVIEWS — and keeping avgRating/ratingCount in sync
  // ============================================================

  Future<List<Review>> fetchReviews(ReviewTargetType type, String targetId) async {
    final snapshot = await _db
        .collection('reviews')
        .where('targetType',
            isEqualTo: type == ReviewTargetType.restaurant ? 'restaurant' : 'room')
        .where('targetId', isEqualTo: targetId)
        .orderBy('createdAt', descending: true)
        .get();

    return snapshot.docs.map((doc) => Review.fromMap(doc.id, doc.data())).toList();
  }

  /// Adds a review and atomically recalculates the parent listing's
  /// avgRating/ratingCount inside a transaction, so the two numbers
  /// can never drift out of sync even under concurrent reviews.
  Future<void> submitReview(Review review) async {
    final collectionName =
        review.targetType == ReviewTargetType.restaurant ? 'restaurants' : 'rooms';

    final targetRef = _db.collection(collectionName).doc(review.targetId);
    final reviewRef = _db
        .collection('reviews')
        .doc(reviewDocId(review.targetType, review.targetId, review.userId));

    await _db.runTransaction((transaction) async {
      final targetSnap = await transaction.get(targetRef);

      // The ID is fixed per user + listing, so a second review would
      // land on the same document — refuse it (the security rules
      // refuse it too, this just gives a friendly message).
      final existingReview = await transaction.get(reviewRef);
      if (existingReview.exists) throw const AlreadyReviewedException();

      final currentCount = (targetSnap.data()?['ratingCount'] ?? 0) as int;
      final currentAvg = ((targetSnap.data()?['avgRating'] ?? 0) as num).toDouble();

      final newCount = currentCount + 1;
      final newAvg = ((currentAvg * currentCount) + review.rating) / newCount;

      transaction.set(reviewRef, review.toMap());
      transaction.update(targetRef, {
        'avgRating': newAvg,
        'ratingCount': newCount,
      });
    });
  }

  /// Review documents are named <type>_<listingId>_<reviewerUid>, which is
  /// what makes "one review per user per listing" enforceable by the
  /// database rules (not just by this app).
  static String reviewDocId(
      ReviewTargetType type, String targetId, String userId) {
    final typeName = type == ReviewTargetType.restaurant ? 'restaurant' : 'room';
    return '${typeName}_${targetId}_$userId';
  }

  Future<bool> hasReviewed(
      ReviewTargetType type, String targetId, String userId) async {
    final doc = await _db
        .collection('reviews')
        .doc(reviewDocId(type, targetId, userId))
        .get();
    return doc.exists;
  }

  // ============================================================
  // SEARCH — load once, filter on the device
  // ============================================================

  /// Upper bound for the "load everything, then filter on the phone"
  /// searches below. Plenty for one campus; past this, search would need
  /// a real search backend rather than a bigger number.
  static const int searchLimit = 300;

  Future<List<RoomListing>> fetchAllRooms() async {
    final snapshot = await _db
        .collection('rooms')
        .orderBy('verified', descending: true)
        .orderBy('avgRating', descending: true)
        .limit(searchLimit)
        .get();

    return snapshot.docs
        .map((doc) => RoomListing.fromMap(doc.id, doc.data()))
        .toList();
  }

  Future<List<RestaurantListing>> fetchAllRestaurants() async {
    final snapshot = await _db
        .collection('restaurants')
        .orderBy('verified', descending: true)
        .orderBy('avgRating', descending: true)
        .limit(searchLimit)
        .get();

    return snapshot.docs
        .map((doc) => RestaurantListing.fromMap(doc.id, doc.data()))
        .toList();
  }

  Future<List<ExamPaper>> fetchExamPapersForType(ExamType examType) async {
    final snapshot = await _db
        .collection('examPapers')
        .where('examType', isEqualTo: examTypeToString(examType))
        .orderBy('examDate', descending: true)
        .limit(searchLimit)
        .get();

    return snapshot.docs
        .map((doc) => ExamPaper.fromMap(doc.id, doc.data()))
        .toList();
  }

  // ============================================================
  // REVIEW MODERATION (admin)
  // ============================================================

  Future<List<Review>> fetchRecentReviews({int limit = 50}) async {
    final snapshot = await _db
        .collection('reviews')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .get();

    return snapshot.docs.map((doc) => Review.fromMap(doc.id, doc.data())).toList();
  }

  /// Names of the listings these reviews are about, keyed "<type>_<id>".
  /// A listing that no longer exists is simply absent from the result.
  Future<Map<String, String>> fetchReviewedListingTitles(List<Review> reviews) async {
    final lookups = <String, Future<DocumentSnapshot<Map<String, dynamic>>>>{};

    for (final review in reviews) {
      final isRestaurant = review.targetType == ReviewTargetType.restaurant;
      final key = '${isRestaurant ? 'restaurant' : 'room'}_${review.targetId}';
      lookups.putIfAbsent(
        key,
        () => _db
            .collection(isRestaurant ? 'restaurants' : 'rooms')
            .doc(review.targetId)
            .get(),
      );
    }

    final titles = <String, String>{};
    for (final entry in lookups.entries) {
      final doc = await entry.value;
      final data = doc.data();
      if (!doc.exists || data == null) continue;
      titles[entry.key] = (data['title'] ?? data['name'] ?? '').toString();
    }
    return titles;
  }

  /// Removes a review AND takes its rating back out of the listing's
  /// average, in one transaction so the two can't drift apart.
  Future<void> deleteReviewAndAdjust(Review review) async {
    final reviewRef = _db.collection('reviews').doc(review.id);
    final targetRef = _db
        .collection(review.targetType == ReviewTargetType.restaurant
            ? 'restaurants'
            : 'rooms')
        .doc(review.targetId);

    await _db.runTransaction((transaction) async {
      final reviewSnap = await transaction.get(reviewRef);
      if (!reviewSnap.exists) return; // already removed

      final targetSnap = await transaction.get(targetRef);
      final data = targetSnap.data();

      if (targetSnap.exists && data != null) {
        final count = (data['ratingCount'] as num?)?.toInt() ?? 0;
        final average = (data['avgRating'] as num?)?.toDouble() ?? 0.0;

        final newCount = count > 0 ? count - 1 : 0;
        final double newAverage = newCount == 0
            ? 0.0
            : ((average * count - review.rating) / newCount)
                .clamp(0.0, 5.0)
                .toDouble();

        transaction.update(
          targetRef,
          {'avgRating': newAverage, 'ratingCount': newCount},
        );
      }

      transaction.delete(reviewRef);
    });
  }

  // ============================================================
  // PROFILE
  // ============================================================

  /// Finishes a profile that has no date of birth yet (accounts made with
  /// Google or phone, and older accounts). The date of birth is written
  /// ONCE — the database rules refuse any later change to it.
  Future<void> completeProfile({
    required String uid,
    required String firstName,
    String middleName = '',
    required String lastName,
    required DateTime dob,
    required String phone,
  }) {
    return _db.collection('users').doc(uid).update({
      'firstName': cleanName(firstName),
      'middleName': cleanName(middleName),
      'lastName': cleanName(lastName),
      'name': composeFullName(firstName, middleName, lastName),
      'dob': Timestamp.fromDate(DateTime.utc(dob.year, dob.month, dob.day)),
      'phone': phone,
    });
  }

  /// The phone number can be changed freely (unlike the name, which is locked
  /// for 60 days after a change, and the date of birth, which never changes).
  Future<void> updatePhone({required String uid, required String phone}) {
    return _db.collection('users').doc(uid).update({'phone': phone});
  }

  /// Changes the user's name and starts the 60-day wait before the next
  /// change. The database rules enforce that wait too (using server time),
  /// so a modified app can't skip it.
  Future<void> updateName({
    required String uid,
    required String firstName,
    String middleName = '',
    required String lastName,
  }) {
    return _db.collection('users').doc(uid).update({
      'firstName': cleanName(firstName),
      'middleName': cleanName(middleName),
      'lastName': cleanName(lastName),
      'name': composeFullName(firstName, middleName, lastName),
      'nameChangedAt': FieldValue.serverTimestamp(),
    });
  }

  // ============================================================
  // DELETE (admin only — the database rules refuse anyone else)
  // ============================================================

  Future<void> deleteNotice(String noticeId) {
    return _db.collection('notices').doc(noticeId).delete();
  }

  Future<void> deleteExamPaper(String paperId) {
    return _db.collection('examPapers').doc(paperId).delete();
  }

  // ============================================================
  // ACCOUNT DELETION
  // ============================================================

  /// Deletes everything tied to [uid]: their reviews (each also comes out of
  /// its listing's average), the listings they own, their feedback, push
  /// token and profile record. Returns the photo URLs of the removed listings
  /// so the caller can delete those files from storage.
  ///
  /// The login itself is removed separately, AFTER this (it needs the user to
  /// still be signed in to pass the database rules).
  Future<List<String>> deleteUserContent(String uid) async {
    final photoUrls = <String>[];

    final reviews = await _step(
      'find your reviews',
      () => _db.collection('reviews').where('userId', isEqualTo: uid).get(),
    );
    for (final doc in reviews.docs) {
      try {
        // Normal case: remove the review AND take it out of the listing's average.
        await deleteReviewAndAdjust(Review.fromMap(doc.id, doc.data()));
      } catch (e) {
        // Reviews written before reviews got per-user IDs can't pass the
        // rating-adjustment rule. Still remove the review itself — it is the
        // user's own data. The listing's average is simply left as it was.
        if (kDebugMode) {
          debugPrint('[account] review ${doc.id}: adjusting the rating failed '
              '($e); deleting the review on its own');
        }
        await _step('delete review ${doc.id}', () => doc.reference.delete());
      }
    }

    for (final collection in ['rooms', 'restaurants']) {
      final listings = await _step(
        'find your $collection',
        () => _db.collection(collection).where('ownerId', isEqualTo: uid).get(),
      );
      for (final doc in listings.docs) {
        final urls = doc.data()['photoUrls'];
        if (urls is List) photoUrls.addAll(urls.map((url) => url.toString()));
        await _step('delete listing ${doc.id}', () => doc.reference.delete());
      }
    }

    final feedback = await _step(
      'find your feedback',
      () => _db.collection('feedback').where('userId', isEqualTo: uid).get(),
    );
    for (final doc in feedback.docs) {
      await _step('delete feedback ${doc.id}', () => doc.reference.delete());
    }

    await _step(
      'delete notification token',
      () => _db.collection('deviceTokens').doc(uid).delete(),
    );
    await _step(
      'delete profile',
      () => _db.collection('users').doc(uid).delete(),
    );

    return photoUrls;
  }

  /// Runs one account-deletion step; in debug runs, says WHICH step failed.
  Future<T> _step<T>(String name, Future<T> Function() action) async {
    try {
      return await action();
    } catch (e) {
      if (kDebugMode) debugPrint('[account] step "$name" failed: $e');
      rethrow;
    }
  }

  /// A person flagging an AI-assistant answer. Saved with the other feedback
  /// (type 'ai_report') so it is read in the same place, and removed with the
  /// rest of their data if they delete their account.
  Future<void> submitAiReport({
    required String userId,
    required String userName,
    required String question,
    required String answer,
    required String reason,
    String note = '',
  }) {
    final q = question.length > 500 ? question.substring(0, 500) : question;
    final a = answer.length > 2500 ? answer.substring(0, 2500) : answer;

    return _db.collection('feedback').add({
      'userId': userId,
      'userName': userName,
      'type': 'ai_report',
      'reason': reason,
      'note': note,
      'question': q,
      'answer': a,
      // A readable summary, so any screen that only shows "message" still helps.
      'message': 'AI REPORT ($reason)\nQuestion: $q\nAnswer: $a' + (note.isEmpty ? '' : '\nNote: $note'),
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    });
  }

  // ============================================================
  // GENERAL FEEDBACK
  // ============================================================

  Future<void> submitFeedback({
    required String userId,
    required String userName,
    required String message,
  }) {
    return _db.collection('feedback').add({
      'userId': userId,
      'userName': userName,
      'message': message,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    });
  }
}
