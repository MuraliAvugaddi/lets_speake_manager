// =====================================================
// 💳 PAYMENT QR + UPI ID  (Fee Verification → "QR & UPI")
//
// Admin uploads the payment QR image and the UPI ID,
// separately for ONLINE and OFFLINE students.
// The student app shows it at once on the "Pay Fee" screen
// (Scan & Pay + "Pay with UPI app" button).
// =====================================================
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';

class PaymentQrSettingsScreen extends StatefulWidget {
  const PaymentQrSettingsScreen({super.key});

  @override
  State<PaymentQrSettingsScreen> createState() =>
      _PaymentQrSettingsScreenState();
}

class _ModeForm {
  final TextEditingController upi = TextEditingController();
  final TextEditingController payee = TextEditingController();
  final TextEditingController note = TextEditingController();
  // 🏦 bank account (3rd way to pay)
  final TextEditingController accName = TextEditingController();
  final TextEditingController accNo = TextEditingController();
  final TextEditingController ifsc = TextEditingController();
  final TextEditingController bank = TextEditingController();
  final TextEditingController branch = TextEditingController();
  String qrUrl = '';
  String updatedBy = '';
  DateTime? updatedAt;
  Uint8List? newQr; // picked, not saved yet
  String newQrName = '';
  bool saving = false;

  void fill(Map m) {
    upi.text = (m['upiId'] ?? '').toString();
    payee.text = (m['payeeName'] ?? '').toString();
    note.text = (m['note'] ?? '').toString();
    accName.text = (m['accountName'] ?? '').toString();
    accNo.text = (m['accountNumber'] ?? '').toString();
    ifsc.text = (m['ifsc'] ?? '').toString();
    bank.text = (m['bankName'] ?? '').toString();
    branch.text = (m['branch'] ?? '').toString();
    qrUrl = (m['qrUrl'] ?? '').toString();
    updatedBy = (m['updatedByName'] ?? '').toString();
    updatedAt = DateTime.tryParse((m['updatedAt'] ?? '').toString())?.toLocal();
    newQr = null;
    newQrName = '';
  }

  void dispose() {
    upi.dispose();
    payee.dispose();
    note.dispose();
    accName.dispose();
    accNo.dispose();
    ifsc.dispose();
    bank.dispose();
    branch.dispose();
  }
}

class _PaymentQrSettingsScreenState extends State<PaymentQrSettingsScreen> {
  static const Color primary = Color(0xFF2563EB);
  static const Color background = Color(0xFFF7F9FC);
  static const Color textPrimary = Color(0xFF172033);
  static const Color textSecondary = Color(0xFF667085);
  static const Color border = Color(0xFFE4EAF2);
  static const Color success = Color(0xFF16A34A);
  static const Color danger = Color(0xFFDC2626);
  static const Color online = Color(0xFF0EA5E9);
  static const Color offline = Color(0xFFF59E0B);

  static final RegExp _upiRe = RegExp(
    r'^[a-zA-Z0-9._-]{2,256}@[a-zA-Z][a-zA-Z0-9.-]{1,64}$',
  );
  static final RegExp _accRe = RegExp(r'^[0-9]{6,20}$'); // 🏦 6–20 digits
  static final RegExp _ifscRe = RegExp(
    r'^[A-Z]{4}0[A-Z0-9]{6}$',
  ); // HDFC0001234

  final Map<String, _ModeForm> forms = {
    'online': _ModeForm(),
    'offline': _ModeForm(),
  };
  String mode = 'online';
  bool loading = true;
  String loadError = '';

