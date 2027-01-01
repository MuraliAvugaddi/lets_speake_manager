import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';

// =====================================================================
// 🗣 CLUB ACCESS — give a student access to a club (Stage 1–7)
//   Only students with access see the club in their app. They get a
//   notification when access is given.
//   POST   /api/clubs/access            { userId, language, stage, note }
//   DELETE /api/clubs/access/:userId?language=
//   GET    /api/clubs/access?userId=
// =====================================================================

const _navy = Color(0xFF155A88);
const _deep = Color(0xFF0E466D);
const _green = Color(0xFF12B76A);
const _red = Color(0xFFE45757);
const _hindi = Color(0xFFE07A1F);
const _border = Color(0xFFD7E7F0);
const _muted = Color(0xFF678196);

/// One club access row from the server
class ClubAccessInfo {
  final String language;
  final String stage;
  final String grantedBy;
  final String note;
  const ClubAccessInfo(this.language, this.stage, this.grantedBy, this.note);

  int get stageNo => int.tryParse(stage.replaceAll(RegExp(r'[^0-9]'), '')) ?? 1;
  String get title => '$language Club • Stage $stageNo';

  factory ClubAccessInfo.fromJson(Map j) => ClubAccessInfo(
        '${j['language'] ?? 'English'}',
        '${j['stage'] ?? 'stage1'}',
        '${j['grantedBy'] ?? ''}',
        '${j['note'] ?? ''}',
      );
}

/// All club access of one student (English + Hindi)
Future<List<ClubAccessInfo>> loadClubAccess(String userId) async {
  try {
    final res = await http
        .get(Uri.parse('${ApiEndpoints.baseUrl}/clubs/access?userId=$userId'), headers: ApiHeaders.auth())
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return [];
    final d = jsonDecode(res.body);
    return ((d is Map ? d['rows'] : null) as List? ?? []).whereType<Map>().map(ClubAccessInfo.fromJson).toList();
  } catch (_) {
    return [];
  }
}

/// Opens the "Give club access" sheet. Returns true when something changed.
///  languages: the languages this student learns (English / Hindi)
///  lockLanguage: trainers may only give their own language
Future<bool> showClubAccessSheet(
  BuildContext context, {
  required String userId,
  required String name,
  List<String> languages = const ['English', 'Hindi'],
  String? lockLanguage,
}) async {
  final changed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ClubAccessSheet(
      userId: userId,
      name: name,
      languages: lockLanguage != null ? [lockLanguage] : (languages.isEmpty ? const ['English'] : languages),
    ),
  );
  return changed == true;
}

class _ClubAccessSheet extends StatefulWidget {
  final String userId;
  final String name;
  final List<String> languages;
  const _ClubAccessSheet({required this.userId, required this.name, required this.languages});

  @override
  State<_ClubAccessSheet> createState() => _ClubAccessSheetState();
}

class _ClubAccessSheetState extends State<_ClubAccessSheet> {
  late String _language = widget.languages.first;
  int _stage = 1;
  final _note = TextEditingController();
  List<ClubAccessInfo> _current = [];
  bool _loading = true;
  bool _saving = false;
  bool _changed = false;
  String _error = '';

