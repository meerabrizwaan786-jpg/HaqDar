import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/rows.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../impact/impact_screens.dart';
import '../public_dashboard/public_dashboard.dart';
import 'campaign_screens.dart';
import 'donations_screen.dart';
import 'profile_screens.dart';

/// Pages of the donor app. A phone shows four of them in the bottom menu;
/// Transparency and Impact Stories open from the home page.
enum DonorPage {
  home('Home', Icons.home_outlined, Icons.home),
  campaigns('Campaigns', Icons.campaign_outlined, Icons.campaign),
  transparency('Transparency', Icons.pie_chart_outline, Icons.pie_chart),
  stories('Impact Stories', Icons.auto_stories_outlined, Icons.auto_stories),
  donations('Donations', Icons.favorite_border, Icons.favorite),
  profile('Profile', Icons.person_outline, Icons.person);

  const DonorPage(this.label, this.icon, this.activeIcon);
  final String label;
  final IconData icon;
  final IconData activeIcon;
}

class DonorHome extends StatefulWidget {
  const DonorHome({super.key, required this.user});
  final Rec user;
  @override
  State<DonorHome> createState() => _DonorHomeState();
}

class _DonorHomeState extends State<DonorHome> {
  static const List<DonorPage> _phoneMenu = [DonorPage.home, DonorPage.campaigns, DonorPage.donations, DonorPage.profile];
  DonorPage _page = DonorPage.home;
  String _query = '';
  String _category = '';

  void _open(DonorPage page, {String query = '', String category = ''}) {
    setState(() {
      _page = page;
      _query = query;
      _category = category;
    });
  }

  Widget _body() {
    switch (_page) {
      case DonorPage.home:
        return _HomePage(user: widget.user, open: _open);
      case DonorPage.campaigns:
        return CampaignList(user: widget.user, query: _query, category: _category);
      case DonorPage.transparency:
        return const TransparencyPage();
      case DonorPage.stories:
        return const StoriesPage();
      case DonorPage.donations:
        return DonationsScreen(user: widget.user);
      case DonorPage.profile:
        return ProfileScreen(user: widget.user);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final body = KeyedSubtree(key: ValueKey<String>('${_page.name}/$_query/$_category'), child: _body());
    if (wide) {
      return Scaffold(
        body: Column(children: [_topMenu(), Expanded(child: body)]),
      );
    }
    final inMenu = _phoneMenu.contains(_page);
    return Scaffold(
      appBar: AppBar(
        leading: inMenu ? null : IconButton(tooltip: 'Back to home', icon: const Icon(Icons.arrow_back), onPressed: () => _open(DonorPage.home)),
        title: _page == DonorPage.home ? const AppLogo() : Text(_page.label),
        actions: const [DemoTag()],
      ),
      body: body,
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.white,
        selectedIndex: inMenu ? _phoneMenu.indexOf(_page) : 0,
        onDestinationSelected: (i) => _open(_phoneMenu[i]),
        destinations: [for (final p in _phoneMenu) NavigationDestination(icon: Icon(p.icon), selectedIcon: Icon(p.activeIcon, color: AppColors.green), label: p.label)],
      ),
    );
  }