  String get _api => '${ApiEndpoints.baseUrl}/fee/payment-settings';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final f in forms.values) {
      f.dispose();
    }
    super.dispose();
  }

  void _snack(
    String title,
    String msg,
    Color color, {
    IconData icon = Icons.info_rounded,
  }) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: color,
          margin: const EdgeInsets.all(14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          content: Row(
            children: [
              Icon(icon, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$title — $msg',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }

  String _msg(http.Response r, String fallback) {
    try {
      final b = jsonDecode(r.body);
      if (b is Map && b['message'] != null) return b['message'].toString();
    } catch (_) {}
    return '$fallback (${r.statusCode})';
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      loadError = '';
    });
    try {
      final r = await http.get(Uri.parse(_api), headers: ApiHeaders.auth());
      if (!mounted) return;
      if (r.statusCode == 200) {
        final b = jsonDecode(r.body) as Map;
        setState(() {
          forms['online']!.fill((b['online'] ?? {}) as Map);
          forms['offline']!.fill((b['offline'] ?? {}) as Map);
        });
      } else {
        setState(() => loadError = _msg(r, 'Could not load'));
      }
    } catch (_) {
      if (mounted)
        setState(() => loadError = 'Connection error. Check the server.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _pickQr() async {
    final f = forms[mode]!;
    try {
      final file = await FilePicker.pickFile(
        type: FileType.image,
        dialogTitle: 'Choose payment QR image',
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        _snack('Too large', 'QR image must be under 5 MB.', danger);
        return;
      }
      setState(() {
        f.newQr = bytes;
        f.newQrName = file.name;
      });
    } catch (e) {
      _snack('Could not open file', '$e', danger);
    }
  }

  Future<void> _save() async {
    final m = mode;
    final f = forms[m]!;
    final upi = f.upi.text.replaceAll(' ', '').trim();
    if (upi.isNotEmpty && !_upiRe.hasMatch(upi)) {
      _snack(
        'Check UPI ID',
        'Example: letsspeak@ybl',
        danger,
        icon: Icons.error_rounded,
      );
      return;
    }
    // 🏦 bank checks (all optional)
    final accNo = f.accNo.text.replaceAll(RegExp(r'[\s-]'), '');
    final ifsc = f.ifsc.text.replaceAll(' ', '').toUpperCase();
    if (accNo.isNotEmpty && !_accRe.hasMatch(accNo)) {
      _snack(
        'Check account number',
        'Only digits, 6 to 20 long.',
        danger,
        icon: Icons.error_rounded,
      );
      return;
    }
    if (accNo.isNotEmpty && !_ifscRe.hasMatch(ifsc)) {
      _snack(
        'Check IFSC',
        'Example: HDFC0001234 (11 letters/digits).',
        danger,
        icon: Icons.error_rounded,
      );
      return;
    }
    if (upi.isEmpty && f.qrUrl.isEmpty && f.newQr == null && accNo.isEmpty) {
      _snack(
        'Nothing to save',
        'Add a QR image, a UPI ID or bank account.',
        danger,
      );
      return;
    }
    setState(() => f.saving = true);
    try {
      final req = http.MultipartRequest('PUT', Uri.parse('$_api/$m'));
      req.headers.addAll(ApiHeaders.auth());
      req.fields['upiId'] = upi;
      req.fields['payeeName'] = f.payee.text.trim();
      req.fields['note'] = f.note.text.trim();
      req.fields['accountName'] = f.accName.text.trim();
      req.fields['accountNumber'] = accNo;
      req.fields['ifsc'] = accNo.isEmpty ? '' : ifsc;
      req.fields['bankName'] = f.bank.text.trim();
      req.fields['branch'] = f.branch.text.trim();
      if (f.newQr != null) {
        req.files.add(
          http.MultipartFile.fromBytes(
            'qr',
            f.newQr!,
            filename: f.newQrName.isEmpty ? 'qr.png' : f.newQrName,
          ),
        );
      }
      final r = await http.Response.fromStream(await req.send());
      if (!mounted) return;
      if (r.statusCode == 200) {
        setState(() => f.fill(jsonDecode(r.body) as Map));
        _snack(
          'Saved',
          '${m == 'online' ? 'Online' : 'Offline'} students see the new details now.',
          success,
          icon: Icons.check_circle_rounded,
        );
      } else {
        _snack(
          'Not saved',
          _msg(r, 'Could not save'),
          danger,
          icon: Icons.error_rounded,
        );
      }
    } catch (_) {
      _snack('Connection error', 'Try again.', danger);
    } finally {
      if (mounted) setState(() => f.saving = false);
    }
  }

  Future<void> _removeQr() async {
    final m = mode;
    final f = forms[m]!;
    if (f.newQr != null) {
      setState(() {
        f.newQr = null;
        f.newQrName = '';
      });
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Remove QR?',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 17),
        ),
        content: Text(
          '${m == 'online' ? 'Online' : 'Offline'} students will see only the UPI ID until you upload a new QR.',
          style: GoogleFonts.poppins(fontSize: 13, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(
              'Remove',
              style: GoogleFonts.poppins(
                color: danger,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => f.saving = true);
    try {
      final r = await http.delete(
        Uri.parse('$_api/$m/qr'),
        headers: ApiHeaders.auth(),
      );
      if (!mounted) return;
      if (r.statusCode == 200) {
        setState(() => f.qrUrl = '');
        _snack(
          'Removed',
          'QR removed.',
          success,
          icon: Icons.check_circle_rounded,
        );
      } else {
        _snack('Not removed', _msg(r, 'Could not remove'), danger);
      }
    } catch (_) {
      _snack('Connection error', 'Try again.', danger);
    } finally {
      if (mounted) setState(() => f.saving = false);
    }
  }

  // ---------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        foregroundColor: textPrimary,
        title: Text(
          'Payment QR & UPI',
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: textPrimary,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: border),
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: primary))
          : loadError.isNotEmpty
          ? _error()
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 30),
                  children: [
                    _modeSwitch(),
                    const SizedBox(height: 14),
                    _qrCard(),
                    const SizedBox(height: 14),
                    _detailsCard(),
                    const SizedBox(height: 14),
                    _bankCard(),
                    const SizedBox(height: 16),
                    _saveButton(),
                    const SizedBox(height: 10),
                    Text(
                      'Students: Pay Fee screen → 1) Scan QR  2) Pay with UPI app  3) Bank transfer → upload screenshot → you verify in Fee Verification.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _error() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_rounded, size: 44, color: textSecondary),
          const SizedBox(height: 10),
          Text(
            loadError,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(color: textSecondary),
          ),
          const SizedBox(height: 12),
          ElevatedButton(onPressed: _load, child: const Text('Try again')),
        ],
      ),
    ),
  );

  Widget _modeSwitch() {
    Widget seg(String value, String label, IconData icon, Color color) {
      final sel = mode == value;
      final f = forms[value]!;
      final ready = f.qrUrl.isNotEmpty || f.upi.text.isNotEmpty;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: () => setState(() => mode = value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              color: sel ? color : Colors.transparent,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 17, color: sel ? Colors.white : textSecondary),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: sel ? Colors.white : textSecondary,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  ready
                      ? Icons.check_circle_rounded
                      : Icons.error_outline_rounded,
                  size: 14,
                  color: sel ? Colors.white : (ready ? success : danger),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          seg('online', 'Online students', Icons.wifi_rounded, online),
          const SizedBox(width: 4),
          seg('offline', 'Offline students', Icons.storefront_rounded, offline),
        ],
      ),
    );
  }

  Widget _card({required Widget child}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: border),
    ),
    child: child,
  );

  Widget _title(String t, String sub) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        t,
        style: GoogleFonts.poppins(
          fontSize: 14.5,
          fontWeight: FontWeight.w700,
          color: textPrimary,
        ),
      ),
      Text(sub, style: GoogleFonts.poppins(fontSize: 11, color: textSecondary)),
    ],
  );

  Widget _qrCard() {
    final f = forms[mode]!;
    final color = mode == 'online' ? online : offline;
    Widget preview;
    if (f.newQr != null) {
      preview = Image.memory(f.newQr!, fit: BoxFit.contain);
    } else if (f.qrUrl.isNotEmpty) {
      preview = Image.network(
        f.qrUrl,
        fit: BoxFit.contain,
        loadingBuilder: (c, w, p) => p == null
            ? w
            : const Center(
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: primary,
                ),
              ),
        errorBuilder: (_, __, ___) => const Center(
          child: Icon(Icons.broken_image_rounded, color: textSecondary),
        ),
      );
    } else {
      preview = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.qr_code_2_rounded,
            size: 70,
            color: Color(0xFFCBD5E1),
          ),
          Text(
            'No QR yet',
            style: GoogleFonts.poppins(fontSize: 12, color: textSecondary),
          ),
        ],
      );
    }

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _title(
            'QR code',
            'What ${mode == 'online' ? 'online' : 'offline'} students scan to pay',
          ),
          const SizedBox(height: 14),
          Center(
            child: Container(
              width: 220,
              height: 220,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: color, width: 3),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: preview,
              ),
            ),
          ),
          if (f.newQr != null) ...[
            const SizedBox(height: 8),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7ED),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'New QR — tap Save to publish',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: const Color(0xFFD97706),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: f.saving ? null : _pickQr,
                  icon: const Icon(Icons.upload_rounded, size: 18),
                  label: Text(
                    f.qrUrl.isEmpty && f.newQr == null
                        ? 'Upload QR'
                        : 'Change QR',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: primary,
                    side: const BorderSide(color: primary),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                ),
              ),
              if (f.qrUrl.isNotEmpty || f.newQr != null) ...[
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: f.saving ? null : _removeQr,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: danger,
                    side: BorderSide(color: danger.withOpacity(0.5)),
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  child: Text(
                    f.newQr != null ? 'Undo' : 'Remove',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  InputDecoration _dec(String label, String hint, IconData icon) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, size: 19, color: textSecondary),
        labelStyle: GoogleFonts.poppins(fontSize: 13, color: textSecondary),
        hintStyle: GoogleFonts.poppins(
          fontSize: 13,
          color: const Color(0xFFB0B8C4),
        ),
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: primary, width: 1.5),
        ),
      );

  Widget _detailsCard() {
    final f = forms[mode]!;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _title('UPI details', 'Used by the "Pay with UPI app" button'),
          const SizedBox(height: 14),
          TextField(
            controller: f.upi,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
            onChanged: (_) => setState(() {}),
            style: GoogleFonts.poppins(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
            decoration: _dec(
              'UPI ID',
              'letsspeak@ybl',
              Icons.alternate_email_rounded,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: f.payee,
            textCapitalization: TextCapitalization.words,
            style: GoogleFonts.poppins(fontSize: 14),
            decoration: _dec(
              'Payee name (shown in UPI app)',
              "Let's Speak with Surendra",
              Icons.person_rounded,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: f.note,
            maxLength: 120,
            style: GoogleFonts.poppins(fontSize: 14),
            decoration: _dec(
              'Note for students (optional)',
              'Pay only to this QR / UPI ID',
              Icons.notes_rounded,
            ),
          ),
          if (f.updatedAt != null)
            Text(
              'Last saved ${DateFormat('d MMM yyyy, h:mm a').format(f.updatedAt!)}'
              '${f.updatedBy.isNotEmpty ? ' by ${f.updatedBy}' : ''}',
              style: GoogleFonts.poppins(fontSize: 10.5, color: textSecondary),
            ),
        ],
      ),
    );
  }

  // ===================================================================
  // 🏦 BANK ACCOUNT — 3rd way to pay (NEFT / IMPS from any bank app)
  // ===================================================================
  Widget _bankCard() {
    final f = forms[mode]!;
    final filled = f.accNo.text.trim().isNotEmpty;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _title(
                  'Bank account',
                  'Students can pay by bank transfer (NEFT / IMPS)',
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (filled ? success : textSecondary).withOpacity(.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  filled ? 'Shown to students' : 'Not shown',
                  style: GoogleFonts.poppins(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: filled ? success : textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: f.accName,
            textCapitalization: TextCapitalization.words,
            style: GoogleFonts.poppins(fontSize: 14),
            decoration: _dec(
              'Account holder name',
              "Let's Speak with Surendra",
              Icons.badge_rounded,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: f.accNo,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(20),
            ],
            onChanged: (_) => setState(() {}),
            style: GoogleFonts.poppins(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              letterSpacing: .5,
            ),
            decoration: _dec(
              'Account number',
              '50100123456789',
              Icons.account_balance_rounded,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: f.ifsc,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
              LengthLimitingTextInputFormatter(11),
            ],
            style: GoogleFonts.poppins(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              letterSpacing: .5,
            ),
            decoration: _dec('IFSC code', 'HDFC0001234', Icons.pin_rounded),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: f.bank,
                  textCapitalization: TextCapitalization.words,
                  style: GoogleFonts.poppins(fontSize: 14),
                  decoration: _dec(
                    'Bank name',
                    'HDFC Bank',
                    Icons.account_balance_wallet_rounded,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: f.branch,
                  textCapitalization: TextCapitalization.words,
                  style: GoogleFonts.poppins(fontSize: 14),
                  decoration: _dec(
                    'Branch (optional)',
                    'Dwaraka Nagar',
                    Icons.location_on_rounded,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Leave the account number empty to hide bank transfer from students.',
            style: GoogleFonts.poppins(fontSize: 10.5, color: textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _saveButton() {
    final f = forms[mode]!;
    return SizedBox(
      height: 50,
      child: ElevatedButton.icon(
        onPressed: f.saving ? null : _save,
        icon: f.saving
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.save_rounded, size: 19),
        label: Text(
          f.saving
              ? 'Saving…'
              : 'Save ${mode == 'online' ? 'Online' : 'Offline'} details',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: primary.withOpacity(0.5),
          disabledForegroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),
      ),
    );
  }
}
