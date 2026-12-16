import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';
import 'package:lets_speake_manager/Api/admin_role.dart';
import 'package:lets_speake_manager/screens/chat/stage_chat.dart';

// =====================================================================
// 💰 FEE TOOLS — used by Fee Verification, Fees and Students screens
//
//   feeProofsOf(student)          → every screenshot of this month (₹2,000 + ₹700)
//   showFeeProofs(...)            → look at them one by one (Previous / Next)
//   showFeeMonthHistory(student)  → 3-dots "Fee history": month by month since joining
//   openStudentChat(student)      → in-app chat with the student (same as Student Chats)
//   feeRupees(2700)               → "₹2,700"
// =====================================================================

const Color _navy = Color(0xFF155A88);
const Color _text = Color(0xFF172033);
const Color _muted = Color(0xFF667085);
const Color _border = Color(0xFFE4EAF2);
const Color _green = Color(0xFF16A34A);
const Color _red = Color(0xFFDC2626);
const Color _amber = Color(0xFFD97706);
const Color _purple = Color(0xFF7C3AED);
const Color _grey = Color(0xFF98A2B3);

int feeMoney(dynamic v) => (num.tryParse('${v ?? 0}') ?? 0).round();

String feeRupees(dynamic v) =>
    '₹${NumberFormat.decimalPattern('en_IN').format(feeMoney(v))}';

DateTime? _date(dynamic v) {
  if (v == null) return null;
  return DateTime.tryParse('$v')?.toLocal();
}

String _when(dynamic v) {
  final d = _date(v);
  return d == null ? '' : DateFormat('dd MMM yyyy, hh:mm a').format(d);
}

String _idOf(dynamic s) => s is Map ? '${s['_id'] ?? s['id'] ?? ''}' : '';
String _nameOf(dynamic s) =>
    s is Map ? '${s['name'] ?? 'Student'}'.trim() : 'Student';

// ---------------------------------------------------------------------
// 🧾 SCREENSHOTS
// ---------------------------------------------------------------------

/// Every screenshot of one month, oldest first, no duplicates:
///   the approved parts (feePayments / payments) + the ones waiting now
///   (feePending: "student says ₹2,000", "student says ₹700").
List<Map<String, dynamic>> _proofs(
  dynamic payments,
  String latest,
  dynamic latestAt,
  String latestStatus, {
  dynamic pending,
}) {
  final out = <Map<String, dynamic>>[];
  final seen = <String>{};
  if (payments is List) {
    var i = 0;
    for (final p in payments) {
      final index = i++;
      if (p is! Map) continue;
      final url = '${p['screenshot'] ?? ''}';
      if (url.isEmpty || seen.contains(url)) continue;
      seen.add(url);
      out.add({
        'url': url,
        'amount': feeMoney(p['amount']),
        'at': p['at'],
        'byName': '${p['byName'] ?? ''}',
        'state': 'approved',
        'paymentIndex': index, // which payment → "remove this one"
      });
    }
  }
  if (pending is List) {
    for (final p in pending) {
      if (p is! Map) continue;
      final url = '${p['url'] ?? ''}';
      if (url.isEmpty || seen.contains(url)) continue;
      seen.add(url);
      out.add({
        'url': url,
        'amount': 0,
        'claim': feeMoney(p['amount']), // what the student says
        'at': p['at'],
        'byName': '',
        'state': latestStatus == 'rejected' ? 'rejected' : 'waiting',
      });
    }
  }
  if (latest.isNotEmpty && !seen.contains(latest)) {
    out.add({
      'url': latest,
      'amount': 0,
      'at': latestAt,
      'byName': '',
      'state': latestStatus,
    });
  }
  return out;
}

