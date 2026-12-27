// =========================================================================
// 🔀 MERGE UI KIT — the look of "Stream Merge" (Streams tab), shared by
//    English Stages + Hindi Stages, so all three tabs look the same:
//      • MergeCreateCard   white card: icon + "Create merge" + subtitle (+ optional switch)
//      • MergeTile         big square tile (like E1 / E2) with a ✓ when picked
//      • MergeTileRow      7 tiles that fill the row evenly
//      • MergeHint         blue tip → amber "what will happen" box
//      • MergeButton       big blue button, grey until something is picked
//      • MergeHowItWorks   light-blue "How it works" card with 01-04 steps
//      • MergeTwoColumns   create card left, how-it-works right (laptop) / stacked (phone)
//      • MergeActiveHeader "Active merges" title + count pill
// =========================================================================
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class MergeColors {
  static const Color primaryBlue = Color(0xFF2563EB);
  static const Color lightBlue = Color(0xFFE7F2F8);
  static const Color paleBlue = Color(0xFFF5F9FF);
  static const Color textPrimary = Color(0xFF173E5C);
  static const Color textSecondary = Color(0xFF6A8295);
  static const Color border = Color(0xFFD7E7F0);
  static const Color success = Color(0xFF16A34A);
  static const Color warning = Color(0xFFD97706);
  static const Color purple = Color(0xFF7A5AF8);
}

Widget mergeLabel(String text, {Widget? trailing}) => Row(children: [
      Expanded(
        child: Text(text,
            style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700, color: MergeColors.textPrimary)),
      ),
      if (trailing != null) trailing,
    ]);

Widget _iconBox(IconData icon, Color bg, Color fg, {double size = 44}) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Icon(icon, color: fg, size: size * 0.48),
    );

class MergeCreateCard extends StatelessWidget {
  final String subtitle;
  final Color accent;
  final Widget? headerTrailing;
  final List<Widget> children;
  const MergeCreateCard({
    super.key,
    required this.subtitle,
    required this.children,
    this.accent = MergeColors.primaryBlue,
    this.headerTrailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: MergeColors.border),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.035), blurRadius: 20, offset: const Offset(0, 8))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(
          spacing: 12,
          runSpacing: 10,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              _iconBox(Icons.merge_type_rounded, accent.withOpacity(.10), accent),
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Create merge',
                    style: GoogleFonts.poppins(fontSize: 16.5, fontWeight: FontWeight.w700, color: MergeColors.textPrimary)),
                Text(subtitle, style: GoogleFonts.poppins(fontSize: 11, color: MergeColors.textSecondary)),
              ]),
            ]),
            if (headerTrailing != null) headerTrailing!,
          ],
        ),
        const SizedBox(height: 18),
        ...children,
      ]),
    );
  }
}

/// small segmented switch for the card header, e.g. [🌐 Online | 🏫 Offline]
class MergeSegment extends StatelessWidget {
  final List<(String value, String label)> items;
  final String value;
  final ValueChanged<String> onChanged;
  final Color accent;
  const MergeSegment({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
    this.accent = MergeColors.primaryBlue,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: MergeColors.paleBlue,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: MergeColors.border),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final it in items)
          InkWell(
            borderRadius: BorderRadius.circular(9),
            onTap: () => onChanged(it.$1),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: value == it.$1 ? accent : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(it.$2,
                  style: GoogleFonts.poppins(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: value == it.$1 ? Colors.white : MergeColors.textPrimary)),
            ),
          ),
      ]),
    );
  }
}

/// one big tile like "E1 / Stream" → here "S2 / Stage" (sub shows why it is blocked)
class MergeTile extends StatelessWidget {
  final String big;
  final String sub;
  final bool selected;
  final bool enabled;
  final Color color;
  final double width;
  final VoidCallback onTap;
  final String? badge; // e.g. "+2" joined
  const MergeTile({
    super.key,
    required this.big,
    required this.sub,
    required this.selected,
    required this.enabled,
    required this.color,
    required this.width,
    required this.onTap,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final disabled = !enabled && !selected;
    return Opacity(
      opacity: disabled ? .45 : 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: disabled ? null : onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: width,
          height: 58,
          decoration: BoxDecoration(
            color: selected ? color.withOpacity(.12) : const Color(0xFFFAFBFD),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? color : MergeColors.border, width: selected ? 1.6 : 1),
          ),
          child: Stack(children: [
            Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(big,
                        style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: selected ? color : MergeColors.textPrimary,
                            height: 1.1)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(fontSize: 8.5, fontWeight: FontWeight.w600, color: MergeColors.textSecondary)),
                ),
              ]),
            ),
            if (selected)
              Positioned(top: 4, right: 4, child: Icon(Icons.check_circle_rounded, size: 14, color: color))
            else if (badge != null)
              Positioned(
                top: 4,
                right: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 0),
                  decoration: BoxDecoration(color: MergeColors.warning.withOpacity(.14), borderRadius: BorderRadius.circular(8)),
                  child: Text(badge!,
                      style: GoogleFonts.poppins(fontSize: 9, fontWeight: FontWeight.w800, color: MergeColors.warning)),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// lays [count] tiles evenly across the card (7 stages fit on one line on a laptop)
