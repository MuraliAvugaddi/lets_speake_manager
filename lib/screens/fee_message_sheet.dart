import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;

import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';

/// ✉️ Message one or many students from the fee screen.
/// The student gets a notification + it is saved on their Messages page.
///   presets: tap one to fill the text, or write your own.
/// Returns true when the message was sent.
Future<bool> showFeeMessageSheet({
  required List<dynamic> students,
  String initialText = '',
}) async {
  if (students.isEmpty) return false;
  final ids = students
      .map((s) => (s['_id'] ?? s['id'] ?? '').toString())
      .where((id) => id.isNotEmpty)
      .toSet()
      .toList();
  if (ids.isEmpty) return false;
  final names = students.map((s) => (s['name'] ?? 'Student').toString()).toList();
  final who = names.length == 1 ? names.first : '${names.length} students';

  const presets = <String>[
    'Your payment screenshot is not clear. Please upload it again.',
    'This is not the correct payment screenshot. Please upload the correct one.',
    'Please pay this month\'s fee and upload the screenshot in the app.',
    'Please pay the remaining fee and upload that screenshot.',
  ];

  final ctrl = TextEditingController(text: initialText);
  bool sending = false;
  String error = '';

  final ok = await Get.dialog<bool>(
    StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
        contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
        title: Row(
          children: [
            const Icon(Icons.mark_chat_unread_rounded, color: Color(0xFF2563EB), size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Message $who',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: const Color(0xFF172033),
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'They get a notification on their phone and see it on their Messages page.',
                  style: GoogleFonts.poppins(color: const Color(0xFF667085), fontSize: 11),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final p in presets)
                      ActionChip(
                        label: Text(
                          p,
                          style: GoogleFonts.poppins(fontSize: 10.5, color: const Color(0xFF172033)),
                        ),
                        backgroundColor: const Color(0xFFEFF6FF),
                        side: const BorderSide(color: Color(0xFFB7D2FF)),
                        onPressed: () => setD(() => ctrl.text = p),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: ctrl,
                  maxLines: 4,
                  minLines: 2,
                  maxLength: 500,
                  style: GoogleFonts.poppins(fontSize: 12.5),
                  decoration: InputDecoration(
                    hintText: 'Write a message…',
                    hintStyle: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF98A2B3)),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.all(12),
                  ),
                ),
                if (error.isNotEmpty)
                  Text(error, style: GoogleFonts.poppins(color: const Color(0xFFDC2626), fontSize: 11)),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: sending ? null : () => Get.back(result: false),
            child: Text('Cancel', style: GoogleFonts.poppins(color: const Color(0xFF667085))),
          ),
          ElevatedButton.icon(
            onPressed: sending
                ? null
                : () async {
                    final text = ctrl.text.trim();
                    if (text.isEmpty) {
                      setD(() => error = 'Write a message first.');
                      return;
                    }
                    setD(() {
                      sending = true;
                      error = '';
                    });
                    try {
                      final res = await http.post(
                        Uri.parse('${ApiEndpoints.baseUrl}/fee/message'),
                        headers: ApiHeaders.json(),
                        body: jsonEncode({'userIds': ids, 'text': text}),
                      );
                      if (res.statusCode == 200) {
                        Get.back(result: true);
                        return;
                      }
                      String msg = 'Could not send (${res.statusCode}).';
                      try {
                        final b = jsonDecode(res.body);
                        if (b is Map && b['message'] != null) msg = b['message'].toString();
                      } catch (_) {}
                      setD(() {
                        sending = false;
                        error = msg;
                      });
                    } catch (e) {
                      setD(() {
                        sending = false;
                        error = 'Connection error. Try again.';
                      });
                    }
                  },
            icon: sending
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.send_rounded, size: 16),
            label: Text('Send', style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ],
      ),
    ),
  );
  if (ok == true) {
    Get.snackbar(
      'Sent',
      'Message sent to $who',
      backgroundColor: const Color(0xFF16A34A),
      colorText: Colors.white,
      snackPosition: SnackPosition.BOTTOM,
      margin: const EdgeInsets.all(16),
      borderRadius: 14,
    );
  }
  return ok == true;
}
