import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../core/store.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../public_dashboard/public_dashboard.dart';


/// Frame of the welcome, login and sign-up pages. Wide screens show the illustration
/// behind a white card. Phones show it on top and the content below.
class AuthFrame extends StatelessWidget {
  const AuthFrame({super.key, required this.children, this.smallImage = false});
  final List<Widget> children;
  final bool smallImage;

  @override
  Widget build(BuildContext context) {
    final content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: children);
    return Scaffold(
      backgroundColor: Colors.white,
      body: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth;
          if (width >= 1180) {
            return Stack(
              fit: StackFit.expand,
              children: [
                Image.asset('assets/images/welcome_wide.png', fit: BoxFit.cover, alignment: Alignment.bottomLeft, excludeFromSemantics: true),
                Align(
                  alignment: Alignment.centerRight,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 24),
                    child: SizedBox(
                      width: 484,
                      child: Card(
                        margin: EdgeInsets.zero,
                        elevation: 14,
                        color: Colors.white,
                        shadowColor: const Color(0x550F4E36),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                        child: Padding(padding: const EdgeInsets.fromLTRB(32, 28, 32, 28), child: content),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }
          final phone = width < 600;
          final height = phone ? width * (smallImage ? 0.5 : 0.72) : width * 0.42;
          return SafeArea(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Image.asset(
                    phone ? 'assets/images/welcome_tall.png' : 'assets/images/welcome_wide.png',
                    height: height,
                    fit: BoxFit.cover,
                    alignment: phone && smallImage ? const Alignment(0, 0.6) : Alignment.bottomCenter,
                    excludeFromSemantics: true,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 36),
                    child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460), child: content)),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Back button, title and an optional action at the top of the login and sign-up cards.
class _AuthTitle extends StatelessWidget {
  const _AuthTitle(this.title, this.text, {this.onLogout});
  final String title;
  final String text;
  final VoidCallback? onLogout;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (Navigator.canPop(context)) IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back), onPressed: () => Navigator.pop(context)),
            const Spacer(),
            if (onLogout != null) TextButton(onPressed: onLogout, child: const Text('Logout')),
          ],
        ),
        Image.asset('assets/images/logo_full.png', height: 84, fit: BoxFit.contain, semanticLabel: 'HaqDar'),
        const SizedBox(height: 16),
        Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, height: 1.2, fontWeight: FontWeight.w700, color: AppColors.text)),
        const SizedBox(height: 6),
        Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.45, color: AppColors.muted)),
        const SizedBox(height: 22),
      ],
    );
  }
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final big = FilledButton.styleFrom(minimumSize: const Size(64, 52), textStyle: const TextStyle(fontFamily: 'DMSans', fontSize: 17, fontWeight: FontWeight.w600));
    return AuthFrame(
      children: [
        Image.asset('assets/images/logo_full.png', height: 112, fit: BoxFit.contain, semanticLabel: 'HaqDar'),
        const SizedBox(height: 10),
        const Text('Every Donation. The Right Destination.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF27845D))),
        const SizedBox(height: 18),
        const Text('Give with Trust. Make an Impact.', textAlign: TextAlign.center, style: TextStyle(fontSize: 26, height: 1.2, fontWeight: FontWeight.w700, color: AppColors.text)),
        const SizedBox(height: 20),
        FilledButton(style: big, onPressed: () => openPage<void>(context, const RegisterScreen()), child: const Text('Create Account')),
        const SizedBox(height: 12),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(64, 52), side: const BorderSide(color: AppColors.green, width: 2), textStyle: const TextStyle(fontFamily: 'DMSans', fontSize: 17, fontWeight: FontWeight.w600)),
          onPressed: () => openPage<void>(context, const LoginScreen()),
          child: const Text('Login'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => openPage<void>(context, const PublicDashboard()),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(child: Text('Explore Public Transparency Dashboard', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
              SizedBox(width: 6),
              Icon(Icons.arrow_forward, size: 18),
            ],
          ),
        ),
        // The demo accounts do not exist in a real Firebase project.
        if (backendMode != 'firebase') ...[
          const Divider(height: 26),
          const Text('Want to explore the demo?', textAlign: TextAlign.center, style: mutedStyle),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in const {'Donor': 'donor@demo.com', 'Organization': 'org@demo.com', 'Admin': 'admin@demo.com'}.entries)
                ActionChip(label: Text('${e.key} Demo'), onPressed: () => runAction(context, () => store.signIn(e.value, 'Demo@123'))),
            ],
          ),
        ],
      ],
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _busy = false;
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    final ok = await runAction(context, action);
    if (ok && mounted) Navigator.popUntil(context, (r) => r.isFirst);
  }

  Future<void> _login() async {
    if (_busy || !_form.currentState!.validate()) return;
    _busy = true;
    await _run(() => store.signIn(_email.text.trim(), _password.text));
    _busy = false;
  }

  Future<void> _reset() async {
    final email = _email.text.trim();
    if (checkEmail(email) != null) {
      showMessage(context, 'Enter your email address first.', isError: true);
      return;
    }
    await runAction(context, () => store.resetPassword(email), success: 'If this email has an account, a reset link has been sent.');
  }

  @override
  Widget build(BuildContext context) {
    return AuthFrame(
      smallImage: true,
      children: [
        const _AuthTitle('Welcome back', 'Login to your HaqDar account.'),
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextInput('Email', _email, keyboard: TextInputType.emailAddress, hint: 'name@gmail.com', check: checkEmail, live: true),
              TextInput('Password', _password, hidden: true, live: true, onSubmit: _login),
              BusyButton(label: 'Login', onPressed: _login),
              TextButton(onPressed: _reset, child: const Text('Forgot password?')),
              if (!store.isDemo) BusyButton(label: 'Continue with Google', outlined: true, icon: Icons.login, onPressed: () => _run(store.signInWithGoogle)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Creates an account. With [completeProfile] the login already exists
/// (for example after Google sign-in) and only the details are missing.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, this.completeProfile = false});
  final bool completeProfile;
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(text: store.account?.name ?? '');
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _again = TextEditingController();
  final _phone = TextEditingController();
  final _orgName = TextEditingController();
  final _regNo = TextEditingController();
  final _orgPhone = TextEditingController();
  final _address = TextEditingController();
  final _about = TextEditingController();
  final _person = TextEditingController();
  String _role = 'donor';
  int _step = 0;
  PickedImage? _certificate;
  PickedImage? _logo;

  bool get _isOrg => _role == 'organization';

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _again, _phone, _orgName, _regNo, _orgPhone, _address, _about, _person]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _next() async {
    if (!_form.currentState!.validate()) return;
    if (_isOrg && _step == 0) {
      setState(() => _step = 1);
      return;
    }
    if (_isOrg && _certificate == null) {
      showMessage(context, 'Add a photo of the registration certificate.', isError: true);
      return;
    }
    final data = <String, dynamic>{
      'role': _role,
      'fullName': _name.text.trim(),
      'phone': _phone.text.trim(),
      if (_isOrg) ...{
        'organization': <String, dynamic>{
          'name': _orgName.text.trim(),
          'registrationNo': _regNo.text.trim(),
          'phone': _orgPhone.text.trim(),
          'address': _address.text.trim(),
          'description': _about.text.trim(),
          'representative': _person.text.trim(),
        },
        'certificate': _certificate!.toData(),
        if (_logo != null) 'logo': _logo!.toData(),
      },
    };
    final ok = await runAction(context, () async {
      // After a failed attempt the login may already exist, so it is not created twice.
      if (store.account == null) await store.signUp(_email.text.trim(), _password.text);
      await store.call('registerProfile', data);
    });
    if (ok && mounted) Navigator.popUntil(context, (r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final complete = widget.completeProfile;
    return AuthFrame(
      smallImage: true,
      children: [
        _AuthTitle(
          complete ? 'Complete your profile' : 'Create your account',
          _isOrg ? 'Join as a verified welfare organization.' : 'Donate and follow where the money goes.',
          onLogout: complete ? () => logout(context) : null,
        ),
        Form(
          key: _form,
          child: Column(
            key: ValueKey(_step),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _step == 0 ? _personFields(complete) : _orgFields(),
          ),
        ),
        const SizedBox(height: 6),
        BusyButton(label: _isOrg && _step == 0 ? 'Next' : 'Create Account', onPressed: _next),
        if (_step == 1) TextButton(onPressed: () => setState(() => _step = 0), child: const Text('Back')),
      ],
    );
  }

  List<Widget> _personFields(bool complete) {
    return [
      const Text('I am joining as', style: boldStyle),
      const SizedBox(height: 8),
      Wrap(
        spacing: 10,
        children: [
          ChoiceChip(label: const Text('Donor'), selected: !_isOrg, onSelected: (_) => setState(() => _role = 'donor')),
          ChoiceChip(label: const Text('Welfare organization'), selected: _isOrg, onSelected: (_) => setState(() => _role = 'organization')),
        ],
      ),
      const SizedBox(height: 18),
      TextInput('Full name', _name, check: checkName, live: true),
      if (!complete) ...[
        TextInput('Email', _email, keyboard: TextInputType.emailAddress, hint: 'name@gmail.com', check: checkEmail, live: true),
        TextInput('Password', _password, hidden: true, help: 'At least 8 characters, with a capital letter, a small letter and a number.', check: checkPassword, live: true),
        TextInput('Confirm password', _again, hidden: true, check: (v) => v == _password.text ? null : 'The passwords do not match', live: true),
      ],
      TextInput('Phone number', _phone, optional: true, keyboard: TextInputType.phone, hint: '0300 1234567', check: checkPhone, live: true),
    ];
  }

  List<Widget> _orgFields() {
    return [
      const Text('Organization details', style: boldStyle),
      const SizedBox(height: 12),
      TextInput('Organization name', _orgName, check: atLeast(3), live: true),
      TextInput('Registration number', _regNo, check: atLeast(3), live: true),
      TextInput('Organization phone', _orgPhone, keyboard: TextInputType.phone, hint: '042 35761234', check: checkPhone, live: true),
      TextInput('Address', _address, lines: 2, check: atLeast(10), live: true),
      TextInput('Authorized representative', _person, check: checkName, live: true),
      TextInput('About the organization', _about, lines: 3, check: atLeast(20), live: true),
      ImageInput(label: 'Registration certificate', help: 'Only the admin can see this.', image: _certificate, onPicked: (v) => setState(() => _certificate = v)),
      ImageInput(label: 'Logo (optional)', image: _logo, camera: false, onPicked: (v) => setState(() => _logo = v)),
    ];
  }
}

class VerifyEmailScreen extends StatelessWidget {
  const VerifyEmailScreen({super.key, required this.email});
  final String email;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Verify your email'), actions: [TextButton(onPressed: () => logout(context), child: const Text('Logout'))]),
      body: PageBody(
        maxWidth: 480,
        children: [
          const SizedBox(height: 24),
          const Icon(Icons.mark_email_unread_outlined, size: 64, color: AppColors.green),
          const SizedBox(height: 16),
          Text('We sent a link to $email. Open it, then come back and press the button below.', textAlign: TextAlign.center),
          const SizedBox(height: 24),
          BusyButton(
            label: 'I have verified my email',
            onPressed: () async {
              await runAction(context, store.refreshAccount);
              if (context.mounted && store.account?.verified != true) showMessage(context, 'Your email is not verified yet.', isError: true);
            },
          ),
          const SizedBox(height: 10),
          BusyButton(label: 'Send the link again', outlined: true, onPressed: () => runAction(context, store.sendVerification, success: 'Verification email sent.')),
        ],
      ),
    );
  }
}

class BlockedScreen extends StatelessWidget {
  const BlockedScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Account suspended'), actions: [TextButton(onPressed: () => logout(context), child: const Text('Logout'))]),
      body: const PageBody(children: [Notice('Your account is suspended. Please contact the platform admin.', isError: true)]),
    );
  }
}
