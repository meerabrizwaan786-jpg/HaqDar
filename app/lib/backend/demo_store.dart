import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../core/format.dart';
import '../core/rows.dart';
import '../core/store.dart';
import '../core/validators.dart';
import 'demo_logic.dart';

/// Runs the whole app with sample data in memory. Nothing is saved after a restart.
class DemoStore implements Store {
  DemoStore._();

  static Future<DemoStore> start() async {
    final s = DemoStore._();
    await s._seed();
    return s;
  }

  static const int _day = 24 * 3600 * 1000;
  final Map<String, Map<String, Rec>> _data = {};
  final Map<String, String> _passwords = {};
  final StreamController<void> _changes = StreamController<void>.broadcast();
  final StreamController<Account?> _accounts = StreamController<Account?>.broadcast();
  Account? _account;
  int _counter = 1000;

  @override
  bool get isDemo => true;

  // ---------- account ----------
  @override
  Account? get account => _account;

  @override
  Stream<Account?> get accountChanges => Stream<Account?>.multi((c) {
        c.add(_account);
        final sub = _accounts.stream.listen(c.add);
        c.onCancel = () {
          sub.cancel();
        };
      });

  void _setAccount(Account? a) {
    _account = a;
    _accounts.add(a);
  }

  String _uidOf(String email) => 'user-${normalize(email)}';

  @override
  Future<void> signIn(String email, String password) async {
    await _pause();
    final key = email.toLowerCase();
    if (_passwords[key] != password) throw AppException('The email or password is not correct.');
    final uid = _uidOf(key);
    if (_get('users', uid)?.s('status') == 'suspended') throw AppException('This account is suspended.');
    _setAccount(Account(uid: uid, email: key, verified: true));
  }

  @override
  Future<void> signUp(String email, String password) async {
    await _pause();
    final key = email.toLowerCase();
    if (_passwords.containsKey(key)) throw AppException('An account with this email already exists. Please log in.');
    _passwords[key] = password;
    _setAccount(Account(uid: _uidOf(key), email: key, verified: true));
  }

  @override
  Future<void> signInWithGoogle() async => throw AppException('Google sign-in works only with Firebase. Use a demo account.');
  @override
  Future<void> resetPassword(String email) async => throw AppException('Password reset works only with Firebase.');
  @override
  Future<void> sendVerification() async {}
  @override
  Future<void> refreshAccount() async {}
  @override
  Future<void> signOut() async => _setAccount(null);

  // ---------- reading ----------
  Map<String, Rec> _col(String name) => _data.putIfAbsent(name, () => <String, Rec>{});
  Rec? _get(String collection, String id) => _col(collection)[id];

  List<Rec> _list(String collection, [Map<String, Object> where = const {}]) {
    return _col(collection).values.where((r) => where.entries.every((w) => r[w.key] == w.value)).toList();
  }

  @override
  Stream<List<Rec>> watch(String collection, {Map<String, Object> where = const {}, int? latest}) {
    return Stream<List<Rec>>.multi((c) {
      List<Rec> read() => _list(collection, where).map(Rec.from).toList();
      c.add(read());
      final sub = _changes.stream.listen((_) => c.add(read()));
      c.onCancel = () {
        sub.cancel();
      };
    });
  }

  @override
  Stream<Rec?> watchDoc(String collection, String id) {
    return Stream<Rec?>.multi((c) {
      Rec? read() {
        final r = _get(collection, id);
        return r == null ? null : Rec.from(r);
      }

      c.add(read());
      final sub = _changes.stream.listen((_) => c.add(read()));
      c.onCancel = () {
        sub.cancel();
      };
    });
  }

  // ---------- writing helpers ----------
  Future<void> _pause() => Future<void>.delayed(const Duration(milliseconds: 250));
  int get _now => DateTime.now().millisecondsSinceEpoch;
  String _id(String prefix) => '$prefix-${++_counter}';
  void _set(String collection, String id, Rec value) => _col(collection)[id] = value;
  void _update(String collection, String id, Rec value) => _col(collection)[id]!.addAll(value);
  Never _fail(String message) => throw AppException(message);

  Rec _need(String collection, String id, String label) => _get(collection, id) ?? _fail('$label was not found.');

  Rec _me() {
    final u = _account == null ? null : _get('users', _account!.uid);
    return u ?? _fail('Please log in first.');
  }

  Rec _role(String role) {
    final u = _me();
    if (u.s('role') != role) _fail('You are not allowed to do this.');
    if (u.s('status') != 'active') _fail('Your account is suspended.');
    return u;
  }

  Rec _org() {
    final org = _need('organizations', _role('organization').s('orgId'), 'Organization');
    if (org.s('status') != 'approved') _fail('Your organization must be approved first.');
    return org;
  }

  String _text(Rec d, String key, String label) {
    final v = d.s(key).trim();
    return v.isEmpty ? _fail('$label is required.') : v;
  }

  String _name(Rec d, String key, String label) {
    final v = _text(d, key, label);
    final problem = checkName(v);
    return problem == null ? v : _fail('$label: $problem.');
  }

  String _phone(Rec d, String key, String label, {bool optional = false}) {
    final v = d.s(key).trim();
    if (v.isEmpty && optional) return '';
    final problem = checkPhone(v);
    return problem == null ? v : _fail('$label: $problem.');
  }

  void _audit(Rec actor, String action, String type, String id, {String before = '', String after = '', String reason = ''}) {
    final logId = _id('LOG');
    _set('audit_logs', logId, {'logId': logId, 'actorUid': actor.s('uid'), 'actorName': actor.s('fullName'), 'actorRole': actor.s('role'), 'action': action, 'targetType': type, 'targetId': id, 'oldValue': before, 'newValue': after, 'reason': reason, 'createdAt': _now});
  }

