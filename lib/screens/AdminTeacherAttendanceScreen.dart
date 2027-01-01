import 'dart:convert';
import 'package:lets_speake_manager/Api/admin_badges.dart';
import 'package:flutter/material.dart';
import 'package:lets_speake_manager/screens/AdminTrainerStudentAttendanceScreen.dart'; // students by trainer
import 'package:flutter/services.dart';
import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_navigation/src/extension_navigation.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';
import 'package:lets_speake_manager/Navigation/AdminShellNavigation.dart';
import 'package:lets_speake_manager/screens/AttendanceReportScreen.dart';
import 'package:lets_speake_manager/screens/AdminHolidayScreen.dart';
import 'package:lets_speake_manager/screens/LeaderboardScreen.dart';
import 'package:lets_speake_manager/screens/register_account_screen.dart';
import 'package:url_launcher/url_launcher.dart'; // 📞 call a trainer

class AdminTeacherAttendanceScreen extends StatefulWidget {
  const AdminTeacherAttendanceScreen({super.key});

  @override
  State<AdminTeacherAttendanceScreen> createState() =>
      _AdminTeacherAttendanceScreenState();
}

class _AdminTeacherAttendanceScreenState
    extends State<AdminTeacherAttendanceScreen>
    with WidgetsBindingObserver {
  // 🔀 one screen, two views: trainers' own check-in  |  their students' attendance
  String _section = 'trainers';
  bool _tableView = false; // 📋 Cards | Table
  List<Map<String, dynamic>> _office = []; // 👔 owner / managers / office staff

  static const Color navy = Color(0xFF155A88);
  static const Color deepNavy = Color(0xFF0E466D);
  static const Color blue = Color(0xFF2C6F9F);
  static const Color teal = Color(0xFF28C2C2);
  static const Color yellow = Color(0xFFF7DF55);

  static const Color textColor = Color(0xFF173A52);
  static const Color secondaryText = Color(0xFF678196);
  static const Color borderColor = Color(0xFFD5E5EE);
  static const Color softSurface = Color(0xFFF4F9FC);
  static const Color backgroundColor = Color(0xFFE8F2F8);
  static const Color cardColor = Color(0xFFFFFFFF);

  static const Color success = Color(0xFF16A66A);
  static const Color error = Color(0xFFE45757);
  static const Color warning = Color(0xFFF2B84B);
  static final Color navy10 = navy.withOpacity(0.10);

  void _openAdminDrawerOrBack() {
    if (AdminShellNavigation.scaffoldKey.currentState != null) {
      AdminShellNavigation.openDrawer();
    } else {
      Get.back();
    }
  }

  String selectedMode = "All";
  String selectedLanguage = "All";
  String selectedStage = "All";
  String activeStatusFilter = "all";

  late DateTime selectedDate;

  List<Map<String, dynamic>> teacherList = [];
  bool isLoading = false;
  Map<String, dynamic>? _holiday; // 🏖 selected date is a holiday
  List<dynamic> _shiftRules = []; // [{label, start, window}]

  final List<String> allModes = ["All", "Online", "Offline"];
  final List<String> allLanguages = ["All", "English", "Hindi"];
  final List<String> allStages = [
    "All",
    "Stage 1",
    "Stage 2",
    "Stage 3",
    "Stage 4",
    "Stage 5",
    "Stage 6",
    "Stage 7",
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this); // 🚀 Register lifecycle observer
    final now = DateTime.now();
    selectedDate = DateTime(now.year, now.month, now.day);
    fetchTeacherAttendance();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this); // 🚀 Clean up observer
    super.dispose();
  }

  // 🚀 Automatically refreshes teacher records when returning to the screen/foreground
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      fetchTeacherAttendance(silent: true);
    }
  }

  Future<void> fetchTeacherAttendance({bool silent = false}) async {
    if (!mounted) return;
    if (!silent) setState(() => isLoading = true);

    String day = selectedDate.day.toString().padLeft(2, '0');
    String month = selectedDate.month.toString().padLeft(2, '0');
    String year = selectedDate.year.toString();
    String dateStr = "$day-$month-$year";

    String queryStage = selectedStage == "All"
        ? "all"
        : selectedStage.replaceAll(RegExp(r'\s+'), '').toLowerCase();
    String queryMode = selectedMode == "All"
        ? "all"
        : selectedMode.toLowerCase();
    String queryLang = selectedLanguage == "All" ? "all" : selectedLanguage;

    try {
      _fetchOffice(
        dateStr,
      ); // 👔 admins & managers for the table (runs side by side)
      // One call: every trainer with BOTH attendances (morning + afternoon) + holiday
      final response = await http.get(
        Uri.parse(
          "${ApiEndpoints.baseUrl}/admin/trainer-attendance?date=$dateStr&stage=$queryStage&language=$queryLang&mode=$queryMode&_t=${DateTime.now().millisecondsSinceEpoch}",
        ),
        headers: ApiHeaders.auth(),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final List trainers = data['trainers'] ?? [];
        final List<Map<String, dynamic>> tempList = trainers
            .whereType<Map>()
            .map((t) {
              final m = Map<String, dynamic>.from(t);
              return <String, dynamic>{
                "teacherId": (m['_id'] ?? '').toString(),
                "teacherName": m['name'] ?? "Unknown Teacher",
                "teacherPhone": m['phone'] ?? "No Phone",
                "mode": (m['mode'] ?? 'online').toString().toLowerCase(),
                "status": (m['status'] ?? 'Absent').toString(),
                "morning": m['morning'] is Map
                    ? Map<String, dynamic>.from(m['morning'])
                    : <String, dynamic>{},
                "afternoon": m['afternoon'] is Map
                    ? Map<String, dynamic>.from(m['afternoon'])
                    : <String, dynamic>{},
                "shiftsAttended": m['shiftsAttended'] ?? 0,
                "stage": (m['stage'] ?? '').toString(),
                "language": (m['language'] ?? '').toString(),
                "section": (m['section'] ?? '').toString(),
                "role": (m['role'] ?? 'teacher').toString(),
                // 🕐 permissions that day: out 5:00 PM → back 6:20 PM
                "permissions": m['permissions'] is List ? m['permissions'] : const [],
              };
            })
            .toList();

        if (mounted) {
          setState(() {
            teacherList = tempList;
            _holiday = data['holiday'] is Map
                ? Map<String, dynamic>.from(data['holiday'])
                : null;
            _shiftRules =
                (data['rules'] is Map ? data['rules']['trainerShifts'] : null)
                    as List? ??
                [];
            isLoading = false;
          });
        }
      } else {
        debugPrint(
          "Trainer attendance failed: ${response.statusCode} ${response.body}",
        );
        if (mounted) setState(() => isLoading = false);
      }
    } catch (e) {
      debugPrint("Teacher Attendance Fetch Error: $e");
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _selectDate(BuildContext context) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: selectedDate.isAfter(today) ? today : selectedDate,
      firstDate: DateTime(2024),
      lastDate: today,
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            colorScheme: ColorScheme.light(
              primary: navy,
              onPrimary: Colors.white,
              surface: cardColor,
              onSurface: textColor,
            ),
            dialogBackgroundColor: cardColor,
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(
                foregroundColor: navy,
                textStyle: GoogleFonts.poppins(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        selectedDate = DateTime(picked.year, picked.month, picked.day);
      });
      fetchTeacherAttendance();
    }
  }

  /// [ Trainer check-in | Students by trainer ]
  // ═════════ 🧭 Compact header: everything in one white card (2 short rows) ═════════
  //  Row 1: [Trainer check-in | Students by trainer]   ……   [📅 date]  [▦ | ☰]
  //  Row 2: [All · Online · Offline · English · Hindi]  ……  [● 7 All] [● 0 Present] [● 0 Late] [● 7 Absent]
  Widget _sectionPill() {
    Widget seg(String key, String label, IconData icon) {
      final on = _section == key;
      return InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () => setState(() => _section = key),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: on ? navy : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: on ? Colors.white : navy),
              const SizedBox(width: 6),
              Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: on ? Colors.white : navy,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: softSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          seg('trainers', 'Trainer check-in', Icons.co_present_rounded),
          seg('students', 'Students by trainer', Icons.insights_rounded),
        ],
      ),
    );
  }

  Widget _miniDateButton() {
    return InkWell(
      onTap: () => _selectDate(context),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: navy10,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: navy.withOpacity(.18)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.calendar_month_rounded, color: navy, size: 16),
            const SizedBox(width: 6),
            Text(
              DateFormat('EEE, d MMM yyyy').format(selectedDate),
              style: GoogleFonts.poppins(
                color: textColor,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              color: secondaryText,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniViewToggle() {
    Widget b(IconData icon, bool table, String tip) {
      final on = _tableView == table;
      return Tooltip(
        message: tip,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => _tableView = table),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 36,
            height: 32,
            decoration: BoxDecoration(
              color: on ? navy : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 18, color: on ? Colors.white : navy),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: softSurface,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          b(Icons.grid_view_rounded, false, 'Cards'),
          b(Icons.view_week_rounded, true, 'Stage board'),
        ],
      ),
    );
  }

  Widget _miniFilter(String label, IconData icon, bool on, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: on ? navy : cardColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: on ? navy : borderColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: on ? Colors.white : navy),
            const SizedBox(width: 5),
            Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: on ? Colors.white : textColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniStatus(String label, int value, Color color, String filter) {
    final on = activeStatusFilter == filter;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => setState(() => activeStatusFilter = filter),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: on ? color.withOpacity(.12) : cardColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: on ? color : borderColor,
            width: on ? 1.3 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text(
              '$value',
              style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: textColor,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: secondaryText,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompactHeader({
    required bool isWeb,
    required int totalCount,
    required int presentCount,
    required int lateCount,
    required int absentCount,
  }) {
    final filters = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        _miniFilter(
          'All',
          Icons.groups_rounded,
          selectedMode == 'All' && selectedLanguage == 'All',
          () => _applyTeacherFilter(mode: 'All', language: 'All'),
        ),
        _miniFilter(
          'Online',
          Icons.wifi_rounded,
          selectedMode == 'Online',
          () => _applyTeacherFilter(mode: 'Online', language: 'All'),
        ),
        _miniFilter(
          'Offline',
          Icons.location_on_rounded,
          selectedMode == 'Offline',
          () => _applyTeacherFilter(mode: 'Offline', language: 'All'),
        ),
        _miniFilter(
          'English',
          Icons.translate_rounded,
          selectedLanguage == 'English',
          () => _applyTeacherFilter(mode: 'All', language: 'English'),
        ),
        _miniFilter(
          'Hindi',
          Icons.language_rounded,
          selectedLanguage == 'Hindi',
          () => _applyTeacherFilter(mode: 'All', language: 'Hindi'),
        ),
      ],
    );

    final statuses = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        _miniStatus('All', totalCount, navy, 'all'),
        _miniStatus('Present', presentCount, success, 'present'),
        _miniStatus('Late', lateCount, const Color(0xFFC78B00), 'late'),
        _miniStatus('Absent', absentCount, error, 'absent'),
      ],
    );

    return Container(
      margin: EdgeInsets.fromLTRB(isWeb ? 24 : 12, 12, isWeb ? 24 : 12, 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 900;
          final line1 = Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: _sectionPill(),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _miniDateButton(),
                  const SizedBox(width: 8),
                  _miniViewToggle(),
                ],
              ),
            ],
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              wide
                  ? Row(
                      children: [
                        _sectionPill(),
                        const Spacer(),
                        _miniDateButton(),
                        const SizedBox(width: 8),
                        _miniViewToggle(),
                      ],
                    )
                  : line1,
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 9),
                child: Divider(height: 1, color: borderColor),
              ),
              wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: filters),
                        const SizedBox(width: 12),
                        statuses,
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [filters, const SizedBox(height: 8), statuses],
                    ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSectionSwitch({required bool isWeb}) {
    Widget seg(String key, String label, IconData icon) {
      final on = _section == key;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _section = key),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              color: on ? navy : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: on ? Colors.white : navy),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: on ? Colors.white : navy,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(isWeb ? 22 : 12, 14, isWeb ? 22 : 12, 2),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: const Color(0xFFD5E5EE)),
            ),
            child: Row(
              children: [
                seg('trainers', 'Trainer check-in', Icons.co_present_rounded),
                const SizedBox(width: 4),
                seg('students', 'Students by trainer', Icons.insights_rounded),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isWeb = width >= 900;

    final totalCount = teacherList.length;
    final presentCount = teacherList
        .where((t) => t['status'] == 'Present')
        .length;
    final lateCount = teacherList
        .where((t) => t['status'] == 'Late' || t['status'] == 'Partial')
        .length;
    final absentCount = teacherList
        .where((t) => t['status'] == 'Absent')
        .length;

    final filteredList = teacherList.where((t) {
      if (activeStatusFilter == 'present') {
        return t['status'] == 'Present';
      }
      if (activeStatusFilter == 'late') {
        return t['status'] == 'Late' || t['status'] == 'Partial';
      }
      if (activeStatusFilter == 'absent') {
        return t['status'] == 'Absent';
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: PreferredSize(
        preferredSize: Size.fromHeight(isWeb ? 60 : 54),
        child: Container(
          height: isWeb ? 60 : 54,
          decoration: const BoxDecoration(
            color: cardColor,
            border: Border(bottom: BorderSide(color: borderColor, width: 1)),
          ),
          child: Row(
            children: [
              // Compact hamburger — no border / no surrounding box.
              SizedBox(
                width: isWeb ? 58 : 50,
                child: Center(
                  child: IconButton(
                    tooltip: 'Menu',
                    onPressed: _openAdminDrawerOrBack,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 42,
                      minHeight: 42,
                    ),
                    splashRadius: 20,
                    icon: AdminMenuIcon(
                      Icons.menu_rounded,
                      color: textColor,
                      size: 25,
                    ),
                  ),
                ),
              ),

              // Small page icon.
              Container(
                width: isWeb ? 38 : 34,
                height: isWeb ? 38 : 34,
                decoration: BoxDecoration(
                  color: navy,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  Icons.co_present_rounded,
                  color: Colors.white,
                  size: isWeb ? 20 : 18,
                ),
              ),

              SizedBox(width: isWeb ? 11 : 9),

              // Compact title + subtitle.
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Teacher Attendance',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        color: textColor,
                        fontSize: isWeb ? 18 : 15,
                        fontWeight: FontWeight.w700,
                        height: 1.05,
                      ),
                    ),
                    if (isWeb)
                      Text(
                        'Manage teacher attendance and daily status',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          color: secondaryText,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w500,
                          height: 1.1,
                        ),
                      ),
                  ],
                ),
              ),

              // Keep registration, date and refresh actions compact.
              _buildTrainerRegistrationButton(isWeb: isWeb),

              IconButton(
                tooltip: 'Holidays',
                onPressed: () async {
                  await Get.to(() => const AdminHolidayScreen());
                  fetchTeacherAttendance(silent: true);
                },
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
                splashRadius: 20,
                icon: const Icon(
                  Icons.beach_access_rounded,
                  color: Color(0xFF7A5AF8),
                  size: 22,
                ),
              ),
              IconButton(
                tooltip: 'Leaderboard',
                onPressed: () =>
                    Get.to(() => const LeaderboardScreen(role: 'teacher')),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
                splashRadius: 20,
                icon: const Icon(
                  Icons.emoji_events_rounded,
                  color: Color(0xFFE3B21B),
                  size: 23,
                ),
              ),
              IconButton(
                tooltip: 'Select date',
                onPressed: () => _selectDate(context),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
                splashRadius: 20,
                icon: const Icon(
                  Icons.calendar_month_rounded,
                  color: textColor,
                  size: 21,
                ),
              ),

              IconButton(
                tooltip: 'Refresh',
                onPressed: isLoading ? null : fetchTeacherAttendance,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
                splashRadius: 20,
                icon: isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: navy,
                        ),
                      )
                    : const Icon(
                        Icons.refresh_rounded,
                        color: textColor,
                        size: 23,
                      ),
              ),

              SizedBox(width: isWeb ? 6 : 2),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1400),
            child: Column(
              children: _section == 'students'
                  ? [
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          isWeb ? 24 : 12,
                          12,
                          isWeb ? 24 : 12,
                          4,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: _sectionPill(),
                        ),
                      ),
                      const Expanded(
                        child: AdminTrainerStudentAttendanceScreen(
                          bodyOnly: true,
                        ),
                      ),
                    ]
                  : [
                      _buildCompactHeader(
                        isWeb: isWeb,
                        totalCount: totalCount,
                        presentCount: presentCount,
                        lateCount: lateCount,
                        absentCount: absentCount,
                      ),
                      _buildHolidayAndRules(isWeb: isWeb),
                      Expanded(
                        child: isLoading
                            ? const Center(
                                child: CircularProgressIndicator(
                                  color: navy,
                                  strokeWidth: 2.5,
                                ),
                              )
                            : _tableView
                            ? _buildTableView(filteredList, isWeb: isWeb)
                            : filteredList.isEmpty
                            ? _buildEmptyState()
                            : RefreshIndicator(
                                color: navy,
                                backgroundColor: Colors.white,
                                onRefresh: fetchTeacherAttendance,
                                child: LayoutBuilder(
                                  builder: (context, constraints) {
                                    final columns = constraints.maxWidth >= 1150
                                        ? 3
                                        : constraints.maxWidth >= 720
                                        ? 2
                                        : 1;

                                    final horizontal = isWeb ? 24.0 : 14.0;

                                    if (columns == 1) {
                                      return ListView.separated(
                                        physics:
                                            const AlwaysScrollableScrollPhysics(
                                              parent: BouncingScrollPhysics(),
                                            ),
                                        padding: EdgeInsets.fromLTRB(
                                          horizontal,
                                          2,
                                          horizontal,
                                          24,
                                        ),
                                        itemCount: filteredList.length,
                                        separatorBuilder: (_, __) =>
                                            const SizedBox(height: 9),
                                        itemBuilder: (context, index) =>
                                            _buildTeacherCard(
                                              filteredList[index],
                                              compact: false,
                                            ),
                                      );
                                    }

                                    return GridView.builder(
                                      physics:
                                          const AlwaysScrollableScrollPhysics(
                                            parent: BouncingScrollPhysics(),
                                          ),
                                      padding: EdgeInsets.fromLTRB(
                                        horizontal,
                                        2,
                                        horizontal,
                                        24,
                                      ),
                                      itemCount: filteredList.length,
                                      gridDelegate:
                                          SliverGridDelegateWithFixedCrossAxisCount(
                                            crossAxisCount: columns,
                                            crossAxisSpacing: 10,
                                            mainAxisSpacing: 10,
                                            mainAxisExtent: 156,
                                          ),
                                      itemBuilder: (context, index) =>
                                          _buildTeacherCard(
                                            filteredList[index],
                                            compact: true,
                                          ),
                                    );
                                  },
                                ),
                              ),
                      ),
                    ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTrainerRegistrationButton({required bool isWeb}) {
    if (!isWeb) {
      return IconButton(
        tooltip: 'Trainer registration',
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 34, height: 34),
        onPressed: () => Get.to(() => const RegisterAccountScreen()),
        icon: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: navy.withOpacity(.09),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: navy.withOpacity(.20)),
          ),
          child: const Icon(
            Icons.person_add_alt_1_rounded,
            color: navy,
            size: 17,
          ),
        ),
      );
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => Get.to(() => const RegisterAccountScreen()),
        borderRadius: BorderRadius.circular(9),
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: BoxDecoration(
            color: navy.withOpacity(.08),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: navy.withOpacity(.22)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.person_add_alt_1_rounded, color: navy, size: 14),
              const SizedBox(width: 6),
              Text(
                'Trainer Registration',
                style: GoogleFonts.poppins(
                  color: navy,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopToolbar({required bool isWeb}) {
    return Container(
      color: cardColor,
      padding: EdgeInsets.fromLTRB(isWeb ? 24 : 14, 12, isWeb ? 24 : 14, 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 650;

          final dateButton = Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _selectDate(context),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: navy10,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: navy.withOpacity(.18)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.calendar_month_rounded,
                      color: navy,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      DateFormat('EEE, d MMM yyyy').format(selectedDate),
                      style: GoogleFonts.poppins(
                        color: textColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 5),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: secondaryText,
                      size: 18,
                    ),
                  ],
                ),
              ),
            ),
          );

          final countBadge = Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: teal.withOpacity(.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: teal.withOpacity(.20)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.groups_rounded, color: navy, size: 18),
                const SizedBox(width: 7),
                Text(
                  '${teacherList.length} teachers',
                  style: GoogleFonts.poppins(
                    color: textColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          );

          if (compact) {
            return Column(
              children: [
                Row(
                  children: [
                    Expanded(child: dateButton),
                    const SizedBox(width: 8),
                    countBadge,
                  ],
                ),
              ],
            );
          }

          return Row(children: [dateButton, const Spacer(), countBadge]);
        },
      ),
    );
  }

  Widget _buildQuickTeacherFilters({required bool isWeb}) {
    return Container(
      color: cardColor,
      padding: EdgeInsets.fromLTRB(isWeb ? 24 : 14, 0, isWeb ? 24 : 14, 10),
      child: SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          children: [
            _teacherQuickFilter(
              title: 'All Trainers',
              icon: Icons.groups_rounded,
              selected: selectedMode == 'All' && selectedLanguage == 'All',
              onTap: () => _applyTeacherFilter(mode: 'All', language: 'All'),
            ),
            _teacherQuickFilter(
              title: 'Online Trainers',
              icon: Icons.wifi_rounded,
              selected: selectedMode == 'Online',
              onTap: () => _applyTeacherFilter(mode: 'Online', language: 'All'),
            ),
            _teacherQuickFilter(
              title: 'Offline Trainers',
              icon: Icons.location_on_rounded,
              selected: selectedMode == 'Offline',
              onTap: () =>
                  _applyTeacherFilter(mode: 'Offline', language: 'All'),
            ),
            _teacherQuickFilter(
              title: 'English Trainers',
              icon: Icons.translate_rounded,
              selected: selectedLanguage == 'English',
              onTap: () =>
                  _applyTeacherFilter(mode: 'All', language: 'English'),
            ),
            _teacherQuickFilter(
              title: 'Hindi Trainers',
              icon: Icons.language_rounded,
              selected: selectedLanguage == 'Hindi',
              onTap: () => _applyTeacherFilter(mode: 'All', language: 'Hindi'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _teacherQuickFilter({
    required String title,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 7),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(11),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: selected ? navy : softSurface,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: selected ? navy : borderColor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: selected ? Colors.white : navy),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    color: selected ? Colors.white : textColor,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _applyTeacherFilter({required String mode, required String language}) {
    setState(() {
      selectedMode = mode;
      selectedLanguage = language;
    });
    fetchTeacherAttendance();
  }

  Widget _buildStatusSummary({
    required int totalCount,
    required int presentCount,
    required int lateCount,
    required int absentCount,
    required bool isWeb,
  }) {
    return Padding(
      padding: EdgeInsets.fromLTRB(isWeb ? 24 : 14, 2, isWeb ? 24 : 14, 10),
      child: Row(
        children: [
          _statusCard(
            label: 'All',
            value: '$totalCount',
            icon: Icons.groups_rounded,
            color: navy,
            filter: 'all',
          ),
          const SizedBox(width: 8),
          _statusCard(
            label: 'Present',
            value: '$presentCount',
            icon: Icons.check_circle_rounded,
            color: success,
            filter: 'present',
          ),
          const SizedBox(width: 8),
          _statusCard(
            label: 'Late',
            value: '$lateCount',
            icon: Icons.schedule_rounded,
            color: const Color(0xFFC78B00),
            filter: 'late',
          ),
          const SizedBox(width: 8),
          _statusCard(
            label: 'Absent',
            value: '$absentCount',
            icon: Icons.cancel_rounded,
            color: error,
            filter: 'absent',
          ),
        ],
      ),
    );
  }

  Widget _statusCard({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
    required String filter,
  }) {
    final selected = activeStatusFilter == filter;

    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => setState(() => activeStatusFilter = filter),
          borderRadius: BorderRadius.circular(12),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            decoration: BoxDecoration(
              color: selected ? color.withOpacity(.11) : cardColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? color : borderColor,
                width: selected ? 1.25 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 29,
                  height: 29,
                  decoration: BoxDecoration(
                    color: color.withOpacity(.10),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: color, size: 15),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        value,
                        style: GoogleFonts.poppins(
                          color: textColor,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          color: secondaryText,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 480),
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: navy10,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.person_search_rounded,
                  color: navy,
                  size: 28,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'No trainer found',
                style: GoogleFonts.poppins(
                  color: textColor,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                'Try another trainer type, language, stage, date or attendance filter.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  color: secondaryText,
                  fontSize: 10.5,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTeacherCard(
    Map<String, dynamic> teacher, {
    required bool compact,
  }) {
    final String name = (teacher['teacherName'] ?? 'Unknown Teacher')
        .toString();
    final String phone = (teacher['teacherPhone'] ?? 'No Phone').toString();
    final String mode = (teacher['mode'] ?? 'offline').toString().toLowerCase();
    final String status = (teacher['status'] ?? 'Absent').toString();
    final statusColor = _statusColor(status);

    final modeColor = mode == 'online' ? blue : const Color(0xFF8B6A00);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: borderColor),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08155A88),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 43,
            height: 43,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: mode == 'online'
                    ? [navy.withOpacity(.13), teal.withOpacity(.14)]
                    : [const Color(0xFFF7F0D8), const Color(0xFFFFF9E9)],
              ),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'T',
              style: GoogleFonts.poppins(
                color: modeColor,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          color: textColor,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _badge(mode.toUpperCase(), modeColor),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        '${_stageLabel(teacher)} • $phone',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          color: secondaryText,
                          fontSize: 9,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    _callIcon(phone), // 📞 tap → phone dialer
                  ],
                ),
                const SizedBox(height: 6),
                // ⏰ two attendances a day
                _shiftLine(teacher['morning'], mode),
                const SizedBox(height: 4),
                _shiftLine(teacher['afternoon'], mode),
                // 🕐 permission (hours out) that day
                for (final p in (teacher['permissions'] as List? ?? const []).whereType<Map>())
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '🕐 Permission ${p['outLabel'] ?? ''} → ${p['status'] == 'out' ? 'still out' : p['backLabel'] ?? ''}'
                      '${'${p['timeText'] ?? ''}'.isNotEmpty ? ' • ${p['timeText']}' : ''}'
                      '${'${p['reason'] ?? ''}'.isNotEmpty ? ' • ${p['reason']}' : ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(fontSize: 10.5, fontWeight: FontWeight.w600, color: const Color(0xFF7A5AF8)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: statusColor.withOpacity(.09),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: statusColor.withOpacity(.25)),
            ),
            child: Text(
              status.toUpperCase(),
              style: GoogleFonts.poppins(
                color: statusColor,
                fontSize: 8.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          SizedBox(
            width: 30,
            child: _reportMenu(
              userId: (teacher['teacherId'] ?? '').toString(),
              name: name,
              role: 'teacher',
            ),
          ),
        ],
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Present':
        return success;
      case 'Late':
      case 'Partial':
        return const Color(0xFFC78B00);
      case 'Holiday':
      case 'Leave': // 🌴 manager entered a leave
        return const Color(0xFF7A5AF8);
      case 'Upcoming':
        return secondaryText;
      default:
        return error;
    }
  }

  /// "Morning  05:26 AM ✓ On time • 72 min"  /  "Afternoon  03:04 PM • 7 min late"
  Widget _shiftLine(dynamic raw, String mode) {
    final s = raw is Map ? raw : const {};
    final label = (s['label'] ?? 'Shift').toString().replaceAll(' shift', '');
    final status = (s['status'] ?? 'Absent').toString();
    final color = _statusColor(status);
    final time = _fmtTime(s['joinedAt']);
    final late = int.tryParse('${s['lateByMinutes'] ?? 0}') ?? 0;
    final mins = int.tryParse('${s['minutes'] ?? 0}') ?? 0;
    final live = s['inClassNow'] == true;

    String detail;
    if (status == 'Present' || status == 'Late') {
      final parts = <String>[
        '${s['isGps'] == true ? 'GPS' : 'Joined'} ${time ?? ''}'.trim(),
        late > 0 ? '$late min late' : 'on time',
        if (mode == 'online' && mins > 0) '$mins min',
        if (live) '🔴 live',
        if (!live && s['leftAt'] != null && s['isGps'] != true)
          'left ${_fmtTime(s['leftAt'])}',
      ];
      detail = parts.join(' • ');
    } else if (status == 'Holiday') {
      detail = _holiday?['title']?.toString() ?? 'Holiday';
    } else if (status == 'Leave') {
      detail = '🌴 on leave';
    } else if (status == 'Upcoming') {
      detail = 'starts ${s['start'] ?? ''}';
    } else {
      detail = 'not marked';
    }

    return Row(
      children: [
        Container(
          width: 64,
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            color: color.withOpacity(.10),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              color: color,
              fontSize: 8,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '${status == 'Present' || status == 'Late' ? '' : '$status • '}$detail',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              color: status == 'Absent' ? error : textColor,
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  /// 🏖 holiday banner + the on-time windows
  Widget _buildHolidayAndRules({required bool isWeb}) {
    final h = _holiday;
    final windows = _shiftRules
        .whereType<Map>()
        .map(
          (r) => r['onlineBy'] != null
              ? '${(r['label'] ?? '').toString().replaceAll(' shift', '')}: online by ${r['onlineBy']}, offline by ${r['offlineBy']}'
              : '${(r['label'] ?? '').toString().replaceAll(' shift', '')} ${r['window'] ?? ''}',
        )
        .join('  •  ');
    return Padding(
      padding: EdgeInsets.fromLTRB(isWeb ? 24 : 14, 2, isWeb ? 24 : 14, 6),
      child: Column(
        children: [
          if (h != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xFFF1EDFF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF7A5AF8).withOpacity(.3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.beach_access_rounded,
                    color: Color(0xFF7A5AF8),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${h['title'] ?? 'Holiday'} — holiday. Trainers are not marked absent and this day is not counted for salary.',
                      style: GoogleFonts.poppins(
                        color: const Color(0xFF4A3AA8),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (windows.isNotEmpty)
            Row(
              children: [
                const Icon(
                  Icons.schedule_rounded,
                  size: 13,
                  color: secondaryText,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'On time: $windows  (after that = Late)',
                    maxLines: 2,
                    style: GoogleFonts.poppins(
                      color: secondaryText,
                      fontSize: 9,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  /// ⋮ menu → monthly calendar / yearly graph for this person
  Widget _reportMenu({
    required String userId,
    required String name,
    required String role,
  }) {
    return PopupMenuButton<String>(
      tooltip: 'Attendance report',
      padding: EdgeInsets.zero,
      icon: const Icon(Icons.more_vert_rounded, color: secondaryText, size: 20),
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: (value) {
        if (userId.isEmpty) return;
        Get.to(
          () => AttendanceReportScreen(
            userId: userId,
            name: name,
            role: role,
            startWithYear: value == 'year',
          ),
        );
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'month',
          child: Row(
            children: [
              const Icon(Icons.calendar_month_rounded, color: navy, size: 18),
              const SizedBox(width: 10),
              Text(
                'Monthly attendance',
                style: GoogleFonts.poppins(
                  color: textColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'year',
          child: Row(
            children: [
              const Icon(Icons.bar_chart_rounded, color: navy, size: 18),
              const SizedBox(width: 10),
              Text(
                'Yearly graph',
                style: GoogleFonts.poppins(
                  color: textColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String? _fmtTime(dynamic iso) {
    if (iso == null) return null;
    try {
      return DateFormat(
        'hh:mm a',
      ).format(DateTime.parse(iso.toString()).toLocal());
    } catch (_) {
      return null;
    }
  }

  /// 👔 Owner / managers / office staff (from My Attendance) — shown in the table view
  Future<void> _fetchOffice(String dateStr) async {
    try {
      final r = await http.get(
        Uri.parse(
          "${ApiEndpoints.baseUrl}/staff/attendance?date=$dateStr&_t=${DateTime.now().millisecondsSinceEpoch}",
        ),
        headers: ApiHeaders.auth(),
      );
      if (r.statusCode != 200) return;
      final List people = (jsonDecode(r.body)['people'] as List?) ?? [];
      if (!mounted) return;
      setState(() {
        _office = people
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      });
    } catch (e) {
      debugPrint('Office staff load failed: $e');
    }
  }

  int _stageNo(Map<String, dynamic> t) {
    final m = RegExp(r'(\d)').firstMatch((t['stage'] ?? '').toString());
    return m != null ? int.parse(m.group(1)!) : 99;
  }

  // ───────── 📋 View switch: Cards | Table ─────────
  Widget _buildViewSwitch({required bool isWeb}) {
    Widget chip(String label, IconData icon, bool table) {
      final on = _tableView == table;
      return Padding(
        padding: const EdgeInsets.only(left: 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _tableView = table),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: on ? navy : cardColor,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: on ? navy : borderColor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: on ? Colors.white : navy),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: on ? Colors.white : navy,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(isWeb ? 24 : 14, 0, isWeb ? 24 : 14, 10),
      child: Row(
        children: [
          Text(
            'View',
            style: GoogleFonts.poppins(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: secondaryText,
            ),
          ),
          chip('Cards', Icons.grid_view_rounded, false),
          chip('Table', Icons.table_rows_rounded, true),
        ],
      ),
    );
  }

  // ───────── 📋 Table: stage → trainer → online/offline, then admins ─────────
  Widget _buildTableView(
    List<Map<String, dynamic>> list, {
    required bool isWeb,
  }) {
    final rows = [...list]
      ..sort((a, b) {
        final l = (a['language'] ?? '').toString().compareTo(
          (b['language'] ?? '').toString(),
        );
        if (l != 0) return l;
        final s = _stageNo(a).compareTo(_stageNo(b));
        if (s != 0) return s;
        final m = (a['mode'] ?? '').toString().compareTo(
          (b['mode'] ?? '').toString(),
        );
        if (m != 0) return m;
        return (a['section'] ?? '').toString().compareTo(
          (b['section'] ?? '').toString(),
        );
      });

    TextStyle head() => GoogleFonts.poppins(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color: deepNavy,
    );
    TextStyle cell() => GoogleFonts.poppins(fontSize: 12.5, color: textColor);

    Widget pill(String text, Color c) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: c.withOpacity(0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.withOpacity(0.35)),
      ),
      child: Text(
        text,
        style: GoogleFonts.poppins(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: c,
        ),
      ),
    );

    Widget card(String title, IconData icon, Widget table) => Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Row(
              children: [
                Icon(icon, size: 18, color: navy),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: table),
        ],
      ),
    );

    final officeTable = DataTable(
      headingRowColor: MaterialStateProperty.all(softSurface),
      headingRowHeight: 42,
      dataRowMinHeight: 44,
      dataRowMaxHeight: 52,
      columnSpacing: 26,
      columns: [
        DataColumn(label: Text('#', style: head())),
        DataColumn(label: Text('Name', style: head())),
        DataColumn(label: Text('Role', style: head())),
        DataColumn(label: Text('Today', style: head())),
        DataColumn(label: Text('Time', style: head())),
      ],
      rows: [
        for (int i = 0; i < _office.length; i++)
          () {
            final p = _office[i];
            final status = (p['status'] ?? 'Absent').toString();
            final role = (p['role'] ?? '').toString();
            return DataRow(
              cells: [
                DataCell(Text('${i + 1}', style: cell())),
                DataCell(
                  Text(
                    (p['name'] ?? '').toString(),
                    style: cell().copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                DataCell(
                  pill(
                    (p['roleName'] ?? role).toString().toUpperCase(),
                    role == 'admin' ? const Color(0xFF7A5AF8) : navy,
                  ),
                ),
                DataCell(pill(status.toUpperCase(), _statusColor(status))),
                DataCell(
                  Text(
                    (p['time'] ?? '').toString().isEmpty
                        ? '–'
                        : p['time'].toString(),
                    style: cell(),
                  ),
                ),
              ],
            );
          }(),
      ],
    );

    final horizontal = isWeb ? 24.0 : 14.0;
    return RefreshIndicator(
      color: navy,
      onRefresh: fetchTeacherAttendance,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(horizontal, 2, horizontal, 24),
        children: [
          if (rows.isEmpty)
            card(
              'Trainers',
              Icons.school_rounded,
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text('No trainers for these filters.', style: cell()),
              ),
            )
          else
            ..._stageBoard(rows),
          card(
            'Admins & managers — ${_office.length}',
            Icons.admin_panel_settings_rounded,
            _office.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('No office staff found.', style: cell()),
                  )
                : officeTable,
          ),
        ],
      ),
    );
  }

  // ═══════════════ 🧭 STAGE BOARD ═══════════════
  //  English ▸ Stage 1 ▸ [Offline] [E1] [E2] [E3] [E4] [E5]  → who teaches + present / absent
  //  Hindi   ▸ Stage 1 ▸ [Online]
  static const Color offlineColor = Color(0xFF8B6A00);

  /// "A" → "E1", "B" → "E2" …   offline → "Offline"   Hindi / no section → "Online"
  String _streamOf(Map<String, dynamic> t) {
    if ((t['mode'] ?? '').toString() != 'online') return 'Offline';
    final sec = (t['section'] ?? '').toString().trim().toUpperCase();
    if (sec.length == 1 && sec.codeUnitAt(0) >= 65 && sec.codeUnitAt(0) <= 90) {
      return 'E${sec.codeUnitAt(0) - 64}';
    }
    return 'Online';
  }

  /// Offline first, then E1 … E5, then plain Online
  int _streamOrder(Map<String, dynamic> t) {
    final s = _streamOf(t);
    if (s == 'Offline') return 0;
    if (s.startsWith('E')) return int.tryParse(s.substring(1)) ?? 50;
    return 60;
  }

  /// first check-in time of the day (morning or afternoon shift)
  String? _joinedAt(Map<String, dynamic> t) {
    for (final k in ['morning', 'afternoon']) {
      final s = t[k];
      if (s is Map && s['joinedAt'] != null) return _fmtTime(s['joinedAt']);
    }
    return null;
  }

  bool _isIn(String status) => status == 'Present' || status == 'Late' || status == 'Partial';

  List<Widget> _stageBoard(List<Map<String, dynamic>> rows) {
    final out = <Widget>[];
    final langs = <String>{for (final t in rows) (t['language'] ?? '').toString()}.toList()
      ..sort((a, b) {
        int o(String l) => l == 'English' ? 0 : (l == 'Hindi' ? 1 : 2);
        return o(a).compareTo(o(b));
      });
    for (final lang in langs) {
      final ofLang = rows.where((t) => (t['language'] ?? '').toString() == lang).toList();
      final present = ofLang.where((t) => _isIn((t['status'] ?? '').toString())).length;
      out.add(_langHeader(lang.isEmpty ? 'Other' : lang, ofLang.length, present));
      final stages = <int>{for (final t in ofLang) _stageNo(t)}.toList()..sort();
      for (final st in stages) {
        final list = ofLang.where((t) => _stageNo(t) == st).toList()
          ..sort((a, b) {
            final o = _streamOrder(a).compareTo(_streamOrder(b));
            return o != 0 ? o : (a['teacherName'] ?? '').toString().compareTo((b['teacherName'] ?? '').toString());
          });
        out.add(_stageRow(st, list));
      }
      out.add(const SizedBox(height: 8));
    }
    return out;
  }

  Widget _langHeader(String lang, int total, int present) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 6, 2, 10),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [deepNavy, navy]),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.translate_rounded, size: 16, color: Colors.white),
              const SizedBox(width: 6),
              Text(lang, style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white)),
            ]),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              '$total trainers  •  $present in  •  ${total - present} not in',
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600, color: secondaryText),
            ),
          ),
        ]),
      );

  Widget _stageRow(int stage, List<Map<String, dynamic>> list) {
    final present = list.where((t) => _isIn((t['status'] ?? '').toString())).length;
    final allIn = present == list.length;
    final label = Container(
      width: 112,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      decoration: BoxDecoration(
        color: softSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(stage == 99 ? 'No stage' : 'Stage $stage',
            style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w800, color: deepNavy)),
        Text('${list.length} trainer${list.length == 1 ? '' : 's'}',
            style: GoogleFonts.poppins(fontSize: 11, color: secondaryText, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: (allIn ? success : (present == 0 ? error : const Color(0xFFC78B00))).withOpacity(.12),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text('$present / ${list.length} in',
              style: GoogleFonts.poppins(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: allIn ? success : (present == 0 ? error : const Color(0xFFC78B00)))),
        ),
      ]),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: borderColor),
      ),
      child: LayoutBuilder(builder: (context, c) {
        final tiles = Wrap(spacing: 8, runSpacing: 8, children: [for (final t in list) _streamTile(t)]);
        if (c.maxWidth < 520) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: double.infinity, child: label),
            const SizedBox(height: 8),
            tiles,
          ]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          label,
          const SizedBox(width: 10),
          Expanded(child: tiles),
        ]);
      }),
    );
  }

  Widget _streamTile(Map<String, dynamic> t) {
    final stream = _streamOf(t);
    final status = (t['status'] ?? 'Absent').toString();
    final sColor = _statusColor(status);
    final streamColor = stream == 'Offline' ? offlineColor : blue;
    final phone = (t['teacherPhone'] ?? '').toString();
    final hasPhone = phone.replaceAll(RegExp(r'[^0-9]'), '').length >= 10;
    final joined = _joinedAt(t);
    return Container(
      width: 196,
      decoration: BoxDecoration(
        color: sColor.withOpacity(.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: sColor.withOpacity(.30)),
      ),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            width: 5,
            decoration: BoxDecoration(
              color: sColor,
              borderRadius: const BorderRadius.horizontal(left: Radius.circular(12)),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: streamColor, borderRadius: BorderRadius.circular(6)),
                    child: Text(stream == 'Offline' || stream == 'Online' ? stream.toUpperCase() : 'STREAM $stream',
                        style: GoogleFonts.poppins(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                  const Spacer(),
                  Text(status.toUpperCase(),
                      style: GoogleFonts.poppins(fontSize: 10, fontWeight: FontWeight.w800, color: sColor)),
                ]),
                const SizedBox(height: 6),
                Text((t['teacherName'] ?? '').toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(fontSize: 13.5, fontWeight: FontWeight.w700, color: textColor)),
                const SizedBox(height: 2),
                Row(children: [
                  Icon(joined != null ? Icons.login_rounded : Icons.schedule_rounded, size: 12, color: secondaryText),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(joined != null ? 'In at $joined' : 'Not checked in',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(fontSize: 11, color: secondaryText)),
                  ),
                  if (hasPhone) _callIcon(phone),
                ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  String _stageLabel(Map<String, dynamic> t) {
    final m = RegExp(r'(\d)').firstMatch((t['stage'] ?? '').toString());
    final stage = m != null ? 'Stage ${m.group(1)}' : 'Stage –';
    final lang = (t['language'] ?? '').toString();
    return lang.isEmpty ? stage : '$lang $stage';
  }

  /// 📞 Open the phone dialer with this number
  Future<void> _callTrainer(String phone) async {
    final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.replaceAll('+', '').length < 10) return;
    final ok = await launchUrl(Uri(scheme: 'tel', path: digits));
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not call. Please dial $phone manually.')),
      );
    }
  }

  /// Small green phone button shown next to a trainer's number
  Widget _callIcon(String phone) {
    if (phone.replaceAll(RegExp(r'[^0-9]'), '').length < 10)
      return const SizedBox.shrink();
    return Tooltip(
      message: 'Call $phone',
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => _callTrainer(phone),
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: success.withOpacity(.10),
            borderRadius: BorderRadius.circular(6),
          ),
          child: const Icon(Icons.call_rounded, size: 12, color: success),
        ),
      ),
    );
  }

  Widget _badge(String text, Color color) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 95),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(.09),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: GoogleFonts.poppins(
          color: color,
          fontSize: 7.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}