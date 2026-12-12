import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:lets_speake_manager/Api/ApiendPoints.dart';

/// 🔐 STEP 2 OF LOGIN — the code sent by SMS to this account's own phone.
///   Step 1 (phone + password) gave a "loginTicket" (valid 10 min).
///   Right code → the server gives the login token → [onLoggedIn] saves it
///   (the person then stays logged in until they log out).
class LoginOtpScreen extends StatefulWidget {
  final String loginTicket;
  final String sentText; // "Code sent to +91 98******10"
  final int resendIn; // seconds
  final Future<void> Function(Map<String, dynamic> data) onLoggedIn;

  const LoginOtpScreen({
    super.key,
    required this.loginTicket,
    required this.sentText,
    required this.onLoggedIn,
    this.resendIn = 60,
  });

  @override
  State<LoginOtpScreen> createState() => _LoginOtpScreenState();
}

class _LoginOtpScreenState extends State<LoginOtpScreen> {
  static const Color navy = Color(0xFF155A88);
  static const Color textDark = Color(0xFF123B57);
  static const Color mutedText = Color(0xFF71889A);
  static const Color errorRed = Color(0xFFE45757);
  static const Color background = Color(0xFFE8F2F8);

  final codeCtrl = TextEditingController();
  bool busy = false;
  String error = '';
  String info = '';
  int wait = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    info = widget.sentText;
    _startWait(widget.resendIn);
  }

  @override
  void dispose() {
    _timer?.cancel();
    codeCtrl.dispose();
    super.dispose();
  }

  void _startWait(int secs) {
    _timer?.cancel();
    setState(() => wait = secs > 0 ? secs : 0);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (wait <= 1) {
        t.cancel();
        setState(() => wait = 0);
      } else {
        setState(() => wait--);
      }
    });
  }

  Map<String, dynamic> _body(http.Response r) {
    try {
      final d = jsonDecode(r.body);
      if (d is Map) return Map<String, dynamic>.from(d);
    } catch (_) {}
    return {};
  }

  void _backToPassword(String msg) {
    Get.back();
    Get.snackbar(
      'Login again',
      msg,
      backgroundColor: errorRed,
      colorText: Colors.white,
      margin: const EdgeInsets.all(14),
      borderRadius: 12,
      snackPosition: SnackPosition.BOTTOM,
    );
  }

  Future<void> _verify() async {
    final code = codeCtrl.text.replaceAll(RegExp(r'\D'), '');
    if (code.length < 4) {
      setState(() => error = 'Enter the code from the SMS.');
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final r = await http
          .post(
            Uri.parse('${ApiEndpoints.baseUrl}/login/otp'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'loginTicket': widget.loginTicket, 'otp': code}),
          )
          .timeout(const Duration(seconds: 25));
      final data = _body(r);
      if (r.statusCode == 200 && data['token'] != null) {
        await widget.onLoggedIn(data);
        return;
      }
      if (data['restart'] == true) {
        _backToPassword((data['message'] ?? 'Please log in again.').toString());
        return;
      }
      setState(() => error = (data['message'] ?? 'Wrong code. Try again.').toString());
    } catch (_) {
      setState(() => error = 'No internet. Please try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _resend() async {
    if (wait > 0 || busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final r = await http
          .post(
            Uri.parse('${ApiEndpoints.baseUrl}/login/otp/resend'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'loginTicket': widget.loginTicket}),
          )
          .timeout(const Duration(seconds: 25));
      final data = _body(r);
      if (data['restart'] == true) {
        _backToPassword((data['message'] ?? 'Please log in again.').toString());
        return;
      }
      if (r.statusCode == 200) {
        setState(() => info = (data['message'] ?? 'New code sent.').toString());
        _startWait(int.tryParse('${data['resendIn'] ?? 60}') ?? 60);
      } else {
        final w = int.tryParse('${data['resendIn'] ?? 0}') ?? 0;
        if (w > 0) _startWait(w);
        setState(() => error = (data['message'] ?? 'Could not send the code.').toString());
      }
    } catch (_) {
      setState(() => error = 'No internet. Please try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        elevation: 0,
        foregroundColor: textDark,
        title: Text('Verify it\'s you', style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 16)),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(Icons.sms_rounded, color: navy, size: 40),
                    const SizedBox(height: 10),
                    Text(
                      'Enter the 6-digit code',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(color: textDark, fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      info,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(color: mutedText, fontSize: 12),
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: codeCtrl,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      maxLength: 6,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: GoogleFonts.poppins(fontSize: 24, letterSpacing: 10, fontWeight: FontWeight.w700, color: textDark),
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: '••••••',
                        filled: true,
                        fillColor: const Color(0xFFF4F8FA),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                      ),
                      onChanged: (v) {
                        if (v.length == 6 && !busy) _verify();
                      },
                      onSubmitted: (_) => _verify(),
                    ),
                    if (error.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(error, textAlign: TextAlign.center, style: GoogleFonts.poppins(color: errorRed, fontSize: 12)),
                    ],
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 50,
                      child: ElevatedButton(
                        onPressed: busy ? null : _verify,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: navy,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                        ),
                        child: busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : Text('Verify & log in', style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: wait > 0 || busy ? null : _resend,
                      child: Text(
                        wait > 0 ? 'Resend code in $wait s' : 'Resend code',
                        style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
