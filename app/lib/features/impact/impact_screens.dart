import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/rows.dart';
import '../../core/store.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../donor/campaign_screens.dart';

/// Stories that the admin has published.
class StoriesPage extends StatelessWidget {
  const StoriesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const PageBody(
      maxWidth: 1120,
      children: [
        Text('Impact stories', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
        Text('Who was helped, what was purchased and what changed.', style: TextStyle(color: AppColors.muted)),
        SizedBox(height: 18),
        StoryList(),
      ],
    );
  }
}

class StoryList extends StatelessWidget {
  const StoryList({super.key, this.limit = 60});
  final int limit;

  @override
  Widget build(BuildContext context) {
    return LiveList(
      collection: 'impact_stories',
      where: const {'visible': true},
      builder: (context, rows) {
        if (rows.isEmpty) return const EmptyState('Stories from completed work will appear here.', icon: Icons.auto_stories_outlined);
        return CardGrid(columns: 2, children: [for (final s in rows.take(limit)) StoryCard(s)]);
      },
    );
  }
}

class StoryCard extends StatelessWidget {
  const StoryCard(this.story, {super.key});
  final Rec story;

  @override
  Widget build(BuildContext context) {
    final s = story;
    return AppCard(
      padding: EdgeInsets.zero,
      onTap: () => openPage<void>(
        context,
        Scaffold(appBar: AppBar(title: const Text('Impact Story')), body: PageBody(maxWidth: 860, children: [StoryContent(s)])),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CoverImage(fileId: s.s('afterFileId'), category: s.s('category'), height: 220),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.s('campaignTitle'), style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.emerald)),
                const SizedBox(height: 4),
                Text(s.s('title'), style: const TextStyle(fontSize: 20, height: 1.25, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text(s.s('afterText'), maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 10),
                const Text('Read the story', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.green)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The full story. Also used by the admin before publishing.
class StoryContent extends StatelessWidget {
  const StoryContent(this.story, {super.key});
  final Rec story;

  @override
  Widget build(BuildContext context) {
    final s = story;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s.s('campaignTitle'), style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.emerald)),
        const SizedBox(height: 4),
        Text(s.s('title'), style: const TextStyle(fontSize: 28, height: 1.2, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        VerifiedOrg('${s.s('orgName')}, ${dateText(s.n('createdAt'))}'),
        const SizedBox(height: 18),
        TwoColumns(left: _side('Before', s.s('beforeText'), s.s('beforeFileId'), AppColors.amberSoft), right: _side('After', s.s('afterText'), s.s('afterFileId'), AppColors.soft)),
        _part(Icons.groups_outlined, 'Who received help?', s.s('whoHelped')),
        _part(Icons.shopping_bag_outlined, 'What was purchased?', s.s('purchased')),
        _part(Icons.volunteer_activism_outlined, 'How were the donations utilized?', s.s('howUsed')),
        if (s.s('reason').isNotEmpty) Notice('Admin: ${s.s('reason')}', isError: true),
      ],
    );
  }

  Widget _side(String title, String text, String fileId, Color color) {
    return AppCard(
      color: color,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (fileId.isNotEmpty) StoredImage(fileId, height: 240, fit: BoxFit.cover, radius: 0),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)), const SizedBox(height: 6), Text(text, style: const TextStyle(fontSize: 16, height: 1.45))],
            ),
          ),
        ],
      ),
    );
  }

  Widget _part(IconData icon, String title, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(radius: 22, backgroundColor: AppColors.soft, child: Icon(icon, color: AppColors.green)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)), const SizedBox(height: 4), Text(text, style: const TextStyle(fontSize: 16, height: 1.45))],
            ),
          ),
        ],
      ),
    );
  }
}

/// The organization's own stories, including those waiting for the admin.
class OrgStoriesPage extends StatelessWidget {
  const OrgStoriesPage({super.key, required this.orgId});
  final String orgId;