  void _notify(Iterable<String> users, String title, String body, String type, [String relatedId = '']) {
    for (final userId in users.toSet()) {
      final id = _id('NTF');
      _set('notifications', id, {'notificationId': id, 'userId': userId, 'title': title, 'body': body, 'type': type, 'relatedId': relatedId, 'isRead': false, 'createdAt': _now});
    }
  }

  Iterable<String> get _admins => _list('users', {'role': 'admin'}).map((u) => u.s('uid')).toList();
  Iterable<String> _donorsOf(String campaignId) => _list('donations', {'campaignId': campaignId, 'paymentStatus': 'successful'}).map((d) => d.s('donorUid')).toList();

  String _file(Rec d, String key, String label, Rec meta, {bool required = true}) {
    final base64 = d.row(key).s('base64');
    if (base64.isEmpty) return required ? _fail('$label is required.') : '';
    final id = _id('FILE');
    _set('files', id, {'fileId': id, 'base64': base64, ...meta});
    return id;
  }

  void _month(String field, int amount) {
    final key = monthKey(_now);
    final m = _col('monthly_stats').putIfAbsent(key, () => <String, dynamic>{'month': key, 'donations': 0, 'verifiedExpenses': 0});
    m[field] = m.n(field) + amount;
  }

  void _risk(String type, String id, String name) {
    final open = _list('ai_alerts', {type == 'campaign' ? 'campaignId' : 'orgId': id, 'status': 'open'});
    _set('risk_scores', '${type}_$id', {'targetType': type, 'targetId': id, 'name': name, ...riskOf(open), 'openAlerts': open.length, 'reasons': open.map((a) => '${a.s('details')} (+${a.n('points')})').toList(), 'updatedAt': _now});
  }

  void _addAlerts(List<Rec> alerts, Rec campaign, String expenseId) {
    for (final a in alerts) {
      final id = _id('ALT');
      _set('ai_alerts', id, {'alertId': id, ...a, 'orgId': campaign.s('orgId'), 'orgName': campaign.s('orgName'), 'campaignId': campaign.s('campaignId'), 'campaignTitle': campaign.s('title'), 'expenseId': expenseId, 'status': 'open', 'resolution': '', 'createdAt': _now});
    }
    _risk('campaign', campaign.s('campaignId'), campaign.s('title'));
    _risk('organization', campaign.s('orgId'), campaign.s('orgName'));
  }

  void _showCampaign(String id, bool visible) {
    _update('campaigns', id, {'visible': visible});
    for (final e in _list('expenses', {'campaignId': id})) {
      e['visible'] = visible && e.s('status') != 'rejected';
    }
  }

  // ---------- actions ----------
  @override
  Future<Rec> call(String action, [Rec data = const {}]) async {
    await _pause();
    final result = _run(action, data);
    if (action != 'getFile' && action != 'suggestCategory') _changes.add(null);
    return result;
  }

  Rec _run(String action, Rec d) {
    switch (action) {
      case 'registerProfile':
        return _register(d);
      case 'updateProfile':
        _update('users', _me().s('uid'), {'fullName': _name(d, 'fullName', 'Full name'), 'phone': _phone(d, 'phone', 'Phone', optional: true), 'showNameToOrg': d['showNameToOrg'] != false});
        return {};
      case 'reviewOrganization':
        return _reviewOrganization(d);
      case 'createCampaign':
        return _createCampaign(d);
      case 'reviewCampaign':
        return _reviewCampaign(d);
      case 'donate':
        return _donate(d);
      case 'confirmTransfer':
        return _confirmTransfer(d);
      case 'getPaymentOptions':
        return {'safepay': true, 'sandbox': true, 'demo': true};
      case 'checkPayment':
        return _finishDemoPayment(d);
      case 'saveBankAccount':
        final org = _org();
        _set('bank_requests', org.s('orgId'), {'orgId': org.s('orgId'), 'orgName': org.s('name'), 'bankName': _text(d, 'bankName', 'Bank name'), 'accountTitle': _text(d, 'accountTitle', 'Account title'), 'iban': _text(d, 'iban', 'IBAN').replaceAll(RegExp(r'[\s-]'), '').toUpperCase(), 'status': 'pending', 'reason': '', 'createdAt': _now});
        _audit(_me(), 'Bank account submitted', 'bank_account', org.s('orgId'));
        _notify(_admins, 'Bank account to verify', org.s('name'), 'bank_account', org.s('orgId'));
        return {};
      case 'reviewBankAccount':
        return _reviewBankAccount(d);
      case 'suggestCategory':
        return {'category': suggestCategory(d.s('text'))};
      case 'submitExpense':
        return _submitExpense(d);
      case 'reviewExpense':
        return _reviewExpense(d);
      case 'resolveAlert':
        return _resolveAlert(d);
      case 'askAssistant':
        final u = _role('donor');
        final c = _need('campaigns', d.s('campaignId'), 'Campaign');
        return answerQuestion(question: _text(d, 'question', 'Question'), campaign: c, expenses: _list('expenses', {'campaignId': c.s('campaignId'), 'visible': true}), myDonations: _list('donations', {'donorUid': u.s('uid'), 'campaignId': c.s('campaignId')}));
      case 'saveBeneficiary':
        return _saveBeneficiary(d);
      case 'deleteBeneficiary':
        _org();
        _col('beneficiaries').remove(d.s('beneficiaryId'));
        return {};
      case 'submitStory':
        return _submitStory(d);
      case 'reviewStory':
        return _reviewStory(d);
      case 'submitComplaint':
        return _submitComplaint(d);
      case 'resolveComplaint':
        final admin = _role('admin');
        final c = _need('complaints', d.s('complaintId'), 'Complaint');
        _update('complaints', c.s('complaintId'), {'status': 'resolved', 'resolution': _text(d, 'resolution', 'Reply')});
        _audit(admin, 'Complaint resolved', 'complaint', c.s('complaintId'), reason: d.s('resolution'));
        _notify([c.s('donorUid')], 'Your ${c.s('type').toLowerCase()} has a reply', d.s('resolution'), 'complaint', c.s('complaintId'));
        return {};
      case 'generateReport':
        return _generateReport(d);
      case 'publishReport':
        final admin = _role('admin');
        final r = _need('reports', d.s('reportId'), 'Report');
        _update('reports', r.s('reportId'), {'status': 'published', 'visible': true, 'publishedBy': admin.s('fullName')});
        _audit(admin, 'Report published', 'report', r.s('reportId'));
        _notify(_list('donations', {'orgId': r.s('orgId'), 'paymentStatus': 'successful'}).map((x) => x.s('donorUid')).toList(), 'Monthly report available', '${r.s('orgName')}, ${monthName(r.s('month'))}', 'report', r.s('reportId'));
        return {};
      case 'setUserStatus':
        final admin = _role('admin');
        final u = _need('users', d.s('uid'), 'User');
        if (u.s('role') == 'admin') _fail('An admin account cannot be changed here.');
        _audit(admin, 'Account ${d.s('status')}', 'user', u.s('uid'), before: u.s('status'), after: d.s('status'));
        _update('users', u.s('uid'), {'status': d.s('status')});
        return {};
      case 'markNotificationsRead':
        for (final n in _list('notifications', {'userId': _me().s('uid')})) {
          n['isRead'] = true;
        }
        return {};
      case 'getFile':
        return {'base64': _need('files', d.s('fileId'), 'File').s('base64')};
      case 'savePushToken':
        return {};
    }
    return _fail('Unknown action.');
  }

