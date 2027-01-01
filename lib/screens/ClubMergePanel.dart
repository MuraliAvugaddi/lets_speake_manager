// =========================================================================
// 🗣 CLUB MERGE — shown inside "Stream Merge" (tab "Clubs")
//
//   The Stage 1 club trainer is absent → merge English Stage 1 Club into Stage 2 Club:
//     • Stage 1 club members tap Join → they go to the Stage 2 club
//     • Stage 1's club trainer taps Start → may join the Stage 2 club to help
//     • club attendance stays in their OWN club (Stage 1)
//   Unmerge here → back to their own club.
//
//   Uses: GET /api/admin/club-merges • POST /api/admin/club-merges { language, hostStage, guestStages }
//         DELETE /api/admin/club-merges/:id • DELETE /api/admin/club-merges
// =========================================================================
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';
import 'package:lets_speake_manager/Api/admin_live.dart';

const Color _primary = Color(0xFF0F5A87);
const Color _text = Color(0xFF173E5C);
const Color _secondary = Color(0xFF6A8295);
const Color _border = Color(0xFFD7E7F0);
const Color _green = Color(0xFF16A34A);
const Color _red = Color(0xFFDC2626);
const Color _club = Color(0xFFE0702A);
const Color _guest = Color(0xFF7A5AF8);

class ClubMergePanel extends StatefulWidget {
  const ClubMergePanel({super.key});

  @override
  State<ClubMergePanel> createState() => _ClubMergePanelState();
}

class _ClubMergePanelState extends State<ClubMergePanel> {
  static const stages = [
    'stage1',
    'stage2',
    'stage3',
    'stage4',
    'stage5',
    'stage6',
    'stage7',
  ];
  bool _loading = true;
  bool _busy = false;
  List<Map<String, dynamic>> _merges = [];
  String _language = 'English';
  String? _host = 'stage1';
  final Set<String> _guests = {};
  void Function()? _stopLive;

  @override
  void initState() {
    super.initState();
    _load();
    _stopLive = AdminLive.on(['club_merge_updated'], _load);
  }

  @override
  void dispose() {
    _stopLive?.call();
    super.dispose();
  }

  String _st(String s) => s.replaceAll('stage', 'Stage ');
  List<Map<String, dynamic>> get _mine =>
      _merges.where((m) => m['language'] == _language).toList();
  bool _isGuest(String s) => _mine.any((m) => m['guestStage'] == s);
  bool _isHost(String s) => _mine.any((m) => m['hostStage'] == s);

  String? _error; // why the list could not load (shown with a Try again button)

