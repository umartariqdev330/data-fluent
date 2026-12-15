import 'package:flutter/material.dart';

import '../models/workspace_models.dart';
import '../services/api_client.dart';
import '../services/workspace_services.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'async_body.dart';
import 'chat/chart_card.dart';
import 'skeleton.dart';

/// "My dashboard": charts pinned from chat answers, re-run with live data (cached a few minutes).
class PinnedDashboard extends StatefulWidget {
  const PinnedDashboard({super.key});

  @override
  State<PinnedDashboard> createState() => _PinnedDashboardState();
}

class _PinnedDashboardState extends State<PinnedDashboard> {
  final _service = PinService();
  List<PinnedChart>? _pins;
  String? _error;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool refresh = false}) async {
    setState(() {
      _refreshing = refresh;
      _error = null;
    });
    try {
      final pins = await _service.list(refresh: refresh);
      if (mounted) setState(() => _pins = pins);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _unpin(PinnedChart pin) async {
    if (await runWithToast(context, () => _service.unpin(pin.id), 'Unpinned')) {
      setState(() => _pins = _pins?.where((p) => p.id != pin.id).toList());
    }
  }

  Future<void> _move(PinnedChart pin, int delta) async {
    final pins = _pins;
    if (pins == null) return;
    final from = pins.indexOf(pin);
    final to = (from + delta).clamp(0, pins.length - 1);
    if (from == to) return;
    setState(() {
      pins.removeAt(from);
      pins.insert(to, pin);
    });
    await runWithToast(context, () => _service.move(pin.id, to), '');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pins = _pins;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(Icons.push_pin_rounded, color: theme.colorScheme.primary, size: 18),
            ),
            const SizedBox(width: Space.md),
            Expanded(child: Text('My Dashboard', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
            if (pins != null && pins.isNotEmpty)
              IconButton(
                tooltip: 'Refresh with live data',
                onPressed: _refreshing ? null : () => _load(refresh: true),
                icon: _refreshing
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh_rounded),
              ),
          ],
        ),
        const SizedBox(height: Space.md),
        if (_error != null)
          Text(_error!, style: TextStyle(color: theme.colorScheme.error))
        else if (pins == null)
          const SkeletonCard(height: 180)
        else if (pins.isEmpty)
          _EmptyHint()
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 640 ? 2 : 1;
              final width = (constraints.maxWidth - Space.md * (columns - 1)) / columns;
              return Wrap(
                spacing: Space.md,
                runSpacing: Space.md,
                children: [
                  for (var i = 0; i < pins.length; i++)
                    SizedBox(
                      width: width,
                      child: _PinTile(
                        pin: pins[i],
                        onUnpin: () => _unpin(pins[i]),
                        onMoveUp: i > 0 ? () => _move(pins[i], -1) : null,
                        onMoveDown: i < pins.length - 1 ? () => _move(pins[i], 1) : null,
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _PinTile extends StatelessWidget {
  final PinnedChart pin;
  final VoidCallback onUnpin;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;

  const _PinTile({required this.pin, required this.onUnpin, this.onMoveUp, this.onMoveDown});

  @override
  Widget build(BuildContext context) {
    final muted = AppColors.of(context).muted;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.push_pin, size: 16, color: theme.colorScheme.primary),
            const SizedBox(width: Space.xs),
            Expanded(
              child: Text(
                pin.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              tooltip: 'Unpin from dashboard',
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.push_pin_outlined, size: 18, color: theme.colorScheme.error),
              onPressed: onUnpin,
            ),
            PopupMenuButton<VoidCallback>(
              tooltip: 'Chart options',
              icon: Icon(Icons.more_vert_rounded, size: 18, color: muted),
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                if (onMoveUp != null)
                  PopupMenuItem(
                    value: onMoveUp,
                    child: const Row(
                      children: [
                        Icon(Icons.arrow_upward_rounded, size: 18),
                        SizedBox(width: Space.sm),
                        Text('Move earlier'),
                      ],
                    ),
                  ),
                if (onMoveDown != null)
                  PopupMenuItem(
                    value: onMoveDown,
                    child: const Row(
                      children: [
                        Icon(Icons.arrow_downward_rounded, size: 18),
                        SizedBox(width: Space.sm),
                        Text('Move later'),
                      ],
                    ),
                  ),
                PopupMenuItem(
                  value: onUnpin,
                  child: Row(
                    children: [
                      Icon(Icons.push_pin_outlined, size: 18, color: theme.colorScheme.error),
                      const SizedBox(width: Space.sm),
                      Text('Unpin from dashboard', style: TextStyle(color: theme.colorScheme.error)),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        Text(
          [
            pin.connectionName,
            if (pin.refreshedAt != null) 'updated ${timeAgo(pin.refreshedAt!)}',
          ].join(' · '),
          style: TextStyle(color: muted, fontSize: 12),
        ),
        const SizedBox(height: Space.sm),
        if (pin.error.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: Text(pin.error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          )
        else if (pin.chart == null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: Text('No chart for the current data (${pin.rowCount} rows).', style: TextStyle(color: muted)),
            ),
          )
        else
          ChartCard(spec: pin.chart!),
      ],
    );
  }
}

class _EmptyHint extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final muted = AppColors.of(context).muted;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.of(context).border),
      ),
      child: Row(
        children: [
          Icon(Icons.push_pin_outlined, color: muted, size: 24),
          const SizedBox(width: Space.md),
          Expanded(
            child: Text(
              'Pin charts here: ask a question in chat, then tap the pin icon (📌) on the answer to pin it to your dashboard. '
              'Pinned charts show live data each time you open Home.',
              style: TextStyle(color: muted, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