  Rec _register(Rec d) {
    final a = _account ?? _fail('Please log in first.');
    if (_get('users', a.uid) != null) return {};
    final role = d.s('role') == 'organization' ? 'organization' : 'donor';
    final fullName = _name(d, 'fullName', 'Full name');
    final phone = _phone(d, 'phone', 'Phone', optional: true);
    var orgId = '';
    if (role == 'organization') {
      orgId = _id('ORG');
      final o = d.row('organization');
      final name = _text(o, 'name', 'Organization name');
      final cert = _file(d, 'certificate', 'Registration certificate', {'kind': 'certificate', 'orgId': orgId});
      final logo = _file(d, 'logo', 'Logo', {'kind': 'logo', 'orgId': orgId}, required: false);
      _set('organizations', orgId, {'orgId': orgId, 'ownerUid': a.uid, 'name': name, 'description': o.s('description'), 'logoFileId': logo, 'status': 'pending', 'verified': false, 'rejectionReason': '', 'createdAt': _now});
      _set('organizations_private', orgId, {'orgId': orgId, 'ownerUid': a.uid, 'registrationNo': o.s('registrationNo'), 'email': a.email, 'phone': _phone(o, 'phone', 'Organization phone'), 'address': o.s('address'), 'representative': _name(o, 'representative', 'Authorized representative'), 'certificateFileId': cert});
      _notify(_admins, 'New organization request', '$name is waiting for verification.', 'organization', orgId);
    }
    final user = <String, dynamic>{'uid': a.uid, 'fullName': fullName, 'email': a.email, 'phone': phone, 'role': role, 'status': 'active', 'orgId': orgId, 'showNameToOrg': true, 'createdAt': _now};
    _set('users', a.uid, user);
    _audit(user, 'Registered', 'user', a.uid);
    return {};
  }

  Rec _reviewOrganization(Rec d) {
    final admin = _role('admin');
    final org = _need('organizations', d.s('orgId'), 'Organization');
    final decision = d.s('decision');
    if (decision != 'approve') _text(d, 'reason', 'Reason');
    final status = {'approve': 'approved', 'reject': 'rejected', 'suspend': 'suspended'}[decision] ?? _fail('Decision is not valid.');
    _audit(admin, 'Organization $status', 'organization', org.s('orgId'), before: org.s('status'), after: status, reason: d.s('reason'));
    _update('organizations', org.s('orgId'), {'status': status, 'verified': status == 'approved', 'rejectionReason': d.s('reason')});
    for (final c in _list('campaigns', {'orgId': org.s('orgId')})) {
      _showCampaign(c.s('campaignId'), status == 'approved' && ['active', 'closed', 'completed'].contains(c.s('status')));
    }
    _notify([org.s('ownerUid')], 'Organization $status', d.s('reason').isEmpty ? 'You can now create campaigns.' : d.s('reason'), 'organization', org.s('orgId'));
    return {};
  }

  Rec _createCampaign(Rec d) {
    final org = _org();
    if (d.n('endDate') <= d.n('startDate') || d.n('endDate') <= _now) _fail('End date must be in the future and after the start date.');
    final old = d.s('campaignId').isEmpty ? null : _need('campaigns', d.s('campaignId'), 'Campaign');
    if (old != null && old.s('status') != 'rejected') _fail('Only a rejected campaign can be submitted again.');
    final id = old?.s('campaignId') ?? _id('CMP');
    final meta = <String, dynamic>{'orgId': org.s('orgId'), 'campaignId': id};
    final image = _file(d, 'image', 'Campaign image', {'kind': 'campaign_image', ...meta}, required: false);
    final doc = _file(d, 'document', 'Supporting document', {'kind': 'campaign_document', ...meta}, required: old == null);
    _set('campaigns', id, {
      'campaignId': id, 'orgId': org.s('orgId'), 'orgName': org.s('name'), 'title': _text(d, 'title', 'Title'), 'category': d.s('category'), 'description': _text(d, 'description', 'Description'), 'purpose': _text(d, 'purpose', 'Purpose'), //
      'target': d.n('target'), 'startDate': d.n('startDate'), 'endDate': d.n('endDate'), 'estimatedBeneficiaries': d.n('estimatedBeneficiaries'), 'imageFileId': image.isEmpty ? (old?.s('imageFileId') ?? '') : image, 'documentFileId': doc.isEmpty ? (old?.s('documentFileId') ?? '') : doc, //
      'status': 'pending', 'visible': false, 'rejectionReason': '', 'collected': 0, 'verifiedTotal': 0, 'pendingTotal': 0, 'donationCount': 0, 'createdAt': _now, //
    });
    _audit(_me(), old == null ? 'Campaign created' : 'Campaign resubmitted', 'campaign', id, after: d.s('title'));
    _notify(_admins, 'Campaign waiting for approval', '${org.s('name')}: ${d.s('title')}', 'campaign', id);
    return {'campaignId': id};
  }

