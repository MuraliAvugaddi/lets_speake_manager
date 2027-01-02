import 'package:flutter/material.dart';

import 'package:get/get.dart';

import 'package:get_storage/get_storage.dart';

import 'package:google_fonts/google_fonts.dart';

import 'package:lets_speake_manager/Navigation/AdminShellNavigation.dart';

import 'package:lets_speake_manager/screens/AdimeStudentAttdance_screen.dart';

import 'package:lets_speake_manager/screens/AdminDashboardScreen.dart';

import 'package:lets_speake_manager/screens/AdminFeedbackScreen.dart';

import 'package:lets_speake_manager/screens/AdminFeeVerificationScreen.dart';

import 'package:lets_speake_manager/screens/AdminFeesManageScreen.dart';

import 'package:lets_speake_manager/screens/AdminSectionMergeScreen.dart';
import 'package:lets_speake_manager/screens/AdminHindiStageMergeScreen.dart';
import 'package:lets_speake_manager/screens/AdminMaterialScreen.dart';
import 'package:lets_speake_manager/screens/AdminClubScreen.dart';
import 'package:lets_speake_manager/screens/AdminStageMessageScreen.dart';
import 'package:lets_speake_manager/screens/chat/stage_chat.dart'; // 💬 student ↔ trainer ↔ manager chats

import 'package:lets_speake_manager/screens/AdminTeacherAttendanceScreen.dart';

import 'package:lets_speake_manager/screens/AdminTestManageScreen.dart';

import 'package:lets_speake_manager/screens/AdminUserControlScreen.dart';

import 'package:lets_speake_manager/screens/LoginScreen.dart';

import 'package:lets_speake_manager/screens/AdminPromoScreen.dart';

import 'package:lets_speake_manager/screens/AdminSpecialClassScreen.dart';

import 'package:lets_speake_manager/screens/LeaderboardScreen.dart';
import 'package:lets_speake_manager/screens/AdminAppUpdateScreen.dart';
import 'package:lets_speake_manager/screens/AdminModeChangesScreen.dart';
import 'package:lets_speake_manager/screens/AdminTestDraftsScreen.dart';
import 'package:lets_speake_manager/screens/AdminDropoutsScreen.dart';
import 'package:lets_speake_manager/screens/AdminPromoteScreen.dart';
import 'package:lets_speake_manager/screens/AdminPromotionRequestsScreen.dart'; // 📝 trainer promotions
import 'package:lets_speake_manager/screens/AdminCourseCompletedScreen.dart'; // 🎓 course completed
import 'package:lets_speake_manager/screens/AdminTrainerStudentAttendanceScreen.dart'; // 📉 attendance by trainer
import 'package:lets_speake_manager/screens/AdminMaterialAccessScreen.dart'; // 📚 open earlier stages' material
import 'package:lets_speake_manager/screens/AdminMyAttendanceScreen.dart'; // 🗂️ office staff attendance
import 'package:lets_speake_manager/screens/AdminPermissionsScreen.dart'; // 🕐 trainer permissions + 🌴 leaves
import 'package:lets_speake_manager/screens/AdminOneToOneScreen.dart'; // 👤 one-by-one classes
import 'package:lets_speake_manager/screens/AdminAdmissionsScreen.dart'; // 📝 admissions (new people we talked to)
import 'package:lets_speake_manager/screens/AdminTrafficScreen.dart'; // 🚦 who is online / server load
import 'package:lets_speake_manager/screens/AdminLiveClassesScreen.dart';
import 'package:lets_speake_manager/Api/admin_live.dart';
import 'package:lets_speake_manager/Api/admin_badges.dart';
import 'package:lets_speake_manager/Api/admin_role.dart'; // 🗂 owner / accounts / quality dashboards
import 'package:lets_speake_manager/screens/AdminHomeDashboardScreen.dart'; // 🏠 page 29
import 'package:lets_speake_manager/screens/register_account_screen.dart';

class Adime_home_screen extends StatefulWidget {
  const Adime_home_screen({super.key});

