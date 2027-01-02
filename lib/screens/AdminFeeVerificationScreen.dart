import 'package:lets_speake_manager/Api/idem_key.dart'; // 🔁 double click = one action
import 'dart:async';
import 'package:lets_speake_manager/Api/admin_badges.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:url_launcher/url_launcher.dart';

import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';
import 'package:lets_speake_manager/Navigation/AdminShellNavigation.dart';
import 'package:lets_speake_manager/screens/payment_qr_settings_screen.dart'; // 💳 QR + UPI
import 'package:lets_speake_manager/Api/stream_names.dart'; // 🧩 A → Stream E1
import 'package:lets_speake_manager/screens/fee_message_sheet.dart'; // ✉️ message students
import 'package:lets_speake_manager/screens/fee_stream_status.dart'; // 🧩 uploaded / not yet per stream
import 'package:lets_speake_manager/screens/fee_tools.dart'; // 🧾 all screenshots · 📅 fee history · 💬 chat

class AdminFeeVerificationScreen extends StatefulWidget {
  const AdminFeeVerificationScreen({super.key});

  @override
  State<AdminFeeVerificationScreen> createState() =>
      _AdminFeeVerificationScreenState();
}

class _AdminFeeVerificationScreenState extends State<AdminFeeVerificationScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const Color primary = Color(0xFF2563EB);
  static const Color primarySoft = Color(0xFFEFF6FF);

  static const Color background = Color(0xFFF7F9FC);
  static const Color surface = Colors.white;

  static const Color textPrimary = Color(0xFF172033);
  static const Color textSecondary = Color(0xFF667085);
  static const Color border = Color(0xFFE4EAF2);

  static const Color success = Color(0xFF16A34A);
  static const Color successSoft = Color(0xFFECFDF3);

  static const Color danger = Color(0xFFDC2626);
  static const Color dangerSoft = Color(0xFFFEF2F2);

  static const Color warning = Color(0xFFD97706);
  static const Color warningSoft = Color(0xFFFFF7ED);

  // 💰 part payment ("half paid")
  static const Color partial = Color(0xFF7C3AED);
  static const Color partialSoft = Color(0xFFF3EEFF);

  /// 💰 monthly fee for ONE course (both courses = 2 ×). Change here if the fee changes.
  static const int feePerCourse = 2700;

  late TabController _tabController;

  bool isLoading = true;
  bool isUpdating = false;

  List<dynamic> pendingStudents = [];
  List<dynamic> historyStudents = [];

  // 📅 History by month: '' = this month (live). On the 1st the live list starts
  // empty for the new month; a past month (Dec, Nov …) shows its saved screenshots.
  String historyMonth = '';
  List<Map<String, dynamic>> historyMonths = [];
  List<dynamic> pastHistory = [];
  Map<String, dynamic> pastSummary = {};
  bool pastLoading = false;

  String selectedFilter = 'all';
  String selectedLanguage = 'all'; // all | English | Hindi
  DateTime? selectedDateFilter;

  final TextEditingController searchController = TextEditingController();

  String searchQuery = '';
  Timer? _autoRefreshTimer;
  IO.Socket? _socket; // 🚀 Real-time socket connection

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _tabController = TabController(
      length: 4,
      vsync: this,
    ); // pending • half paid • history • by stream
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });

    fetchAllData();
    _initSocketListener();

    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      fetchAllData(silent: true);
    });
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    _socket?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _tabController.dispose();
    searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      fetchAllData(silent: true);
    }
  }

  void _initSocketListener() {
    try {
      final uri = Uri.parse(ApiEndpoints.baseUrl);
      final host = "${uri.scheme}://${uri.host}:${uri.port}";

      _socket = IO.io(host, <String, dynamic>{
        'transports': ['websocket'],
        'autoConnect': true,
        'auth': {'token': ApiHeaders.token ?? ''},
      });

      _socket?.onConnect((_) {
        debugPrint("🔌 Fee verification connected to Socket.io");
        _socket?.emit('join_admin_room');
      });

      // 🚀 Instantly refresh pending lists when a student uploads a screenshot
      _socket?.on('fee_update', (_) {
        debugPrint("⚡ Real-time fee update received! Refreshing lists.");
        fetchAllData(silent: true);
      });
    } catch (e) {
      debugPrint("Socket init error: $e");
    }
  }

  Future<void> fetchAllData({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() => isLoading = true);
    }

    await Future.wait([fetchPendingFees(), fetchFeeHistory()]);

    if (!silent && mounted) {
      setState(() => isLoading = false);
    }
  }

  Future<void> fetchPendingFees() async {
    try {
      final response = await http.get(
        Uri.parse(ApiEndpoints.pendingFees),
        headers: ApiHeaders.auth(),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (mounted) {
          setState(() {
            pendingStudents = data['students'] ?? [];
          });
        }
      }
    } catch (e) {
      debugPrint('Error fetching pending fees: $e');
    }
  }

  Future<void> fetchFeeHistory() async {
    try {
      final response = await http.get(
        Uri.parse(ApiEndpoints.feeHistory),
        headers: ApiHeaders.auth(),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (mounted) {
          setState(() {
            historyStudents = data['students'] ?? [];
            historyMonths = (data['months'] as List? ?? const [])
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          });
        }
      }
    } catch (e) {
      debugPrint('Error fetching fee history: $e');
    }
  }

  void _showSnack(String text, Color color) {
    Get.snackbar(
      'Fee history',
      text,
      backgroundColor: color,
      colorText: Colors.white,
      snackPosition: SnackPosition.BOTTOM,
      margin: const EdgeInsets.all(16),
      borderRadius: 14,
    );
  }

  /// 📅 History → a past month (read-only, from the saved monthly records)
  Future<void> _pickHistoryMonth(Map<String, dynamic> m) async {
    final key = m['current'] == true ? '' : '${m['monthYear'] ?? ''}';
    if (key == historyMonth) return;
    setState(() {
      historyMonth = key;
      pastHistory = [];
      pastSummary = {};
      pastLoading = key.isNotEmpty;
    });
    if (key.isEmpty) return;
    try {
      final r = await http
          .get(
            Uri.parse('${ApiEndpoints.baseUrl}/fee/history/month?month=$key'),
            headers: ApiHeaders.auth(),
          )
          .timeout(const Duration(seconds: 25));
      if (!mounted || historyMonth != key) return;
      if (r.statusCode == 200) {
        final d = jsonDecode(r.body);
        setState(() {
          pastHistory = d['students'] ?? [];
          pastSummary = d['summary'] is Map
              ? Map<String, dynamic>.from(d['summary'])
              : {};
          pastLoading = false;
        });
      } else {
        setState(() => pastLoading = false);
        _showSnack('Could not load that month (${r.statusCode})', danger);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => pastLoading = false);
      _showSnack('Connection error', danger);
    }
  }

  Widget _historyMonthBar(bool isMobile) {
    if (historyMonths.length <= 1 && historyMonth.isEmpty)
      return const SizedBox.shrink();
    final s = pastSummary;
    int n(String k) => int.tryParse('${s[k] ?? 0}') ?? 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_month_rounded,
                  size: 17,
                  color: primary,
                ),
                const SizedBox(width: 6),
                for (final m in historyMonths)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(
                        m['current'] == true
                            ? '${m['label']} (this month)'
                            : '${m['label']}',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color:
                              (m['current'] == true
                                  ? historyMonth.isEmpty
                                  : historyMonth == '${m['monthYear']}')
                              ? Colors.white
                              : textPrimary,
                        ),
                      ),
                      selected: m['current'] == true
                          ? historyMonth.isEmpty
                          : historyMonth == '${m['monthYear']}',
                      showCheckmark: false,
                      selectedColor: primary,
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: border),
                      onSelected: (_) => _pickHistoryMonth(m),
                    ),
                  ),
              ],
            ),
          ),
          if (historyMonth.isNotEmpty && !pastLoading && s.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 2),
              child: Text(
                '✅ ${n('paid')} paid  •  💰 ${n('partial')} half  •  ⏳ ${n('pending')} not checked  •  ❌ ${n('notPaid') + n('rejected')} not paid  •  ${feeRupees(s['amount'])} received  (saved month — read only)',
                style: GoogleFonts.poppins(
                  color: textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> verifyFee(
    String userId,
    String status, {
    int? amount,
    int? totalFee,
    List<int>? amounts, // one amount per waiting screenshot (₹2,000 + ₹700)
    String reason = '',
  }) async {
    if (isUpdating) return;
    setState(() => isUpdating = true);

    try {
      final response = await http.post(
        Uri.parse(ApiEndpoints.verifyFee),
        headers: {...ApiHeaders.json(), ...IdemKey.header('verify')}, // 🔁 double click = one approval
        body: jsonEncode({
          'userId': userId,
          'status': status,
          if (amounts != null)
            'amounts': amounts
          else if (amount != null)
            'amount': amount,
          if (totalFee != null) 'totalFee': totalFee,
          if (reason.isNotEmpty) 'reason': reason, // ✉️ shown to the student
        }),
      );

      if (response.statusCode == 200) {
        String serverMsg = '';
        try {
          serverMsg = (jsonDecode(response.body)['message'] ?? '').toString();
        } catch (_) {}
        Get.snackbar(
          'Updated',
          status == 'verified'
              ? (serverMsg.isNotEmpty
                    ? serverMsg
                    : 'Payment approved successfully')
              : 'Payment rejected successfully',
          backgroundColor: status == 'verified' ? success : danger,
          colorText: Colors.white,
          snackPosition: SnackPosition.BOTTOM,
          margin: const EdgeInsets.all(16),
          borderRadius: 14,
        );

        await fetchAllData(silent: true);
      } else {
        Get.snackbar(
          'Error',
          'Unable to update payment status',
          backgroundColor: danger,
          colorText: Colors.white,
          snackPosition: SnackPosition.BOTTOM,
          margin: const EdgeInsets.all(16),
          borderRadius: 14,
        );
      }
    } catch (e) {
      debugPrint('verifyFee error: $e');
    } finally {
      if (mounted) setState(() => isUpdating = false);
    }
  }

  Future<void> _selectDate(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDateFilter ?? DateTime.now(),
      firstDate: DateTime(2025),
      lastDate: DateTime(2030),
      builder: (context, child) {
        return Theme(
          data: Theme.of(
            context,
          ).copyWith(colorScheme: const ColorScheme.light(primary: primary)),
          child: child!,
        );
      },
    );

    if (picked != null && mounted) {
      setState(() => selectedDateFilter = picked);
    }
  }

  /// Course the fee is for (student picks it when uploading; old uploads are guessed by the server)
  String _language(dynamic student) {
    final v = (student['feeLanguage'] ?? '').toString().toLowerCase();
    if (v == 'both') return 'Both'; // one payment for English + Hindi
    return v == 'hindi' ? 'Hindi' : 'English';
  }

  /// "Both" counts for the English AND the Hindi filter
  bool _isCourse(dynamic student, String course) {
    final l = _language(student);
    return l == course || l == 'Both';
  }

  int _money(dynamic v) => num.tryParse('${v ?? 0}')?.round() ?? 0;
  int _paid(dynamic s) => _money(s['feeAmountPaid']);
  int _due(dynamic s) => _money(s['feeAmountDue']);
  int _left(dynamic s) => (_due(s) - _paid(s)).clamp(0, 1 << 30);

  /// students who paid only part of this month's fee
  List<dynamic> get halfPaidStudents =>
      historyStudents.where((s) => _status(s) == 'partial').toList();

  bool _isOnline(dynamic student) {
    return (student['mode'] ?? 'online').toString().toLowerCase() == 'online';
  }

  String _studentName(dynamic student) {
    return (student['name'] ?? student['studentName'] ?? 'Student').toString();
  }

  String _studentPhone(dynamic student) {
    return (student['phone'] ?? student['mobile'] ?? '').toString();
  }

  String _status(dynamic student) {
    return (student['feePaymentStatus'] ??
            student['status'] ??
            'pending_verification')
        .toString()
        .toLowerCase();
  }

  String _statusText(String status) {
    switch (status) {
      case 'verified':
      case 'approved':
        return 'VERIFIED';
      case 'rejected':
        return 'REJECTED';
      case 'partial':
        return 'HALF PAID';
      case 'pending_verification':
      case 'pending':
        return 'PENDING';
      default:
        return status.replaceAll('_', ' ').toUpperCase();
    }
  }

  DateTime? _getSubmittedDate(dynamic student) {
    final value = student['feeSubmittedAt'];
    if (value == null) return null;
    try {
      return DateTime.parse(value.toString());
    } catch (_) {
      return null;
    }
  }

  bool _matchesDate(dynamic student) {
    if (selectedDateFilter == null) return true;
    final date = _getSubmittedDate(student);
    if (date == null) return false;
    return date.year == selectedDateFilter!.year &&
        date.month == selectedDateFilter!.month &&
        date.day == selectedDateFilter!.day;
  }

  bool _matchesSearch(dynamic student) {
    final query = searchQuery.trim().toLowerCase();
    if (query.isEmpty) return true;
    return _studentName(student).toLowerCase().contains(query) ||
        _studentPhone(student).toLowerCase().contains(query);
  }

  List<dynamic> _filteredStudents(
    List<dynamic> list, {
    required bool isHistory,
  }) {
    return list.where((student) {
      final online = _isOnline(student);
      if (selectedFilter == 'online' && !online) return false;
      if (selectedFilter == 'offline' && online) return false;
      if (selectedLanguage != 'all' && !_isCourse(student, selectedLanguage))
        return false;
      if (isHistory && !_matchesDate(student)) return false;
      if (!_matchesSearch(student)) return false;
      return true;
    }).toList();
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'verified':
      case 'approved':
        return success;
      case 'rejected':
        return danger;
      case 'partial':
        return partial;
      default:
        return warning;
    }
  }

  Color _statusBackground(String status) {
    switch (status) {
      case 'verified':
      case 'approved':
        return successSoft;
      case 'rejected':
        return dangerSoft;
      case 'partial':
        return partialSoft;
      default:
        return warningSoft;
    }
  }

  void _openAdminDrawer() {
    AdminShellNavigation.openDrawer();
  }

  Widget _buildHeader(BuildContext context, bool isMobile) {
    return Container(
      width: double.infinity,
      height: isMobile ? 54 : 60,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: border, width: 1)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: isMobile ? 50 : 58,
            child: Center(
              child: IconButton(
                tooltip: 'Open menu',
                onPressed: _openAdminDrawer,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
                icon: AdminMenuIcon(
                  Icons.menu_rounded,
                  color: textPrimary,
                  size: 25,
                ),
              ),
            ),
          ),
          Container(
            width: isMobile ? 34 : 38,
            height: isMobile ? 34 : 38,
            decoration: BoxDecoration(
              color: const Color(0xFF0F5A87),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              Icons.verified_rounded,
              color: Colors.white,
              size: isMobile ? 18 : 20,
            ),
          ),
          SizedBox(width: isMobile ? 9 : 11),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Fee Verification',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: textPrimary,
                    fontSize: isMobile ? 15 : 18,
                    fontWeight: FontWeight.w700,
                    height: 1.05,
                  ),
                ),
              ],
            ),
          ),
          // 📊 month report: paid / not paid per stage, stream, online / offline
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Material(
              color: const Color(0xFFE8F5EE),
              borderRadius: BorderRadius.circular(11),
              child: InkWell(
                borderRadius: BorderRadius.circular(11),
                onTap: () => Get.to(() => const FeeMonthReportScreen()),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: isMobile ? 9 : 12,
                    vertical: 7,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.insights_rounded,
                        color: success,
                        size: isMobile ? 17 : 19,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        isMobile ? 'Report' : 'Monthly report',
                        style: GoogleFonts.poppins(
                          color: success,
                          fontSize: isMobile ? 11 : 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // 💳 upload payment QR + UPI ID (online / offline)
          Padding(
            padding: const EdgeInsets.only(right: 2),
            child: Material(
              color: primarySoft,
              borderRadius: BorderRadius.circular(11),
              child: InkWell(
                borderRadius: BorderRadius.circular(11),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const PaymentQrSettingsScreen(),
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: isMobile ? 9 : 12,
                    vertical: 7,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.qr_code_2_rounded,
                        color: primary,
                        size: isMobile ? 17 : 19,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'QR & UPI',
                        style: GoogleFonts.poppins(
                          color: primary,
                          fontSize: isMobile ? 11 : 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(right: isMobile ? 5 : 9),
            child: IconButton(
              tooltip: 'Refresh',
              onPressed: isLoading ? null : () => fetchAllData(),
              icon: isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: primary,
                      ),
                    )
                  : const Icon(
                      Icons.refresh_rounded,
                      color: textPrimary,
                      size: 23,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required Color iconBackground,
    required bool isMobile,
  }) {
    return Container(
      height: 58,
      padding: EdgeInsets.symmetric(horizontal: isMobile ? 7 : 9, vertical: 5),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(isMobile ? 17 : 20),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Container(
            width: isMobile ? 28 : 30,
            height: isMobile ? 28 : 30,
            decoration: BoxDecoration(
              color: iconBackground,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: isMobile ? 14 : 15),
          ),
          SizedBox(width: isMobile ? 6 : 7),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: textSecondary,
                    fontSize: isMobile ? 8 : 8.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  style: GoogleFonts.poppins(
                    color: textPrimary,
                    fontSize: isMobile ? 16 : 17,
                    fontWeight: FontWeight.w700,
                    height: 1.05,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabs(bool isMobile) {
    return Container(
      height: isMobile ? 38 : 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F7FB),
        borderRadius: BorderRadius.circular(12),
      ),
      child: TabBar(
        controller: _tabController,
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: BoxDecoration(
          color: primary,
          borderRadius: BorderRadius.circular(10),
        ),
        labelColor: Colors.white,
        unselectedLabelColor: textSecondary,
        labelStyle: GoogleFonts.poppins(
          fontWeight: FontWeight.w700,
          fontSize: isMobile ? 10.5 : 12,
        ),
        unselectedLabelStyle: GoogleFonts.poppins(
          fontWeight: FontWeight.w600,
          fontSize: isMobile ? 10.5 : 12,
        ),
        tabs: [
          Tab(height: 32, text: 'Pending (${pendingStudents.length})'),
          Tab(height: 32, text: 'Half Paid (${halfPaidStudents.length})'),
          Tab(height: 32, text: 'History (${historyStudents.length})'),
          const Tab(height: 32, text: 'By stream'),
        ],
      ),
    );
  }

  // ───────── 🧭 compact top card ─────────
  Widget _segBox(List<Widget> children) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: const Color(0xFFF4F7FB),
      borderRadius: BorderRadius.circular(11),
      border: Border.all(color: border),
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: children),
  );

  Widget _seg(
    String label,
    bool on,
    Color color,
    VoidCallback onTap, {
    int? count,
    IconData? icon,
  }) => InkWell(
    borderRadius: BorderRadius.circular(8),
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: on ? color : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: on ? Colors.white : textSecondary),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: on ? Colors.white : textSecondary,
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 0),
              decoration: BoxDecoration(
                color: on ? Colors.white.withOpacity(.22) : border,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$count',
                style: GoogleFonts.poppins(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: on ? Colors.white : textSecondary,
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _buildTopCard(BuildContext context, bool isMobile) {
    final tab = _tabController.index;
    final showFilters = tab != 3;
    final list = tab == 0
        ? pendingStudents
        : (tab == 1 ? halfPaidStudents : historyStudents);
    final en = list.where((s) => _isCourse(s, 'English')).length;
    final hi = list.where((s) => _isCourse(s, 'Hindi')).length;

    final course = _segBox([
      _seg(
        'All',
        selectedLanguage == 'all',
        const Color(0xFF0F5A87),
        () => setState(() => selectedLanguage = 'all'),
        count: list.length,
      ),
      _seg(
        '🇬🇧 English',
        selectedLanguage == 'English',
        primary,
        () => setState(() => selectedLanguage = 'English'),
        count: en,
      ),
      _seg(
        '🇮🇳 Hindi',
        selectedLanguage == 'Hindi',
        const Color(0xFFEA580C),
        () => setState(() => selectedLanguage = 'Hindi'),
        count: hi,
      ),
    ]);
    final mode = _segBox([
      _seg(
        'All',
        selectedFilter == 'all',
        primary,
        () => setState(() => selectedFilter = 'all'),
      ),
      _seg(
        'Online',
        selectedFilter == 'online',
        primary,
        () => setState(() => selectedFilter = 'online'),
        icon: Icons.wifi_rounded,
      ),
      _seg(
        'Offline',
        selectedFilter == 'offline',
        primary,
        () => setState(() => selectedFilter = 'offline'),
        icon: Icons.person_outline_rounded,
      ),
    ]);
    final search = SizedBox(
      height: 38,
      child: TextField(
        controller: searchController,
        onChanged: (value) => setState(() => searchQuery = value),
        style: GoogleFonts.poppins(color: textPrimary, fontSize: 12),
        decoration: InputDecoration(
          isDense: true,
          hintText: 'Search name or phone',
          hintStyle: GoogleFonts.poppins(color: textSecondary, fontSize: 12),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: textSecondary,
            size: 19,
          ),
          suffixIcon: searchQuery.isEmpty
              ? null
              : IconButton(
                  onPressed: () {
                    searchController.clear();
                    setState(() => searchQuery = '');
                  },
                  icon: const Icon(
                    Icons.close_rounded,
                    color: textSecondary,
                    size: 17,
                  ),
                ),
          filled: true,
          fillColor: const Color(0xFFF7F9FC),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 9,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: const BorderSide(color: border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: const BorderSide(color: primary, width: 1.3),
          ),
        ),
      ),
    );
    final date = tab != 2
        ? null
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(11),
                onTap: () => _selectDate(context),
                child: Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: selectedDateFilter != null
                        ? primary.withOpacity(.08)
                        : surface,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: selectedDateFilter != null ? primary : border,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.calendar_month_rounded,
                        size: 16,
                        color: primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        selectedDateFilter == null
                            ? 'Any date'
                            : DateFormat('dd MMM').format(selectedDateFilter!),
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (selectedDateFilter != null)
                IconButton(
                  tooltip: 'Clear date',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => selectedDateFilter = null),
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 17,
                    color: Color(0xFFE45757),
                  ),
                ),
            ],
          );

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildTabs(isMobile),
          if (showFilters) ...[
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, c) {
                if (c.maxWidth >= 900) {
                  return Row(
                    children: [
                      course,
                      const SizedBox(width: 8),
                      Expanded(child: search),
                      const SizedBox(width: 8),
                      mode,
                      if (date != null) ...[const SizedBox(width: 8), date],
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    search,
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          course,
                          const SizedBox(width: 8),
                          mode,
                          if (date != null) ...[const SizedBox(width: 8), date],
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  // 🇬🇧 English / 🇮🇳 Hindi split
  Widget _buildLanguageBar(bool isMobile) {
    final list = _tabController.index == 0
        ? pendingStudents
        : (_tabController.index == 1 ? halfPaidStudents : historyStudents);
    final en = list.where((s) => _isCourse(s, 'English')).length;
    final hi = list.where((s) => _isCourse(s, 'Hindi')).length;

    Widget seg(String value, String label, int count, Color color) {
      final selected = selectedLanguage == value;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: () => setState(() => selectedLanguage = value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: EdgeInsets.symmetric(vertical: isMobile ? 7 : 8),
            decoration: BoxDecoration(
              color: selected ? color : Colors.transparent,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: selected ? Colors.white : textSecondary,
                      fontSize: isMobile ? 10.5 : 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? Colors.white.withOpacity(.22) : border,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$count',
                    style: GoogleFonts.poppins(
                      color: selected ? Colors.white : textSecondary,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          seg('all', 'All courses', list.length, const Color(0xFF0F5A87)),
          const SizedBox(width: 3),
          seg('English', '🇬🇧 English', en, primary),
          const SizedBox(width: 3),
          seg('Hindi', '🇮🇳 Hindi', hi, const Color(0xFFEA580C)),
        ],
      ),
    );
  }

  Widget _buildFilterSection(BuildContext context, bool isMobile) {
    final showDateFilter = _tabController.index == 2;

    return Container(
      padding: EdgeInsets.all(isMobile ? 6 : 7),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Column(
        children: [
          TextField(
            controller: searchController,
            onChanged: (value) => setState(() => searchQuery = value),
            style: GoogleFonts.poppins(color: textPrimary, fontSize: 11.5),
            decoration: InputDecoration(
              hintText: 'Search student name or phone...',
              hintStyle: GoogleFonts.poppins(
                color: textSecondary,
                fontSize: 11.5,
              ),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: textSecondary,
              ),
              suffixIcon: searchQuery.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        searchController.clear();
                        setState(() => searchQuery = '');
                      },
                      icon: const Icon(
                        Icons.close_rounded,
                        color: textSecondary,
                      ),
                    ),
              filled: true,
              fillColor: const Color(0xFFF7F9FC),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 8,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: primary, width: 1.3),
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (isMobile)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _filterButtons(context, showDateFilter, true),
              ),
            )
          else
            Row(children: _filterButtons(context, showDateFilter, false)),
        ],
      ),
    );
  }

  List<Widget> _filterButtons(
    BuildContext context,
    bool showDateFilter,
    bool isMobile,
  ) {
    final widgets = <Widget>[];

    if (showDateFilter) {
      widgets.add(
        _buildFilterButton(
          icon: Icons.calendar_month_rounded,
          text: selectedDateFilter == null
              ? 'All Dates'
              : DateFormat('dd MMM yyyy').format(selectedDateFilter!),
          selected: false,
          onTap: () => _selectDate(context),
        ),
      );
      widgets.add(const SizedBox(width: 8));
      if (selectedDateFilter != null) {
        widgets.add(
          _buildFilterButton(
            icon: Icons.close_rounded,
            text: 'Clear Date',
            selected: false,
            isDanger: true,
            onTap: () => setState(() => selectedDateFilter = null),
          ),
        );
        widgets.add(const SizedBox(width: 8));
      }
    }

    if (!isMobile && widgets.isNotEmpty) widgets.add(const Spacer());

    widgets.add(
      _buildFilterButton(
        icon: Icons.list_alt_rounded,
        text: 'All',
        selected: selectedFilter == 'all',
        onTap: () => setState(() => selectedFilter = 'all'),
      ),
    );
    widgets.add(const SizedBox(width: 8));
    widgets.add(
      _buildFilterButton(
        icon: Icons.wifi_rounded,
        text: 'Online',
        selected: selectedFilter == 'online',
        onTap: () => setState(() => selectedFilter = 'online'),
      ),
    );
    widgets.add(const SizedBox(width: 8));
    widgets.add(
      _buildFilterButton(
        icon: Icons.person_outline_rounded,
        text: 'Offline',
        selected: selectedFilter == 'offline',
        onTap: () => setState(() => selectedFilter = 'offline'),
      ),
    );

    return widgets;
  }

  Widget _buildFilterButton({
    required IconData icon,
    required String text,
    required bool selected,
    required VoidCallback onTap,
    bool isDanger = false,
  }) {
    final Color contentColor = selected
        ? Colors.white
        : (isDanger ? danger : textSecondary);
    final Color borderColor = selected
        ? primary
        : (isDanger ? danger.withOpacity(0.25) : border);

    return Material(
      color: selected ? primary : surface,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: contentColor),
              const SizedBox(width: 7),
              Text(
                text,
                style: GoogleFonts.poppins(
                  color: contentColor,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// ✅ Approve → how much money is in this screenshot? (full or part payment)
  Future<void> _approveWithAmount(dynamic student) async {
    final name = _studentName(student);
    final courses = _language(student) == 'Both' ? 2 : 1;
    final paidBefore = _paid(student);
    final total0 = _due(student) > 0 ? _due(student) : feePerCourse * courses;
    final totalCtrl = TextEditingController(text: '$total0');

    // 🧾 every waiting screenshot gets its own amount (student's amount filled in)
    final shots = feePendingOf(student);
    final left0 = (total0 - paidBefore).clamp(0, 1 << 30);
    final amountCtrls = <TextEditingController>[
      for (var i = 0; i < (shots.isEmpty ? 1 : shots.length); i++)
        TextEditingController(
          text: shots.isNotEmpty && feeMoney(shots[i]['amount']) > 0
              ? '${feeMoney(shots[i]['amount'])}'
              : ((shots.length <= 1) ? '$left0' : ''),
        ),
    ];
    final proofs = feeProofsOf(
      student,
    ).where((p) => p['state'] != 'approved').toList();

    int amountAt(int i) => int.tryParse(amountCtrls[i].text.trim()) ?? 0;
    int amountSum() {
      var t = 0;
      for (var i = 0; i < amountCtrls.length; i++) {
        t += amountAt(i);
      }
      return t;
    }

    final ok = await Get.dialog<bool>(
      StatefulBuilder(
        builder: (context, setD) {
          final total = int.tryParse(totalCtrl.text.trim()) ?? 0;
          final amount = amountSum();
          final paidNow = paidBefore + amount;
          final left = (total - paidNow).clamp(0, 1 << 30);
          final valid = amount > 0 && total > 0;
          final isPart = valid && paidNow < total;

          InputDecoration deco(String label, {String? helper}) =>
              InputDecoration(
                labelText: label,
                helperText: helper,
                prefixText: '₹ ',
                isDense: true,
                labelStyle: GoogleFonts.poppins(
                  fontSize: 12.5,
                  color: textSecondary,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
              );

          Widget shotRow(int i) {
            final claim = shots.isEmpty ? 0 : feeMoney(shots[i]['amount']);
            final url = shots.isEmpty ? '' : '${shots[i]['url'] ?? ''}';
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (url.isNotEmpty)
                    GestureDetector(
                      onTap: () => showFeeProofs(
                        name: name,
                        proofs: proofs,
                        start: i
                            .clamp(0, proofs.isEmpty ? 0 : proofs.length - 1)
                            .toInt(),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          url,
                          width: 46,
                          height: 60,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const SizedBox(
                            width: 46,
                            height: 60,
                            child: Icon(
                              Icons.image_outlined,
                              color: textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (url.isNotEmpty) const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: amountCtrls[i],
                      keyboardType: TextInputType.number,
                      autofocus: i == 0,
                      onChanged: (_) => setD(() {}),
                      decoration: deco(
                        shots.length > 1
                            ? 'Screenshot ${i + 1} — amount'
                            : 'Amount in this screenshot',
                        helper: claim > 0
                            ? 'Student says ₹$claim${amountAt(i) != claim ? '  •  you changed it' : ''}'
                            : (shots.length > 1 ? '₹0 = not a payment' : null),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }

          return AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(
              shots.length > 1
                  ? 'Approve ${shots.length} screenshots • $name'
                  : 'Approve payment • $name',
              style: GoogleFonts.poppins(
                color: textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (paidBefore > 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          'Already received this month: ₹$paidBefore',
                          style: GoogleFonts.poppins(
                            color: partial,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    for (var i = 0; i < amountCtrls.length; i++) shotRow(i),
                    if (amountCtrls.length > 1)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          'In these screenshots: ₹$amount',
                          style: GoogleFonts.poppins(
                            color: textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    TextField(
                      controller: totalCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setD(() {}),
                      decoration: deco(
                        courses == 2
                            ? 'Total fee this month (both courses)'
                            : 'Total fee this month',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: !valid
                            ? warningSoft
                            : (isPart ? partialSoft : successSoft),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        !valid
                            ? 'Enter the amount received.'
                            : isPart
                            ? '💰 Half paid — ₹$left left. The student gets a notification with the amount left.'
                            : '✅ Fully paid (₹$paidNow of ₹$total).',
                        style: GoogleFonts.poppins(
                          color: !valid
                              ? warning
                              : (isPart ? partial : success),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Get.back(result: false),
                child: Text(
                  'Cancel',
                  style: GoogleFonts.poppins(
                    color: textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              ElevatedButton(
                onPressed: !valid ? null : () => Get.back(result: true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isPart ? partial : success,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: Text(
                  isPart ? 'Save half payment' : 'Approve',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          );
        },
      ),
    );

    final amount = amountSum();
    final total = int.tryParse(totalCtrl.text.trim()) ?? 0;
    if (ok != true || amount <= 0 || total <= 0) return;
    final userId = (student['_id'] ?? student['id'])?.toString();
    if (userId == null || userId.isEmpty) return;
    // 2+ screenshots from the new server → one amount each; else one amount (old server works too)
    final hasList =
        student is Map && student['feePending'] is List && shots.length > 1;
    await verifyFee(
      userId,
      'verified',
      amount: amount,
      totalFee: total,
      amounts: hasList
          ? [for (var i = 0; i < amountCtrls.length; i++) amountAt(i)]
          : null,
    );
  }

  Future<void> _confirmVerification(dynamic student, String status) async {
    if (status == 'verified') return _approveWithAmount(student);
    if (status == 'rejected') return _rejectWithReason(student);
    final name = _studentName(student);
    final isApprove = status == 'verified';

    final result = await Get.dialog<bool>(
      AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          isApprove ? 'Approve Payment?' : 'Reject Payment?',
          style: GoogleFonts.poppins(
            color: textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          isApprove
              ? 'Approve payment submitted by $name?'
              : 'Reject payment submitted by $name?',
          style: GoogleFonts.poppins(color: textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: Text(
              'Cancel',
              style: GoogleFonts.poppins(
                color: textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: isUpdating ? null : () => Get.back(result: true),
            style: ElevatedButton.styleFrom(
              backgroundColor: isApprove ? success : danger,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              isApprove ? 'Approve' : 'Reject',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    if (result != true) return;
    final userId = (student['_id'] ?? student['id'])?.toString();
    if (userId == null || userId.isEmpty) return;
    await verifyFee(userId, status);
  }

  /// ❌ Reject + tell the student WHY (they see it in the app + get a notification)
  Future<void> _rejectWithReason(dynamic student) async {
    final name = _studentName(student);
    const reasons = [
      'Screenshot is not clear',
      'Not a payment screenshot',
      'Wrong amount',
      'Payment not received in our account',
      'Same screenshot uploaded again',
    ];
    final ctrl = TextEditingController(text: reasons.first);
    final ok = await Get.dialog<bool>(
      StatefulBuilder(
        builder: (context, setD) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            'Reject $name\'s screenshot?',
            style: GoogleFonts.poppins(
              color: textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Reason (the student sees it and is asked to upload again):',
                    style: GoogleFonts.poppins(
                      color: textSecondary,
                      fontSize: 11.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final r in reasons)
                        ChoiceChip(
                          label: Text(
                            r,
                            style: GoogleFonts.poppins(fontSize: 10.5),
                          ),
                          selected: ctrl.text == r,
                          onSelected: (_) => setD(() => ctrl.text = r),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: ctrl,
                    maxLength: 300,
                    minLines: 1,
                    maxLines: 3,
                    onChanged: (_) => setD(() {}),
                    style: GoogleFonts.poppins(fontSize: 12.5),
                    decoration: InputDecoration(
                      hintText: 'Or write your own reason',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      contentPadding: const EdgeInsets.all(10),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Get.back(result: false),
              child: Text(
                'Cancel',
                style: GoogleFonts.poppins(
                  color: textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Get.back(result: true),
              style: ElevatedButton.styleFrom(
                backgroundColor: danger,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                'Reject',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final userId = (student['_id'] ?? student['id'])?.toString();
    if (userId == null || userId.isEmpty) return;
    await verifyFee(userId, 'rejected', reason: ctrl.text.trim());
  }

  /// 🧩 "EN S6 • E2" / "HI S2" — which class the student is in now
  String _classText(dynamic s) {
    List<int> nums(dynamic v) => v is List
        ? v.map((e) => int.tryParse('$e') ?? 0).where((n) => n > 0).toList()
        : <int>[];
    final en = nums(s['englishStages']);
    final hi = nums(s['hindiStages']);
    final parts = <String>[];
    if (en.isNotEmpty) {
      final stream = StreamNames.of(s['stream']).replaceFirst('Stream ', '');
      parts.add('EN S${en.join('+S')}${stream.isEmpty ? '' : ' • $stream'}');
    }
    if (hi.isNotEmpty) parts.add('HI S${hi.join('+S')}');
    return parts.join('  |  ');
  }

  /// 2 = 2nd screenshot of this month (first part already received)
  int _paymentNo(dynamic s) => int.tryParse('${s['paymentNumber'] ?? 0}') ?? 0;

  /// "SAYS ₹2,000 + ₹700" — the amounts the student typed when uploading
  String _claimText(dynamic s) {
    final claims = feePendingOf(
      s,
    ).map((p) => feeMoney(p['amount'])).where((a) => a > 0).toList();
    if (claims.isEmpty) return '';
    return 'SAYS ${claims.map(feeRupees).join(' + ')}';
  }

  Widget _buildPaymentCard(
    BuildContext context,
    dynamic student, {
    required bool isHistory,
    required bool isMobile,
  }) {
    final name = _studentName(student);
    final phone = _studentPhone(student);
    final online = _isOnline(student);
    final status = _status(student);
    final submittedDate = _getSubmittedDate(student);

    final statusColor = _statusColor(status);
    final statusBackground = _statusBackground(status);

    // 🧾 every screenshot of this month (₹2,000 first + ₹700 later → 2)
    final proofs = feeProofsOf(student);
    final hasScreenshot = proofs.isNotEmpty;
    final screenshot = hasScreenshot ? '${proofs.last['url']}' : '';
    void openProofs() => showFeeProofs(
      name: name,
      proofs: proofs,
      start: proofs.length - 1, // newest first on screen
    );
    final compactImageSize = isMobile ? 66.0 : 78.0;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: EdgeInsets.all(isMobile ? 8 : 9),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          GestureDetector(
            onTap: hasScreenshot ? openProofs : null,
            child: Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: compactImageSize,
                    height: compactImageSize,
                    color: const Color(0xFFF2F4F7),
                    child: hasScreenshot
                        ? Image.network(
                            screenshot,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(
                              Icons.broken_image_outlined,
                              color: textSecondary,
                              size: 24,
                            ),
                          )
                        : const Icon(
                            Icons.image_outlined,
                            color: textSecondary,
                            size: 24,
                          ),
                  ),
                ),
                // "2" = two screenshots this month (tap → see both)
                if (proofs.length > 1)
                  Positioned(
                    right: 3,
                    top: 3,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: partial,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white, width: 1.2),
                      ),
                      child: Text(
                        '${proofs.length}',
                        style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(width: isMobile ? 9 : 11),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: textPrimary,
                    fontSize: isMobile ? 13.5 : 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 5,
                  runSpacing: 3,
                  children: [
                    _buildBadge(
                      _language(student) == 'Both'
                          ? '🇬🇧🇮🇳 BOTH'
                          : (_language(student) == 'Hindi'
                                ? '🇮🇳 HINDI'
                                : '🇬🇧 ENGLISH'),
                      _language(student) == 'Both'
                          ? const Color(0xFF0E9F8E)
                          : (_language(student) == 'Hindi'
                                ? const Color(0xFFEA580C)
                                : const Color(0xFF0F5A87)),
                      _language(student) == 'Both'
                          ? const Color(0xFFE6F7F4)
                          : (_language(student) == 'Hindi'
                                ? const Color(0xFFFFF1E6)
                                : const Color(0xFFE6F0F7)),
                    ),
                    _buildBadge(
                      online ? 'ONLINE' : 'OFFLINE',
                      online ? primary : warning,
                      online ? primarySoft : warningSoft,
                    ),
                    // 🧩 stage + stream ("EN S6 • E2")
                    if (_classText(student).isNotEmpty)
                      _buildBadge(
                        _classText(student),
                        const Color(0xFF0F8C8C),
                        const Color(0xFFE6F6F6),
                      ),
                    // 🧾 waiting: what the student says is in the screenshot(s)
                    if (!isHistory && _claimText(student).isNotEmpty)
                      _buildBadge(
                        _claimText(student),
                        const Color(0xFF0F5A87),
                        const Color(0xFFE6F0F7),
                      ),
                    // history: paid in 2 / 3 parts this month
                    if (isHistory && proofs.length > 1)
                      _buildBadge(
                        '${proofs.length} PAYMENTS',
                        partial,
                        partialSoft,
                      ),
                    // 2nd / 3rd screenshot this month (part payments)
                    if (!isHistory && _paymentNo(student) >= 2)
                      _buildBadge(
                        _paymentNo(student) == 2
                            ? '2ND SCREENSHOT'
                            : '${_paymentNo(student)}TH SCREENSHOT',
                        partial,
                        partialSoft,
                      ),
                    _buildBadge(
                      _statusText(status),
                      statusColor,
                      statusBackground,
                    ),
                    // 💰 paid / left this month
                    if (_paid(student) > 0 && _due(student) > 0)
                      _buildBadge(
                        _left(student) > 0
                            ? '₹${_paid(student)} PAID • ₹${_left(student)} LEFT'
                            : '₹${_paid(student)} PAID',
                        _left(student) > 0 ? partial : success,
                        _left(student) > 0 ? partialSoft : successSoft,
                      ),
                  ],
                ),
                if (phone.isNotEmpty || submittedDate != null) ...[
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 10,
                    runSpacing: 2,
                    children: [
                      if (phone.isNotEmpty)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              phone,
                              style: GoogleFonts.poppins(
                                color: textSecondary,
                                fontSize: isMobile ? 10.5 : 11.5,
                              ),
                            ),
                            _callIcon(phone), // 📞 call button
                          ],
                        ),
                      if (submittedDate != null)
                        Text(
                          DateFormat(
                            'dd MMM yyyy, hh:mm a',
                          ).format(submittedDate),
                          style: GoogleFonts.poppins(
                            color: textSecondary,
                            fontSize: isMobile ? 10 : 11,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          // ✉️ message the student ("upload again", "pay the rest" …)
          SizedBox(
            height: 32,
            width: 34,
            child: IconButton(
              tooltip: 'Message student',
              padding: EdgeInsets.zero,
              onPressed: () => showFeeMessageSheet(
                students: [student],
                initialText: status == 'rejected'
                    ? 'Your payment screenshot is not clear. Please upload it again.'
                    : (status == 'partial'
                          ? 'Please pay the remaining fee and upload that screenshot.'
                          : ''),
              ),
              icon: const Icon(Icons.chat_rounded, color: primary, size: 18),
            ),
          ),
          // ⋮ 📅 fee history month by month · 💬 chat in the app
          SizedBox(
            height: 32,
            width: 30,
            child: PopupMenuButton<String>(
              tooltip: 'More',
              padding: EdgeInsets.zero,
              icon: const Icon(
                Icons.more_vert_rounded,
                color: textSecondary,
                size: 18,
              ),
              onSelected: (v) async {
                if (v == 'months') showFeeMonthHistory(student);
                if (v == 'chat') openStudentChat(student);
                if (v == 'remove' && await showRemovePaymentDialog(student)) {
                  fetchAllData(silent: true);
                }
              },
              itemBuilder: (_) => [
                if (student['pastMonth'] != true &&
                    (status == 'verified' ||
                        status == 'partial' ||
                        _paid(student) > 0))
                  const PopupMenuItem(
                    value: 'remove',
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_sweep_rounded,
                          size: 18,
                          color: danger,
                        ),
                        SizedBox(width: 8),
                        Text('Remove approved screenshot'),
                      ],
                    ),
                  ),
                const PopupMenuItem(
                  value: 'months',
                  child: Row(
                    children: [
                      Icon(
                        Icons.calendar_month_rounded,
                        size: 18,
                        color: primary,
                      ),
                      SizedBox(width: 8),
                      Text('Fee history (all months)'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'chat',
                  child: Row(
                    children: [
                      Icon(Icons.forum_rounded, size: 18, color: primary),
                      SizedBox(width: 8),
                      Text('Chat in the app'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          if (hasScreenshot)
            SizedBox(
              height: 32,
              child: OutlinedButton.icon(
                onPressed: openProofs,
                icon: const Icon(Icons.image_outlined, size: 14),
                label: Text(
                  proofs.length > 1
                      ? (isMobile
                            ? 'Proofs (${proofs.length})'
                            : 'View Proofs (${proofs.length})')
                      : (isMobile ? 'Proof' : 'View Proof'),
                  style: GoogleFonts.poppins(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: primary,
                  backgroundColor: primarySoft,
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  side: const BorderSide(color: Color(0xFFB7D2FF)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
              ),
            ),
          if (!isHistory &&
              (status == 'pending_verification' || status == 'pending')) ...[
            const SizedBox(width: 6),
            SizedBox(
              height: 32,
              child: OutlinedButton(
                onPressed: isUpdating
                    ? null
                    : () => _confirmVerification(student, 'rejected'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: danger,
                  backgroundColor: dangerSoft,
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  side: const BorderSide(color: Color(0xFFFECACA)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
                child: const Icon(Icons.close_rounded, size: 16),
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              height: 32,
              child: ElevatedButton(
                onPressed: isUpdating
                    ? null
                    : () => _confirmVerification(student, 'verified'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: success,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
                child: const Icon(Icons.check_rounded, size: 16),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // 📞 Call the student directly from the payment card
  Future<void> _callStudent(String phone) async {
    final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.length < 10) return;
    final ok = await launchUrl(Uri(scheme: 'tel', path: digits));
    if (!ok) {
      Get.snackbar(
        'Could not open dialer',
        'Please dial $phone manually.',
        backgroundColor: danger,
        colorText: Colors.white,
        snackPosition: SnackPosition.BOTTOM,
        margin: const EdgeInsets.all(16),
        borderRadius: 14,
      );
    }
  }

  Widget _callIcon(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.length < 10) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Tooltip(
        message: 'Call $phone',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _callStudent(phone),
            borderRadius: BorderRadius.circular(6),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: success.withOpacity(.10),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(Icons.call_rounded, color: success, size: 13),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBadge(String text, Color color, Color backgroundColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: GoogleFonts.poppins(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: .2,
        ),
      ),
    );
  }

  Widget _buildStudentList(
    List<dynamic> list, {
    required bool isHistory,
    bool halfPaid = false,
  }) {
    if (isLoading && list.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: primary));
    }
    // half-paid tab: no date filter (the whole month counts)
    final filtered = _filteredStudents(list, isHistory: isHistory && !halfPaid);
    if (filtered.isEmpty) {
      return halfPaid
          ? Center(
              child: Text(
                'No half-paid students 🎉',
                style: GoogleFonts.poppins(
                  color: textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          : _buildEmptyState(isHistory: isHistory);
    }
    return RefreshIndicator(
      color: primary,
      onRefresh: fetchAllData,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 8, bottom: 18),
        itemCount: filtered.length,
        itemBuilder: (context, index) {
          return _buildPaymentCard(
            context,
            filtered[index],
            isHistory: isHistory,
            isMobile: MediaQuery.sizeOf(context).width < 700,
          );
        },
      ),
    );
  }

  Widget _buildEmptyState({required bool isHistory}) {
    return Center(
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 76,
                height: 64,
                decoration: BoxDecoration(
                  color: primarySoft,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: const Icon(
                  Icons.receipt_long_outlined,
                  color: primary,
                  size: 36,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                isHistory
                    ? 'No transaction history found'
                    : 'No pending fee verifications',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  color: textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStats(
    bool isMobile,
    int onlineCount,
    int offlineCount,
    int showingCount,
  ) {
    final cards = [
      _buildStatCard(
        title: 'Pending',
        value: '${pendingStudents.length}',
        subtitle: 'Awaiting review',
        icon: Icons.pending_actions_rounded,
        iconColor: warning,
        iconBackground: warningSoft,
        isMobile: isMobile,
      ),
      _buildStatCard(
        title: 'Pending English',
        value:
            '${pendingStudents.where((s) => _isCourse(s, 'English')).length}',
        subtitle: 'English course',
        icon: Icons.translate_rounded,
        iconColor: const Color(0xFF0F5A87),
        iconBackground: const Color(0xFFE6F0F7),
        isMobile: isMobile,
      ),
      _buildStatCard(
        title: 'Pending Hindi',
        value: '${pendingStudents.where((s) => _isCourse(s, 'Hindi')).length}',
        subtitle: 'Hindi course',
        icon: Icons.language_rounded,
        iconColor: const Color(0xFFEA580C),
        iconBackground: const Color(0xFFFFF1E6),
        isMobile: isMobile,
      ),
      _buildStatCard(
        title: 'Half paid',
        value: '${halfPaidStudents.length}',
        subtitle: 'Part of the fee',
        icon: Icons.account_balance_wallet_outlined,
        iconColor: partial,
        iconBackground: partialSoft,
        isMobile: isMobile,
      ),
    ];

    if (isMobile) {
      return SizedBox(
        height: 76,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.zero,
          itemCount: cards.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (context, index) =>
              SizedBox(width: 118, child: cards[index]),
        ),
      );
    }

    return Row(
      children: [
        for (int i = 0; i < cards.length; i++) ...[
          Expanded(child: cards[i]),
          if (i != cards.length - 1) const SizedBox(width: 10),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 700;
        final pendingFiltered = _filteredStudents(
          pendingStudents,
          isHistory: false,
        );
        final historyFiltered = _filteredStudents(
          historyStudents,
          isHistory: true,
        );
        final halfFiltered = _filteredStudents(
          halfPaidStudents,
          isHistory: false,
        );
        final currentList = _tabController.index == 0
            ? pendingFiltered
            : (_tabController.index == 1 ? halfFiltered : historyFiltered);

        final onlineCount = historyStudents
            .where((student) => _isOnline(student))
            .length;
        final offlineCount = historyStudents
            .where((student) => !_isOnline(student))
            .length;

        return Scaffold(
          backgroundColor: background,
          body: SafeArea(
            child: Column(
              children: [
                _buildHeader(context, isMobile),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1200),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: isMobile ? 16 : 24,
                        ),
                        child: Column(
                          children: [
                            const SizedBox(height: 10),
                            // 🧭 ONE card: tabs on top, then course • search • online/offline • date
                            //    (the 4 count boxes are gone — the counts are on the tabs + course chips)
                            AnimatedBuilder(
                              animation: _tabController,
                              builder: (context, child) =>
                                  _buildTopCard(context, isMobile),
                            ),
                            const SizedBox(height: 10),
                            Expanded(
                              child: TabBarView(
                                controller: _tabController,
                                children: [
                                  _buildStudentList(
                                    pendingStudents,
                                    isHistory: false,
                                  ),
                                  _buildStudentList(
                                    halfPaidStudents,
                                    isHistory: true,
                                    halfPaid: true,
                                  ),
                                  // 📅 this month (live) or a saved past month
                                  Column(
                                    children: [
                                      _historyMonthBar(isMobile),
                                      Expanded(
                                        child:
                                            historyMonth.isNotEmpty &&
                                                pastLoading
                                            ? const Center(
                                                child:
                                                    CircularProgressIndicator(
                                                      color: primary,
                                                    ),
                                              )
                                            : _buildStudentList(
                                                historyMonth.isEmpty
                                                    ? historyStudents
                                                    : pastHistory
                                                          .where(
                                                            (s) =>
                                                                '${(s as Map)['feePaymentStatus']}' !=
                                                                'not_submitted',
                                                          )
                                                          .toList(),
                                                isHistory: true,
                                              ),
                                      ),
                                    ],
                                  ),
                                  // 🧩 per stage + stream: uploaded / not yet
                                  const FeeStreamStatusView(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
