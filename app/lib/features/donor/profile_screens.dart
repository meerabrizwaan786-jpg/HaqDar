import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/rows.dart';
import '../../core/store.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../public_dashboard/public_dashboard.dart';
import 'feedback_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.user});
  final Rec user;

  @override
  Widget build(BuildContext context) {
    final name = user.s('fullName');
    return PageBody(
      maxWidth: 560,
      children: [
        const SizedBox(height: 12),
        CircleAvatar(
          radius: 36,
          backgroundColor: AppColors.soft,
          child: Text(name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: AppColors.darkGreen)),
        ),
        const SizedBox(height: 10),
        Text(name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
        Text(user.s('email'), textAlign: TextAlign.center, style: mutedStyle),
        const SizedBox(height: 20),
        _item(context, Icons.person_outline, 'Personal information & settings', () => openPage<void>(context, EditProfileScreen(user: user))),
        LiveList(
          collection: 'notifications',
          where: {'userId': user.s('uid'), 'isRead': false},
          builder: (context, unread) => _item(context, Icons.notifications_none, unread.isEmpty ? 'Notifications' : 'Notifications (${unread.length} new)', () => openPage<void>(context, NotificationsScreen(uid: user.s('uid')))),
        ),
        _item(context, Icons.feedback_outlined, 'Feedback & complaints', () => openPage<void>(context, const FeedbackScreen())),
        _item(context, Icons.public, 'Public transparency dashboard', () => openPage<void>(context, const PublicDashboard())),
        _item(context, Icons.logout, 'Logout', () => logout(context)),
      ],
    );
  }

  Widget _item(BuildContext context, IconData icon, String label, VoidCallback onTap) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      onTap: onTap,
      child: Row(
        children: [Icon(icon, color: AppColors.green), const SizedBox(width: 14), Expanded(child: Text(label, style: boldStyle)), const Icon(Icons.chevron_right, color: AppColors.muted)],
      ),
    );
  }
}

class EditProfileScreen extends StatelessWidget {
  const EditProfileScreen({super.key, required this.user});
  final Rec user;
  @override
  Widget build(BuildContext context) {
    return Scaffold(appBar: AppBar(title: const Text('Personal information')), body: PageBody(maxWidth: 520, children: [ProfileForm(user: user)]));
  }
}

/// Shared by donors and organization staff.
class ProfileForm extends StatefulWidget {
  const ProfileForm({super.key, required this.user});
  final Rec user;
  @override
  State<ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<ProfileForm> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(text: widget.user.s('fullName'));
  late final TextEditingController _phone = TextEditingController(text: widget.user.s('phone'));
  late bool _showName = widget.user['showNameToOrg'] != false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          TextInput('Full name', _name, check: checkName, live: true),
          TextInput('Phone number', _phone, optional: true, keyboard: TextInputType.phone, check: checkPhone, live: true),
          if (widget.user.s('role') == 'donor')
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Show my name to organizations'),
              subtitle: const Text('If off, new donations appear as "Anonymous donor".'),
              value: _showName,
              onChanged: (v) => setState(() => _showName = v),
            ),
          const SizedBox(height: 12),
          BusyButton(
            label: 'Save',
            onPressed: () async {
              if (!_form.currentState!.validate()) return;
              await runAction(context, () => store.call('updateProfile', {'fullName': _name.text.trim(), 'phone': _phone.text.trim(), 'showNameToOrg': _showName}), success: 'Saved.');
            },
          ),
        ],
      ),
    );
  }
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key, required this.uid});
  final String uid;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [TextButton(onPressed: () => runAction(context, () => store.call('markNotificationsRead')), child: const Text('Mark all read'))],
      ),
      body: PageBody(children: [NotificationList(uid: uid)]),
    );
  }
}

class NotificationList extends StatelessWidget {
  const NotificationList({super.key, required this.uid, this.limit = 100});
  final String uid;
  final int limit;

  @override
  Widget build(BuildContext context) {
    return LiveList(
      collection: 'notifications',
      where: {'userId': uid},
      builder: (context, rows) {
        if (rows.isEmpty) return const EmptyState('Updates about donations, expenses and receipts will appear here.', icon: Icons.notifications_none);
        return Column(
          children: [
            for (final n in rows.take(limit))
              AppCard(
                color: n.yes('isRead') ? Colors.white : AppColors.soft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Expanded(child: Text(n.s('title'), style: boldStyle)), const SizedBox(width: 8), Text(dateText(n.n('createdAt')), style: mutedStyle)],
                    ),
                    const SizedBox(height: 2),
                    Text(n.s('body')),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