  @override
  State<Adime_home_screen> createState() => _Adime_home_screenState();
}

class _Adime_home_screenState extends State<Adime_home_screen> {
  // ============================================================
  // COLORS
  // ============================================================

  static const Color navy = Color(0xFF0A4A75);
  static const Color blue = Color(0xFF2E86C9);
  static const Color teal = Color(0xFF19B8B8);
  static const Color yellow = Color(0xFFF4C542);

  static const Color background = Color(0xFFF5FAFD);
  static const Color surface = Colors.white;
  static const Color softSurface = Color(0xFFEAF4FA);
  static const Color border = Color(0xFFD5E5EE);
  static const Color text = Color(0xFF173A52);
  static const Color secondaryText = Color(0xFF6B8496);
  static const Color success = Color(0xFF16A66A);
  static const Color error = Color(0xFFE45757);

  static bool _openedDashboard =
      false; // only the first time after the app opens

  @override
  void initState() {
    super.initState();
    AdminBadges.start(); // 🔴 red counts in the menu
    // 🗂 accountant / quality check: open their own first screen (never a screen of another dashboard)
    if (!AdminRole.canOpen(AdminShellNavigation.selectedIndex.value)) {
      AdminShellNavigation.selectedIndex.value = AdminRole.homePage;
    }
    // 🏠 owner / manager: open on the Dashboard after login
    if (AdminRole.isOwnerOrManager &&
        !_openedDashboard &&
        AdminShellNavigation.selectedIndex.value == 0) {
      _openedDashboard = true;
      AdminShellNavigation.selectedIndex.value = AdminRole.homePage;
    }
    if (AdminRole.isOwnerOrManager) {
      StageChat.start(); // 💬 chat list refresh (owner / manager only)
      AdminLive.on(
        const ['chat_update'],
        StageChat.changed,
        debounce: const Duration(milliseconds: 500),
      );
    }
  }

  // ============================================================
  // ADMIN MODULES
  // ============================================================