/// this month's screenshots of a student row (fee screens)
List<Map<String, dynamic>> feeProofsOf(dynamic s) {
  if (s is! Map) return const [];
  final status = '${s['feePaymentStatus'] ?? ''}';
  return _proofs(
    s['feePayments'],
    '${s['feePaymentScreenshot'] ?? ''}',
    s['feeSubmittedAt'],
    status == 'rejected'
        ? 'rejected'
        : (status == 'verified' ? 'approved' : 'waiting'),
    pending: s['feePending'],
  );
}

/// 🧾 screenshots waiting for the manager + what the student says is in each
List<Map<String, dynamic>> feePendingOf(dynamic s) {
  if (s is! Map) return const [];
  final raw = s['feePending'];
  final out = <Map<String, dynamic>>[];
  if (raw is List) {
    for (final p in raw) {
      if (p is Map && '${p['url'] ?? ''}'.isNotEmpty) {
        out.add(Map<String, dynamic>.from(p));
      }
    }
  }
  // screenshot from an older app / server (no list yet)
  final status = '${s['feePaymentStatus'] ?? ''}';
  final shot = '${s['feePaymentScreenshot'] ?? ''}';
  if (out.isEmpty && shot.isNotEmpty && (status == 'pending_verification' || status == 'pending')) {
    out.add({'url': shot, 'amount': 0, 'at': s['feeSubmittedAt']});
  }
  return out;
}

/// screenshots of one month in the fee history
List<Map<String, dynamic>> _monthProofs(Map m) {
  final status = '${m['status'] ?? ''}';
  return _proofs(
    m['payments'],
    '${m['screenshot'] ?? ''}',
    null,
    status == 'rejected'
        ? 'rejected'
        : (status == 'paid' ? 'approved' : 'waiting'),
  );
}

String _proofTitle(Map p, int i) {
  final amount = feeMoney(p['amount']);
  final claim = feeMoney(p['claim']);
  final no = 'Screenshot ${i + 1}';
  if (amount > 0) return '$no • ${feeRupees(amount)}';
  if (p['state'] == 'rejected') return '$no • rejected';
  if (p['state'] == 'approved') return no;
  if (claim > 0) return '$no • says ${feeRupees(claim)}';
  return '$no • not checked';
}

String _proofLine(Map p) {
  final parts = <String>[];
  final amount = feeMoney(p['amount']);
  final claim = feeMoney(p['claim']);
  if (amount > 0) parts.add(feeRupees(amount));
  if (amount <= 0 && claim > 0) parts.add('student says ${feeRupees(claim)}');
  final when = _when(p['at']);
  if (when.isNotEmpty) parts.add(when);
  if (p['state'] == 'approved') {
    final by = '${p['byName'] ?? ''}'.trim();
    parts.add(by.isEmpty ? 'approved' : 'approved by $by');
  } else if (p['state'] == 'rejected') {
    parts.add('rejected');
  } else {
    parts.add('waiting for check');
  }
  return parts.join('  •  ');
}

