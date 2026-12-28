/// Whose the waiting replies are (CONTRACT.md rule 11). Free of any Flutter
/// import, like the other rules, so it is tested on the Dart VM. The same rule
/// as the Android SDK's `TelyBotRules` and `TelyBotOwner`.
library;

import 'dart:convert';

import 'sha256.dart';

/// Who a `setUser` token says the customer is: its payload's `sub`, a string or
/// a number, read WITHOUT verifying it (the server does that). Null for
/// anything else: the customer is unknown.
String? tokenSubject(String token) {
  final List<String> parts = token.split('.');
  if (parts.length != 3) {
    return null;
  }
  try {
    final Object? claims = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
    if (claims is! Map) {
      return null;
    }
    final Object? sub = claims['sub'];
    if (sub is String) {
      return sub.isEmpty ? null : sub;
    }
    // A number too big to be held exactly would be another customer's as well.
    if (sub is int) {
      return '$sub';
    }
    return sub is double && sub.abs() < 9007199254740992 ? '$sub' : null;
  } on FormatException {
    return null;
  }
}

/// The short, one-way mark of whose the waiting replies are: it is what is kept
/// in memory and on disk, never the id or the token. An unknown customer is the
/// token itself, so only the very same token is the same customer. Null for no
/// token.
String? ownerMark(String? token) {
  if (token == null || token.isEmpty) {
    return null;
  }
  final String? sub = tokenSubject(token);
  final String identity = sub != null ? 'sub:$sub' : 'token:$token';
  return sha256(utf8.encode(identity)).take(8).map((int b) => b.toRadixString(16).padLeft(2, '0')).join();
}

/// Whether the waiting replies and the unread mark go. [stored]: the mark kept
/// beside the waits; [previous] and [next]: the marks of the token replaced and
/// the new one; [signedOut]: `TelyBot.clearUser` was called.
bool forgetsWaits(String? stored, String? previous, String? next, {required bool signedOut}) =>
    signedOut || (previous != null && previous != next) || (stored != null && stored != next);

/// Whose the waiting replies are, across `setUser`, `clearUser` and the read of
/// the device's copy, in either order.
class TelyBotOwner {
  /// The mark kept beside the waits; null for a visitor's.
  String? get mark => _mark;
  String? _mark;

  /// The app has called setUser or clearUser in this process, and with whom
  /// last.
  bool _said = false;
  String? _user;

  /// Told to forget before the device's copy was read: it goes when it is.
  bool _dropStored = false;
  bool _hasRead = false;

  /// setUser or clearUser. True: forget the waits and the unread mark.
  bool userSaid(String? previous, String? next, {required bool signedOut}) {
    final bool forget = forgetsWaits(_mark, previous, next, signedOut: signedOut);
    _said = true;
    _user = next;
    _mark = next;
    if (forget && !_hasRead) {
      _dropStored = true;
    }
    return forget;
  }

  /// The device's copy was read, kept under [stored]. True: it is not this
  /// customer's. An app that has said nothing keeps it as it is.
  bool read(String? stored) {
    final bool drop = _dropStored || (_said && forgetsWaits(stored, null, _user, signedOut: false));
    _mark = _said ? _user : stored;
    _dropStored = false;
    _hasRead = true;
    return drop;
  }

  /// The page listed its waits: they are whoever is signed in now.
  void listed() {
    _mark = _user;
  }
}