  Rec _reviewCampaign(Rec d) {
    final admin = _role('admin');
    final c = _need('campaigns', d.s('campaignId'), 'Campaign');
    final decision = d.s('decision');
    if (decision == 'reject' || decision == 'hide') _text(d, 'reason', 'Reason');
    final status = {'approve': 'active', 'reject': 'rejected', 'hide': 'hidden', 'show': c.n('endDate') > _now ? 'active' : 'closed', 'close': 'closed'}[decision] ?? _fail('Decision is not valid.');
    final org = _need('organizations', c.s('orgId'), 'Organization');
    _audit(admin, 'Campaign $status', 'campaign', c.s('campaignId'), before: c.s('status'), after: status, reason: d.s('reason'));
    _update('campaigns', c.s('campaignId'), {'status': status, 'rejectionReason': d.s('reason')});
    _showCampaign(c.s('campaignId'), org.s('status') == 'approved' && ['active', 'closed', 'completed'].contains(status));
    _notify([org.s('ownerUid')], 'Campaign $status', d.s('reason').isEmpty ? c.s('title') : '${c.s('title')}: ${d.s('reason')}', 'campaign', c.s('campaignId'));
    return {'status': status};
  }

  void _countDonation(Rec donation) {
    final c = _need('campaigns', donation.s('campaignId'), 'Campaign');
    final amount = donation.n('amount');
    final before = c.n('collected');
    final after = before + amount;
    final target = c.n('target');
    _update('campaigns', c.s('campaignId'), {'collected': after, 'donationCount': c.n('donationCount') + 1, 'lastDonationAt': _now});
    final recordId = _id('REC');
    _set('donation_records', recordId, {'recordId': recordId, 'amount': amount, 'campaignId': c.s('campaignId'), 'campaignTitle': c.s('title'), 'orgName': c.s('orgName'), 'createdAt': _now});
    _month('donations', amount);
    _notify([donation.s('donorUid')], 'Your donation was successful', '${money(amount)} to ${c.s('title')}. ID: ${donation.s('donationId')}', 'donation', donation.s('donationId'));
    final org = _need('organizations', c.s('orgId'), 'Organization');
    _notify([org.s('ownerUid')], 'New donation received', '${money(amount)} for ${c.s('title')}', 'donation', donation.s('donationId'));
    if (before < target && after >= target) {
      _notify(_donorsOf(c.s('campaignId')), 'Target reached', '${c.s('title')} has reached 100% of its target.', 'campaign', c.s('campaignId'));
    } else if (before < target * 0.75 && after >= target * 0.75) {
      _notify(_donorsOf(c.s('campaignId')), '75% of target reached', '${c.s('title')} has reached 75% of its target.', 'campaign', c.s('campaignId'));
    }
  }

  Rec _donate(Rec d) {
    final u = _role('donor');
    final amount = d.n('amount');
    if (amount <= 0) _fail('Donation amount must be greater than zero.');
    final c = _need('campaigns', d.s('campaignId'), 'Campaign');
    if (!c.acceptsDonations || !c.yes('visible')) _fail('This campaign is not accepting donations.');
    final method = d.s('method');
    if (method == 'bank_transfer') _text(d, 'reference', 'Bank transfer reference');
    final status = {'demo': 'successful', 'demo_fail': 'failed', 'bank_transfer': 'pending', 'safepay': 'processing'}[method] ?? _fail('Payment method is not valid.');
    if (method == 'bank_transfer' && _get('bank_accounts', c.s('orgId')) == null) _fail('This organization has no verified bank account yet.');
    final id = _id('DON');
    final donation = <String, dynamic>{'donationId': id, 'donorUid': u.s('uid'), 'donorName': u.yes('showNameToOrg') ? u.s('fullName') : 'Anonymous donor', 'campaignId': c.s('campaignId'), 'campaignTitle': c.s('title'), 'orgId': c.s('orgId'), 'orgName': c.s('orgName'), 'amount': amount, 'type': 'one_time', 'paymentStatus': status, if (method == 'bank_transfer') 'transferRef': d.s('reference'), 'createdAt': _now};
    _set('donations', id, donation);
    _set('payments', id, {'donationId': id, 'donorUid': u.s('uid'), 'payerName': u.s('fullName'), 'method': method, 'reference': method == 'bank_transfer' ? d.s('reference') : 'DEMO-${id.substring(4)}', 'test': true, 'amount': amount, 'createdAt': _now});
    if (status == 'successful') {
      _countDonation(donation);
      _audit(u, 'Donation received', 'donation', id, after: money(amount));
    } else if (status != 'processing') {
      final failed = status == 'failed';
      _notify([u.s('uid')], failed ? 'Payment failed' : 'Bank transfer submitted', failed ? 'Your donation was not recorded as successful. Please try again.' : 'Your donation will be counted after the transfer is confirmed.', 'donation', id);
      if (!failed) _notify([_need('organizations', c.s('orgId'), 'Organization').s('ownerUid')], 'Bank transfer to confirm', '${money(amount)} for ${c.s('title')}. Reference: ${d.s('reference')}', 'donation', id);
    }
    return {'donationId': id, 'paymentStatus': status};
  }