  @override
  Widget build(BuildContext context) {
    return PageBody(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(onPressed: () => openPage<void>(context, StoryForm(orgId: orgId)), icon: const Icon(Icons.add), label: const Text('Add Story')),
        ),
        const SizedBox(height: 14),
        LiveList(
          collection: 'impact_stories',
          where: {'orgId': orgId},
          builder: (context, rows) {
            if (rows.isEmpty) return const EmptyState('Show donors what their help achieved. Press Add Story to begin.', icon: Icons.auto_stories_outlined);
            return Column(
              children: [
                for (final s in rows)
                  AppCard(
                    onTap: () => openPage<void>(context, Scaffold(appBar: AppBar(title: const Text('Impact Story')), body: PageBody(maxWidth: 860, children: [StoryContent(s)]))),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [Text(s.s('title'), style: boldStyle), Text('${s.s('campaignTitle')}, ${dateText(s.n('createdAt'))}', style: mutedStyle)],
                          ),
                        ),
                        StatusChip(s.s('status')),
                      ],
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

class StoryForm extends StatefulWidget {
  const StoryForm({super.key, required this.orgId});
  final String orgId;
  @override
  State<StoryForm> createState() => _StoryFormState();
}

class _StoryFormState extends State<StoryForm> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _who = TextEditingController();
  final _bought = TextEditingController();
  final _used = TextEditingController();
  final _before = TextEditingController();
  final _after = TextEditingController();
  String _campaign = '';
  PickedImage? _beforeImage;
  PickedImage? _afterImage;
  bool _consent = false;

  @override
  void dispose() {
    for (final c in [_title, _who, _bought, _used, _before, _after]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    if (_campaign.isEmpty || !_consent) {
      showMessage(context, _campaign.isEmpty ? 'Choose a campaign.' : 'Please confirm the permission first.', isError: true);
      return;
    }
    final ok = await runAction(
      context,
      () => store.call('submitStory', {
        'campaignId': _campaign,
        'title': _title.text.trim(),
        'whoHelped': _who.text.trim(),
        'purchased': _bought.text.trim(),
        'howUsed': _used.text.trim(),
        'beforeText': _before.text.trim(),
        'afterText': _after.text.trim(),
        'consent': _consent,
        if (_beforeImage != null) 'beforeImage': _beforeImage!.toData(),
        if (_afterImage != null) 'afterImage': _afterImage!.toData(),
      }),
      success: 'Story sent to the admin for review.',
    );
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add Impact Story')),
      body: PageBody(
        maxWidth: 640,
        children: [
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                LiveList(
                  collection: 'campaigns',
                  where: {'orgId': widget.orgId},
                  builder: (context, rows) {
                    final usable = rows.where((c) => ['active', 'closed', 'completed'].contains(c.s('status')));
                    return ChoiceInput(label: 'Campaign', value: _campaign, options: {for (final c in usable) c.s('campaignId'): c.s('title')}, onChanged: (v) => setState(() => _campaign = v));
                  },
                ),
                TextInput('Story title', _title),
                TextInput('Who received help?', _who, lines: 2, hint: 'Describe the group. Do not write full names or addresses.'),
                TextInput('What was purchased?', _bought, lines: 2),
                TextInput('How were the donations utilized?', _used, lines: 3),
                TextInput('Before', _before, lines: 2),
                TextInput('After', _after, lines: 2),
              ],
            ),
          ),
          ImageInput(label: 'Before photo (optional)', image: _beforeImage, onPicked: (v) => setState(() => _beforeImage = v)),
          ImageInput(label: 'After photo (optional)', image: _afterImage, onPicked: (v) => setState(() => _afterImage = v)),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _consent,
            onChanged: (v) => setState(() => _consent = v ?? false),
            title: const Text('Everyone who can be recognized has agreed to be shown. For a child, the guardian has agreed.'),
          ),
          const SizedBox(height: 12),
          BusyButton(label: 'Send for Review', onPressed: _send),
        ],
      ),
    );
  }
}