  /// Website style menu for wide screens.
  Widget _topMenu() {
    return Material(
      color: Colors.white,
      shape: const Border(bottom: BorderSide(color: AppColors.line)),
      child: SizedBox(
        height: 72,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Row(
            children: [
              InkWell(onTap: () => _open(DonorPage.home), child: const AppLogo()),
              const Spacer(),
              const DemoTag(),
              for (final p in DonorPage.values)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: p == _page ? AppColors.green : AppColors.text,
                      backgroundColor: p == _page ? AppColors.soft : Colors.transparent,
                      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () => _open(p),
                    child: Text(p.label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

typedef OpenPage = void Function(DonorPage page, {String query, String category});

class _HomePage extends StatelessWidget {
  const _HomePage({required this.user, required this.open});
  final Rec user;
  final OpenPage open;

  @override
  Widget build(BuildContext context) {
    return PageBody(
      maxWidth: 1120,
      children: [
        _Hero(name: user.s('fullName').split(' ').first, open: open),
        const SizedBox(height: 20),
        TextField(
          textInputAction: TextInputAction.search,
          onSubmitted: (v) => open(DonorPage.campaigns, query: v.trim()),
          decoration: fieldStyle('Search campaigns', icon: Icons.search),
        ),
        const SizedBox(height: 16),
        CategoryPictures(onSelected: (c) => open(DonorPage.campaigns, category: c)),
        LiveList(collection: 'campaigns', where: const {'visible': true}, builder: (context, rows) => _campaigns(context, rows)),
        _Heading('Impact stories', action: 'Read all', onTap: () => open(DonorPage.stories)),
        const StoryList(limit: 2),
      ],
    );
  }

  Widget _campaigns(BuildContext context, List<Rec> rows) {
    final active = rows.where((c) => c.acceptsDonations).toList();
    if (active.isEmpty) return const EmptyState('There is no open campaign at the moment. Please check again soon.');
    // Featured: closest to the target, but not finished. Popular: most donations among the others.
    final featured = active.where((c) => c.progress < 1).toList()..sort((a, b) => b.progress.compareTo(a.progress));
    final top = featured.take(3).toList();
    final shown = top.map((c) => c.s('campaignId')).toSet();
    final popular = active.where((c) => !shown.contains(c.s('campaignId')) && c.n('donationCount') > 0).toList()
      ..sort((a, b) => b.n('donationCount').compareTo(a.n('donationCount')));
    final recent = rows.where((c) => c.n('lastDonationAt') > 0).toList()..sort((a, b) => b.n('lastDonationAt').compareTo(a.n('lastDonationAt')));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (top.isNotEmpty) ...[
          _Heading('Featured causes', action: 'See all', onTap: () => open(DonorPage.campaigns)),
          CardGrid(children: [for (final c in top) CampaignCard(c, user: user)]),
        ],
        const SizedBox(height: 14),
        _TrustBand(rows: rows, onTap: () => open(DonorPage.transparency)),
        if (popular.isNotEmpty) ...[
          const _Heading('Popular campaigns'),
          CardGrid(children: [for (final c in popular.take(3)) CampaignCard(c, user: user)]),
        ],
        if (recent.isNotEmpty) ...[
          const _Heading('Recently funded'),
          CardGrid(columns: 2, children: [for (final c in recent.take(4)) CampaignRow(c, user: user, note: 'Last donation on ${dateText(c.n('lastDonationAt'))}')]),
        ],
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.action, this.onTap});
  final String title;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 32, bottom: 14),
      child: Row(
        children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w700))),
          if (action != null) TextButton(onPressed: onTap, child: Text(action!, style: boldStyle)),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.name, required this.open});
  final String name;
  final OpenPage open;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 900;
        final text = Padding(
          padding: EdgeInsets.all(wide ? 44 : 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Welcome, $name', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.gold)),
              const SizedBox(height: 10),
              Text('Your kindness can change a life today', style: TextStyle(fontSize: wide ? 36 : 28, height: 1.15, fontWeight: FontWeight.w700, color: Colors.white)),
              const SizedBox(height: 12),
              const Text('Choose a verified cause, then follow your campaign\'s expenses and receipts.', style: TextStyle(fontSize: 16, height: 1.45, color: Color(0xFFDCEBE2))),
              const SizedBox(height: 22),
              Wrap(
                spacing: 12,
                runSpacing: 10,
                children: [
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.darkGreen),
                    onPressed: () => open(DonorPage.campaigns),
                    child: const Text('Donate Now'),
                  ),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(backgroundColor: Colors.transparent, foregroundColor: Colors.white, side: const BorderSide(color: Colors.white)),
                    onPressed: () => open(DonorPage.transparency),
                    child: const Text('See where money goes'),
                  ),
                ],
              ),
            ],
          ),
        );
        return ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: ColoredBox(
            color: AppColors.green,
            child: wide
                ? SizedBox(
                    height: 400,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: text),
                        Expanded(child: Image.asset('assets/images/hero.png', fit: BoxFit.cover, excludeFromSemantics: true)),
                      ],
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [Image.asset('assets/images/hero.png', height: 190, fit: BoxFit.cover, excludeFromSemantics: true), text],
                  ),
          ),
        );
      },
    );
  }
}

/// Live totals with a link to the full transparency page.
class _TrustBand extends StatelessWidget {
  const _TrustBand({required this.rows, required this.onTap});
  final List<Rec> rows;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      color: AppColors.soft,
      padding: const EdgeInsets.all(20),
      onTap: onTap,
      child: TwoColumns(
        left: const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Open books for everyone', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.darkGreen)),
              SizedBox(height: 6),
              Text('See what was received, what was spent and what is left. Verified expenses have a receipt checked by the admin.'),
            ],
          ),
        ),
        right: Column(
          children: [
            InfoRow('Donations received', money(sumOf(rows, 'collected'))),
            InfoRow('Verified expenses', money(sumOf(rows, 'verifiedTotal'))),
            const Align(
              alignment: Alignment.centerRight,
              child: Padding(padding: EdgeInsets.only(top: 6), child: Text('Open transparency dashboard', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.green))),
            ),
          ],
        ),
      ),
    );
  }
}