  Rec _finishDemoPayment(Rec d) {
    final u = _role('donor');
    final don = _need('donations', d.s('donationId'), 'Donation');
    if (don.s('donorUid') != u.s('uid')) _fail('This is not your donation.');
    if (don.s('paymentStatus') == 'processing' && d.s('demoOutcome') == 'paid') {
      don['paymentStatus'] = 'successful';
      _countDonation(don);
      _audit(u, 'Online payment received', 'donation', don.s('donationId'), after: money(don.n('amount')));
    } else if (don.s('paymentStatus') == 'processing' && d.s('demoOutcome') == 'failed') {
      don['paymentStatus'] = 'failed';
    }
    return {'paymentStatus': don.s('paymentStatus')};
  }

  Rec _reviewBankAccount(Rec d) {
    final admin = _role('admin');
    final r = _need('bank_requests', d.s('orgId'), 'Bank account');
    if (r.s('status') != 'pending') _fail('This bank account was already reviewed.');
    if (r.s('iban') != d.s('iban')) _fail('The account was changed. Please open it again.');
    final approved = d.s('decision') == 'approve';
    if (!approved) _text(d, 'reason', 'Reason');
    if (approved) _set('bank_accounts', r.s('orgId'), {'orgId': r.s('orgId'), 'bankName': r.s('bankName'), 'accountTitle': r.s('accountTitle'), 'iban': r.s('iban'), 'updatedAt': _now});
    r.addAll({'status': approved ? 'approved' : 'rejected', 'reason': d.s('reason')});
    _audit(admin, 'Bank account ${r.s('status')}', 'bank_account', r.s('orgId'), reason: d.s('reason'));
    _notify([_need('organizations', r.s('orgId'), 'Organization').s('ownerUid')], 'Bank account ${r.s('status')}', approved ? 'Donors can now send bank transfers to this account.' : d.s('reason'), 'bank_account', r.s('orgId'));
    return {};
  }

  Rec _confirmTransfer(Rec d) {
    final u = _me();
    final don = _need('donations', d.s('donationId'), 'Donation');
    final isOrg = u.s('role') == 'organization';
    if (isOrg && don.s('orgId') != _org().s('orgId')) _fail('This is not your donation.');
    if (!isOrg) _role('admin');
    if (don.s('paymentStatus') != 'pending') _fail('This transfer was already reviewed.');
    var action = 'Transfer confirmed';
    if (d.yes('received')) {
      don['paymentStatus'] = 'successful';
      _countDonation(don);
    } else if (isOrg) {
      don['orgAnswer'] = 'not_found';
      _notify(_admins, 'Bank transfer needs a decision', '${don.s('orgName')} could not find ${money(don.n('amount'))} (${don.s('transferRef')}).', 'donation', don.s('donationId'));
      action = 'Transfer reported as not found';
    } else {
      don['paymentStatus'] = 'failed';
      _notify([don.s('donorUid')], 'Bank transfer not found', 'Your transfer could not be confirmed. Please check the reference number or send a complaint from your profile.', 'donation', don.s('donationId'));
      action = 'Transfer not found';
    }
    _audit(u, action, 'donation', don.s('donationId'), after: money(don.n('amount')));
    return {};
  }

  Rec _submitExpense(Rec d) {
    final org = _org();
    final c = _need('campaigns', d.s('campaignId'), 'Campaign');
    if (c.s('orgId') != org.s('orgId')) _fail('This is not your campaign.');
    final amount = d.n('amount');
    if (amount <= 0) _fail('Expense amount must be greater than zero.');
    final old = d.s('expenseId').isEmpty ? null : _need('expenses', d.s('expenseId'), 'Expense');
    if (old != null && !['rejected', 'correction'].contains(old.s('status'))) _fail('This expense cannot be changed now.');
    final id = old?.s('expenseId') ?? _id('EXP');
    final receiptId = _id('RCP');
    final fileId = _file(d, 'receipt', 'Receipt photo', {'kind': 'receipt', 'orgId': org.s('orgId'), 'campaignId': c.s('campaignId'), 'expenseId': id});
    final ocr = d.row('ocr');
    final invoice = d.s('invoiceNo').isEmpty ? ocr.s('invoiceNo') : d.s('invoiceNo');
    final vendorKey = normalize(d.s('vendor'));
    final invoiceKey = normalize(invoice);
    final receipt = <String, dynamic>{'receiptId': receiptId, 'expenseId': id, 'orgId': org.s('orgId'), 'campaignId': c.s('campaignId'), 'fileId': fileId, 'invoiceNo': invoice, 'ocr': ocr, 'invoiceKey': vendorKey.isEmpty || invoiceKey.isEmpty ? '' : '${vendorKey}_$invoiceKey', 'sha256': d.row('receipt').s('base64'), 'createdAt': _now};
    final counted = old != null && old.s('status') == 'correction' ? old.n('amount') : 0;
    final balanceBefore = c.available + counted;
    final expense = <String, dynamic>{
      'expenseId': id, 'campaignId': c.s('campaignId'), 'campaignTitle': c.s('title'), 'orgId': org.s('orgId'), 'orgName': org.s('name'), 'category': d.s('category'), 'amount': amount, 'date': d.n('date'), 'vendor': _text(d, 'vendor', 'Vendor'), 'description': _text(d, 'description', 'Description'), //
      'invoiceNo': invoice, 'receiptId': receiptId, 'receiptFileId': fileId, 'status': 'pending', 'visible': c.yes('visible'), 'reason': '', 'reviewedBy': '', 'reviewedAt': 0, 'createdAt': old?.n('createdAt') ?? _now, 'updatedAt': _now, //
    };
    _audit(_me(), old == null ? 'Expense added' : 'Expense resubmitted', 'expense', id, before: old == null ? '' : money(old.n('amount')), after: money(amount));
    _update('campaigns', c.s('campaignId'), {'pendingTotal': c.n('pendingTotal') - counted + amount});
    _set('expenses', id, expense);
    _set('receipts', receiptId, receipt);
    for (final a in _list('ai_alerts', {'expenseId': id, 'status': 'open'})) {
      a.addAll({'status': 'resolved', 'resolution': 'Replaced by a new submission.', 'resolvedBy': 'System'});
    }
    final alerts = detectAlerts(expense: expense, receipt: receipt, campaign: c, otherReceipts: _list('receipts'), orgExpenses: _list('expenses', {'orgId': org.s('orgId')}), balanceBefore: balanceBefore);
    _addAlerts(alerts, c, id);
    _notify(_admins, alerts.isEmpty ? 'Receipt to review' : 'Receipt to review (with alerts)', '${org.s('name')}: ${money(amount)} for ${c.s('title')}', 'receipt', id);
    if (c.yes('visible')) _notify(_donorsOf(c.s('campaignId')), 'New expense recorded', '${money(amount)} for ${d.s('category')} in ${c.s('title')}. The receipt is uploaded and waiting for review.', 'expense', id);
    return {'expenseId': id, 'alerts': alerts.length};
  }