class MergeTileRow extends StatelessWidget {
  final int count;
  final Widget Function(int i, double width) tile;
  const MergeTileRow({super.key, required this.count, required this.tile});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      const gap = 8.0;
      final perRow = c.maxWidth >= 560 ? count : 4;
      final w = ((c.maxWidth - gap * (perRow - 1)) / perRow).clamp(56.0, 120.0);
      return Wrap(spacing: gap, runSpacing: gap, children: [for (int i = 0; i < count; i++) tile(i, w)]);
    });
  }
}

class MergeHint extends StatelessWidget {
  final String? text; // null → the blue "pick …" tip
  final String tip;
  const MergeHint({super.key, required this.text, required this.tip});

  @override
  Widget build(BuildContext context) {
    final empty = text == null;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: Container(
        key: ValueKey(text ?? tip),
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: empty ? MergeColors.paleBlue : const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: empty ? const Color(0xFFDCEBFF) : MergeColors.warning.withOpacity(.35)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(empty ? Icons.info_outline_rounded : Icons.merge_type_rounded,
              size: 18, color: empty ? MergeColors.primaryBlue : MergeColors.warning),
          const SizedBox(width: 9),
          Expanded(
            child: Text(text ?? tip,
                style: GoogleFonts.poppins(fontSize: 11.5, color: const Color(0xFF36516E), height: 1.5)),
          ),
        ]),
      ),
    );
  }
}

class MergeButton extends StatelessWidget {
  final String label;
  final bool enabled;
  final bool busy;
  final VoidCallback onPressed;
  const MergeButton({super.key, required this.label, required this.enabled, required this.busy, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: ElevatedButton(
        onPressed: enabled && !busy ? onPressed : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: MergeColors.primaryBlue,
          disabledBackgroundColor: MergeColors.primaryBlue.withOpacity(0.35),
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: busy
            ? const SizedBox(width: 21, height: 21, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
            : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(Icons.merge_type_rounded, size: 20),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(label,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(fontSize: 13.5, fontWeight: FontWeight.w700)),
                ),
              ]),
      ),
    );
  }
}

class MergeHowItWorks extends StatelessWidget {
  final List<(String title, String text)> steps;
  const MergeHowItWorks({super.key, required this.steps});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: MergeColors.lightBlue,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFD9E9FF)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          _iconBox(Icons.help_outline_rounded, Colors.white, MergeColors.primaryBlue),
          const SizedBox(width: 12),
          Text('How it works',
              style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700, color: MergeColors.textPrimary)),
        ]),
        const SizedBox(height: 18),
        for (int i = 0; i < steps.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == steps.length - 1 ? 0 : 14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(9)),
                child: Text('0${i + 1}',
                    style: GoogleFonts.poppins(fontSize: 10, fontWeight: FontWeight.w700, color: MergeColors.primaryBlue)),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(steps[i].$1,
                      style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w700, color: MergeColors.textPrimary)),
                  const SizedBox(height: 2),
                  Text(steps[i].$2,
                      style: GoogleFonts.poppins(fontSize: 11, color: MergeColors.textSecondary, height: 1.45)),
                ]),
              ),
            ]),
          ),
      ]),
    );
  }
}

class MergeTwoColumns extends StatelessWidget {
  final Widget left;
  final Widget right;
  const MergeTwoColumns({super.key, required this.left, required this.right});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth >= 960) {
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 5, child: left),
          const SizedBox(width: 22),
          Expanded(flex: 4, child: right),
        ]);
      }
      return Column(children: [left, const SizedBox(height: 16), right]);
    });
  }
}

class MergeActiveHeader extends StatelessWidget {
  final String title;
  final String pill;
  final bool live;
  const MergeActiveHeader({super.key, required this.title, required this.pill, this.live = false});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Flexible(
              child: Text(title,
                  style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700, color: MergeColors.textPrimary)),
            ),
            if (live) ...[
              const SizedBox(width: 8),
              Text('● Live', style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w700, color: MergeColors.success)),
            ],
          ]),
          Text('Stays on until you unmerge (or the absent trainer taps "I\'m back").',
              style: GoogleFonts.poppins(fontSize: 11, color: MergeColors.textSecondary)),
        ]),
      ),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(color: MergeColors.lightBlue, borderRadius: BorderRadius.circular(20)),
        child: Text(pill,
            style: GoogleFonts.poppins(fontSize: 10.5, fontWeight: FontWeight.w700, color: MergeColors.primaryBlue)),
      ),
    ]);
  }
}