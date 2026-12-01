import 'package:flutter/material.dart';

import '../../services/chat_service.dart';
import '../../theme/app_theme.dart';
import 'report_answer_sheet.dart';

/// "Ask" tab: an assistant for questions about Purwanchal Campus, Dharan and
/// life in Dharan city.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  static const List<String> _suggestions = [
    'What programs does Purwanchal Campus offer?',
    'Explain recursion in simple words',
    'What are the best places to visit in Dharan?',
    'How do I write a good CV as a fresh graduate?',
  ];

  final ChatService _service = ChatService();
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final List<ChatTurn> _turns = [];
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _report(int index) async {
    final answer = _turns[index].text;
    final question = (index > 0 && _turns[index - 1].fromUser) ? _turns[index - 1].text : '';
    final messenger = ScaffoldMessenger.of(context);

    final sent = await showReportAnswerSheet(context, question: question, answer: answer);
    if (sent) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Thanks. We will review this answer.')),
      );
    }
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _controller.text).trim();
    if (text.isEmpty || _sending) return;

    FocusScope.of(context).unfocus();
    _controller.clear();

    setState(() {
      _turns.add(ChatTurn(fromUser: true, text: text));
      _sending = true;
    });
    _scrollToEnd();

    try {
      final answer = await _service.ask(_turns);
      if (!mounted) return;
      setState(() => _turns.add(ChatTurn(fromUser: false, text: answer)));
    } on ChatException catch (e) {
      if (!mounted) return;
      setState(() => _turns.add(ChatTurn(fromUser: false, text: e.message, isError: true)));
    } catch (_) {
      if (!mounted) return;
      setState(() => _turns.add(const ChatTurn(
            fromUser: false,
            text: 'Something went wrong. Please try again.',
            isError: true,
          )));
    } finally {
      if (mounted) setState(() => _sending = false);
      _scrollToEnd();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Ask Campus AI'),
        actions: [
          if (_turns.isNotEmpty)
            IconButton(
              tooltip: 'New chat',
              icon: const Icon(Icons.add_comment_outlined),
              onPressed: _sending ? null : () => setState(_turns.clear),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _turns.isEmpty
                ? _EmptyState(suggestions: _suggestions, onPick: _send)
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    itemCount: _turns.length + (_sending ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == _turns.length) return const _TypingBubble();
                      final turn = _turns[index];
                      return _Bubble(
                        turn: turn,
                        onReport: (!turn.fromUser && !turn.isError) ? () => _report(index) : null,
                      );
                    },
                  ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Text(
              'AI can make mistakes. Check important facts, and see the official notices for fees, dates and deadlines. Tap Report on a bad answer.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: Colors.grey),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: ChatService.maxQuestionLength,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Ask me anything...',
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.arrow_upward_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final List<String> suggestions;
  final ValueChanged<String> onPick;

  const _EmptyState({required this.suggestions, required this.onPick});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppTheme.primary.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.auto_awesome_rounded, size: 36, color: AppTheme.primary),
          ),
          const SizedBox(height: 16),
          Text('Ask me anything',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            'Studies, programming, careers, Purwanchal Campus, Dharan and more.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600),
          ),
          const SizedBox(height: 22),
          for (final suggestion in suggestions)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => onPick(suggestion),
                  style: OutlinedButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  ),
                  child: Text(suggestion, textAlign: TextAlign.left),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final ChatTurn turn;
  final VoidCallback? onReport;

  const _Bubble({required this.turn, this.onReport});

  @override
  Widget build(BuildContext context) {
    final isUser = turn.fromUser;
    final background = isUser
        ? AppTheme.primary
        : (turn.isError ? AppTheme.danger.withOpacity(0.08) : Colors.white);
    final foreground = isUser
        ? Colors.white
        : (turn.isError ? AppTheme.danger : AppTheme.textPrimary);

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Container(
            margin: EdgeInsets.only(bottom: onReport == null ? 10 : 2),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.82),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(16),
              border: isUser ? null : Border.all(color: const Color(0xFFEAECF0)),
            ),
            child: SelectableText(
              turn.text,
              style: TextStyle(color: foreground, height: 1.4),
            ),
          ),
          if (onReport != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextButton.icon(
                onPressed: onReport,
                icon: const Icon(Icons.flag_outlined, size: 14),
                label: const Text('Report', style: TextStyle(fontSize: 12)),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.grey.shade600,
                  minimumSize: const Size(0, 28),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFEAECF0)),
        ),
        child: const SizedBox(
          height: 16,
          width: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}