  Rec _reviewExpense(Rec d) {
    final admin = _role('admin');
    final e = _need('expenses', d.s('expenseId'), 'Expense');
    if (e.s('status') != 'pending') _fail('This expense was already reviewed.');
    final decision = d.s('decision');
    if (decision != 'approve') _text(d, 'reason', 'Reason');
    final status = {'approve': 'verified', 'reject': 'rejected', 'correction': 'correction'}[decision] ?? _fail('Decision is not valid.');
    final c = _need('campaigns', e.s('campaignId'), 'Campaign');
    final amount = e.n('amount');
    e.addAll({'status': status, 'reason': d.s('reason'), 'reviewedBy': admin.s('uid'), 'reviewedAt': _now, 'updatedAt': _now, 'visible': c.yes('visible') && status != 'rejected'});
    if (status != 'correction') _update('campaigns', c.s('campaignId'), {'pendingTotal': c.n('pendingTotal') - amount});
    if (status == 'verified') {
      _update('campaigns', c.s('campaignId'), {'verifiedTotal': c.n('verifiedTotal') + amount});
      _month('verifiedExpenses', amount);
      if (c.yes('visible')) _notify(_donorsOf(c.s('campaignId')), 'Expense verified', 'The receipt of ${money(amount)} in ${c.s('title')} has been verified.', 'expense', e.s('expenseId'));
    }
    final label = {'verified': 'Receipt approved', 'rejected': 'Receipt rejected', 'correction': 'Correction needed'}[status] ?? '';
    _audit(admin, label, 'expense', e.s('expenseId'), before: 'pending', after: status, reason: d.s('reason'));
    _notify([_need('organizations', e.s('orgId'), 'Organization').s('ownerUid')], label, '${money(amount)} for ${c.s('title')}${d.s('reason').isEmpty ? '' : ': ${d.s('reason')}'}', 'expense', e.s('expenseId'));
    if (status == 'rejected') {
      final total = _list('expenses', {'orgId': e.s('orgId'), 'status': 'rejected'}).length;
      final open = _list('ai_alerts', {'orgId': e.s('orgId'), 'type': 'repeated_rejections', 'status': 'open'});
      if (total >= 3 && open.isEmpty) {
        _addAlerts([
          {'type': 'repeated_rejections', 'details': '$total receipts of this organization are currently rejected.', 'points': alertPoints['repeated_rejections']},
        ], c, '');
      }
    }
    return {'status': status};
  }

  Rec _resolveAlert(Rec d) {
    final admin = _role('admin');
    final a = _need('ai_alerts', d.s('alertId'), 'Alert');
    a.addAll({'status': 'resolved', 'resolution': _text(d, 'resolution', 'Resolution note'), 'resolvedBy': admin.s('fullName')});
    _risk('campaign', a.s('campaignId'), a.s('campaignTitle'));
    _risk('organization', a.s('orgId'), a.s('orgName'));
    _audit(admin, 'Alert resolved', 'alert', a.s('alertId'), reason: d.s('resolution'));
    return {};
  }

  Rec _saveBeneficiary(Rec d) {
    final org = _org();
    final c = _need('campaigns', d.s('campaignId'), 'Campaign');
    final id = d.s('beneficiaryId').isEmpty ? _id('BEN') : d.s('beneficiaryId');
    _set('beneficiaries', id, {'beneficiaryId': id, 'orgId': org.s('orgId'), 'campaignId': c.s('campaignId'), 'campaignTitle': c.s('title'), 'internalRef': _text(d, 'internalRef', 'Name or reference'), 'category': d.s('category'), 'supportDate': d.n('supportDate'), 'details': _text(d, 'details', 'Details'), 'status': d.s('status'), 'createdAt': _now});
    _audit(_me(), 'Beneficiary saved', 'beneficiary', id);
    return {'beneficiaryId': id};
  }

  Rec _submitStory(Rec d) {
    final org = _org();
    final c = _need('campaigns', d.s('campaignId'), 'Campaign');
    if (!d.yes('consent')) _fail('Please confirm that the people in the photos have agreed.');
    final id = _id('STR');
    final meta = <String, dynamic>{'kind': 'story_image', 'orgId': org.s('orgId'), 'storyId': id};
    _set('impact_stories', id, {
      'storyId': id, 'orgId': org.s('orgId'), 'orgName': org.s('name'), 'campaignId': c.s('campaignId'), 'campaignTitle': c.s('title'), 'category': c.s('category'), //
      'title': _text(d, 'title', 'Title'), 'whoHelped': _text(d, 'whoHelped', 'Who received help'), 'purchased': _text(d, 'purchased', 'What was purchased'), //
      'howUsed': _text(d, 'howUsed', 'How the donations were used'), 'beforeText': _text(d, 'beforeText', 'Before'), 'afterText': _text(d, 'afterText', 'After'), //
      'beforeFileId': _file(d, 'beforeImage', 'Before photo', meta, required: false), 'afterFileId': _file(d, 'afterImage', 'After photo', meta, required: false), //
      'status': 'pending', 'visible': false, 'reason': '', 'createdAt': _now, //
    });
    _audit(_me(), 'Impact story submitted', 'story', id, after: d.s('title'));
    _notify(_admins, 'Impact story to review', '${org.s('name')}: ${d.s('title')}', 'story', id);
    return {'storyId': id};
  }