  ClubAccessInfo? get _mine {
    for (final c in _current) {
      if (c.language == _language) return c;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final list = await loadClubAccess(widget.userId);
    if (!mounted) return;
    setState(() {
      _current = list;
      _loading = false;
      _pickFromCurrent();
    });
  }

  void _pickFromCurrent() {
    final m = _mine;
    _stage = m?.stageNo ?? 1;
    _note.text = ''; // new note / reason each time
  }

  Future<void> _give() async {
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      final res = await http
          .post(
            Uri.parse('${ApiEndpoints.baseUrl}/clubs/access'),
            headers: {...ApiHeaders.auth(), 'Content-Type': 'application/json'},
            body: jsonEncode({
              'userId': widget.userId,
              'language': _language,
              'stage': 'stage$_stage',
              'note': _note.text.trim(),
            }),
          )
          .timeout(const Duration(seconds: 15));
      final d = jsonDecode(res.body);
      if (res.statusCode != 200) throw (d is Map ? d['message'] : null) ?? 'Error ${res.statusCode}';
      _changed = true;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        backgroundColor: _green,
        content: Text('${d['message'] ?? 'Club access given'} They got a notification.'),
      ));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _remove() async {
    final reason = _note.text.trim();
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      final res = await http
          .delete(
            Uri.parse('${ApiEndpoints.baseUrl}/clubs/access/${widget.userId}?language=$_language'
                '&reason=${Uri.encodeQueryComponent(reason)}'),
            headers: ApiHeaders.auth(),
          )
          .timeout(const Duration(seconds: 15));
      final d = jsonDecode(res.body);
      if (res.statusCode != 200) throw (d is Map ? d['message'] : null) ?? 'Error ${res.statusCode}';
      _changed = true;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${d['message'] ?? 'Removed'}')));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mine = _mine;
    final accent = _language == 'Hindi' ? _hindi : _navy;
    final same = mine != null && mine.stageNo == _stage;

    return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 560),
          margin: const EdgeInsets.symmetric(horizontal: 0),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(color: _border, borderRadius: BorderRadius.circular(4)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(color: accent.withOpacity(.1), borderRadius: BorderRadius.circular(15)),
                        child: Icon(Icons.forum_rounded, color: accent),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Club access',
                                style: GoogleFonts.poppins(color: _deep, fontSize: 16, fontWeight: FontWeight.w800)),
                            Text(widget.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.poppins(color: _muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context, _changed),
                        icon: const Icon(Icons.close_rounded, color: _muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2F7FA),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      'Student needs more speaking practice? Give access to a club. Only students with access '
                      'can see and join the club, and they get a notification.',
                      style: GoogleFonts.poppins(color: _deep, fontSize: 10.5, height: 1.45),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.all(30),
                      child: Center(child: CircularProgressIndicator(color: _navy)),
                    )
                  else ...[
                    if (widget.languages.length > 1) ...[
                      _label('Language'),
                      Row(
                        children: widget.languages.map((l) {
                          final sel = l == _language;
                          final c = l == 'Hindi' ? _hindi : _navy;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(l),
                              selected: sel,
                              showCheckmark: false,
                              selectedColor: c,
                              backgroundColor: Colors.white,
                              side: BorderSide(color: sel ? c : _border),
                              labelStyle: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w700, color: sel ? Colors.white : _deep),
                              onSelected: (_) => setState(() {
                                _language = l;
                                _pickFromCurrent();
                              }),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (mine != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: _green.withOpacity(.08),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(color: _green.withOpacity(.3)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.verified_rounded, color: _green, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Has ${mine.title}${mine.grantedBy.isNotEmpty ? ' • given by ${mine.grantedBy}' : ''}',
                                style: GoogleFonts.poppins(color: _deep, fontSize: 11, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    _label('Which club stage?'),
                    Row(
                      children: List.generate(7, (i) { // 🗣 Club Stage 1 … 7
                        final n = i + 1;
                        final sel = n == _stage;
                        return Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(right: n == 7 ? 0 : 6),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => setState(() => _stage = n),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                height: 62,
                                decoration: BoxDecoration(
                                  color: sel ? accent : Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: sel ? accent : _border, width: sel ? 1.6 : 1),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text('STAGE',
                                        style: GoogleFonts.poppins(
                                            color: sel ? Colors.white70 : _muted,
                                            fontSize: 8,
                                            fontWeight: FontWeight.w700)),
                                    Text('$n',
                                        style: GoogleFonts.poppins(
                                            color: sel ? Colors.white : _deep,
                                            fontSize: 19,
                                            height: 1.1,
                                            fontWeight: FontWeight.w800)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 14),
                    _label(mine != null ? 'Note / reason (needed to remove)' : 'Note (optional)'),
                    TextField(
                      controller: _note,
                      maxLength: 200,
                      maxLines: 2,
                      minLines: 1,
                      style: GoogleFonts.poppins(fontSize: 12),
                      decoration: InputDecoration(
                        hintText: 'e.g. Speaking is weak, needs daily practice',
                        hintStyle: GoogleFonts.poppins(fontSize: 11, color: _muted),
                        counterText: '',
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xFFF7FAFC),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: _border)),
                        enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: _border)),
                      ),
                    ),
                    if (_error.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(_error,
                            style: GoogleFonts.poppins(color: _red, fontSize: 11, fontWeight: FontWeight.w600)),
                      ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: _saving || same ? null : _give,
                        icon: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.how_to_reg_rounded),
                        label: Text(
                          same
                              ? 'Already in $_language Club Stage $_stage'
                              : mine != null
                                  ? 'Move to $_language Club Stage $_stage'
                                  : 'Give access • $_language Club Stage $_stage',
                          style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 12.5),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: _border,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ),
                    if (mine != null) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: TextButton.icon(
                          onPressed: _saving ? null : _remove,
                          icon: const Icon(Icons.block_rounded, color: _red, size: 18),
                          label: Text('Remove club access',
                              style: GoogleFonts.poppins(color: _red, fontWeight: FontWeight.w700, fontSize: 12)),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t, style: GoogleFonts.poppins(color: _deep, fontSize: 12, fontWeight: FontWeight.w700)),
      );
}
