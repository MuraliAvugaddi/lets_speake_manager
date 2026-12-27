import 'package:get_storage/get_storage.dart';

// =========================================================================
// 🗂 WHO IS LOGGED IN → WHICH DASHBOARD
//
//   admin / manager  → 👔 Owner & Manager dashboard (everything, as before)
//   accountant       → 💰 Accounts dashboard   (Fee Verification + Fees & monthly report)
//   quality          → ✅ Quality Check dashboard (Posters & Reels, Study Material,
//                                               Stage Messages = notifications to students)
//
// The server checks the same rules, so even a typed web address can't open
// another dashboard's data.
// =========================================================================
class AdminRole {
  AdminRole._();

  static const panelRoles = ['admin', 'manager', 'mentor', 'accountant', 'quality'];

  /// role of the logged-in account ("admin", "manager", "accountant", "quality")
  static String get role {
    final user = GetStorage().read('user');
    return user is Map ? (user['role'] ?? '').toString().toLowerCase() : '';
  }

  /// 🧑‍🏫 a mentor has the same screens as a manager
  static bool get isOwnerOrManager => role == 'admin' || role == 'manager' || role == 'mentor';
  static bool get isMentor => role == 'mentor';
  static bool get isAccountant => role == 'accountant';
  static bool get isQuality => role == 'quality';

  /// may this account log in to the admin panel at all?
  static bool canOpenPanel(String r) => panelRoles.contains(r.toLowerCase());

  /// page indexes this account may open (null = all)
  ///   4 = Fees (status, reminders, month report) · 7 = Fee Verification
  ///   9 = Posters & Reels · 19 = Study Material · 20 = Stage Messages
  static Set<int>? get allowedPages {
    if (isAccountant) return const {7, 4, 28}; // 28 = My Attendance (29 Dashboard = owner / manager only)
    if (isQuality) return const {9, 19, 20, 28};
    return null;
  }

  static bool canOpen(int index) => allowedPages == null || allowedPages!.contains(index);

  /// first screen after login
  static int get homePage {
    if (isAccountant) return 7;
    if (isQuality) return 9;
    return 29; // 🏠 Dashboard
  }

  /// dashboard name shown at the top of the menu
  static String get dashboardTitle {
    if (isAccountant) return 'Accounts';
    if (isQuality) return 'Quality Check';
    return role == 'manager' ? 'Manager' : (role == 'mentor' ? 'Mentor' : 'Owner');
  }

  static String get dashboardSubtitle {
    if (isAccountant) return 'Fees • verification • monthly report';
    if (isQuality) return 'Reels • material • notifications';
    return 'Full control';
  }
}
