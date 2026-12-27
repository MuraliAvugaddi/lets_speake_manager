// =========================================================================
// 📚 MATERIAL ACCESS — open Stage 1 … (current − 1) study material
//
//   Old students put straight into Stage 3 have Stage 1 + 2 material locked.
//   • "Open for everyone" → every student gets the material of all stages
//     below their current stage (one tap, shows how many first)
//   • search one student → open just for them
//   Live class / attendance stay ONLY in the current stage.
//   Works with the student app already on phones (no new version needed):
//   the student sees it after reopening the app.
//   Uses: GET  /api/admin/material-access/preview
//         POST /api/admin/material-access/open-earlier { userId? }
//         GET  /api/admin/all-students?search=
// =========================================================================
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';
import 'package:lets_speake_manager/Api/admin_badges.dart';
import 'package:lets_speake_manager/Navigation/AdminShellNavigation.dart';

const Color _text = Color(0xFF173A52);
const Color _secondary = Color(0xFF6B8496);
const Color _border = Color(0xFFD5E5EE);
const Color _bg = Color(0xFFF5FAFD);
const Color _navy = Color(0xFF0A4A75);
const Color _green = Color(0xFF16A66A);
const Color _red = Color(0xFFE45757);
const Color _amber = Color(0xFFE59E1B);

const _stages = [
  'stage1',
  'stage2',
  'stage3',
  'stage4',
  'stage5',
  'stage6',
  'stage7',
];

class AdminMaterialAccessScreen extends StatefulWidget {
  final bool embedded;

  /// shown INSIDE Study Material → no app bar, no own scrolling
  final bool bodyOnly;
  final Widget? header; // 🧭 Study Material's "Upload PDFs | Who can see" pill
  const AdminMaterialAccessScreen({
    super.key,
    this.embedded = false,
    this.bodyOnly = false,
    this.header,
  });

  @override
  State<AdminMaterialAccessScreen> createState() =>
      _AdminMaterialAccessScreenState();
}

