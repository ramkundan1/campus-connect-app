import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../config/supabase_config.dart';

/// One message in the conversation.
class ChatTurn {
  final bool fromUser;
  final String text;
  final bool isError;

  const ChatTurn({required this.fromUser, required this.text, this.isError = false});
}

class ChatException implements Exception {
  final String message;

  const ChatException(this.message);

  @override
  String toString() => message;
}

/// Talks to the "chat" action of the server function. The AI provider's key
/// lives only on the server; this app just sends the conversation and shows the
/// answer. The server checks the person is signed in and limits how much each
/// person (and everyone together) can ask per day.
class ChatService {
  static const int maxQuestionLength = 500;

  /// Sends the recent conversation (ending with the user's newest question)
  /// and returns the assistant's answer.
  Future<String> ask(List<ChatTurn> conversation) async {
    if (!SupabaseConfig.isConfigured) {
      throw const ChatException('The assistant is not set up yet.');
    }

    final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (idToken == null) throw const ChatException('Please sign in again.');

    // The last 10 turns are plenty of context and keep each request small.
    final recent = conversation
        .where((turn) => !turn.isError)
        .toList()
        .reversed
        .take(10)
        .toList()
        .reversed;

    final http.Response response;
    try {
      response = await http
          .post(
            Uri.parse(SupabaseConfig.uploadFunctionUrl),
            headers: {
              'Authorization': 'Bearer $idToken',
              'Content-Type': 'application/json',
              'x-action': 'chat',
            },
            body: jsonEncode({
              'messages': [
                for (final turn in recent)
                  {'role': turn.fromUser ? 'user' : 'assistant', 'content': turn.text},
              ],
            }),
          )
          .timeout(const Duration(seconds: 45));
    } on TimeoutException {
      throw const ChatException('The assistant took too long. Please try again.');
    } catch (_) {
      throw const ChatException('No internet connection. Please try again.');
    }

    Map<String, dynamic> body = {};
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) body = decoded;
    } catch (_) {}

    final reply = body['reply'];
    if (response.statusCode == 200 && reply is String && reply.trim().isNotEmpty) {
      return reply.trim();
    }

    final message = body['message'] ?? body['error'];
    throw ChatException(
      message is String && message.isNotEmpty
          ? message
          : 'The assistant is unavailable right now. Please try again later.',
    );
  }
}
