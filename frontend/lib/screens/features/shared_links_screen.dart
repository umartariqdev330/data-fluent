import 'package:flutter/material.dart';

import '../../models/workspace_models.dart';
import '../../services/workspace_services.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/async_body.dart';
import '../../widgets/feedback.dart';
import '../../widgets/page_layout.dart';

/// Active share links (report downloads anyone with the link can open), with revoke.
class SharedLinksScreen extends StatefulWidget {
  const SharedLinksScreen({super.key});

  @override
  State<SharedLinksScreen> createState() => _SharedLinksScreenState();
}

class _SharedLinksScreenState extends State<SharedLinksScreen> {
  final _service = ShareService();
  late Future<List<ShareLink>> _links = _service.list();

  void _reload() => setState(() => _links = _service.list());

  Future<void> _revoke(ShareLink link) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Revoke this link?',
      message: 'Anyone who has it will no longer be able to download the report.',
    );
    if (!confirmed || !mounted) return;
    if (await runWithToast(context, () => _service.revoke(link.id), 'Link revoked')) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Shared links')),
      body: AsyncBody<List<ShareLink>>(
        future: _links,
        onRetry: _reload,
        builder: (context, links) => PageBody(
          maxWidth: 680,
          onRefresh: () async => _reload(),
          children: [
            if (links.isEmpty)
              const EmptyState(
                icon: Icons.link_off_rounded,
                title: 'No active links',
                message: 'Share an answer from its ⋯ menu > Share link. Links expire on their own.',
              ),
            for (final link in links)
              Card(
                margin: const EdgeInsets.only(bottom: Space.md),
                child: ListTile(
                  leading: Icon(link.format == 'pdf' ? Icons.picture_as_pdf_outlined : Icons.grid_on_rounded),
                  title: Text('${link.format.toUpperCase()} report'),
                  subtitle: Text(
                    'Expires ${shortDate(link.expiresAt.toLocal())} · ${plural(link.downloads, 'download')}',
                    style: TextStyle(color: AppColors.of(context).muted),
                  ),
                  trailing: TextButton(onPressed: () => _revoke(link), child: const Text('Revoke')),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