  static const List<_AdminModule> modules = [
    // 📋 menu order (owner asked): Dashboard → attendance → live → merge → chats → messages … promotions → completed → dropouts last
    // 🏠 DASHBOARD — first screen for owner / manager
    _AdminModule(
      index: 29,
      title: 'Dashboard',
      subtitle: 'Today at a glance',
      icon: Icons.space_dashboard_rounded,
      color: navy,
    ),

    // 🚦 traffic: who is online, how many in classes, how busy the server is
    _AdminModule(
      index: 33,
      title: 'Traffic',
      subtitle: 'Online now • server load',
      icon: Icons.speed_rounded,
      color: Color(0xFF7A5AF8),
    ),

    _AdminModule(
      index: 0,
      title: 'Students',
      subtitle: 'Access, accounts & analytics',
      icon: Icons.people_alt_rounded,
      color: navy,
    ),

    _AdminModule(
      index: 2,
      title: 'Attendance',
      subtitle: 'Student daily attendance',
      icon: Icons.fact_check_rounded,
      color: success,
    ),

    _AdminModule(
      index: 3,
      title: 'Trainer Attendance',
      subtitle: 'Check-in + students by trainer',
      icon: Icons.co_present_rounded,
      color: teal,
    ),

    // 📝 admissions: new people we talked to → who joined (per manager, daily / monthly)
    _AdminModule(
      index: 32,
      title: 'Admissions',
      subtitle: 'New people we talked to • joined?',
      icon: Icons.how_to_reg_rounded,
      color: Color(0xFF16A66A),
    ),

    // 👤 one-by-one classes: 1on1 trainers + their students and times
    _AdminModule(
      index: 31,
      title: 'One-by-one classes',
      subtitle: '1 trainer + 1 student • online',
      icon: Icons.person_pin_rounded,
      color: Color(0xFF1AA6A6),
    ),

    // 🕐 trainer permissions (hours out) + 🌴 leaves, monthly report
    _AdminModule(
      index: 30,
      title: 'Permissions & Leaves',
      subtitle: 'Trainer hours out • leave days',
      icon: Icons.more_time_rounded,
      color: Color(0xFF7A5AF8),
    ),

    // 🗂️ office staff mark their own attendance (no location)
    _AdminModule(
      index: 28,
      title: 'My Attendance',
      subtitle: 'Office staff • mark present',
      icon: Icons.fingerprint_rounded,
      color: Color(0xFF16A66A),
    ),

    // 👀 listen to any running class quietly (English section / Hindi / offline)
    _AdminModule(
      index: 16,
      title: 'Watch Live Classes',
      subtitle: 'Join any class • students see you',
      icon: Icons.headphones_rounded,
      color: Color(0xFF0E6BA8),
    ),

    // SECTION MERGE
    _AdminModule(
      index: 6,
      title: 'Stream Merge',
      subtitle: 'English streams, English & Hindi stages',
      icon: Icons.merge_type_rounded,
      color: teal,
    ),

    // 💬 STUDENT CHATS (student ↔ trainer ↔ manager)
    _AdminModule(
      index: 21,
      title: 'Student Chats',
      subtitle: 'Student ↔ trainer • waiting for you',
      icon: Icons.forum_rounded,
      color: Color(0xFF7C3AED),
    ),

    // 📨 STAGE MESSAGES (message to one stage / online / offline)
    _AdminModule(
      index: 20,
      title: 'Stage Messages',
      subtitle: 'Message one stage • online / offline',
      icon: Icons.campaign_rounded,
      color: Color(0xFF0E9F8E),
    ),

    _AdminModule(
      index: 1,
      title: 'Tests',
      subtitle: 'Create, results & trainer tests',
      icon: Icons.assignment_rounded,
      color: blue,
    ),

    // 📉 "Attendance by Trainer" now lives INSIDE Trainer Attendance (tab "Students by trainer")

    // 🗣 speaking clubs (5 English + 5 Hindi)
    _AdminModule(
      index: 23,
      title: 'Speaking Clubs',
      subtitle: 'Members, live status & attendance',
      icon: Icons.forum_rounded,
      color: success,
    ),

    _AdminModule(
      index: 4,
      title: 'Fees',
      subtitle: 'Fee status & reminders',
      icon: Icons.account_balance_wallet_rounded,
      color: yellow,
    ),

    // FEE VERIFICATION
    _AdminModule(
      index: 7,
      title: 'Fee Verification',
      subtitle: 'Verify tuition payments',
      icon: Icons.verified_rounded,
      color: success,
    ),

    _AdminModule(
      index: 5,
      title: 'Feedback',
      subtitle: 'Reviews & student feedback',
      icon: Icons.rate_review_rounded,
      color: blue,
    ),

    // 🔀 Hindi Stage Merge is now a tab inside Stream Merge (page 18 kept for old links)

    // 📚 STUDY MATERIAL (PDF per stage day → saved offline on phones)
    _AdminModule(
      index: 19,
      title: 'Study Material',
      subtitle: 'Upload PDFs + who can see them',
      icon: Icons.picture_as_pdf_rounded,
      color: Color(0xFF0F5A87),
    ),

    // ✍️ Trainer Tests is now a tab inside Tests (page 14 kept)

    // 🔁 online ↔ offline for 1 day / 2 days / 1 week
    _AdminModule(
      index: 13,
      title: 'Converted Students',
      subtitle: 'Online ↔ offline for some days',
      icon: Icons.swap_horiz_rounded,
      color: Color(0xFFE59E1B),
    ),

    // 📚 Material Access is now the "Who can see" tab inside Study Material (page 27 kept)

    // 👔 STAFF ACCOUNTS (create trainer / manager logins)
    _AdminModule(
      index: 22,
      title: 'Staff Accounts',
      subtitle: 'Trainer, manager, accounts & quality logins',
      icon: Icons.manage_accounts_rounded,
      color: Color(0xFF0E7490),
    ),

    // 🎓 move a whole class to the next stage (old stage = material only)
    _AdminModule(
      index: 17,
      title: 'Promote Students',
      subtitle: 'Next stage • old stage = material only',
      icon: Icons.trending_up_rounded,
      color: Color(0xFF16A66A),
    ),

    // 📝 trainers' end-of-month decisions → approve, pick the stream
    _AdminModule(
      index: 24,
      title: 'Trainer Promotions',
      subtitle: 'Promote • stay • dropout • need to talk',
      icon: Icons.how_to_reg_rounded,
      color: Color(0xFF16A66A),
    ),

    // 🎓 finished the whole course (all material, no classes)
    _AdminModule(
      index: 25,
      title: 'Course Completed',
      subtitle: 'Who finished English / Hindi',
      icon: Icons.school_rounded,
      color: Color(0xFF0E7490),
    ),

    // 🚪 students who stopped in the middle (principal calls them)
    _AdminModule(
      index: 15,
      title: 'Dropouts',
      subtitle: 'Who stopped, why, fees pending',
      icon: Icons.person_off_rounded,
      color: Color(0xFFE45757),
    ),
  ];

