// 🔁 One random id per button press → header "Idempotency-Key".
// If the same request reaches the server twice (double tap, slow internet, the
// app retries), the server runs it ONCE and sends the same answer back.
import 'dart:math';

class IdemKey {
  static final Random _r = Random.secure();
  static const _chars = 'abcdefghijklmnopqrstuvwxyz0123456789';

  /// e.g. "fee-k3x9…" (letters, digits and "-" only — what the server accepts)
  static String make([String prefix = 'req']) =>
      '$prefix-${DateTime.now().millisecondsSinceEpoch}-${List.generate(12, (_) => _chars[_r.nextInt(_chars.length)]).join()}';

  static Map<String, String> header([String prefix = 'req']) => {'Idempotency-Key': make(prefix)};
}