  Rec _reviewStory(Rec d) {
    final admin = _role('admin');
    final story = _need('impact_stories', d.s('storyId'), 'Story');
    final approved = d.s('decision') == 'approve';
    if (!approved) _text(d, 'reason', 'Reason');
    final status = approved ? 'approved' : 'rejected';
    _audit(admin, 'Impact story $status', 'story', story.s('storyId'), before: story.s('status'), after: status, reason: d.s('reason'));
    story.addAll({'status': status, 'visible': approved, 'reason': d.s('reason')});
    _notify([_need('organizations', story.s('orgId'), 'Organization').s('ownerUid')], 'Impact story $status', approved ? story.s('title') : '${story.s('title')}: ${d.s('reason')}', 'story', story.s('storyId'));
    if (approved) _notify(_donorsOf(story.s('campaignId')), 'New impact story', '${story.s('campaignTitle')}: ${story.s('title')}', 'story', story.s('storyId'));
    return {'status': status};
  }

  Rec _submitComplaint(Rec d) {
    final u = _role('donor');
    final c = d.s('campaignId').isEmpty ? null : _need('campaigns', d.s('campaignId'), 'Campaign');
    final id = _id('CPL');
    _set('complaints', id, {'complaintId': id, 'donorUid': u.s('uid'), 'donorName': u.s('fullName'), 'type': d.s('type'), 'campaignId': c?.s('campaignId') ?? '', 'campaignTitle': c?.s('title') ?? 'General', 'orgId': c?.s('orgId') ?? '', 'message': _text(d, 'message', 'Message'), 'status': 'open', 'resolution': '', 'createdAt': _now});
    _notify(_admins, 'New ${d.s('type').toLowerCase()}', c?.s('title') ?? 'General', 'complaint', id);
    return {'complaintId': id};
  }

  Rec _generateReport(Rec d) {
    final u = _me();
    final orgId = u.s('role') == 'organization' ? _org().s('orgId') : _role('admin').isEmpty ? '' : d.s('orgId');
    final org = _need('organizations', orgId, 'Organization');
    final campaignId = d.s('campaignId');
    final where = <String, Object>{if (campaignId.isEmpty) 'orgId': orgId else 'campaignId': campaignId};
    final month = _text(d, 'month', 'Month');
    final id = 'RPT-$orgId-${campaignId.isEmpty ? 'all' : campaignId}-$month';
    _set('reports', id, {'reportId': id, 'orgId': orgId, 'orgName': org.s('name'), 'campaignId': campaignId, 'campaignTitle': campaignId.isEmpty ? 'All campaigns' : _need('campaigns', campaignId, 'Campaign').s('title'), 'month': month, ...buildReport(month, _list('donations', where), _list('expenses', where)), 'status': 'draft', 'visible': false, 'createdAt': _now});
    _audit(u, 'Report generated', 'report', id);
    if (u.s('role') != 'admin') _notify(_admins, 'Report waiting for review', monthName(month), 'report', id);
    return {'reportId': id};
  }