  // ENGAGE — screens for announcements, special days and rankings
  // (index 8 stays reserved for Student/User Control)
  static const List<_AdminModule> engageModules = [
    _AdminModule(
      index: 9,
      title: 'Posters & Reels',
      subtitle: 'Popup on the student home screen',
      icon: Icons.perm_media_rounded,
      color: Color(0xFFD6336C),
    ),
    _AdminModule(
      index: 10,
      title: 'Special Classes',
      subtitle: 'Rain day online • Principal class',
      icon: Icons.campaign_rounded,
      color: Color(0xFF7B2FF7),
    ),
    _AdminModule(
      index: 11,
      title: 'Leaderboard',
      subtitle: 'Best trainers, students & top rated',
      icon: Icons.emoji_events_rounded,
      color: Color(0xFFE3B21B),
    ),
    _AdminModule(
      index: 12,
      title: 'App Update',
      subtitle: '"New version available" for students',
      icon: Icons.system_update_rounded,
      color: Color(0xFF16A66A),
    ),
  ];

  // ============================================================
  // PAGES
  // 0-7  = management modules
  // 8    = Student/User Control
  // 9-11 = engage modules
  // ============================================================

  static const int pageCount =
      34; // 33 = Traffic, 32 = Admissions, 31 = One-by-one classes, 30 = Permissions & Leaves, 29 = Dashboard, 28 = My Attendance, 27 = Material Access, 26 = Attendance by Trainer, 25 = Course Completed, 24 = Trainer Promotions, // 23 = Speaking Clubs, 22 = Staff Accounts, 21 = Student Requests, 20 = Stage Messages, 19 = Study Material, 12 = App Update, 13 = Converted Students, 14 = Trainer Tests, 15 = Dropouts, 16 = Watch Live Classes, 17 = Promote Students, 18 = Hindi Stage Merge

  final List<Widget?> _pages = List<Widget?>.filled(pageCount, null);

  dynamic _lastDetailUser;

  // ============================================================
  // PAGE BUILDER
  // ============================================================

  Widget _pageAt(int index) {
    // 🗂 a screen of another dashboard (e.g. a student opened from a list) → friendly stop
    if (!AdminRole.canOpen(index)) return _notForThisDashboard();

    // ------------------------------------------------------------
    // INDEX 8 = STUDENT / USER CONTROL
    // ------------------------------------------------------------

    if (index == 8) {
      final user = AdminShellNavigation.detailUser.value;

      if (user != null) {
        if (!identical(_lastDetailUser, user)) {
          _pages[8] = AdminUserControlScreen(user: user);

          _lastDetailUser = user;
        }
      }

      // Safety fallback
      _pages[8] ??= const AdminDashboardScreen();

      return _pages[8]!;
    }

    // ------------------------------------------------------------
    // INDEX 0-7, 9-11 = NORMAL MODULES
    // ------------------------------------------------------------

    if (_pages[index] == null) {
      _pages[index] = _buildModule(index);
    }

    return _pages[index]!;
  }