class _AdminMaterialAccessScreenState extends State<AdminMaterialAccessScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  bool _searching = false;
  List<Map<String, dynamic>> _found = [];
  // 🔎 filters: language · stage · what the stage is for the student
  String _fLang = 'English';
  String _fStage = ''; // '' = any stage
  String _fKind = ''; // '' = live + material · live · material · locked
  int _total = 0;
  int _page = 1;
  int _pages = 1;
  bool _loadingMore = false;

  bool get _filtering => _fStage.isNotEmpty;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _toast(String msg, Color c) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: GoogleFonts.poppins(color: Colors.white)),
        backgroundColor: c,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<Map<String, dynamic>?> _open({String? userId}) async {
    try {
      final r = await http
          .post(
            Uri.parse(
              '${ApiEndpoints.baseUrl}/admin/material-access/open-earlier',
            ),
            headers: ApiHeaders.json(),
            body: jsonEncode({if (userId != null) 'userId': userId}),
          )
          .timeout(const Duration(seconds: 120));
      final d = jsonDecode(r.body);
      if (r.statusCode != 200)
        throw (d is Map ? d['message'] : null) ?? 'Could not open';
      return Map<String, dynamic>.from(d);
    } catch (e) {
      _toast(e.toString(), _red);
      return null;
    }
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => _runSearch(v));
  }

  /// search (name / phone) and / or the stage filters → student list (50 at a time)
  Future<void> _runSearch(String v, {bool more = false}) async {
    final q = v.trim();
    if (q.length < 2 && !_filtering) {
      setState(() {
        _found = [];
        _total = 0;
      });
      return;
    }
    final page = more ? _page + 1 : 1;
    setState(() => more ? _loadingMore = true : _searching = true);
    try {
      final params = <String, String>{
        'limit': '50',
        'page': '$page',
        'includeDropouts': 'true',
        if (q.length >= 2) 'search': q,
        if (_filtering) 'language': _fLang,
        if (_filtering) 'stage': _fStage,
        if (_filtering && _fKind.isNotEmpty) 'material': _fKind,
      };
      final uri = Uri.parse(
        ApiEndpoints.allStudents,
      ).replace(queryParameters: params);
      final r = await http
          .get(uri, headers: ApiHeaders.auth())
          .timeout(const Duration(seconds: 30));
      final d = jsonDecode(r.body);
      final list = d is Map ? (d['students'] ?? []) : (d is List ? d : []);
      final rows = List<Map<String, dynamic>>.from(
        list.map((s) => Map<String, dynamic>.from(s)),
      );
      _found = more ? [..._found, ...rows] : rows;
      _total = d is Map
          ? ((d['total'] ?? rows.length) as num).toInt()
          : rows.length;
      _page = page;
      _pages = d is Map ? ((d['totalPages'] ?? 1) as num).toInt() : 1;
    } catch (_) {
      if (!more) _found = [];
    }
    if (mounted) {
      setState(() {
        _searching = false;
        _loadingMore = false;
      });
    }
  }

  void _setFilter(VoidCallback change) {
    setState(change);
    _runSearch(_search.text);
  }

  Widget _chip(
    String label,
    bool on,
    VoidCallback onTap, {
    Color color = _navy,
  }) => Padding(
    padding: const EdgeInsets.only(right: 6, bottom: 6),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: on ? color : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: on ? color : _border),
        ),
        child: Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: on ? Colors.white : _text,
          ),
        ),
      ),
    ),
  );

  // 🔹 small chip (30px) for the compact card
  Widget _tchip(
    String label,
    bool on,
    VoidCallback onTap, {
    Color color = _navy,
  }) => InkWell(
    borderRadius: BorderRadius.circular(18),
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.symmetric(
        horizontal: 11,
        vertical: 6,
      ), // ⚠️ no alignment → chip stays small
      decoration: BoxDecoration(
        color: on ? color : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: on ? color : _border),
      ),
      child: Text(
        label,
        style: GoogleFonts.poppins(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: on ? Colors.white : _text,
        ),
      ),
    ),
  );

  /// 🧭 ONE white card: [pill] • language | stages | kind • search
  Widget _compactCard() {
    final sep = Container(
      width: 1,
      height: 20,
      color: _border,
      margin: const EdgeInsets.symmetric(horizontal: 2),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (widget.header != null) widget.header!,
              Text(
                'Live = class + material • Material only • Locked',
                style: GoogleFonts.poppins(fontSize: 11, color: _secondary),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, color: _border),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final l in ['English', 'Hindi'])
                _tchip(
                  l,
                  _fLang == l,
                  () => _setFilter(() => _fLang = l),
                  color: const Color(0xFF0E7490),
                ),
              sep,
              _tchip(
                'Any stage',
                _fStage.isEmpty,
                () => _setFilter(() {
                  _fStage = '';
                  _fKind = '';
                }),
              ),
              for (final st in _stages)
                _tchip(
                  'Stage ${st.replaceAll('stage', '')}',
                  _fStage == st,
                  () => _setFilter(() => _fStage = st),
                ),
              if (_filtering) ...[
                sep,
                _tchip(
                  'All',
                  _fKind.isEmpty,
                  () => _setFilter(() => _fKind = ''),
                ),
                _tchip(
                  '🎧 Live',
                  _fKind == 'live',
                  () => _setFilter(() => _fKind = 'live'),
                  color: _navy,
                ),
                _tchip(
                  '📚 Material',
                  _fKind == 'material',
                  () => _setFilter(() => _fKind = 'material'),
                  color: _green,
                ),
                _tchip(
                  '🔒 Locked',
                  _fKind == 'locked',
                  () => _setFilter(() => _fKind = 'locked'),
                  color: const Color(0xFF6B7280),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 42,
            child: TextField(
              controller: _search,
              onChanged: _onSearch,
              style: GoogleFonts.poppins(color: _text, fontSize: 13),
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                hintText: _filtering
                    ? 'Search inside this stage (name or phone)'
                    : 'Search name or phone',
                hintStyle: GoogleFonts.poppins(color: _secondary, fontSize: 13),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: _secondary,
                  size: 20,
                ),
                filled: true,
                fillColor: const Color(0xFFF4F9FC),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _border),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filters() => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Filter by stage',
          style: GoogleFonts.poppins(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: _text,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          children: [
            for (final l in ['English', 'Hindi'])
              _chip(
                l,
                _fLang == l,
                () => _setFilter(() => _fLang = l),
                color: const Color(0xFF0E7490),
              ),
          ],
        ),
        Wrap(
          children: [
            _chip(
              'Any stage',
              _fStage.isEmpty,
              () => _setFilter(() {
                _fStage = '';
                _fKind = '';
              }),
            ),
            for (final st in _stages)
              _chip(
                'Stage ${st.replaceAll('stage', '')}',
                _fStage == st,
                () => _setFilter(() => _fStage = st),
              ),
          ],
        ),
        if (_filtering)
          Wrap(
            children: [
              _chip(
                'Live + material',
                _fKind.isEmpty,
                () => _setFilter(() => _fKind = ''),
              ),
              _chip(
                '🎧 Live class',
                _fKind == 'live',
                () => _setFilter(() => _fKind = 'live'),
                color: _navy,
              ),
              _chip(
                '📚 Material only',
                _fKind == 'material',
                () => _setFilter(() => _fKind = 'material'),
                color: _green,
              ),
              _chip(
                '🔒 Locked',
                _fKind == 'locked',
                () => _setFilter(() => _fKind = 'locked'),
                color: const Color(0xFF6B7280),
              ),
            ],
          ),
      ],
    ),
  );

  Future<void> _openOne(Map<String, dynamic> s) async {
    final id = '${s['_id'] ?? s['id'] ?? ''}';
    if (id.isEmpty) return;
    setState(() => _busy.add(id));
    final d = await _open(userId: id);
    if (d != null) {
      _toast(
        '${s['name'] ?? 'Student'}: ${d['message'] ?? 'Done'}',
        (d['students'] ?? 0) == 0 ? _navy : _green,
      );
      await _runSearch(_search.text);
    }
    if (mounted) setState(() => _busy.remove(id));
  }

  /// the page body — also used INSIDE Study Material ("Who can see" tab) with inside: true
  Widget _listView(bool wide, {bool inside = false}) => ListView(
    padding: inside
        ? EdgeInsets.zero
        : EdgeInsets.fromLTRB(wide ? 22 : 12, 14, wide ? 22 : 12, 40),
    shrinkWrap: inside,
    physics: inside ? const NeverScrollableScrollPhysics() : null,
    children: [
      if (inside) ...[
        _compactCard(),
        const SizedBox(height: 12),
      ] else ...[
        Text(
          'Find students',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w700,
            fontSize: 15,
            color: _text,
          ),
        ),
        const SizedBox(height: 8),
        _filters(),
        const SizedBox(height: 10),
        TextField(
          controller: _search,
          onChanged: _onSearch,
          style: GoogleFonts.poppins(color: _text),
          decoration: InputDecoration(
            hintText: _filtering
                ? 'Search inside this stage (name or phone)'
                : 'Search name or phone',
            hintStyle: GoogleFonts.poppins(color: _secondary),
            prefixIcon: const Icon(Icons.search_rounded, color: _secondary),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _border),
            ),
          ),
        ),
        const SizedBox(height: 10),
      ],
      if (_searching)
        const Padding(
          padding: EdgeInsets.all(20),
          child: Center(child: CircularProgressIndicator(color: _navy)),
        )
      else ...[
        if (_filtering || _search.text.trim().length >= 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _total == 0
                  ? 'No students found'
                  : '$_total student${_total == 1 ? '' : 's'}${_filtering ? ' • $_fLang Stage ${_fStage.replaceAll('stage', '')}' : ''}',
              style: GoogleFonts.poppins(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: _secondary,
              ),
            ),
          ),
        for (final s in _found) _studentCard(s),
        if (_page < _pages)
          Center(
            child: TextButton.icon(
              onPressed: _loadingMore
                  ? null
                  : () => _runSearch(_search.text, more: true),
              icon: _loadingMore
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.expand_more_rounded),
              label: Text('Show more (${_total - _found.length} left)'),
            ),
          ),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 700;
    if (widget.bodyOnly) return _listView(wide, inside: true);
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _text,
        surfaceTintColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: !widget.embedded,
        leading:
            widget.embedded &&
                AdminShellNavigation.shouldShowMenuButton(context)
            ? IconButton(
                icon: AdminMenuIcon(Icons.menu_rounded),
                onPressed: AdminShellNavigation.openDrawer,
              )
            : null,
        titleSpacing:
            widget.embedded &&
                !AdminShellNavigation.shouldShowMenuButton(context)
            ? 20.0
            : null,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Material Access 📚',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w800,
                fontSize: 17,
                color: _text,
              ),
            ),
            Text(
              'Open or lock study material — stage by stage',
              style: GoogleFonts.poppins(fontSize: 10.5, color: _secondary),
            ),
          ],
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: _border),
        ),
      ),
      body: _listView(wide),
    );
  }

  /// tap one stage → its material ON / OFF for this student
  Future<void> _toggleStage(
    Map<String, dynamic> s,
    String lang,
    String stage,
    bool open,
  ) async {
    final id = '${s['_id'] ?? s['id'] ?? ''}';
    final key = '$id|$lang|$stage';
    if (id.isEmpty || _busy.contains(key)) return;
    setState(() => _busy.add(key));
    try {
      final r = await http
          .post(
            Uri.parse('${ApiEndpoints.baseUrl}/admin/material-access/set'),
            headers: ApiHeaders.json(),
            body: jsonEncode({
              'userId': id,
              'language': lang,
              'stage': stage,
              'open': open,
            }),
          )
          .timeout(const Duration(seconds: 30));
      final d = jsonDecode(r.body);
      if (r.statusCode != 200)
        throw (d is Map ? d['message'] : null) ?? 'Could not change';
      if (d['changed'] == true) {
        final f = lang == 'Hindi' ? 'hindiDone' : 'englishDone';
        final done = Map<String, dynamic>.from(s[f] is Map ? s[f] : {});
        done[stage] = open;
        setState(() => s[f] = done); // show it at once …
        unawaited(_runSearch(_search.text)); // … and confirm from the server
      }
      _toast(
        '${d['message'] ?? 'Done'}',
        d['changed'] == true ? (open ? _green : _navy) : _amber,
      );
    } catch (e) {
      _toast(e.toString(), _red);
    }
    if (mounted) setState(() => _busy.remove(key));
  }

  /// one row of 7 stages: Live class (blue) · Material open (green) · Locked (grey)
  Widget _stageRow(Map<String, dynamic> s, String lang) {
    final id = '${s['_id'] ?? s['id'] ?? ''}';
    final a = s[lang == 'Hindi' ? 'hindiAccess' : 'englishAccess'];
    final d = s[lang == 'Hindi' ? 'hindiDone' : 'englishDone'];
    final access = a is Map ? a : const {};
    final done = d is Map ? d : const {};
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            lang,
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _text,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final st in _stages)
                Builder(
                  builder: (_) {
                    final live = access[st] == true;
                    final mat = !live && done[st] == true;
                    final busy = _busy.contains('$id|$lang|$st');
                    final c = live
                        ? _navy
                        : (mat ? _green : const Color(0xFF98A2B3));
                    final n = st.replaceAll('stage', '');
                    return Tooltip(
                      message: live
                          ? 'Stage $n: live class (material included)'
                          : (mat
                                ? 'Stage $n: material open — tap to lock'
                                : 'Stage $n: locked — tap to open material'),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: live || busy
                            ? null
                            : () => _toggleStage(s, lang, st, !mat),
                        child: Container(
                          width: 92,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: c.withValues(
                              alpha: live || mat ? 0.12 : 0.05,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: c.withValues(alpha: 0.5)),
                          ),
                          child: busy
                              ? const Center(
                                  child: SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                )
                              : Column(
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          live
                                              ? Icons.headset_mic_rounded
                                              : (mat
                                                    ? Icons.menu_book_rounded
                                                    : Icons.lock_rounded),
                                          size: 13,
                                          color: c,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Stage $n',
                                          style: GoogleFonts.poppins(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            color: c,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      live
                                          ? 'Live class'
                                          : (mat ? 'Material ✓' : 'Locked'),
                                      style: GoogleFonts.poppins(
                                        fontSize: 9.5,
                                        color: c,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _studentCard(Map<String, dynamic> s) {
    final id = '${s['_id'] ?? s['id'] ?? ''}';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${s['name'] ?? 'Student'}${s['isDropout'] == true ? ' • dropout' : ''}',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: _text,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _busy.contains(id) ? null : () => _openOne(s),
                icon: _busy.contains(id)
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.lock_open_rounded, size: 16),
                label: Text(
                  'Open all earlier',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          Text(
            'Tap a stage to open or lock its study material. Blue = live class (cannot change here).',
            style: GoogleFonts.poppins(fontSize: 11, color: _secondary),
          ),
          _stageRow(s, 'English'),
          _stageRow(s, 'Hindi'),
        ],
      ),
    );
  }
}
