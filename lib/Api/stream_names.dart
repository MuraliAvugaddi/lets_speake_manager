/// 🧩 Online section letter → the name the office uses
///   A → "Stream E1", B → "Stream E2", C → "Stream E3" …  (E = English)
/// (the database still saves A, B, C — only the name on screen changes)
class StreamNames {
  /// "A" → "Stream E1" ("" / "None" / "All" → "")
  static String of(dynamic section) {
    final s = (section ?? '').toString().trim().toUpperCase();
    if (s.isEmpty || s == 'NONE' || s == 'ALL') return '';
    if (s == 'ONETOONE') return '1on1'; // 👤 one-by-one trainer
    final c = s.codeUnitAt(0);
    if (s.length == 1 && c >= 65 && c <= 90) return 'Stream E${c - 64}';
    return 'Stream $s';
  }

  /// "A" → "E1"
  static String short(dynamic section) => of(section).replaceFirst('Stream ', '');

  /// ["B", "C"] → "E2, E3"
  static String shortJoin(Iterable<dynamic> sections, [String sep = ', ']) =>
      sections.map(short).where((e) => e.isNotEmpty).join(sep);
}
