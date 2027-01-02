import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:lets_speake_manager/Api/ApiendPoints.dart';
import 'package:lets_speake_manager/Api/api_headers.dart';
import 'package:lets_speake_manager/Navigation/AdminShellNavigation.dart';
import 'package:lets_speake_manager/Api/stream_names.dart'; // 🧩 A → Stream E1

class RegisterAccountScreen extends StatefulWidget {
  const RegisterAccountScreen({super.key});

  @override
  State<RegisterAccountScreen> createState() => _RegisterAccountScreenState();
}

class _RegisterAccountScreenState extends State<RegisterAccountScreen> {
  static const Color navy = Color(0xFF155A88);
  static const Color deepNavy = Color(0xFF0E466D);
  static const Color blue = Color(0xFF2C6F9F);
  static const Color teal = Color(0xFF28C2C2);
  static const Color yellow = Color(0xFFF7DF55);

  static const Color background = Color(0xFFE8F2F8);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color softSurface = Color(0xFFF4F9FC);
  static const Color border = Color(0xFFD5E5EE);
  static const Color textColor = Color(0xFF173A52);
  static const Color secondaryText = Color(0xFF678196);
  static const Color success = Color(0xFF16A66A);
  static const Color error = Color(0xFFE45757);
  static const Color warning = Color(0xFFF2B84B);

  final nameController = TextEditingController();
  final phoneController = TextEditingController();
  final passwordController = TextEditingController();

  String selectedRole = "teacher";
  String selectedMode = "online";
  String selectedLanguage = "English";
  String selectedStage = "stage1";
  String selectedSection = "A";
  // "class" = normal batch trainer, "club" = 🗣 speaking-club trainer
  String selectedTrainerType = "class";

  bool isLoading = false;
  bool isFetchingStaff = true;
  bool obscurePassword = true;

  List<dynamic> registeredStaffList = [];

  final List<String> allStages = [
    "stage1",
    "stage2",
    "stage3",
    "stage4",
    "stage5",
    "stage6",
    "stage7",
  ];
  final List<String> allSections = ["A", "B", "C", "D", "E", "None"];
  final box = GetStorage();

  @override
  void initState() {
    super.initState();
    fetchRegisteredStaff();
  }

  @override
  void dispose() {
    nameController.dispose();
    phoneController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  void _goBack() {
    if (Navigator.of(context).canPop()) {
      Get.back();
      return;
    }

    // If this screen is the shell's first route, open the admin drawer.
    AdminShellNavigation.openDrawer();
  }

  Future<void> fetchRegisteredStaff() async {
    if (!mounted) return;
    setState(() => isFetchingStaff = true);

    try {
      final response = await http.get(
        Uri.parse("${ApiEndpoints.baseUrl}/admin/teachers"),
        headers: ApiHeaders.auth(),
      );

      if (!mounted) return;
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        setState(() {
          registeredStaffList = data['teachers'] ?? [];
          isFetchingStaff = false;
        });
      } else {
        debugPrint(
          "Fetch staff failed: ${response.statusCode} ${response.body}",
        );
        setState(() => isFetchingStaff = false);
      }
    } catch (e) {
      debugPrint("Fetch staff error: $e");
      if (mounted) setState(() => isFetchingStaff = false);
    }
  }