  Future<void> _load() async {
    try {
      final r = await http
          .get(
            Uri.parse('${ApiEndpoints.baseUrl}/admin/club-merges'),
            headers: ApiHeaders.auth(),
          )
          .timeout(const Duration(seconds: 20));
      if (!mounted) return;
      // ⚠️ before: any answer other than 200 returned here and the spinner never stopped
      if (r.statusCode != 200) {
        setState(() {
          _loading = false;
          _error = r.statusCode == 404
              ? 'Club merge is not on the server yet.\nUpdate the backend, then try again.'
              : 'Could not load club merges (${r.statusCode}).';
        });
        return;
      }
      final d = jsonDecode(r.body);
      setState(() {
        _merges = List<Map<String, dynamic>>.from(
          ((d['merges'] as List?) ?? []).whereType<Map>().map(
            (e) => Map<String, dynamic>.from(e),
          ),
        );
        _error = null;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'No internet / server not reachable.';
        });
      }
    }
  }

  void _toast(String m, Color c) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(m, style: GoogleFonts.poppins(color: Colors.white)),
        backgroundColor: c,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _send(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    setState(() => _busy = true);
    try {
      final uri = Uri.parse('${ApiEndpoints.baseUrl}$path');
      final r =
          await (method == 'POST'
                  ? http.post(
                      uri,
                      headers: ApiHeaders.json(),
                      body: jsonEncode(body ?? {}),
                    )
                  : http.delete(uri, headers: ApiHeaders.json()))
              .timeout(const Duration(seconds: 30));
      final d = jsonDecode(r.body);
      if (r.statusCode >= 300)
        throw (d is Map ? d['message'] : null) ?? 'Failed';
      _toast('${d['message'] ?? 'Done'}', _green);
      _guests.clear();
      await _load();
    } catch (e) {
      _toast(e.toString(), _red);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _box({required Widget child}) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: _border),
    ),
    child: child,
  );

  Widget _label(String t) => Text(
    t,
    style: GoogleFonts.poppins(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: _text,
    ),
  );

  Widget _tile(
    String s, {
    required bool on,
    required bool disabled,
    required String sub,
    required VoidCallback onTap,
    Color c = _club,
  }) => SizedBox(
    width: 104,
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: disabled ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: on ? c.withValues(alpha: 0.10) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: on ? c : _border, width: on ? 1.6 : 1),
        ),
        child: Column(
          children: [
            Text(
              _st(s),
              style: GoogleFonts.poppins(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: disabled ? _secondary.withValues(alpha: 0.5) : _text,
              ),
            ),
            Text(
              sub,
              style: GoogleFonts.poppins(
                fontSize: 10,
                color: disabled
                    ? _secondary.withValues(alpha: 0.5)
                    : _secondary,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_loading)
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    if (_error != null) {
      return _box(
        child: Column(
          children: [
            const Icon(Icons.cloud_off_rounded, size: 42, color: _secondary),
            const SizedBox(height: 8),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(fontSize: 13, color: _text),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () {
                setState(() => _loading = true);
                _load();
              },
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      );
    }
    final canSubmit = _host != null && _guests.isNotEmpty && !_busy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _box(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: _club.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.forum_rounded, color: _club),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Merge clubs',
                          style: GoogleFonts.poppins(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: _text,
                          ),
                        ),
                        Text(
                          'Club trainer absent → members join another club',
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            color: _secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                children: [
                  for (final l in const ['English', 'Hindi'])
                    ChoiceChip(
                      label: Text(
                        l,
                        style: GoogleFonts.poppins(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      selected: _language == l,
                      onSelected: (_) => setState(() {
                        _language = l;
                        _guests.clear();
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              _label('1. Club with trainer present (host)'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in stages)
                    _tile(
                      s,
                      on: _host == s,
                      disabled: _isGuest(s),
                      sub: _isGuest(s)
                          ? 'Merged'
                          : (_isHost(s) ? 'Hosting' : 'Club'),
                      onTap: () => setState(() {
                        _host = s;
                        _guests.remove(s);
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              _label('2. Clubs joining (trainer absent) — pick one or more'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in stages)
                    _tile(
                      s,
                      on: _guests.contains(s),
                      c: _guest,
                      disabled: s == _host || _isGuest(s) || _isHost(s),
                      sub: s == _host
                          ? 'Host'
                          : (_isGuest(s)
                                ? 'Merged'
                                : (_isHost(s) ? 'Hosting' : 'Club')),
                      onTap: () => setState(
                        () => _guests.contains(s)
                            ? _guests.remove(s)
                            : _guests.add(s),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              if (_guests.isNotEmpty && _host != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _guest.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${(_guests.toList()..sort()).map(_st).join(', ')} club members will join $_language ${_st(_host!)} Club. '
                    'Their club attendance stays in their own club.',
                    style: GoogleFonts.poppins(fontSize: 12, color: _text),
                  ),
                ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _club,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: canSubmit
                      ? () => _send('POST', '/admin/club-merges', {
                          'language': _language,
                          'hostStage': _host,
                          'guestStages': _guests.toList(),
                        })
                      : null,
                  icon: const Icon(Icons.merge_type_rounded),
                  label: Text(
                    'Merge clubs',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
        _box(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Active club merges • ${_merges.length}',
                      style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _text,
                      ),
                    ),
                  ),
                  if (_merges.length > 1)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _send('DELETE', '/admin/club-merges'),
                      child: Text(
                        'Unmerge all',
                        style: GoogleFonts.poppins(
                          color: _red,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (_merges.isEmpty)
                Text(
                  'No clubs are merged. Every club meets on its own.',
                  style: GoogleFonts.poppins(fontSize: 12.5, color: _secondary),
                ),
              for (final m in _merges)
                Container(
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _border),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.forum_rounded, color: _club, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${m['guestLabel']}  →  ${m['hostLabel']}',
                              style: GoogleFonts.poppins(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: _text,
                              ),
                            ),
                            Text(
                              'by ${m['mergedByName'] ?? ''}',
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                color: _secondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _primary,
                        ),
                        onPressed: _busy
                            ? null
                            : () => _send(
                                'DELETE',
                                '/admin/club-merges/${m['_id']}',
                              ),
                        child: Text(
                          'Unmerge',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