/// 🖼 look at the screenshots one by one (chips on top + Previous / Next)
void showFeeProofs({
  required String name,
  required List<Map<String, dynamic>> proofs,
  int start = 0,
}) {
  if (proofs.isEmpty) return;
  var index = start < 0 ? 0 : (start >= proofs.length ? proofs.length - 1 : start);
  Get.dialog(
    StatefulBuilder(
      builder: (ctx, setD) {
        final p = proofs[index];
        return Dialog(
          backgroundColor: Colors.white,
          insetPadding: const EdgeInsets.all(18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820, maxHeight: 880),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          proofs.length > 1
                              ? '$name • ${proofs.length} screenshots'
                              : '$name • Payment proof',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            color: _text,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: Get.back,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  if (proofs.length > 1) ...[
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (var i = 0; i < proofs.length; i++)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(
                                  _proofTitle(proofs[i], i),
                                  style: GoogleFonts.poppins(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: i == index ? Colors.white : _text,
                                  ),
                                ),
                                selected: i == index,
                                showCheckmark: false,
                                selectedColor: _navy,
                                backgroundColor: Colors.white,
                                side: BorderSide(
                                  color: i == index ? _navy : _border,
                                ),
                                onSelected: (_) => setD(() => index = i),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  Text(
                    _proofLine(p),
                    style: GoogleFonts.poppins(
                      color: p['state'] == 'rejected' ? _red : _muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: InteractiveViewer(
                      minScale: 0.7,
                      maxScale: 4,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          '${p['url']}',
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => Padding(
                            padding: const EdgeInsets.all(40),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.broken_image_outlined,
                                  color: _muted,
                                  size: 40,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Could not load this screenshot',
                                  style: GoogleFonts.poppins(
                                    color: _muted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (proofs.length > 1) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        TextButton.icon(
                          onPressed: index > 0
                              ? () => setD(() => index--)
                              : null,
                          icon: const Icon(Icons.chevron_left_rounded),
                          label: const Text('Previous'),
                        ),
                        Expanded(
                          child: Text(
                            '${index + 1} / ${proofs.length}',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.poppins(
                              color: _muted,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: index < proofs.length - 1
                              ? () => setD(() => index++)
                              : null,
                          icon: const Icon(Icons.chevron_right_rounded),
                          label: const Text('Next'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

// ---------------------------------------------------------------------
// 💬 IN-APP CHAT with the student (opens the same chat as "Student Chats")
// ---------------------------------------------------------------------
Future<void> openStudentChat(dynamic student, {String draft = ''}) async {
  final id = _idOf(student);
  if (id.isEmpty) return;
  // 💰 Accounts dashboard: student chats belong to the managers → call / WhatsApp instead
  if (AdminRole.isAccountant) {
    Get.snackbar('Chat is for managers', 'Use Call or WhatsApp, or the "Message" button to send a fee message.',
        backgroundColor: _navy, colorText: Colors.white, snackPosition: SnackPosition.BOTTOM, margin: const EdgeInsets.all(12));
    return;
  }
  Get.dialog(
    const Center(child: CircularProgressIndicator(color: _navy)),
    barrierDismissible: false,
  );
  String chatId = '';
  String error = '';
  try {
    chatId = await StageChat.startChat({
      'studentId': id,
      'language': '',
      'stage': '',
    });
  } catch (e) {
    error = '$e';
  }
  if (Get.isDialogOpen == true) Get.back();
  if (chatId.isEmpty) {
    Get.snackbar(
      'Could not open the chat',
      error.isEmpty ? 'Please try again.' : error,
      backgroundColor: _red,
      colorText: Colors.white,
      snackPosition: SnackPosition.BOTTOM,
      margin: const EdgeInsets.all(16),
      borderRadius: 14,
    );
    return;
  }
  final openId = chatId;
  await Get.to(
    () => StageChatScreen(id: openId, side: ChatSide.staff, draft: draft),
  );
}

// ---------------------------------------------------------------------
// 📅 FEE HISTORY — month by month since the student joined
// ---------------------------------------------------------------------
Future<void> showFeeMonthHistory(dynamic student) async {
  final id = _idOf(student);
  if (id.isEmpty) return;
  await Get.dialog(
    Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 780),
        child: _FeeMonthHistory(student: Map<String, dynamic>.from(student)),
      ),
    ),
  );
}

class _FeeMonthHistory extends StatefulWidget {
  final Map<String, dynamic> student;
  const _FeeMonthHistory({required this.student});

  @override
  State<_FeeMonthHistory> createState() => _FeeMonthHistoryState();
}

class _FeeMonthHistoryState extends State<_FeeMonthHistory> {
  bool _loading = true;
  String _error = '';
  Map<String, dynamic> _data = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final r = await http
          .get(
            Uri.parse(
              '${ApiEndpoints.baseUrl}/fee/student/${_idOf(widget.student)}/months',
            ),
            headers: ApiHeaders.auth(),
          )
          .timeout(const Duration(seconds: 20));
      if (!mounted) return;
      if (r.statusCode == 200) {
        final d = jsonDecode(r.body);
        setState(() {
          _data = d is Map ? Map<String, dynamic>.from(d) : {};
          _loading = false;
        });
      } else {
        setState(() {
          _loading = false;
          _error = r.statusCode == 404
              ? 'Fee history is new — update the server first.'
              : 'Could not load (${r.statusCode}).';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Connection error. Try again.';
      });
    }
  }

  List<Map<String, dynamic>> get _months =>
      ((_data['months'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

  Map<String, dynamic> get _summary => _data['summary'] is Map
      ? Map<String, dynamic>.from(_data['summary'])
      : <String, dynamic>{};

  @override
  Widget build(BuildContext context) {
    final name = _nameOf(widget.student);
    final joined = _date((_data['student'] as Map?)?['joinedAt']);
    final since = '${_data['trackingSince'] ?? ''}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: _navy.withOpacity(.10),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.calendar_month_rounded,
                  color: _navy,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$name • Fee history',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        color: _text,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (joined != null)
                      Text(
                        'Joined ${DateFormat('dd MMM yyyy').format(joined)}',
                        style: GoogleFonts.poppins(
                          color: _muted,
                          fontSize: 11,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Message in app',
                onPressed: () => openStudentChat(widget.student),
                icon: const Icon(Icons.forum_rounded, color: _navy),
              ),
              IconButton(
                onPressed: Get.back,
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator(color: _navy)),
            )
          else if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _error,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(color: _red, fontSize: 12.5),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(onPressed: _load, child: const Text('Try again')),
                  ],
                ),
              ),
            )
          else ...[
            _summaryRow(),
            if (since.isNotEmpty && (feeMoney(_summary['noRecord']) > 0))
              Padding(
                padding: const EdgeInsets.only(top: 6, right: 6),
                child: Text(
                  'ℹ️ Month-by-month fee records start from $since. Older months show "No record".',
                  style: GoogleFonts.poppins(color: _muted, fontSize: 10.5),
                ),
              ),
            const SizedBox(height: 8),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.only(right: 6),
                itemCount: _months.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (_, i) => _monthRow(_months[i]),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _pill(String text, Color color) => Container(
    margin: const EdgeInsets.only(right: 6, bottom: 6),
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: color.withOpacity(.10),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      text,
      style: GoogleFonts.poppins(
        color: color,
        fontSize: 11,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  Widget _summaryRow() {
    final s = _summary;
    return Wrap(
      children: [
        _pill('✅ ${feeMoney(s['paid'])} paid', _green),
        if (feeMoney(s['partial']) > 0)
          _pill('💰 ${feeMoney(s['partial'])} half paid', _purple),
        if (feeMoney(s['pending']) > 0)
          _pill('⏳ ${feeMoney(s['pending'])} to check', _amber),
        _pill('❌ ${feeMoney(s['notPaid'])} not paid', _red),
        if (feeMoney(s['noRecord']) > 0)
          _pill('➖ ${feeMoney(s['noRecord'])} no record', _grey),
        _pill('Total received ${feeRupees(s['amountPaid'])}', _navy),
      ],
    );
  }

  (String, Color, IconData) _meta(String status, bool current) {
    switch (status) {
      case 'paid':
        return ('Paid', _green, Icons.check_circle_rounded);
      case 'paid_old':
        return ('Paid (old record)', _green, Icons.check_circle_outline_rounded);
      case 'partial':
        return ('Half paid', _purple, Icons.timelapse_rounded);
      case 'pending':
        return ('Screenshot waiting for check', _amber, Icons.hourglass_top_rounded);
      case 'rejected':
        return ('Screenshot rejected', _red, Icons.cancel_rounded);
      case 'paused':
        return ('Classes paused', _grey, Icons.pause_circle_rounded);
      case 'no_record':
        return ('No record', _grey, Icons.remove_circle_outline_rounded);
      default:
        return (current ? 'Not paid yet' : 'Not paid', _red, Icons.error_rounded);
    }
  }

  Widget _monthRow(Map<String, dynamic> m) {
    final current = m['current'] == true;
    final status = '${m['status'] ?? 'not_paid'}';
    final (label, color, icon) = _meta(status, current);
    final paid = feeMoney(m['amountPaid']);
    final due = feeMoney(m['amountDue']);
    final proofs = _monthProofs(m);
    final money = paid <= 0
        ? ''
        : (due > paid
              ? '${feeRupees(paid)} of ${feeRupees(due)} • ${feeRupees(due - paid)} left'
              : feeRupees(paid));

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
      decoration: BoxDecoration(
        color: current ? _navy.withOpacity(.04) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: current ? _navy.withOpacity(.35) : _border),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '${m['label'] ?? m['monthYear'] ?? ''}',
                      style: GoogleFonts.poppins(
                        color: _text,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (current) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: _navy,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          'THIS MONTH',
                          style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontSize: 8,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                Text(
                  money.isEmpty ? label : '$label • $money',
                  style: GoogleFonts.poppins(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (proofs.isNotEmpty)
            TextButton.icon(
              onPressed: () => showFeeProofs(
                name: '${_nameOf(widget.student)} • ${m['label'] ?? ''}',
                proofs: proofs,
              ),
              icon: const Icon(Icons.image_outlined, size: 16),
              label: Text(
                proofs.length > 1 ? 'View (${proofs.length})' : 'View',
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------
// 🗑 APPROVED BY MISTAKE → remove that screenshot
// The student gets a notification ("… please upload it again"). The money of the
// other screenshots stays counted (₹2,000 ok + ₹700 wrong → ₹700 left).
// Returns true when something was removed.
// ---------------------------------------------------------------------
Future<bool> showRemovePaymentDialog(dynamic student) async {
  final id = _idOf(student);
  if (id.isEmpty) return false;
  final name = _nameOf(student);
  final approved = feeProofsOf(student)
      .where((p) => p['state'] == 'approved' && p['paymentIndex'] != null)
      .toList();
  final isPaid = student is Map &&
      ('${student['feeStatus'] ?? ''}' == 'paid' ||
          '${student['feePaymentStatus'] ?? ''}' == 'verified' ||
          '${student['feePaymentStatus'] ?? ''}' == 'partial');
  if (approved.isEmpty && !isPaid) {
    Get.snackbar(
      'Nothing to remove',
      'No approved screenshot this month.',
      snackPosition: SnackPosition.BOTTOM,
      margin: const EdgeInsets.all(16),
    );
    return false;
  }

  const reasons = [
    'Screenshot is not clear',
    'Payment not received in our account',
    'Wrong amount',
    'Approved by mistake',
  ];
  // -1 = everything this month
  int pick = approved.length == 1
      ? approved.first['paymentIndex'] as int
      : (approved.isEmpty ? -1 : -2);
  final reasonCtrl = TextEditingController(text: reasons.first);
  bool busy = false;
  String error = '';

  final done = await Get.dialog<bool>(
    StatefulBuilder(
      builder: (ctx, setD) {
        Widget option(int value, Widget title, {Widget? leading}) {
          final on = pick == value;
          return InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setD(() => pick = value),
            child: Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: on ? _red.withOpacity(.06) : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: on ? _red : _border, width: on ? 1.5 : 1),
              ),
              child: Row(
                children: [
                  Icon(
                    on ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                    color: on ? _red : _muted,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  if (leading != null) ...[leading, const SizedBox(width: 10)],
                  Expanded(child: title),
                ],
              ),
            ),
          );
        }

        return AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              const Icon(Icons.delete_sweep_rounded, color: _red),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Remove screenshot • $name',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(color: _text, fontSize: 15.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Approved by mistake? Remove it. The student gets a notification to upload again. Other screenshots stay counted.',
                    style: GoogleFonts.poppins(color: _muted, fontSize: 11.5, height: 1.4),
                  ),
                  const SizedBox(height: 10),
                  for (var i = 0; i < approved.length; i++)
                    option(
                      approved[i]['paymentIndex'] as int,
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _proofTitle(approved[i], i),
                            style: GoogleFonts.poppins(color: _text, fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            _when(approved[i]['at']),
                            style: GoogleFonts.poppins(color: _muted, fontSize: 10.5),
                          ),
                        ],
                      ),
                      leading: GestureDetector(
                        onTap: () => showFeeProofs(name: name, proofs: approved, start: i),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(
                            '${approved[i]['url']}',
                            width: 42,
                            height: 54,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const SizedBox(
                              width: 42,
                              height: 54,
                              child: Icon(Icons.image_outlined, color: _muted),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (approved.length != 1)
                    option(
                      -1,
                      Text(
                        approved.isEmpty
                            ? 'Undo this month\'s approval (start again)'
                            : 'Remove ALL ${approved.length} (start again)',
                        style: GoogleFonts.poppins(color: _text, fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    'Reason (the student sees it)',
                    style: GoogleFonts.poppins(color: _text, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final r in reasons)
                        ChoiceChip(
                          label: Text(r, style: GoogleFonts.poppins(fontSize: 10.5)),
                          selected: reasonCtrl.text == r,
                          showCheckmark: false,
                          selectedColor: _red.withOpacity(.12),
                          backgroundColor: Colors.white,
                          side: BorderSide(color: reasonCtrl.text == r ? _red : _border),
                          onSelected: (_) => setD(() => reasonCtrl.text = r),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: reasonCtrl,
                    maxLength: 300,
                    maxLines: 2,
                    minLines: 1,
                    onChanged: (_) => setD(() {}),
                    decoration: InputDecoration(
                      hintText: 'Or write your own reason',
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  if (error.isNotEmpty)
                    Text(error, style: GoogleFonts.poppins(color: _red, fontSize: 11.5)),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Get.back(result: false),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: (busy || pick == -2)
                  ? null
                  : () async {
                      setD(() {
                        busy = true;
                        error = '';
                      });
                      try {
                        final r = await http
                            .post(
                              Uri.parse('${ApiEndpoints.baseUrl}/fee/remove-payment'),
                              headers: ApiHeaders.json(),
                              body: jsonEncode({
                                'userId': id,
                                if (pick == -1) 'all': true else 'index': pick,
                                'reason': reasonCtrl.text.trim(),
                              }),
                            )
                            .timeout(const Duration(seconds: 20));
                        String msg = '';
                        try {
                          msg = '${jsonDecode(r.body)['message'] ?? ''}';
                        } catch (_) {}
                        if (r.statusCode == 200) {
                          Get.back(result: true);
                          Get.snackbar(
                            'Removed',
                            msg.isEmpty ? 'The student was asked to upload again.' : msg,
                            backgroundColor: _navy,
                            colorText: Colors.white,
                            snackPosition: SnackPosition.BOTTOM,
                            margin: const EdgeInsets.all(16),
                            borderRadius: 14,
                          );
                          return;
                        }
                        setD(() {
                          busy = false;
                          error = r.statusCode == 404
                              ? 'Update the server first (this is new).'
                              : (msg.isEmpty ? 'Could not remove (${r.statusCode}).' : msg);
                        });
                      } catch (_) {
                        setD(() {
                          busy = false;
                          error = 'Connection error. Try again.';
                        });
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: _red,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: busy
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.delete_outline_rounded, size: 17),
              label: Text(
                pick == -2 ? 'Choose a screenshot' : 'Remove',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        );
      },
    ),
  );
  return done == true;
}