  Future<void> registerAccount() async {
    final name = nameController.text.trim();
    final phone = phoneController.text.trim();
    final password = passwordController.text.trim();

    if (name.isEmpty || phone.isEmpty || password.isEmpty) {
      _message(
        "Required fields",
        "Please enter name, phone number and password.",
        error: true,
      );
      return;
    }

    // manager + 🗂 office accounts (accountant / quality) have no teaching assignment
    final bool isManager = selectedRole != "teacher";
    // Existing business rule: Hindi is online-only and has no section.
    final bool isClub = !isManager && selectedTrainerType == "club";
    final bool isOne = !isManager && selectedTrainerType == "one"; // 👤 1on1 trainer
    final String finalMode = (!isManager && (selectedLanguage == "Hindi" || isClub || isOne))
        ? "online"
        : selectedMode;
    final String finalSection = isClub
        ? "Club"
        : isOne
        ? "OneToOne"
        : (!isManager && finalMode == "online" && selectedLanguage == "English")
            ? selectedSection
            : "None";
    final String digits = phone.replaceAll(RegExp(r'\D'), '');
    final String phone10 = digits.length > 10 ? digits.substring(digits.length - 10) : digits;
    if (phone10.length != 10) {
      _message("Phone number", "Enter a valid 10-digit phone number.", error: true);
      return;
    }
    if (password.length < 6) {
      _message("Password", "Password must be at least 6 characters.", error: true);
      return;
    }

    // Staff accounts can only be created with an admin/manager login token.
    if ((ApiHeaders.token ?? '').isEmpty) {
      _message(
        "Session expired",
        "Please log out and log in again, then create the account.",
        error: true,
      );
      return;
    }

    if (!mounted) return;
    setState(() => isLoading = true);

    try {
      final response = await http.post(
        Uri.parse(ApiEndpoints.register),
        headers: ApiHeaders.json(),
        body: jsonEncode({
          "name": name,
          "phone": phone10,
          "password": password,
          "mode": finalMode,
          "role": selectedRole,
          "language": isManager ? "English" : selectedLanguage,
          "teacherStage": isManager ? "stage1" : selectedStage,
          "teacherSection": finalSection,
        }),
      ).timeout(const Duration(seconds: 25));

      Map data = {};
      try {
        final d = jsonDecode(response.body);
        if (d is Map) data = d;
      } catch (_) {}

      if (response.statusCode == 401 || response.statusCode == 403) {
        _message(
          "Not allowed",
          data['message']?.toString() ?? "Your login expired. Please log out and log in again.",
          error: true,
        );
        return;
      }

      if (response.statusCode == 201 || response.statusCode == 200) {
        _message(
          "Account created",
          selectedRole == "teacher"
              ? (isClub
                  ? "Club trainer account registered for $selectedLanguage ${selectedStage.replaceAll('stage', 'Stage ')} club."
                  : "Trainer account registered successfully.")
              : {
                    "accountant": "Accountant account created — it opens the Accounts dashboard (fees only).",
                    "quality": "Quality Check account created — it opens reels, study material and messages.",
                    "mentor": "Mentor account created — she sees everything a manager sees.",
                  }[selectedRole] ??
                  "Manager account registered successfully.",
        );

        nameController.clear();
        phoneController.clear();
        passwordController.clear();

        if (mounted) {
          setState(() {
            selectedRole = "teacher";
            selectedMode = "online";
            selectedLanguage = "English";
            selectedStage = "stage1";
            selectedSection = "A";
            selectedTrainerType = "class";
          });
        }

        await fetchRegisteredStaff();
      } else {
        _message(
          "Registration failed",
          data['message']?.toString() ?? "Registration failed.",
          error: true,
        );
      }
    } catch (e) {
      debugPrint("Register account error: $e");
      _message(
        "Connection error",
        "Could not connect to the server.",
        error: true,
      );
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> deleteStaff(String staffId) async {
    try {
      final response = await http.delete(
        Uri.parse("${ApiEndpoints.users}/$staffId"),
        headers: ApiHeaders.auth(),
      );

      if (response.statusCode == 200) {
        _message("Deleted", "Staff member removed successfully.");
        await fetchRegisteredStaff();
      } else {
        String msg = "Could not delete this staff member.";
        try {
          final body = jsonDecode(response.body);
          if (body is Map && body['message'] != null)
            msg = body['message'].toString();
        } catch (_) {}
        _message("Delete failed", msg, error: true);
      }
    } catch (e) {
      debugPrint("Delete staff error: $e");
      _message(
        "Connection error",
        "Could not connect to the server.",
        error: true,
      );
    }
  }

  void _message(String title, String message, {bool error = false}) {
    Get.snackbar(
      title,
      message,
      snackPosition: SnackPosition.BOTTOM,
      margin: const EdgeInsets.all(14),
      borderRadius: 12,
      backgroundColor: error ? _RegisterAccountScreenState.error : success,
      colorText: Colors.white,
      duration: const Duration(seconds: 3),
    );
  }

  void _confirmDelete(String staffId, String staffName) {
    Get.dialog(
      Dialog(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 410),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: error.withOpacity(.10),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.delete_outline_rounded, color: error),
                ),
                const SizedBox(height: 13),
                Text(
                  "Delete staff account?",
                  style: GoogleFonts.poppins(
                    color: textColor,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  "Remove $staffName from the registered staff list?",
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    color: secondaryText,
                    fontSize: 11.5,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Get.back(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: textColor,
                          side: const BorderSide(color: border),
                          minimumSize: const Size.fromHeight(44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        child: const Text("Cancel"),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          Get.back();
                          deleteStaff(staffId);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: error,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          minimumSize: const Size.fromHeight(44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        child: const Text("Delete"),
                      ),
                    ),
                  ],
                ),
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

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        toolbarHeight: isWeb ? 70 : 60,
        leading: IconButton(
          tooltip: "Go back",
          onPressed: _goBack,
          icon: const Icon(Icons.arrow_back_rounded, color: textColor),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [deepNavy, blue]),
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(
                Icons.person_add_alt_1_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "Trainer Registration",
                  style: GoogleFonts.poppins(
                    color: textColor,
                    fontSize: isWeb ? 18 : 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (isWeb)
                  Text(
                    "Create accounts and manage registered staff",
                    style: GoogleFonts.poppins(
                      color: secondaryText,
                      fontSize: 10,
                    ),
                  ),
              ],
            ),
          ],
        ),
        actions: [
          if (isWeb)
            Padding(
              padding: const EdgeInsets.only(right: 18),
              child: _headerCount(),
            ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final content = isWeb ? _webLayout() : _mobileLayout();

            return SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.only(bottom: isWeb ? 28 : 20),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 1380,
                    minWidth: isWeb ? 0 : constraints.maxWidth,
                  ),
                  child: content,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _webLayout() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 390, child: _registrationPanel()),
          const SizedBox(width: 16),
          Expanded(child: _directoryPanel()),
        ],
      ),
    );
  }

  Widget _mobileLayout() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
      child: Column(
        children: [
          _registrationPanel(),
          const SizedBox(height: 14),
          _directoryPanel(),
        ],
      ),
    );
  }

  Widget _registrationPanel() {
    final isHindi = selectedLanguage == "Hindi";
    final isClub = selectedTrainerType == "club";
    final isOne = selectedTrainerType == "one"; // 👤 1on1 trainer
    final isEnglishOnline =
        !isClub && !isOne && selectedLanguage == "English" && selectedMode == "online";

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _panelHeader(
            Icons.person_add_alt_1_rounded,
            "Create account",
            "Set the login and teaching assignment.",
          ),
          const SizedBox(height: 16),
          _label("Account type"),
          const SizedBox(height: 7),
          Row(
            children: [
              Expanded(
                child: _choice(
                  title: "Trainer",
                  subtitle: "Teacher",
                  icon: Icons.school_rounded,
                  selected: selectedRole == "teacher",
                  onTap: () => setState(() => selectedRole = "teacher"),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _choice(
                  title: "Manager",
                  subtitle: "Management",
                  icon: Icons.manage_accounts_rounded,
                  selected: selectedRole == "manager",
                  onTap: () => setState(() => selectedRole = "manager"),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // 🗂 office dashboards
          Row(
            children: [
              Expanded(
                child: _choice(
                  title: "Accountant",
                  subtitle: "Fees only",
                  icon: Icons.account_balance_wallet_rounded,
                  selected: selectedRole == "accountant",
                  onTap: () => setState(() => selectedRole = "accountant"),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _choice(
                  title: "Quality check",
                  subtitle: "Reels • material",
                  icon: Icons.verified_rounded,
                  selected: selectedRole == "quality",
                  onTap: () => setState(() => selectedRole = "quality"),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // 🧑‍🏫 mentor = all manager screens
          Row(
            children: [
              Expanded(
                child: _choice(
                  title: "Mentor",
                  subtitle: "Same as manager",
                  icon: Icons.psychology_alt_rounded,
                  selected: selectedRole == "mentor",
                  onTap: () => setState(() => selectedRole = "mentor"),
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(child: SizedBox()),
            ],
          ),
          const SizedBox(height: 14),
          _textField(
            nameController,
            "Full name",
            "Enter name",
            Icons.person_outline_rounded,
          ),
          const SizedBox(height: 10),
          _textField(
            phoneController,
            "Phone / Login ID",
            "Enter phone number",
            Icons.phone_outlined,
            keyboardType: TextInputType.phone,
          ),
          const SizedBox(height: 10),
          _textField(
            passwordController,
            "Password",
            "Create password",
            Icons.lock_outline_rounded,
            obscureText: obscurePassword,
            suffixIcon: IconButton(
              onPressed: () =>
                  setState(() => obscurePassword = !obscurePassword),
              icon: Icon(
                obscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: secondaryText,
                size: 18,
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (selectedRole == "accountant" || selectedRole == "quality") ...[
            _sectionDivider("Dashboard"),
            const SizedBox(height: 11),
            _info(
              selectedRole == "accountant" ? Icons.account_balance_wallet_rounded : Icons.verified_rounded,
              selectedRole == "accountant"
                  ? "Logs in to this admin app and sees ONLY: Fee Verification and Fees (status, reminders, monthly report). Can't open students, classes or settings."
                  : "Logs in to this admin app and sees ONLY: Posters & Reels, Study Material and Stage Messages (notifications to students). Can't open fees, students or classes.",
              teal,
            ),
          ] else if (selectedRole == "mentor") ...[
            _sectionDivider("Dashboard"),
            const SizedBox(height: 11),
            _info(
              Icons.psychology_alt_rounded,
              "The mentor logs in to this admin app and sees EVERYTHING a manager sees: students, attendance, live classes, merges, chats, tests, fees … (only the owner can make another owner).",
              teal,
            ),
          ] else if (selectedRole == "manager") ...[
            _sectionDivider("Manager for"),
            const SizedBox(height: 11),
            _dropdown(
              label: "Students",
              value: selectedMode,
              icon: selectedMode == "online" ? Icons.wifi_rounded : Icons.location_on_outlined,
              items: const ["online", "offline"],
              display: (v) => v == "online" ? "Online students" : "Offline students",
              onChanged: (value) {
                if (value != null) setState(() => selectedMode = value);
              },
            ),
            Padding(
              padding: const EdgeInsets.only(top: 9),
              child: _info(
                Icons.info_outline_rounded,
                "The manager logs in to this admin app. Student requests of these students go to this manager.",
                teal,
              ),
            ),
          ] else ...[
          _sectionDivider("Teaching assignment"),
          const SizedBox(height: 11),
          _dropdown(
            label: "Trainer type",
            value: selectedTrainerType,
            icon: isClub ? Icons.forum_rounded : isOne ? Icons.person_pin_rounded : Icons.co_present_outlined,
            items: const ["class", "club", "one"],
            display: (v) => v == "club"
                ? "Club trainer (speaking club)"
                : v == "one"
                ? "1on1 trainer (one-by-one)"
                : "Class trainer (batch)",
            onChanged: (value) {
              if (value == null) return;
              setState(() {
                selectedTrainerType = value;
                if (value == "club") {
                  selectedMode = "online";
                  if (!allStages.take(7).contains(selectedStage)) selectedStage = "stage1";
                }
                if (value == "one") selectedMode = "online";
              });
            },
          ),
          const SizedBox(height: 9),
          _dropdown(
            label: "Language",
            value: selectedLanguage,
            icon: Icons.translate_rounded,
            items: const ["English", "Hindi"],
            display: (v) => v,
            onChanged: (value) {
              if (value == null) return;
              setState(() {
                selectedLanguage = value;
                if (value == "Hindi") {
                  selectedMode = "online";
                  selectedSection = "None";
                } else if (selectedSection == "None") {
                  selectedSection = "A";
                }
              });
            },
          ),
          if (!isHindi && !isClub && !isOne) ...[
            const SizedBox(height: 9),
            _dropdown(
              label: "Mode",
              value: selectedMode,
              icon: selectedMode == "online"
                  ? Icons.wifi_rounded
                  : Icons.location_on_outlined,
              items: const ["online", "offline"],
              display: (v) => v == "online" ? "Online" : "Offline",
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  selectedMode = value;
                  selectedSection = value == "offline" ? "None" : "A";
                });
              },
            ),
          ],
          if (!isOne) const SizedBox(height: 9),
          if (!isOne) _dropdown(
            label: "Stage",
            value: selectedStage,
            icon: Icons.layers_outlined,
            items: isClub ? allStages.take(7).toList() : allStages, // 🗣 clubs: Stage 1–7
            display: (v) => v.toUpperCase(),
            onChanged: (value) {
              if (value != null) setState(() => selectedStage = value);
            },
          ),
          if (isEnglishOnline) ...[
            const SizedBox(height: 9),
            _dropdown(
              label: "Stream",
              value: selectedSection,
              icon: Icons.groups_outlined,
              items: allSections,
              display: (v) => v == "None" ? "No stream" : "${StreamNames.of(v)}",
              onChanged: (value) {
                if (value != null) setState(() => selectedSection = value);
              },
            ),
          ],
          if (isOne)
            Padding(
              padding: const EdgeInsets.only(top: 9),
              child: _info(
                Icons.person_pin_rounded,
                "1on1 trainer: always online. Students of any $selectedLanguage stage, one at a time, each at his own time. Give students to this trainer in 'One-by-one classes'.",
                teal,
              ),
            )
          else if (isClub)
            Padding(
              padding: const EdgeInsets.only(top: 9),
              child: _info(
                Icons.forum_rounded,
                "Runs the $selectedLanguage Club ${selectedStage.replaceAll('stage', 'Stage ')}. Only students given club access (by their trainer or the admin) can join — any section, online or offline. The club opens only when this trainer goes live, in club hours.",
                teal,
              ),
            )
          else if (isHindi)
            Padding(
              padding: const EdgeInsets.only(top: 9),
              child: _info(
                Icons.wifi_rounded,
                "Hindi is automatically Online. Stream is not required.",
                teal,
              ),
            ),
          ],
          const SizedBox(height: 15),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              onPressed: isLoading ? null : registerAccount,
              style: ElevatedButton.styleFrom(
                backgroundColor: navy,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              icon: isLoading
                  ? const SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.add_rounded, size: 19),
              label: Text(
                isLoading ? "Creating..." : "Create account",
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _directoryPanel() {
    return _card(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _panelHeader(
            Icons.groups_rounded,
            "Registered staff",
            "Grouped by language → mode → stage. Managers are separate.",
            trailing: _headerCount(),
          ),
          const SizedBox(height: 14),
          if (isFetchingStaff)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 70),
              child: Center(
                child: CircularProgressIndicator(color: navy, strokeWidth: 2.2),
              ),
            )
          else if (registeredStaffList.isEmpty)
            _emptyState()
          else
            _buildGroupedDirectory(),
        ],
      ),
    );
  }

  Widget _buildGroupedDirectory() {
    final grouped = <String, List<dynamic>>{};

    for (final staff in registeredStaffList) {
      final role = (staff['role'] ?? 'teacher').toString().toLowerCase();

      if (role == "manager") {
        grouped.putIfAbsent("MANAGERS", () => []).add(staff);
        continue;
      }
      if (role == "mentor") {
        grouped.putIfAbsent("MENTORS", () => []).add(staff);
        continue;
      }
      if (role == "accountant" || role == "quality") {
        grouped.putIfAbsent("ACCOUNTS & QUALITY CHECK", () => []).add(staff);
        continue;
      }

      final language = (staff['language'] ?? 'English')
          .toString()
          .trim()
          .toLowerCase();
      final mode = (staff['mode'] ?? 'online').toString().trim().toLowerCase();
      final stage = (staff['teacherStage'] ?? 'stage1')
          .toString()
          .trim()
          .toLowerCase();

      final languageName = language == "hindi" ? "Hindi" : "English";
      final modeName = mode == "offline" ? "Offline" : "Online";
      final stageName = stage.replaceFirst("stage", "Stage ");
      final key = "$languageName • $modeName • $stageName";

      grouped.putIfAbsent(key, () => []).add(staff);
    }

    final keys = grouped.keys.toList()
      ..sort((a, b) {
        if (a == "MANAGERS") return -1;
        if (b == "MANAGERS") return 1;
        if (a == "MENTORS") return -1;
        if (b == "MENTORS") return 1;
        if (a == "ACCOUNTS & QUALITY CHECK") return -1;
        if (b == "ACCOUNTS & QUALITY CHECK") return 1;
        return a.compareTo(b);
      });

    return Column(
      children: [
        for (int i = 0; i < keys.length; i++) ...[
          _groupSection(
            title: keys[i],
            staff: grouped[keys[i]]!,
            isManagerGroup: keys[i] == "MANAGERS" || keys[i] == "MENTORS" || keys[i] == "ACCOUNTS & QUALITY CHECK",
          ),
          if (i != keys.length - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _groupSection({
    required String title,
    required List<dynamic> staff,
    required bool isManagerGroup,
  }) {
    final Color groupColor = isManagerGroup ? teal : navy;
    final parts = title.split(" • ");

    return Container(
      decoration: BoxDecoration(
        color: softSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 9),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: groupColor.withOpacity(.10),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    isManagerGroup
                        ? Icons.manage_accounts_rounded
                        : (parts.length > 1 && parts[1] == "Online"
                              ? Icons.wifi_rounded
                              : Icons.location_on_outlined),
                    color: groupColor,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: GoogleFonts.poppins(
                          color: textColor,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (!isManagerGroup)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Wrap(
                            spacing: 5,
                            children: [
                              _badge(parts[0], navy),
                              _badge(
                                parts.length > 1 ? parts[1] : "",
                                parts.length > 1 && parts[1] == "Online"
                                    ? teal
                                    : warning,
                              ),
                              if (parts.length > 2)
                                _badge(parts[2], secondaryText),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                _countBadge(staff.length),
              ],
            ),
          ),
          const Divider(height: 1, color: border),
          ...staff.map((staff) => _staffRow(staff)),
        ],
      ),
    );
  }


  // ✏️ EDIT TRAINER / MANAGER — name, phone (= login username), new password,
  //    and for trainers: language, online/offline, stage, section
  Future<void> _openEditStaff(dynamic staff) async {
    final String id = (staff['_id'] ?? staff['id'] ?? '').toString();
    final String editRole = (staff['role'] ?? '').toString().toLowerCase();
    final bool isManager = editRole != 'teacher'; // manager / accountant / quality: no teaching fields
    final nameC = TextEditingController(text: (staff['name'] ?? '').toString());
    final phoneC = TextEditingController(
      text: (staff['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^(91|0)(?=\d{10}$)'), ''),
    );
    final passC = TextEditingController();
    String language = (staff['language'] ?? 'English').toString();
    String mode = (staff['mode'] ?? 'online').toString().toLowerCase();
    String stage = (staff['teacherStage'] ?? 'stage1').toString();
    String section = (staff['teacherSection'] ?? 'A').toString();
    String trainerType = section.toLowerCase() == 'club'
        ? 'club'
        : section.toLowerCase() == 'onetoone'
        ? 'one' // 👤 1on1 trainer
        : 'class';
    if (!['English', 'Hindi'].contains(language)) language = 'English';
    if (!['online', 'offline'].contains(mode)) mode = 'online';
    if (!allStages.contains(stage)) stage = 'stage1';
    if (!allSections.contains(section) || section == 'None') section = 'A';
    // 🔁 two shifts (same stage): morning in one mode, afternoon in the other
    final ts = staff['twoShift'] is Map ? Map<String, dynamic>.from(staff['twoShift']) : <String, dynamic>{};
    bool twoShift = ts['on'] == true;
    String twoMorning = ts['morning'] == 'offline' ? 'offline' : 'online';
    if (twoShift && allSections.contains('${ts['section']}') && ts['section'] != 'None') section = '${ts['section']}';
    bool saving = false;
    bool hidePass = true;
    String? err;

    InputDecoration deco(String label, IconData icon) => InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, size: 19, color: navy),
          filled: true,
          fillColor: softSurface,
          isDense: true,
          labelStyle: GoogleFonts.poppins(fontSize: 12, color: secondaryText),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: border)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: border)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: navy, width: 1.3)),
        );

    Widget pills(List<String> items, String value, String Function(String) label, void Function(String) onTap) => Wrap(
          spacing: 6,
          runSpacing: 6,
          children: items.map((e) {
            final sel = e == value;
            return ChoiceChip(
              label: Text(label(e)),
              selected: sel,
              showCheckmark: false,
              labelStyle: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w700, color: sel ? Colors.white : textColor),
              selectedColor: navy,
              backgroundColor: softSurface,
              side: BorderSide(color: sel ? navy : border),
              onSelected: (_) => onTap(e),
            );
          }).toList(),
        );

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final bool club = trainerType == 'club';
          final bool one = trainerType == 'one'; // 👤 1on1 trainer: online, no stage / stream
          final bool canTwoShift = !isManager && !club && !one && language == 'English';
          final bool twoOn = canTwoShift && twoShift;
          final bool showSection = !isManager && !club && !one && language == 'English' && (mode == 'online' || twoOn);
          final String twoAfternoon = twoMorning == 'online' ? 'offline' : 'online';
          String modeName(String m) => m == 'online' ? 'Online ${StreamNames.short(section)}' : 'Offline';

          Future<void> save() async {
            final name = nameC.text.trim();
            final phone = phoneC.text.replaceAll(RegExp(r'\D'), '');
            final pass = passC.text.trim();
            if (name.length < 2) return setSheet(() => err = 'Enter the name');
            if (phone.length != 10) return setSheet(() => err = 'Enter a valid 10-digit phone number');
            if (pass.isNotEmpty && pass.length < 6) return setSheet(() => err = 'Password must be at least 6 characters');
            setSheet(() {
              saving = true;
              err = null;
            });
            try {
              final body = <String, dynamic>{
                'name': name,
                'phone': phone,
                if (pass.isNotEmpty) 'password': pass,
                if (!isManager) ...{
                  'language': language,
                  'mode': (language == 'Hindi' || club || one) ? 'online' : mode,
                  'teacherStage': stage,
                  'teacherSection': club ? 'Club' : one ? 'OneToOne' : (showSection ? section : 'None'),
                  // 🔁 server switches online ↔ offline at 12:00 noon by itself
                  'twoShift': twoOn
                      ? {'on': true, 'morning': twoMorning, 'section': section}
                      : {'on': false},
                },
              };
              final res = await http
                  .put(Uri.parse("${ApiEndpoints.baseUrl}/admin/staff/$id"),
                      headers: ApiHeaders.json(), body: jsonEncode(body))
                  .timeout(const Duration(seconds: 20));
              final data = jsonDecode(res.body);
              if (res.statusCode == 200) {
                if (Navigator.of(sheetCtx).canPop()) Navigator.of(sheetCtx).pop();
                _message(
                  "Saved",
                  pass.isNotEmpty
                      ? "${data['message'] ?? 'Updated'}\nThey must log in again with the new password."
                      : (data['message'] ?? 'Updated').toString(),
                );
                await fetchRegisteredStaff();
                return;
              }
              setSheet(() {
                saving = false;
                err = (data['message'] ?? 'Could not save').toString();
              });
            } catch (_) {
              setSheet(() {
                saving = false;
                err = 'Could not connect to the server.';
              });
            }
          }

          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: Container(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .9),
              decoration: const BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(color: border, borderRadius: BorderRadius.circular(4)),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                          {'manager': 'Edit manager', 'mentor': 'Edit mentor', 'accountant': 'Edit accountant', 'quality': 'Edit quality check'}[editRole] ??
                              'Edit trainer',
                          style: GoogleFonts.poppins(fontSize: 17, fontWeight: FontWeight.w800, color: textColor)),
                      Text('Phone number is the login username',
                          style: GoogleFonts.poppins(fontSize: 11, color: secondaryText)),
                      const SizedBox(height: 14),
                      TextField(
                        controller: nameC,
                        textCapitalization: TextCapitalization.words,
                        style: GoogleFonts.poppins(fontSize: 13),
                        decoration: deco('Full name', Icons.person_outline_rounded),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: phoneC,
                        keyboardType: TextInputType.phone,
                        maxLength: 10,
                        style: GoogleFonts.poppins(fontSize: 13),
                        decoration: deco('Phone (login username)', Icons.phone_outlined).copyWith(counterText: ''),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: passC,
                        obscureText: hidePass,
                        style: GoogleFonts.poppins(fontSize: 13),
                        decoration: deco('New password (leave empty to keep)', Icons.lock_outline_rounded).copyWith(
                          suffixIcon: IconButton(
                            icon: Icon(hidePass ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 19),
                            onPressed: () => setSheet(() => hidePass = !hidePass),
                          ),
                        ),
                      ),
                      if (!isManager) ...[
                        const SizedBox(height: 14),
                        Text('Trainer type', style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700, color: textColor)),
                        const SizedBox(height: 6),
                        pills(const ['class', 'club', 'one'], trainerType,
                            (e) => e == 'club' ? '🗣 Club trainer' : e == 'one' ? '👤 1on1 trainer' : 'Class trainer',
                            (v) => setSheet(() {
                                  trainerType = v;
                                  if (v == 'one') mode = 'online';
                                  if (v == 'club') {
                                    mode = 'online';
                                    if (!allStages.take(7).contains(stage)) stage = 'stage1';
                                  }
                                })),
                        const SizedBox(height: 12),
                        Text('Language', style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700, color: textColor)),
                        const SizedBox(height: 6),
                        pills(const ['English', 'Hindi'], language, (e) => e, (v) => setSheet(() {
                              language = v;
                              if (v == 'Hindi') mode = 'online';
                            })),
                        if (canTwoShift) ...[
                          const SizedBox(height: 12),
                          Container(
                            decoration: BoxDecoration(
                              color: twoOn ? navy.withValues(alpha: 0.06) : softSurface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: twoOn ? navy.withValues(alpha: 0.4) : border),
                            ),
                            child: SwitchListTile(
                              dense: true,
                              value: twoShift,
                              activeColor: navy,
                              title: Text('🔁 Two shifts (online + offline)',
                                  style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w800, color: textColor)),
                              subtitle: Text('Same stage • changes mode by itself at 12:00 noon',
                                  style: GoogleFonts.poppins(fontSize: 10.5, color: secondaryText)),
                              onChanged: (v) => setSheet(() => twoShift = v),
                            ),
                          ),
                        ],
                        if (twoOn) ...[
                          const SizedBox(height: 12),
                          Text('🌅 Morning shift (5:30 AM – 12:00 PM)',
                              style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700, color: textColor)),
                          const SizedBox(height: 6),
                          pills(const ['online', 'offline'], twoMorning, (e) => e == 'online' ? 'Online' : 'Offline',
                              (v) => setSheet(() => twoMorning = v)),
                        ] else if (language == 'English' && !club && !one) ...[
                          const SizedBox(height: 12),
                          Text('Class type', style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700, color: textColor)),
                          const SizedBox(height: 6),
                          pills(const ['online', 'offline'], mode, (e) => e == 'online' ? 'Online' : 'Offline',
                              (v) => setSheet(() => mode = v)),
                        ],
                        if (!one) ...[
                          const SizedBox(height: 12),
                          Text('Stage', style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700, color: textColor)),
                          const SizedBox(height: 6),
                          pills(club ? allStages.take(7).toList() : allStages, stage, (e) => e.replaceAll('stage', 'Stage '),
                              (v) => setSheet(() => stage = v)),
                        ],
                        if (showSection) ...[
                          const SizedBox(height: 12),
                          Text(twoOn ? 'Online stream (for the online shift)' : 'Stream',
                              style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700, color: textColor)),
                          const SizedBox(height: 6),
                          pills(allSections.where((e) => e != 'None').toList(), section == 'None' ? 'A' : section, (e) => StreamNames.short(e),
                              (v) => setSheet(() => section = v)),
                        ],
                        if (twoOn) ...[
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(color: softSurface, borderRadius: BorderRadius.circular(12), border: Border.all(color: border)),
                            child: Text(
                              '🌅 Morning: ${stage.replaceAll('stage', 'Stage ')} ${modeName(twoMorning)}'
                              ' — ${twoMorning == 'online' ? 'join class by 5:25 AM' : 'GPS check-in by 5:20 AM'}\n'
                              '🌇 Afternoon: ${stage.replaceAll('stage', 'Stage ')} ${modeName(twoAfternoon)}'
                              ' — ${twoAfternoon == 'online' ? 'join class by 3:25 PM' : 'GPS check-in by 3:20 PM'}\n'
                              'The app switches by itself at 12:00 noon and back at midnight.',
                              style: GoogleFonts.poppins(fontSize: 11, color: textColor, height: 1.5),
                            ),
                          ),
                        ],
                        if (club) ...[
                          const SizedBox(height: 10),
                          Text(
                            'Runs the $language Club ${stage.replaceAll('stage', 'Stage ')} (clubs are Stage 1–7). Joins only in club hours.',
                            style: GoogleFonts.poppins(fontSize: 11, color: secondaryText, height: 1.4),
                          ),
                        ],
                      ],
                      if (err != null) ...[
                        const SizedBox(height: 12),
                        Text(err!, style: GoogleFonts.poppins(color: error, fontSize: 12, fontWeight: FontWeight.w600)),
                      ],
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          onPressed: saving ? null : save,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: navy,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          child: saving
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : Text('Save changes', style: GoogleFonts.poppins(fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
    // (controllers are not disposed here: the sheet may still be closing)
  }

  Widget _staffRow(dynamic staff) {
    final String id = (staff['_id'] ?? staff['id'] ?? '').toString();
    final String name = (staff['name'] ?? 'Unknown').toString();
    final String phone = (staff['phone'] ?? 'No phone').toString();
    final String role = (staff['role'] ?? 'teacher').toString();
    final String language = (staff['language'] ?? 'English').toString();
    final String mode = (staff['mode'] ?? 'online').toString();
    final String stage = (staff['teacherStage'] ?? 'stage1').toString();
    final String section = (staff['teacherSection'] ?? 'None').toString();
    final bool twoShift = staff['twoShift'] is Map && staff['twoShift']['on'] == true;

    final bool isManager = role.toLowerCase() != "teacher"; // manager / accountant / quality
    final Color roleColor = isManager ? teal : blue;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
      child: Row(
        children: [
          Container(
            width: 39,
            height: 39,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: roleColor.withOpacity(.10),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Text(
              name.trim().isEmpty ? "T" : name.trim()[0].toUpperCase(),
              style: GoogleFonts.poppins(
                color: roleColor,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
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
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    _badge({'manager': 'MANAGER', 'mentor': 'MENTOR', 'accountant': 'ACCOUNTANT', 'quality': 'QUALITY CHECK'}[role.toLowerCase()] ?? 'TRAINER', roleColor),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  phone,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(color: secondaryText, fontSize: 9),
                ),
                if (!isManager)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Wrap(
                      spacing: 5,
                      runSpacing: 3,
                      children: [
                        _badge(language, navy),
                        _badge(
                          mode.toLowerCase() == "online" ? "ONLINE" : "OFFLINE",
                          mode.toLowerCase() == "online" ? teal : warning,
                        ),
                        _badge(stage.toUpperCase(), secondaryText),
                        if (twoShift) _badge("🔁 2 SHIFTS", navy),
                        if (section.toLowerCase() == "onetoone") _badge("👤 1on1", navy),
                        if (section.toLowerCase() == "club")
                          _badge("CLUB", success)
                        else if (section.toLowerCase() != "none")
                          _badge("SEC $section", blue),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: "Edit",
            visualDensity: VisualDensity.compact,
            onPressed: () => _openEditStaff(staff),
            icon: const Icon(Icons.edit_outlined, color: navy, size: 19),
          ),
          IconButton(
            tooltip: "Delete",
            visualDensity: VisualDensity.compact,
            onPressed: () => _confirmDelete(id, name),
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: error,
              size: 19,
            ),
          ),
        ],
      ),
    );
  }

  Widget _choice({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? navy.withOpacity(.08) : softSurface,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: selected ? navy : border,
              width: selected ? 1.2 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(icon, color: selected ? navy : secondaryText, size: 18),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.poppins(
                        color: textColor,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: GoogleFonts.poppins(
                        color: secondaryText,
                        fontSize: 7.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                const Icon(Icons.check_circle_rounded, color: navy, size: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _textField(
    TextEditingController controller,
    String label,
    String hint,
    IconData icon, {
    TextInputType? keyboardType,
    bool obscureText = false,
    Widget? suffixIcon,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(label),
        const SizedBox(height: 5),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          obscureText: obscureText,
          style: GoogleFonts.poppins(color: textColor, fontSize: 11),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: GoogleFonts.poppins(color: secondaryText, fontSize: 10),
            prefixIcon: Icon(icon, color: navy, size: 18),
            suffixIcon: suffixIcon,
            filled: true,
            fillColor: softSurface,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 11,
              vertical: 11,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: navy, width: 1.2),
            ),
          ),
        ),
      ],
    );
  }

  Widget _dropdown<T>({
    required String label,
    required T value,
    required IconData icon,
    required List<T> items,
    required String Function(T) display,
    required ValueChanged<T?> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(label),
        const SizedBox(height: 5),
        DropdownButtonFormField<T>(
          value: value,
          isExpanded: true,
          dropdownColor: surface,
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: secondaryText,
            size: 19,
          ),
          style: GoogleFonts.poppins(
            color: textColor,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            prefixIcon: Icon(icon, color: navy, size: 18),
            filled: true,
            fillColor: softSurface,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 9,
              vertical: 5,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: navy, width: 1.2),
            ),
          ),
          items: items
              .map(
                (item) => DropdownMenuItem<T>(
                  value: item,
                  child: Text(display(item), overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: onChanged,
        ),
      ],
    );
  }

  Widget _card({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(16),
  }) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A155A88),
            blurRadius: 14,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _panelHeader(
    IconData icon,
    String title,
    String subtitle, {
    Widget? trailing,
  }) {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: navy.withOpacity(.09),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: navy, size: 19),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.poppins(
                  color: textColor,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  color: secondaryText,
                  fontSize: 9.5,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing],
      ],
    );
  }

  Widget _sectionDivider(String title) {
    return Row(
      children: [
        Expanded(child: Container(height: 1, color: border)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9),
          child: Text(
            title,
            style: GoogleFonts.poppins(
              color: navy,
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Expanded(child: Container(height: 1, color: border)),
      ],
    );
  }

  Widget _info(IconData icon, String text, Color color) {
    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: color.withOpacity(.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(.18)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.poppins(
                color: textColor,
                fontSize: 8.8,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _badge(String text, Color color) {
    if (text.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(.08),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: GoogleFonts.poppins(
          color: color,
          fontSize: 7.2,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _countBadge(int count) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: navy.withOpacity(.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        "$count",
        style: GoogleFonts.poppins(
          color: navy,
          fontSize: 9,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _headerCount() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: teal.withOpacity(.09),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: teal.withOpacity(.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.groups_rounded, color: teal, size: 15),
          const SizedBox(width: 5),
          Text(
            "${registeredStaffList.length} staff",
            style: GoogleFonts.poppins(
              color: textColor,
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 55, horizontal: 20),
      decoration: BoxDecoration(
        color: softSurface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: border),
      ),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: navy.withOpacity(.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.groups_outlined, color: navy, size: 26),
          ),
          const SizedBox(height: 11),
          Text(
            "No registered staff",
            style: GoogleFonts.poppins(
              color: textColor,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            "Create a trainer or manager from the registration panel.",
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(color: secondaryText, fontSize: 9.5),
          ),
        ],
      ),
    );
  }

  Widget _label(String text) {
    return Text(
      text,
      style: GoogleFonts.poppins(
        color: textColor,
        fontSize: 9.5,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}
