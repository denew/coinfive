import 'package:flutter/material.dart';

import '../models/app_message.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/notepad_dialog.dart';
import '../widgets/system_message_card.dart';

enum _MessageFilter { all, notes, system }

class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  _MessageFilter _filter = _MessageFilter.all;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final p = context.palette;
        final all = widget.appState.activeMessages;
        final filtered = all.where((m) {
          return switch (_filter) {
            _MessageFilter.all => true,
            _MessageFilter.notes => m.kind == AppMessageKind.notepad,
            _MessageFilter.system => m.kind == AppMessageKind.system,
          };
        }).toList();
        final latestNote = widget.appState.latestNotepadMessage;

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Notes & Alerts',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
                Text(
                  '${all.length} active · Notepad & System Wire',
                  style: TextStyle(fontSize: 11, color: p.textSecondary),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Refresh messages',
                icon: const Icon(Icons.refresh_rounded),
                onPressed: widget.appState.refreshMessages,
              ),
              if (latestNote != null)
                IconButton(
                  tooltip: 'Preview Startup Note',
                  icon: Icon(Icons.sticky_note_2_outlined, color: p.accent),
                  onPressed: () => NotepadDialog.show(
                    context,
                    message: latestNote,
                    onDismiss: () =>
                        widget.appState.markMessageSeen(latestNote.id),
                    onDismissForever: () =>
                        widget.appState.dismissMessage(latestNote.id),
                  ),
                ),
              if (widget.appState.unreadMessageCount > 0)
                IconButton(
                  tooltip: 'Mark all read',
                  icon: const Icon(Icons.done_all_rounded),
                  onPressed: widget.appState.markAllMessagesSeen,
                ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                // Filter bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                  child: Row(
                    children: [
                      _FilterPill(
                        label: 'All (${all.length})',
                        selected: _filter == _MessageFilter.all,
                        onTap: () =>
                            setState(() => _filter = _MessageFilter.all),
                      ),
                      const SizedBox(width: 8),
                      _FilterPill(
                        label: 'Notepad',
                        selected: _filter == _MessageFilter.notes,
                        onTap: () =>
                            setState(() => _filter = _MessageFilter.notes),
                      ),
                      const SizedBox(width: 8),
                      _FilterPill(
                        label: 'System Wire',
                        selected: _filter == _MessageFilter.system,
                        onTap: () =>
                            setState(() => _filter = _MessageFilter.system),
                      ),
                    ],
                  ),
                ),

                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Text(
                            'No active messages right now.',
                            style: TextStyle(color: p.textSecondary),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                          itemCount: filtered.length,
                          itemBuilder: (context, idx) {
                            final msg = filtered[idx];
                            final unread =
                                !widget.appState.isMessageSeen(msg.id);
                            if (msg.kind == AppMessageKind.notepad) {
                              return _NotepadPreviewCard(
                                message: msg,
                                isUnread: unread,
                                onTap: () => NotepadDialog.show(
                                  context,
                                  message: msg,
                                  onDismiss: () =>
                                      widget.appState.markMessageSeen(msg.id),
                                  onDismissForever: () =>
                                      widget.appState.dismissMessage(msg.id),
                                ),
                                onDismiss: () =>
                                    widget.appState.dismissMessage(msg.id),
                              );
                            }
                            return SystemMessageCard(
                              message: msg,
                              isUnread: unread,
                              onTap: () =>
                                  widget.appState.markMessageSeen(msg.id),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: selected ? p.onAccent : p.textPrimary,
      ),
      selectedColor: p.accent,
      backgroundColor: p.surface,
      side: BorderSide(color: selected ? p.accent : p.border),
      onSelected: (_) => onTap(),
    );
  }
}

/// Compact torn-paper Notepad preview card inside the Messages list.
class _NotepadPreviewCard extends StatelessWidget {
  const _NotepadPreviewCard({
    required this.message,
    required this.isUnread,
    required this.onTap,
    required this.onDismiss,
  });

  final AppMessage message;
  final bool isUnread;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(10),
              bottomRight: Radius.circular(10),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Image.asset(
                'assets/notepad.png',
                fit: BoxFit.fitWidth,
                width: double.infinity,
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                decoration: const BoxDecoration(
                  color: NotepadDialog.paperColor,
                  borderRadius: BorderRadius.only(
                    bottomLeft: Radius.circular(10),
                    bottomRight: Radius.circular(10),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            message.title,
                            style: NotepadDialog.notepadFont(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: NotepadDialog.inkColor,
                              height: 1.1,
                            ),
                          ),
                        ),
                        if (isUnread)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: NotepadDialog.inkColor,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'NEW',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: NotepadDialog.paperColor,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      message.proseBody,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: NotepadDialog.notepadFont(
                        fontSize: 18,
                        color: NotepadDialog.inkColor,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        InkWell(
                          onTap: onDismiss,
                          borderRadius: BorderRadius.circular(6),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.close_rounded,
                                  size: 13,
                                  color: NotepadDialog.inkMuted,
                                ),
                                SizedBox(width: 3),
                                Text(
                                  'Dismiss',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: NotepadDialog.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const Text(
                          'Tap to open full note →',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: NotepadDialog.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
