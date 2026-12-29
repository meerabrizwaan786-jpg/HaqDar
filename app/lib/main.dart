import 'package:flutter/material.dart';

import 'backend/demo_store.dart';
import 'backend/firebase_store.dart';
import 'core/config.dart';
import 'core/rows.dart';
import 'core/store.dart';
import 'core/theme.dart';
import 'core/widgets.dart';
import 'features/admin/admin_home.dart';
import 'features/auth/auth_screens.dart';
import 'features/donor/donor_home.dart';
import 'features/organization/org_home.dart';
import 'services/push.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String? problem;
  try {
    store = backendMode == 'demo' ? await DemoStore.start() : await FirebaseStore.start();
  } catch (e) {
    problem = e.toString();
  }
  runApp(TransparentWelfareApp(problem: problem));
}

class TransparentWelfareApp extends StatelessWidget {
  const TransparentWelfareApp({super.key, this.problem});
  final String? problem;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HaqDar',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: problem == null ? const AppGate() : StartProblem(problem!),
    );
  }
}

class StartProblem extends StatelessWidget {
  const StartProblem(this.message, {super.key});
  final String message;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: PageBody(children: [const SectionTitle('The app could not start'), Notice(message, isError: true)]),
    );
  }
}

/// Decides which part of the app to show: login, donor, organization or admin.
class AppGate extends StatefulWidget {
  const AppGate({super.key});
  @override
  State<AppGate> createState() => _AppGateState();
}

class _AppGateState extends State<AppGate> {
  final Stream<Account?> _accounts = store.accountChanges;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Account?>(
      stream: _accounts,
      initialData: store.account,
      builder: (context, snap) {
        final account = snap.data;
        if (account == null) return const WelcomeScreen();
        return Material(
          color: AppColors.warm,
          child: LiveDoc(
            key: ValueKey<String>(account.uid),
            collection: 'users',
            id: account.uid,
            builder: (context, user) => _home(account, user),
          ),
        );
      },
    );
  }

  Widget _home(Account account, Rec? user) {
    if (user == null) return const RegisterScreen(completeProfile: true);
    if (user.s('status') == 'suspended') return const BlockedScreen();
    if (!account.verified && user.s('role') != 'admin') return VerifyEmailScreen(email: account.email);
    registerPush(account.uid);
    switch (user.s('role')) {
      case 'admin':
        return const AdminHome();
      case 'organization':
        return OrgHome(user: user);
      default:
        return DonorHome(user: user);
    }
  }
}
