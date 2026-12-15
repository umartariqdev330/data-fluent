import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_theme.dart';

/// Modern, elevated message input pinned to the bottom of the chat.
/// On hardware keyboards Enter sends and Shift+Enter inserts a new line.
class ChatComposer extends StatefulWidget {
  final TextEditingController controller;
  final bool enabled;
  final bool sending;
  final String hint;
  final VoidCallback onSend;

  const ChatComposer({
    super.key,
    required this.controller,
    required this.enabled,
    required this.sending,
    required this.hint,
    required this.onSend,
  });

  @override
  State<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends State<ChatComposer> {
  late final _focus = FocusNode(onKeyEvent: _handleKey);

  bool get _hasText => widget.controller.text.trim().isNotEmpty;
  bool get _canSend => widget.enabled && !widget.sending && _hasText;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    _focus.dispose();
    super.dispose();
  }

  void _onTextChanged() => setState(() {});

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    final isEnter = event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (event is KeyDownEvent && isEnter && !HardwareKeyboard.instance.isShiftPressed) {
      if (_canSend) widget.onSend();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final app = AppColors.of(context);
    final showHint = MediaQuery.sizeOf(context).width >= Breakpoints.compact;

    return Container(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, Space.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: app.border.withValues(alpha: 0.6),
          ),
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: _focus.hasFocus ? theme.colorScheme.surface : app.tint,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: _focus.hasFocus
                        ? primary.withValues(alpha: 0.6)
                        : app.border,
                    width: _focus.hasFocus ? 1.5 : 1.0,
                  ),
                  boxShadow: _focus.hasFocus
                      ? [BoxShadow(color: Brand.orange.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 6))]
                      : null,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12, right: 6),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: primary.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.auto_awesome_rounded,
                          size: 16,
                          color: primary,
                        ),
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        controller: widget.controller,
                        focusNode: _focus,
                        enabled: widget.enabled,
                        minLines: 1,
                        maxLines: 6,
                        maxLength: 2000,
                        textCapitalization: TextCapitalization.sentences,
                        keyboardType: TextInputType.multiline,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 15,
                          height: 1.4,
                        ),
                        decoration: InputDecoration(
                          hintText: widget.hint,
                          hintStyle: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                            fontSize: 14,
                          ),
                          counterText: '',
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6, left: 6),
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: widget.sending
                            ? const Padding(
                                padding: EdgeInsets.all(10),
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Container(
                                decoration: BoxDecoration(
                                  gradient: _canSend ? Brand.gradient : null,
                                  color: _canSend
                                      ? null
                                      : app.border,
                                  shape: BoxShape.circle,
                                  boxShadow: _canSend
                                      ? [
                                          BoxShadow(
                                            color: Brand.orange.withValues(alpha: 0.4),
                                            blurRadius: 8,
                                            offset: const Offset(0, 2),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: IconButton(
                                  tooltip: 'Send question',
                                  onPressed: _canSend ? widget.onSend : null,
                                  icon: Icon(
                                    Icons.arrow_upward_rounded,
                                    size: 20,
                                    color: _canSend
                                        ? Colors.white
                                        : app.muted,
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
              if (showHint)
                Padding(
                  padding: const EdgeInsets.only(top: Space.xs + 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.verified_user_rounded,
                        size: 11,
                        color: app.muted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Read-only · your records never go to the AI · Enter to send',
                        style: TextStyle(
                          fontSize: 11,
                          color: app.muted,
                          fontWeight: FontWeight.w500,
                        ),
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