  // ---------- sample data ----------
  Future<void> _seed() async {
    Future<Rec> paper(List<String> lines) async => {'base64': await _drawPaper(lines)};
    void login(String email) => _account = Account(uid: _uidOf(email), email: email, verified: true);
    for (final e in ['donor@demo.com', 'org@demo.com', 'admin@demo.com']) {
      _passwords[e] = 'Demo@123';
    }
    final adminId = _uidOf('admin@demo.com');
    _set('users', adminId, {'uid': adminId, 'fullName': 'Admin', 'email': 'admin@demo.com', 'phone': '', 'role': 'admin', 'status': 'active', 'orgId': '', 'showNameToOrg': true, 'createdAt': _now});
    login('donor@demo.com');
    _run('registerProfile', {'role': 'donor', 'fullName': 'Ayesha Khan'});
    login('org@demo.com');
    _run('registerProfile', {
      'role': 'organization',
      'fullName': 'Hope Representative',
      'certificate': await paper(['SAMPLE CERTIFICATE', 'Hope Foundation', 'Demo data only']),
      'organization': <String, dynamic>{'name': 'Hope Foundation', 'registrationNo': 'DEMO-001', 'phone': '0300-0000000', 'address': 'Lahore', 'representative': 'Hope Representative', 'description': 'A fictional organization that supports families with food, education and medical help.'},
    });
    final orgId = _me().s('orgId');
    login('admin@demo.com');
    _run('reviewOrganization', {'orgId': orgId, 'decision': 'approve'});

    // A made-up account: there is no bank with the code DEMO.
    _set('bank_accounts', orgId, {'orgId': orgId, 'bankName': 'Demo Bank (not real)', 'accountTitle': 'Hope Foundation', 'iban': 'PK44DEMO0000000000001234', 'updatedAt': _now});
    _set('bank_requests', orgId, {'orgId': orgId, 'orgName': 'Hope Foundation', 'bankName': 'Demo Bank (not real)', 'accountTitle': 'Hope Foundation', 'iban': 'PK44DEMO0000000000001234', 'status': 'approved', 'reason': '', 'createdAt': _now});

    Future<String> campaign(String title, String category, int target, int people, String purpose, {bool approve = true}) async {
      login('org@demo.com');
      final id = _run('createCampaign', {'title': title, 'category': category, 'target': target, 'estimatedBeneficiaries': people, 'purpose': purpose, 'description': '$purpose All expenses are recorded with receipts.', 'startDate': _now - _day, 'endDate': _now + 45 * _day, 'document': await paper(['SAMPLE CAMPAIGN DOCUMENT', title])}).s('campaignId');
      login('admin@demo.com');
      if (approve) _run('reviewCampaign', {'campaignId': id, 'decision': 'approve'});
      return id;
    }

    final food = await campaign('Food for Families', 'Food & Grocery', 100000, 50, 'Monthly grocery packages for 50 families.');
    final school = await campaign('School Supplies', 'Education', 200000, 100, 'Books, bags and stationery for 100 students.');
    final medical = await campaign('Medicine for Patients', 'Medical Assistance', 150000, 40, 'Medicines and lab tests for 40 patients who cannot afford them.');
    final water = await campaign('Clean Water Pump', 'Clean Water', 180000, 300, 'One hand pump for a village of 300 people.');
    final relief = await campaign('Winter Relief Kits', 'Emergency Relief', 120000, 80, 'Tents and warm blankets for 80 people.');
    final orphan = await campaign('A Happy Home', 'Orphan Support', 90000, 25, 'Clothes, meals and toys for 25 orphan children.');

    _passwords['donor2@demo.com'] = 'Demo@123';
    login('donor2@demo.com');
    _run('registerProfile', {'role': 'donor', 'fullName': 'Bilal Ahmed'});
    void give(String email, String id, int amount) {
      login(email);
      _run('donate', {'campaignId': id, 'amount': amount, 'method': 'demo'});
    }

    give('donor2@demo.com', food, 40000);
    give('donor2@demo.com', water, 45000);
    give('donor2@demo.com', medical, 60000);
    give('donor@demo.com', medical, 3000);
    give('donor2@demo.com', medical, 30000);
    give('donor2@demo.com', orphan, 22000);
    give('donor@demo.com', relief, 4000);
    give('donor2@demo.com', relief, 26000);
    give('donor@demo.com', school, 8000);
    give('donor2@demo.com', school, 72000);
    give('donor2@demo.com', water, 9000);
    give('donor2@demo.com', food, 20000);
    give('donor@demo.com', food, 5000);

    Future<String> expense(int amount, int shown, String vendor, String invoice, String description, {String? to, String category = 'Food & Grocery'}) async {
      login('org@demo.com');
      return _run('submitExpense', {
        'campaignId': to ?? food, 'amount': amount, 'category': category, 'date': _now, 'vendor': vendor, 'description': description, 'invoiceNo': invoice, //
        'ocr': <String, dynamic>{'vendor': vendor, 'date': dateText(_now), 'total': shown, 'invoiceNo': invoice},
        'receipt': await paper([vendor, 'Invoice No: $invoice', dateText(_now), description, 'Total: ${money(shown)}', 'SAMPLE RECEIPT']),
      }).s('expenseId');
    }

    final first = await expense(25000, 25000, 'ABC Store', 'INV-1025', 'Grocery packages');
    login('admin@demo.com');
    _run('reviewExpense', {'expenseId': first, 'decision': 'approve'});
    Future<void> verified(int amount, String vendor, String invoice, String description, String to, String category) async {
      final id = await expense(amount, amount, vendor, invoice, description, to: to, category: category);
      login('admin@demo.com');
      _run('reviewExpense', {'expenseId': id, 'decision': 'approve'});
    }

    await verified(30000, 'City Book Depot', 'BK-310', 'School bags and notebooks', school, 'Education');
    await verified(42000, 'Care Pharmacy', 'PH-77', 'Medicines for patients', medical, 'Medical Assistance');
    await verified(12000, 'Warm House', 'WH-12', 'Blankets for families', relief, 'Emergency Relief');

    void story(Rec d) {
      login('org@demo.com');
      final id = _run('submitStory', {...d, 'consent': true}).s('storyId');
      login('admin@demo.com');
      _run('reviewStory', {'storyId': id, 'decision': 'approve'});
    }

    story({'campaignId': food, 'title': 'A full kitchen for the month', 'whoHelped': 'Families registered with Hope Foundation in Lahore.', 'purchased': 'Flour, rice, cooking oil, lentils and sugar.', 'howUsed': 'The groceries were bought in bulk, packed by volunteers and delivered to each home.', 'beforeText': 'Families were skipping meals near the end of the month.', 'afterText': 'Each family received groceries for the whole month.'});
    story({'campaignId': school, 'title': 'Ready for the first day of school', 'whoHelped': 'Students from low-income families.', 'purchased': 'School bags, notebooks and stationery.', 'howUsed': 'Each student received one complete school kit.', 'beforeText': 'Many students came to class without books or a bag.', 'afterText': 'Students now have their own books and bags.'});
    await expense(5000, 4000, 'City Transport', 'CT-88', 'Delivery of packages');
    _account = null;
  }

  /// Draws a plain sample paper, so the demo needs no image files.
  Future<String> _drawPaper(List<String> lines) async {
    const width = 600.0;
    final height = 100.0 + lines.length * 46;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(Rect.fromLTWH(0, 0, width, height), Paint()..color = const Color(0xFFFDFCF7));
    for (var i = 0; i < lines.length; i++) {
      final painter = TextPainter(
        text: TextSpan(text: lines[i], style: TextStyle(fontSize: 26, color: const Color(0xFF1D2928), fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w400)),
        textDirection: TextDirection.ltr,
      );
      painter.layout(maxWidth: width - 60);
      painter.paint(canvas, Offset(30, 40 + i * 46));
    }
    final image = await recorder.endRecording().toImage(width.toInt(), height.toInt());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return base64Encode(bytes!.buffer.asUint8List());
  }
}