  Widget _notForThisDashboard() => Center(
    child: Padding(
      padding: const EdgeInsets.all(30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.lock_outline_rounded,
            size: 46,
            color: secondaryText,
          ),
          const SizedBox(height: 10),
          Text(
            'Not part of the ${AdminRole.dashboardTitle} dashboard',
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w700,
              color: text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Ask the owner or a manager for this.',
            style: GoogleFonts.poppins(fontSize: 12, color: secondaryText),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: navy,
              foregroundColor: Colors.white,
            ),
            onPressed: () =>
                AdminShellNavigation.selectedIndex.value = AdminRole.homePage,
            child: const Text('Back to my dashboard'),
          ),
        ],
      ),
    ),
  );

  // ============================================================
  // LOGOUT
  // ============================================================

  void _logout() {
    AdminLive.reset(); // close live updates (next login opens a new one)
    GetStorage().erase();

    AdminBadges.stop();
    Get.offAll(() => const AdminLoginScreen());

    Get.snackbar(
      'Logged Out',
      'Successfully signed out of Admin Center.',
      backgroundColor: error,
      colorText: Colors.white,
      snackPosition: SnackPosition.BOTTOM,
      margin: const EdgeInsets.all(16),
      borderRadius: 12,
    );
  }

  // ============================================================
  // MODULE BUILDER
  // ============================================================

  Widget _buildModule(int index) {
    switch (index) {
      case 0:
        return const AdminDashboardScreen();

      // 🏠 dashboard (owner / manager first screen)
      case 29:
        return const AdminHomeDashboardScreen();

      case 1:
        return const AdminTestManageScreen();

      case 2:
        return const AdimeStudentAttdance_screen();

      case 3:
        return const AdminTeacherAttendanceScreen();

      case 4:
        return const AdminFeesManageScreen();

      case 5:
        return const AdminFeedbackScreen();

      // SECTION MERGE
      case 6:
        return const AdminSectionMergeScreen();

      // FEE VERIFICATION
      case 7:
        return const AdminFeeVerificationScreen();

      // ENGAGE
      case 9:
        return const AdminPromoScreen(embedded: true);

      case 10:
        return const AdminSpecialClassScreen(embedded: true);

      case 11:
        return const LeaderboardScreen(embedded: true, role: 'student');

      // 📲 "New version available" message for students
      case 12:
        return const AdminAppUpdateScreen(embedded: true);

      // 🔁 online ↔ offline for some days
      case 13:
        return const AdminModeChangesScreen(embedded: true);

      // ✍️ trainer tests waiting for approval
      case 14:
        return const AdminTestDraftsScreen(embedded: true);

      // 🚪 dropouts
      case 15:
        return const AdminDropoutsScreen(embedded: true);

      // 👀 watch live classes
      case 16:
        return const AdminLiveClassesScreen(embedded: true);

      // 🎓 promote a class to the next stage
      case 17:
        return const AdminPromoteScreen(embedded: true);

      // 🔀 Hindi stage merge
      case 18:
        return const AdminHindiStageMergeScreen();

      // 📚 study material PDFs
      case 19:
        return const AdminMaterialScreen();

      // 📨 messages to one stage / online / offline
      case 20:
        return const AdminStageMessageScreen();

      // 🙋 student → trainer → manager requests
      case 21:
        return const StageChatListScreen(
          side: ChatSide.staff,
          embedded: true,
        ); // 💬 replaces the request list

      // 👔 create trainer / manager accounts
      case 22:
        return const RegisterAccountScreen();

      // 🗣 speaking clubs — live status + club attendance
      case 23:
        return const AdminClubScreen();

      case 24:
        return const AdminPromotionRequestsScreen(embedded: true);

      case 25:
        return const AdminCourseCompletedScreen(embedded: true);

      // 📉 attendance by trainer
      case 26:
        return const AdminTrainerStudentAttendanceScreen(embedded: true);

      // 📚 open earlier stages' material
      case 27:
        return const AdminMaterialAccessScreen(embedded: true);

      // 🗂️ office staff attendance
      case 28:
        return const AdminMyAttendanceScreen(embedded: true);

      // 🕐 trainer permissions + 🌴 leaves
      case 30:
        return const AdminPermissionsScreen(embedded: true);

      // 👤 one-by-one (1on1) classes
      case 31:
        return const AdminOneToOneScreen(embedded: true);

      // 📝 admissions
      case 32:
        return const AdminAdmissionsScreen(embedded: true);

      // 🚦 traffic (online now + server load)
      case 33:
        return const AdminTrafficScreen(embedded: true);

      default:
        return const SizedBox.shrink();
    }
  }

  // ============================================================
  // NAVIGATION ITEM
  // ============================================================

  Widget _navItem(_AdminModule item) {
    final index = item.index;
    return Obx(() {
      final selected = AdminShellNavigation.selectedIndex.value == index;

      return Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: () {
              AdminBadges.opened(index);
              AdminShellNavigation.selectModule(index);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
              decoration: BoxDecoration(
                color: selected ? navy : Colors.transparent,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Row(
                children: [
                  Container(
                    width: 37,
                    height: 37,
                    decoration: BoxDecoration(
                      color: selected
                          ? Colors.white.withValues(alpha: .13)
                          : item.color.withValues(alpha: .10),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      item.icon,
                      size: 19,
                      color: selected ? Colors.white : item.color,
                    ),
                  ),

                  const SizedBox(width: 10),

                  Expanded(
                    child: Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        color: selected ? Colors.white : text,
                        fontSize: 12.5,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w600,
                      ),
                    ),
                  ),

                  // 🔴 something waits for the admin here
                  if (AdminBadges.of(index) > 0)
                    Container(
                      constraints: const BoxConstraints(minWidth: 22),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: selected ? Colors.white : error,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        AdminBadges.of(index) > 99
                            ? '99+'
                            : '${AdminBadges.of(index)}',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(
                          color: selected ? error : Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }

  Widget _groupTitle(
    String title, {
    EdgeInsets padding = const EdgeInsets.fromLTRB(10, 14, 10, 9),
  }) {
    return Padding(
      padding: padding,
      child: Text(
        title,
        style: GoogleFonts.poppins(
          color: secondaryText,
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
        ),
      ),
    );
  }

  // ============================================================
  // SYSTEM STATUS
  // ============================================================

  Widget _status() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: softSurface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: success,
              shape: BoxShape.circle,
            ),
          ),

          const SizedBox(width: 8),

          Text(
            'System live',
            style: GoogleFonts.poppins(
              color: text,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // LOGOUT BUTTON
  // ============================================================

  Widget _logoutButton() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _logout,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: error.withValues(alpha: .07),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: error.withValues(alpha: .16)),
          ),
          child: Row(
            children: [
              const Icon(Icons.logout_rounded, color: error, size: 18),

              const SizedBox(width: 10),

              Text(
                'Logout',
                style: GoogleFonts.poppins(
                  color: error,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // DESKTOP SIDEBAR
  // ============================================================

  // 🗂 only the screens of THIS dashboard (owner / manager = all)
  List<_AdminModule> _visible(List<_AdminModule> list) =>
      list.where((m) => AdminRole.canOpen(m.index)).toList();

  String get _menuTitle => AdminRole.isOwnerOrManager
      ? 'MANAGEMENT'
      : '${AdminRole.dashboardTitle.toUpperCase()} DASHBOARD';

  /// "💰 Accounts dashboard" card at the top of the menu (office accounts)
  Widget _dashboardCard() {
    if (AdminRole.isOwnerOrManager) return const SizedBox.shrink();
    final c = AdminRole.isAccountant
        ? const Color(0xFF16A66A)
        : const Color(0xFFD6336C);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.withOpacity(0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.withOpacity(0.25)),
      ),
      child: Row(
        children: [
          Icon(
            AdminRole.isAccountant
                ? Icons.account_balance_wallet_rounded
                : Icons.verified_rounded,
            color: c,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${AdminRole.dashboardTitle} dashboard',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: text,
                  ),
                ),
                Text(
                  AdminRole.dashboardSubtitle,
                  style: GoogleFonts.poppins(
                    fontSize: 10.5,
                    color: secondaryText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sidebar() {
    return Container(
      width: 252,
      decoration: const BoxDecoration(
        color: surface,
        border: Border(right: BorderSide(color: border)),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          children: [
            const SizedBox(height: 12),
            _dashboardCard(),

            // ----------------------------------------------------
            // MANAGEMENT TITLE
            // ----------------------------------------------------
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 9),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _menuTitle,
                  style: GoogleFonts.poppins(
                    color: secondaryText,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
            ),

            // ----------------------------------------------------
            // NAVIGATION
            // ----------------------------------------------------
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final m in _visible(modules)) _navItem(m),
                  if (_visible(engageModules).isNotEmpty)
                    _groupTitle(
                      AdminRole.isOwnerOrManager ? 'ENGAGE' : 'CONTENT',
                    ),
                  for (final m in _visible(engageModules)) _navItem(m),
                ],
              ),
            ),

            // ----------------------------------------------------
            // STATUS
            // ----------------------------------------------------
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: _status(),
            ),

            // ----------------------------------------------------
            // LOGOUT
            // ----------------------------------------------------
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 18),
              child: _logoutButton(),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // MOBILE / TABLET DRAWER
  // ============================================================

  Widget _drawer() {
    return Drawer(
      width: 286,
      backgroundColor: surface,
      child: SafeArea(
        child: Column(
          children: [
            // ----------------------------------------------------
            // TITLE + CLOSE BUTTON
            // ----------------------------------------------------
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 20, 10, 18),
              child: Row(
                children: [
                  const Spacer(),

                  IconButton(
                    onPressed: AdminShellNavigation.closeDrawer,
                    icon: const Icon(Icons.close_rounded, color: secondaryText),
                  ),
                ],
              ),
            ),

            const Divider(height: 1, color: border),
            _dashboardCard(),

            // ----------------------------------------------------
            // NAVIGATION
            // ----------------------------------------------------
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 18, 12, 10),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                    child: Text(
                      _menuTitle,
                      style: GoogleFonts.poppins(
                        color: secondaryText,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ),

                  for (final m in _visible(modules)) _navItem(m),
                  if (_visible(engageModules).isNotEmpty)
                    _groupTitle(
                      AdminRole.isOwnerOrManager ? 'ENGAGE' : 'CONTENT',
                    ),
                  for (final m in _visible(engageModules)) _navItem(m),
                ],
              ),
            ),

            // ----------------------------------------------------
            // STATUS
            // ----------------------------------------------------
            Padding(padding: const EdgeInsets.all(12), child: _status()),

            // ----------------------------------------------------
            // LOGOUT
            // ----------------------------------------------------
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 18),
              child: _logoutButton(),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: AdminShellNavigation.scaffoldKey,
      backgroundColor: background,

      // Drawer navigation is for mobile/tablet only.
      // Desktop/web uses the permanent sidebar.
      drawer: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 1000) {
            return const SizedBox.shrink();
          }

          return _drawer();
        },
      ),

      body: LayoutBuilder(
        builder: (context, constraints) {
          final desktop = constraints.maxWidth >= 1000;

          return Row(
            children: [
              if (desktop) _sidebar(),

              Expanded(
                child: Obx(
                  () => IndexedStack(
                    index: AdminShellNavigation.selectedIndex.value,

                    children: List<Widget>.generate(pageCount, (i) {
                      if (i == AdminShellNavigation.selectedIndex.value) {
                        return _pageAt(i);
                      }

                      return _pages[i] ?? const SizedBox.shrink();
                    }),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ================================================================
// ADMIN MODULE MODEL
// ================================================================

class _AdminModule {
  final int index; // page index in the IndexedStack
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;

  const _AdminModule({
    required this.index,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
  });
}
