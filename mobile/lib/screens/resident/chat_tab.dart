import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/strings.dart';
import '../../models/models.dart';
import '../../services/api_client.dart';
import '../../state/settings_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../shared/emergency_screen.dart';
import 'booking_screen.dart';
import 'complaint_form_screen.dart';
import 'providers_screen.dart';

class _Entry {
  _Entry.user(this.text)
      : isUser = true,
        reply = null,
        userText = text,
        isError = false;
  _Entry.assistant(this.text, {this.reply, this.userText = '', this.isError = false}) : isUser = false;

  final bool isUser;
  final String text;
  final ChatReply? reply;
  final String userText; // the resident message this reply answers
  final bool isError;
}

class ChatTab extends StatefulWidget {
  const ChatTab({super.key});

  @override
  State<ChatTab> createState() => _ChatTabState();
}

class _ChatTabState extends State<ChatTab> {
  final List<_Entry> _items = [];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _loadingHistory = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    try {
      final h = await context.read<ApiClient>().chatHistory();
      if (!mounted) return;
      setState(() {
        String lastUser = '';
        for (final m in h) {
          if (m.role == 'user') {
            lastUser = m.content;
            _items.add(_Entry.user(m.content));
          } else {
            _items.add(_Entry.assistant(m.content, userText: lastUser));
          }
        }
      });
      _toBottom();
    } catch (_) {
      // History is optional; the chat still works without it.
    } finally {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty || _sending) return;
    final api = context.read<ApiClient>();
    final lang = context.read<SettingsState>().lang;
    setState(() {
      _items.add(_Entry.user(text));
      _input.clear();
      _sending = true;
    });
    _toBottom();
    try {
      final r = await api.chat(text, lang);
      if (!mounted) return;
      setState(() => _items.add(_Entry.assistant(r.reply, reply: r, userText: text)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _items.add(_Entry.assistant(errorText(e), userText: text, isError: true)));
    } finally {
      if (mounted) setState(() => _sending = false);
      _toBottom();
    }
  }

  @override
  Widget build(BuildContext context) {
    final suggestions = [
      context.tr('sugg_1'),
      context.tr('sugg_2'),
      context.tr('sugg_3'),
    ];
    return Column(children: [
      Expanded(
        child: _loadingHistory
            ? const LoadingView()
            : _items.isEmpty
                ? ListView(padding: const EdgeInsets.all(20), children: [
                    const SizedBox(height: 20),
                    const Icon(Icons.smart_toy, size: 64, color: kBrand),
                    const SizedBox(height: 12),
                    Text(context.tr('assistant_intro_title'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text(context.tr('assistant_intro'),
                        textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade700)),
                    const SizedBox(height: 20),
                    for (final s in suggestions)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: ActionChip(
                          avatar: const Icon(Icons.chat_bubble_outline, size: 16),
                          label: Text(s),
                          onPressed: () => _send(s),
                        ),
                      ),
                  ])
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                    itemCount: _items.length + (_sending ? 1 : 0),
                    itemBuilder: (context, i) {
                      if (i == _items.length) return const _Typing();
                      return _Message(entry: _items[i]);
                    },
                  ),
      ),
      Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _input,
              minLines: 1,
              maxLines: 4,
              maxLength: 2000,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              decoration: InputDecoration(
                hintText: context.tr('chat_hint'),
                counterText: '',
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
            ),
          ),
          const SizedBox(width: 6),
          IconButton.filled(
            onPressed: _sending ? null : () => _send(),
            icon: const Icon(Icons.send),
            tooltip: context.tr('send'),
          ),
        ]),
      ),
    ]);
  }
}

class _Typing extends StatelessWidget {
  const _Typing();
  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 10),
            Text(context.tr('thinking')),
          ]),
        ),
      );
}

class _Message extends StatelessWidget {
  const _Message({required this.entry});
  final _Entry entry;

  @override
  Widget build(BuildContext context) {
    final mine = entry.isUser;
    final reply = entry.reply;
    final emergency = reply?.isEmergency ?? false;
    final bubbleColor = mine
        ? kBrand
        : entry.isError
            ? Colors.red.shade50
            : emergency
                ? const Color(0xFFFEF2F2)
                : Colors.white;
    final textColor = mine ? Colors.white : Colors.black87;

    return Column(
      crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.86),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: bubbleColor,
            borderRadius: BorderRadius.circular(16),
            border: emergency ? Border.all(color: kDanger, width: 1.5) : null,
          ),
          child: SelectableText(entry.text, style: TextStyle(color: textColor, height: 1.4)),
        ),
        if (reply != null) _Actions(reply: reply, userText: entry.userText),
      ],
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.reply, required this.userText});
  final ChatReply reply;
  final String userText;

  @override
  Widget build(BuildContext context) {
    final widgets = <Widget>[];

    if (reply.isEmergency) {
      widgets.add(FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: kDanger),
        onPressed: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const EmergencyScreen())),
        icon: const Icon(Icons.emergency),
        label: Text(context.tr('emergency_numbers')),
      ));
    }

    if (reply.category != null) {
      widgets.add(Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Chip(
          avatar: Icon(categoryIcon(reply.category!), size: 18),
          label: Text('${context.tr('detected')}: ${context.tr('cat_${reply.category}')}'),
        ),
      ));
    }

    if (reply.providers.isNotEmpty) {
      widgets.add(Text(context.tr('available_now'),
          style: const TextStyle(fontWeight: FontWeight.w700)));
      widgets.add(Wrap(spacing: 8, runSpacing: 4, children: [
        for (final p in reply.providers.take(3))
          ActionChip(
            avatar: const Icon(Icons.event_available, size: 18),
            label: Text('${context.tr('book')} ${p.name}'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                  builder: (_) => BookingScreen(provider: p, initialDescription: userText)),
            ),
          ),
      ]));
      widgets.add(TextButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => ProvidersScreen(category: reply.category, description: userText))),
        child: Text(context.tr('see_all_providers')),
      ));
    }

    if (reply.ownerContact != null) {
      widgets.add(OwnerCard(
          apartment: reply.ownerContact!, message: context.tr('no_provider_available')));
    }

    if (!reply.isEmergency && reply.category != null) {
      widgets.add(OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => ComplaintFormScreen(
                initialDescription: userText, initialCategory: reply.category))),
        icon: const Icon(Icons.report_problem_outlined),
        label: Text(context.tr('submit_complaint')),
      ));
    }

    if (widgets.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [for (final w in widgets) Padding(padding: const EdgeInsets.only(top: 4), child: w)],
      ),
    );
  }
}
